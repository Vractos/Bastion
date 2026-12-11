# Bastion architecture

This document explains how Bastion is built and why. Read it before you change code.
Code comments point to its sections by name, for example "ARCHITECTURE.md, Known limits".
How to build, test and run Bastion is in `docs/DEVELOPMENT.md`.

## What Bastion is

Bastion is a website blocker for macOS 27, written in Swift 6 and SwiftUI. It blocks the
sites you list, and it has a built-in "Adult content" preset. It does not block Mac apps.

It has four ways to block:

- **The Always-on list.** Its sites are always blocked.
- **Focus sessions.** A countdown that blocks the lists and the sites you choose. A
  **Normal** session can end early after a wait (10 minutes by default). A **Locked**
  session cannot end before its timer runs out.
- **Schedules.** Lists and sites blocked on chosen days between two times of day.
- **Daily limits.** An allowance a day for any lists plus sites, shared by all of them.
  It is either a number of minutes a day (when they are used up, the sites are blocked
  until local midnight) or a number of opens a day ("5 opens a day, 20 minutes each"): the
  sites are blocked except while an open runs.

Sessions, schedules and limits each pick block lists and, next to them, sites of their own
that belong to no list.

Bastion is built to resist bypass. Anything that blocks less waits behind a cooldown
(24 hours by default). The goal is friction, not proof: an administrator who uses `sudo`
on purpose can always remove it (see "Known limits").

The app has a main window (Now, Block lists, Schedules, Limits, Settings), a menu bar item
with a quick start for Normal sessions, and a shield page that blocked tabs are sent to.
It follows the system's dark or light appearance.

## Two processes and the trust boundary

Bastion runs as two processes. Policy is decided and enforced only in the root one.

| Process | Runs as | Started by | Job |
|---|---|---|---|
| `BastionDaemon` | root | a LaunchDaemon with `KeepAlive` | The single source of truth. Stores the state, decides what is blocked, writes the hosts file, supervises the app. |
| `Bastion.app` | the user | a LaunchAgent with `KeepAlive`, installed root-owned in `/Applications` | The window, the menu bar item and the tab watcher in one process. Shows the daemon's state and sends requests. |

The app is a client, and the daemon treats it as hostile. The app says *what* it wants.
The daemon alone decides whether that blocks more or less, and when it applies.

### The daemon

- It keeps lists, sessions, schedules, limits, usage counters and waiting changes in its
  state file (see "Persistence").
- It works out what is blocked right now, writes that into a marked section of
  `/etc/hosts` and flushes the DNS cache (see "How blocking works").
- It queues every change that blocks less behind the cooldown (see "Policy model").
- It runs every timer on one trusted clock that changing the system time does not move
  (see "ClockReading and the trusted clock").
- It supervises the app and restarts it when it goes silent (see "App supervision").
- It installs updates, which it fetches and checks itself (see "Updates").
- It calls system tools (`launchctl`, `dscacheutil`, `killall`) through `ToolRunner`, which
  stops a tool that has not finished after 10 seconds. One hung tool would otherwise hold
  its caller for good; for the DNS flushes that would mean no flush ever again.
- A planned stop (launchd's SIGTERM) ends the tick loop and saves the state once more
  before the daemon exits (see "Persistence").
- Every reply carries `DaemonHealth`: whether the state was saved and whether the hosts
  file is enforced. The app can then warn instead of showing a block that would not
  survive a restart.

The daemon target (`BastionDaemon/`) stays thin: the entry point, DNS flushes, restarting
the app, running tools, logging, and the network and file effects of an update. Its logic
lives in `BastionEngine`, where it is tested.

### The app

- **Tab watcher.** About once a second it reads the active tab of every window of each
  browser it can script, and sends a blocked tab to the shield page (see "The tab watcher
  and the shield page").
- **Usage.** It tells the daemon which daily limits are in use and whether it can see
  usage at all. It never sends an amount of time (see "Daily limits and usage").
- **Interface.** The main window, the menu bar item and the notification banners.
- **Onboarding.** A short setup in its own window, shown instead of the main window until
  it is finished once (see "First-run onboarding").
- launchd starts it without a window (`--background`) at login and again whenever it is
  quit. It is in the Dock only while its main window or the onboarding window is open.
- **Open links.** It handles `bastion://` links, the Open button of an opens shield, in
  `AppDelegate` (`application(_:open:)`, then `OpenLinkInbox`), and the windows take no
  external events (`.handlesExternalEvents(matching: [])`), so a click
  never opens the window. This is the one way into the app from outside that is not the
  daemon (see "The open link").

### Three libraries

The local package `Packages/BastionCore` has three libraries. None imports SwiftUI or
AppKit.

| Library | Linked by | Holds |
|---|---|---|
| `BastionCore` | the app and the daemon | Three kinds of code: the wire contract (the request, reply and status types and the values they carry), the policy functions both sides call (`PolicyLimits`, `Change.target`, the schedule and limit checks, the deletion and limit rules), and the app's own pure logic, kept here so it is tested. The daemon links all of it but uses only the first two. |
| `BastionEngine` | the daemon only | The state, the policy, the trusted clock, the hosts file, the state file and the daemon's run loop. |
| `BastionWording` | the app only | The English wording of the interface and the banners: durations, counts, times of day, schedules, limits, waiting changes, refusals, the delete alert and the notification texts. Foundation only, so it is tested like the rest. |

The app-only part of `BastionCore` is the folders `Watching/` (all but `UsageMeasurement`,
which a usage report carries), `Notifications/`, `Preferences/`, `Starters/`,
`Onboarding/`, `Presets/`, `Focus/` and `Integrations/`, and a few
files in the shared folders: the XPC client and its reply order, `BlockDecider`,
`ListDeletionConsequences`, `ExtraSiteCoverage`, `URLComponents.isWebPage`,
`LimitUsageDecider`, `LimitMinutesStep`, `WallTimeJitter`, `Schedule.nextToOpen` and
`PolicyError.onlySaysAlreadyDone`. The open link's parts are in `Watching/`: `OpenLink`,
`OpenToken`, `OpenTokenBook`, `OpenLinkClaim` and `ShieldOpens`. The package's README lists
them in its folder map. So what crosses the wire, and what the daemon decides by, is the
rest of the library.

Two rules about opens are shared. `OpenAvailability` says whether an open can start;
the daemon's `startOpen`, the Limits row's button and the shield all ask it.
`ActiveBlocks.blocksEvery`, which it calls, matches sites with `DomainMatcher`, so the
matcher is shared too.

**The app target never links `BastionEngine`.** This keeps "policy is enforced only in the
daemon" true at compile time: the app cannot even name `BlockingState`, `FocusSession` or
`ClockReading`. The app does word what the daemon will do ("this takes 24 hours"). For that
it calls the same pure function in `BastionCore` that the daemon decides by, never a copy
of the rule. The daemon never links `BastionWording`: it has nothing to say to a person.

## IPC

The app and the daemon talk over one XPC Mach service, named in `DaemonService`.

- **One message.** The protocol `DaemonXPC` has one method. It takes an encoded
  `DaemonRequest` and replies with an encoded `DaemonReply`, both as JSON
  (`BastionJSON`). XPC can carry only Objective-C types. Sending our own enums as JSON
  keeps them exhaustive on both sides.
- **Requests.** The app can ask for the status, submit a `Change`, cancel a waiting
  change, start a session, ask to end it early, take that request back, report usage,
  start an open of an opens limit, use an emergency pass, and ask for an update to be
  installed (see "Updates").
  There is no request that sets state directly.
  - A session on lists and sites of its own is `startSessionWithSites`. It is a new case
    and not a field added to `startSession`, because a case never gets a new field: an
    older app's `startSession` still decodes.
  - `startOpen(limitID:)` is not a `Change`. It changes no configuration, spends only the
    limit's own allowance and removes only that limit's own block, never another source's.
    It is the one sanctioned way to block less at once: the cooldown guarded the allowance
    when the limit was made or raised, so waiting again would only repeat that rule. The
    daemon refuses it by `OpenAvailability` (see "Daily limits and usage").
  - `useEmergencyPass(target:)` is the second, and last, sanctioned way to block less at
    once. It spends one of the passes a week the person set, and raising that number
    waited the cooldown (`Change.setEmergencyPasses`). It ends a session, or lifts one
    limit or one schedule, never another source's block. The daemon refuses it by
    `EmergencyPassAvailability` (see "Emergency passes").
- **Replies.** `status` (a read-only `StatusSnapshot` and the `DaemonHealth`), `refused`
  (a `PolicyError`; nothing changed), `unavailable` (the daemon cannot serve requests,
  for example while its state is unreadable; what was blocked stays blocked) and
  `malformedRequest`.
- **The once-a-second poll.** The app's usage report is its poll: the reply is a fresh
  status. The app's request times out after 3 seconds, and it treats a status older than
  5 seconds as stale. A failed connection is replaced with a new one. In the app this is
  `DaemonConnection`; `AppModel` only takes in the snapshots it lets through.
- **End times, not time left.** A status says when a session ends and when a waiting
  change applies, as wall times the daemon works out for each status from its trusted
  deadlines. It carries no time left, so it stays the same from one second to the next,
  and the app counts down from the end times itself. `AppModel` keeps each part of the
  status in its own observed property and keeps a wall time it already has when the
  same one comes back a few microseconds off (`WallTimeJitter`), so a screen is redrawn
  only when what it shows changes. Only a daily limit in use changes every second.
- **Code signing, both ways.** The daemon accepts only a client signed as the app by the
  expected team. The app accepts only a daemon signed as the daemon by the same team.
  Without the second check, any process of the user could register the same service name
  in the user's own launchd domain and tell the watcher "nothing is blocked". Both checks
  pin the Team ID and the bundle identifier, not the certificate's name, which changes
  when the certificate is reissued. Both are tested.
- **Size.** Requests over 64 KiB are refused before they are decoded.
- **Ordering.** The daemon puts every request on one queue that a single task drains.
  A task per request would let requests overtake each other, so "end early" followed by
  "keep session" could be applied the other way round. A client that leaves goes through
  the same queue, after every request it sent.
- **A client leaving.** The daemon exports one connection object per client and hears
  when it is invalidated. If that client's latest report was measuring usage, the daemon
  treats the departure as "usage cannot be measured" (see "Fail-closed rules").
- **Who can connect.** Any process signed as the app by the expected team, from any
  logged-in user. A copy of the app in another login session reports that it cannot see
  usage, so it never blocks or unblocks on its own.
- **Versions.** The app and the daemon are installed together (by `install.sh` and by an
  update alike), so the status only has to be read by the app of the same version: a field can leave it, and an app of another
  version may then find the daemon's answers unreadable until both are updated. Requests
  stay readable for longer. An older app's report is refused as malformed, which the
  daemon treats as silence. Its changes still work: a `Change` case is never given a new
  field (a missing key does not decode), so a new payload is a new case and the old one
  stays.

## How blocking works

Two layers block: the hosts file, written by the daemon, and the tab watcher, run by the
app. Each one keeps working while the other is down.

### The hosts file

- The daemon writes a marked section into `/etc/hosts`. The section runs from
  `# >>> Bastion (managed block list, changes are overwritten)` to `# <<< Bastion`. Each
  blocked name gets a `0.0.0.0` line and a `::` line. A rule on a site also blocks its
  `www.` form. Everything outside the section is kept.
- After a write it flushes the DNS cache. Flushes run one at a time, with at most one
  waiting, so quick changes do not pile them up.
- It rebuilds the section only when the set of blocked names changes, and writes only when
  the file differs. With the Adult content preset on, the section is about 154,000 lines
  (5.6 MB).
- It watches the file by path (`lstat`, including the change time) and puts its section
  back when someone edits it. It reads and writes raw bytes and replaces the file
  atomically. A symlink at the path is replaced by a real file.
- The hosts file is used, and not a local DNS proxy, because `/etc/hosts` is honoured
  whichever resolver is active, also when a VPN manages DNS.
- The hosts file has no wildcards, so a subdomain that is not listed is caught only by the
  tab watcher.

### The tab watcher and the shield page

- About once a second, the watcher reads the active tab URL of every window of each
  running browser it can script, through AppleScript. The list is
  `ScriptableBrowser.all`: Dia, Safari, Google Chrome, Arc, Brave, Microsoft Edge,
  Vivaldi and Chromium. A browser that is not running is never sent an Apple Event.
  macOS asks once for each browser whether Bastion may control it (Automation consent).
  The watcher sends a browser no Apple Event until that is answered, and the question is
  asked apart from the reading, off the main actor (see "Automation consent and the
  watcher hold"). During onboarding the watcher holds back the browsers not asked yet, so
  the Browser access step asks in context.
- A tab whose site is blocked is redirected to the shield page. The page is
  `Bastion/Shield/shield.html` inside the app bundle, opened as a `file://` URL. The
  query carries the site, the end of the block, whether the app writes times with a 12- or
  a 24-hour clock (`ShieldClock`), the accent and the optional shield message
  (`ShieldAppearance`). The page writes only through `textContent` and accepts only the
  five accent names.
- The shield page never navigates by itself. When a block ends, the watcher recognises
  its own shield tab and sends it back to the site (`ShieldReturn`). Permanent blocks have
  no way back. A shield in a background tab goes back when that tab is next in front.
- The watcher runs its own loop against the last blocks the daemon reported. It keeps
  blocking while the daemon cannot be reached. It carries its own copy of the Adult
  content list, so the preset also covers subdomains and browsers that ignore the hosts
  file.
- A browser that does not answer in time, or whose tabs take longer than half a second
  to read, is skipped for 20 seconds (`BrowserPauses`). Its tabs count
  as unread meanwhile. Each look is marked with a signpost (category `watcher`), so its
  cost can be measured in Instruments.
- The decisions are pure code in `BastionCore` (`BlockDecider`, `UsagePass`,
  `ShieldQuery`, `ShieldReturn`, `TabReading`, `BrowserPauses`), where they are tested:
  where each tab goes (`TabDestination`) and how each browser's last look went
  (`BrowserWatchStatus`, the only part of the watcher that Settings reads). The app keeps
  the AppleScript and AppKit parts: `TabWatcher` runs the loop and each pass, and
  `TabShielder` redirects the tabs of one pass.
- `BlockDecider` names a reason in a fixed order: permanent blocks, then the Adult content
  preset, then every other temporary block, and an opens limit last, so the opens shield
  appears only when an opens limit is the only reason. A leniency that leaves a page open
  for one pass (usage that cannot be measured right now) is asked about every reason that
  blocks the page, never only the first, so it cannot hide a block that stays.
- A site a session or a schedule blocks on its own, outside its lists, has its own
  wording ("one of the sites this focus session blocks"), from `BlockReason.sessionSite`
  and `.scheduleSite`. It counts down and goes back like the list wording.
- An opens shield has four states, from `OpenAvailability` and written into its address
  as `open`: `ready` (an open can start: the button), `gap` (the gap after the last open
  runs: the button waits and wakes by itself at the gap's end), `used` (every open of
  today is used: no button) and `elsewhere` (an open would not unblock the site right now,
  for example because another source blocks it too: no button). The address also
  carries the opens left, the opens a day, the minutes each and, during the gap, its end
  (`next`, seconds since 1970) and length. The page reads the gap's end from its address
  and counts down to it on its own clock; it never asks the app.
- A shield already in a tab is reloaded with a newer one when what it says no longer holds
  while its page is still blocked: the session it names has ended but an opens limit still
  blocks the site, the opens of an opens shield came back, or its token is no longer the
  app's (`ShieldQuery.isCurrent`). It keeps the look it was opened with, and it is never
  reloaded only because a time it counts down to moved.
- The shield never offers an unblock button, with one exception: an opens shield, while an
  open can start, has a button that starts one (see "The open link"). It unblocks only what
  the opens limit would allow from the app's Limits screen anyway.

### The open link

An opens shield's button follows `bastion://open?limit=<UUID>&token=<32 hex>`. The page
builds the link from checked parts of its own address (`limit`, `token`, `scheme`).

- The scheme is set per build by the `BASTION_URL_SCHEME` build setting, which
  `Support/Bastion-Info.plist` registers: `bastion` in Release, `bastion-dev` in Debug, so
  a development build never takes the installed app's links.
- Any web page or local process can open such a link, so it is untrusted input.
  `OpenLink` accepts exactly that form: one of the two schemes, the host `open`, no path,
  user, password, port or fragment, and a query of exactly one `limit` (a UUID) and one
  `token` (32 characters of `0-9a-f`). Anything else is ignored.
- The token is the only fence. `OpenTokenBook` holds one random token per opens limit,
  only in the app's memory; the daemon never sees it. Every shield of that limit carries
  the same token. It is spent when the daemon accepts an open, and kept when the daemon
  refuses one. A link with any other token, including one from a shield made before the
  app restarted, starts nothing and shows nothing; the watcher then gives that shield the
  current token.
- macOS brings an app forward whenever it hands it a link. `LinkFocus` gives focus back to
  the app that was in front, so a page cannot bring Bastion up with a made-up link, and a
  click on Open stays in the browser. Only a start the daemon refused opens the Limits
  screen, to say why.
- Even a valid link decides nothing. The app sends `startOpen`, and the daemon decides by
  `OpenAvailability`, the same rule the shield's state comes from. A page that reads a
  shield's address can therefore start at most one open, and only one the daemon would
  allow anyway.
- The gap's end on the page is rounded up to the whole second, so rounding never wakes the
  button before the daemon's gap is over.

### Daily limits and usage

- A limit is on any lists plus sites of its own (`LimitSubject.listsAndSites`; the older
  `.site` and `.list` still decode). It is one allowance shared by all its sites. Lowering
  a limit applies at once. Raising, deleting or moving it waits (see "Blocking more is
  instant, blocking less waits").
- A limit's `LimitAllowance` is one of two kinds. **Time a day** (`.timePerDay`): the
  sites are open until today's minutes are used. **Opens a day**
  (`.opens(count:minutesEach:gapMinutes:)`): the sites are blocked except while an open
  runs. An open can start while today has opens left, the gap after the last open is over,
  no open runs, the limit covers a site, and some of its sites are blocked by nothing else
  (`OpenAvailability`). An opens limit keeps its minutes a day, validated but never
  counted, so switching back is always valid.
- **Opens run on the trusted clock.** `BlockingState.startOpen` counts the open in today's
  usage and starts an `OpenTimer`. The open ends at its planned end, or sooner when the
  limit's minutes each are lowered meanwhile; nothing makes it longer. The end is recorded
  at the planned end even when the tick that sees it is late (after sleep, say), and an
  end brought forward by an edit is recorded when the edit applied, never earlier, so
  lowering the minutes cannot bring the next open closer. The gap counts from that
  recorded end.
- The count of opens resets with the usage day, under the same rules as the minutes. The
  timers live outside `DailyUsage` on purpose: the daily reset replaces that value whole,
  which would end an open that runs past midnight and erase its gap. Such an open counts
  for the day it started, and its gap carries over.
- The app reports no usage for an opens limit (`LimitUsageDecider` leaves them out), and
  the daemon charges it none.
- **Usage is measured by the daemon.** Once a second the app reports which limits are in
  use and a `UsageMeasurement`:
  - `.measuring`: the app can see what is in front.
  - `.interrupted`: the app cannot see for a moment (a browser did not answer, no reading
    yet, the login session is not on screen).
  - `.unmeasurable`: a browser Bastion cannot read is in front.
- The daemon charges the time that passed on its own trusted clock. A repeated or delayed
  report cannot add or hide usage. A silence or an interruption of up to 10 seconds is
  charged in full when reports come back. A longer one blocks every limited site.
- Only the visible tab of the front window of the frontmost browser counts, while the
  screen is on and unlocked. A tab that is merely open costs nothing. Every browser
  Bastion reads shares one budget.
- **Browsers Bastion cannot read** are listed in `UnreadableBrowser.all` (Firefox and its
  relatives, Opera, Orion and others, and the beta channels of the readable ones). Web
  apps installed from a browser count as browsers Bastion cannot read. While one is the
  frontmost app, nothing is charged and every limited site is blocked at once, through the
  hosts file. A browser Bastion reads but cannot read right now (no Automation consent, a
  second running copy) counts the same way while it is in front. One that runs only in the
  background changes nothing.
- A used-up limit is blocked until local midnight. The reset follows the local date, but
  comes no sooner than 20 trusted hours after the one before.

### Fail-closed rules

When Bastion cannot tell, it blocks.

- **Unreadable state.** If both state files are unreadable, or there is no state while the
  hosts file has a Bastion section, the daemon keeps enforcing exactly that section. It
  refuses requests, reports the problem and retries loading. It never answers "I don't
  know" with "nothing is blocked". There is no "could not read it, start empty" path.
- **Usage that cannot be measured** blocks every site under a limit of time a day. That
  covers silence over 10 seconds, a browser Bastion cannot read in front, and the app
  leaving while it was measuring. Only a measured report ends an unmeasurable spell. An
  interruption, silence, sleep or a daemon restart does not.
- **Opens limits are the one exception.** They count opens, not time, and each open runs
  on the daemon's trusted clock, so they need no usage measurement. Unmeasured usage
  neither opens nor blocks them (`BlockReason.ofOpensLimit`): their sites are blocked
  except while an open runs, measured or not.
- **The daemon unreachable.** The tab watcher keeps blocking against the last blocks it
  received.
- **Unknown values.** An unknown `UsageMeasurement` decodes as `.unmeasurable`.
- **A running session** keeps blocking everything it started with, even if its lists
  change.

### App supervision

Every request from the app is a sign of life. After 15 seconds of silence the daemon
restarts the app's launchd job, or loads it again if it was unloaded. A restart that did
not help is repeated a minute later. Sleep does not count as silence: the supervisor
notices a long gap between its own ticks. While the watcher is down, sites under a daily
limit are blocked, because usage cannot be measured.

## Policy model

### Blocking more is instant, blocking less waits

Every user action that changes what is blocked is a `Change`: add or remove a list or a
rule, rename a list, switch the Adult content preset, set the end-early wait or the
loosening cooldown, and add, edit or delete a schedule or a limit.

Several sites that belong together travel in one change, so they apply whole or not at
all: New list sends the list with its ticked sites (`addListWithRules`), and a suggested
site sends all its domains (`addRules`). One change carries at most
`PolicyLimits.maximumRulesPerChange` rules, which keeps the largest request under the size
limit. A rule the list already has is skipped. Adding a site back withdraws its queued
removal, alone or with other sites (`ChangeTarget.overlaps`).

`BlockConfiguration.effect(of:)` classifies each change in one exhaustive switch:

- A change that **blocks more**, or blocks the same, applies at once.
- A change that **blocks less** waits for the loosening cooldown (24 hours by default)
  as a pending change. Removing a site, raising a limit, switching the preset off,
  shortening a cooldown and deleting a list that has sites all wait. Renaming a list and
  deleting an empty list block nothing less, so they apply at once.
- A mixed change, such as a schedule edit that adds one hour and removes another, waits
  as a whole.
- Adding sites or lists to a schedule or a limit is instant; removing any waits. This is
  decided structurally, by what the edit names, never by the sites the lists hold now:
  the new definition must name every list and every site of its own the old one named
  (`ScheduleDefinition.coversEverySite(of:)`, `LimitSubject.covers(_:)`).
- For a limit, `LimitDefinition.loosening(from:)` names why an edit blocks less
  (`LimitLoosening`): it drops sites, changes the kind (time to opens or back, which
  waits both ways), raises the minutes, or raises the opens (more opens, longer opens or
  a shorter gap). Fewer or shorter opens and a longer gap are instant. The app words its
  notes from the same value.

Each change also has a target (`Change.target`, in `BastionCore`). It keeps contradictory
changes out of the queue, and lets the app find what is waiting about one thing. A
pending change can be cancelled. Cancelling only keeps the stricter state.

### Sessions

A session blocks the lists it was started with, as they were at the start, and its sites
of its own. Both are a frozen copy in `FocusSession`, never shrunk: the sites belong to no
list, and nothing is added to them later. On the shield, a site of its own is
`BlockReason.sessionSite`. A Normal
session can be asked to end early; it then keeps running for the end-early wait, and
"keep session" takes the request back. A Locked session has no end-early request at all.
Sessions last from 1 minute to 24 hours.

### Schedules

A schedule blocks its lists on chosen days between a start and an end minute, and can run
past midnight. It blocks its lists as they are now, not as they were when its window
opened. Its sites of its own (`ScheduleDefinition.rules`) are standing configuration, like
its lists: they belong to the schedule, are never saved into a list, and an edit can
change them. On the shield, such a site is `BlockReason.scheduleSite`. An edit applies at
once only if the new schedule names every list and site the old one named and covers it
at every minute of the week. Anything else waits.

### Emergency passes

A pass is a way out the person sets up in advance: 0 to 3 a week, 0 (off) by default, so
an update never hands one out. More passes wait the cooldown; fewer apply at once. A pass
is used only from Settings, after a 10-second wait in the app's sheet (friction only; the
daemon decides). `EmergencyPassAvailability` is the one rule: passes on, one left, the
target running, not lifted already.

- **A session** ends at once, Normal or Locked.
- **A limit** is lifted for the rest of the usage day: it blocks nothing and is charged
  nothing until the daily reset, which keeps its trusted-clock rule, so moving the date
  neither ends the lift early nor stretches it. Then it counts again from zero.
- **A schedule** is lifted until its open window closes, or the daily reset if that comes
  first. Its next window blocks again.
- Everything else keeps blocking: the Always-on list, the Adult content preset, sessions,
  other schedules and limits, and waiting changes keep their wait.
- A pass comes back `PolicyLimits.emergencyPassRecharge` (7 days) after its use, on the
  trusted clock. The uses and the lifts (`PassLift`) live in `BlockingState`, outside
  `DailyUsage`, like the open timers.

### Bounds

`PolicyLimits` holds the bounds on everything the user can set: durations, numbers of
lists, rules, schedules and limits, and name lengths. For opens limits it holds
`opensPerDay` (1 to 50), `openMinutes` (1 to 240) and `openGapMinutes` (0 to 24 hours). A
session, a schedule or a limit has at most `maximumRulesPerChange` sites of its own, which
keeps its request under the size limit. The daemon validates against it, and the app's
pickers read the same values. Unbounded values are traps: an infinite cooldown
could never be undone, and a state file that grew without limit could one day fail to
load.

### BlockingState transactions

`BlockingState` (in `BastionEngine`) holds the trusted clock, the configuration, the
session, the pending changes, the schedules and the usage. Every state change goes
through its public calls, and there is no second path:

- Each call takes the current `ClockReading`.
- Each call is a transaction: it works on a copy and commits only if nothing threw, so a
  failed call leaves the state untouched.
- Each call returns the `StateEvent`s it caused (a session ended, a schedule window
  opened, a pending change applied, and so on).

`BlockingCoordinator` is the daemon's loop around it. It handles each request and each
once-a-second tick, saves the state, enforces the hosts file and reports health. Side
effects come in as injected values and closures, which is why the daemon's logic is tested
without root. Its public methods are synchronous, so each request and tick is atomic.

### ClockReading and the trusted clock

A `ClockReading` is one moment read from every clock the daemon has: the boot session,
the continuous clock (which keeps counting during sleep and cannot be set by the user),
the wall clock, and the offset of local time from UTC. It is passed in everywhere, so
tests control time.

`TrustedClock` turns readings into trusted time. It only moves forward. Within one boot it
trusts only the continuous clock, so changing the system time does not shorten a session
or a cooldown. The continuous clock restarts at zero on reboot, so across a restart only
the wall clock is left to measure with (see "Known limits"). A wall clock set to the past
counts as no time.

**Only schedules and the daily reset of limits follow the wall clock**
(`ClockReading.utcOffset`). They follow local time by nature. The daily reset is also
held to the trusted clock: a new day starts no sooner than 20 trusted hours after the one
before, so changing the date cannot hand out a fresh budget. Every other timer runs on
the trusted clock.

## Persistence

### The state file

- The daemon's state lives in `/Library/Application Support/Bastion/`, a root-owned
  folder (mode 0700). It holds `state.json`, an identical `state.backup.json` (both 0600)
  and the Adult content list (`adult-content.txt`), which the daemon reads at start.
- Both files are written atomically. The folder is closed before anything is written, so
  the lists are never readable by other users, not even for a moment.
- `StateFile` wraps the state in a versioned envelope with a `schemaVersion`. A newer
  schema is refused. The version is checked before the shape of the state.
- Saved types use labelled enum payloads. A field added later gets a default, so older
  files keep loading. `StateFileTests` fails for any saved key that is not classified in
  `keysWithDefaults`.
- These fields have defaults: a session's and a schedule's `rules` (none), a limit's
  `allowance` (time a day), `openTimers` (none running, none ended), each usage
  entry's `opens` (none started), `emergencyPassesPerWeek` (0, off), `emergencyPassUses`
  and `passLifts` (none). A limit on lists plus sites is its own `LimitSubject`
  case, `listsAndSites`, so limits saved as `.site` or `.list` still decode.
- `Change` is the exception: its coding is synthesized, which gives a missing key no
  default. A change that needs a new field becomes a new case (`addListWithRules` next to
  `addList`), so queued changes in older files, and an older app's requests, still decode.
- The state is saved after every event, and at least once a minute to refresh the clock
  checkpoint. A planned stop (launchd's SIGTERM) saves once more before the daemon exits.
  Up to 60 seconds of counted usage can be lost if the daemon dies between two saves.

### Preferences

Choices that never change what is blocked are the app's own preferences, kept in the
app's `UserDefaults`. The daemon never reads them, so they have no cooldown. Editing them
by hand gives a different colour, sentence or fewer banners, never a way around a block.

- The accent colour (five presets, amber by default).
- The shield message: none, one of three built-in sentences, or the user's own text of at
  most 120 characters.
- The five notification switches, and the notification baseline (see below).
- Whether to check for updates automatically (on by default).
- Per-list suggestion settings (category, hidden suggestions, removed sites) and the lists
  last used for a session.
- Whether onboarding is done (see "First-run onboarding").
- Session presets, which preset started the running session, and the Focus and
  integration switches (see "Presets, macOS Focus and integrations").

**Notifications.** The daemon's events never leave it. The app derives banners from two
statuses in a row (`NotificationDecider`, in `BastionCore`). It compares a small baseline
with no countdowns in it, saved in its defaults, so a restart repeats nothing. A change
that took effect is inferred from it leaving the queue at its due time. Banners have no
sound: a session ended, 5 minutes left on a limit, a limit used up (off by default), a
waiting change took effect, and an emergency pass came back (off by default). An open of an opens limit that is about to end gets a banner 2
minutes before (`NotificationDecider.openEndingWarning`), under the same switch as the
5-minute limit banner; an open of 2 minutes or less gets none, and opens limits get no
5-minute or used-up banner.

## Presets, macOS Focus and integrations

All three live in the app. None is a way around a block: each ends in an ordinary
`startSessionWithSites` (or `requestSessionEnd`), which the daemon decides as for a click.

- **Session presets** (`SessionPreset`, `SessionPresetBook`) name a session's lists, sites,
  length, strictness and macOS Focus. A preset only describes a request, so saving one is
  no `Change` and waits for nothing. Now's preset menu fills the session in from one; the
  menu bar panel shows them in place of the three lengths, and a Locked preset opens Now
  to be started there. The app writes down which preset started the running session
  (`PresetSessionMark`); the daemon knows sessions, not presets.
- **Bastion to Focus.** No public API lets an app turn a Focus on, so the person makes a
  shortcut named "Bastion Focus", and the app runs it with `/usr/bin/shortcuts` and the
  input `Work on` or `Work off` (`FocusAction`). `FocusSyncDecider` turns a preset's Focus on
  once when its session starts and off once when it is over, and leaves alone a session
  the Focus itself started. What it turned on is saved, so a restart still turns it off.
- **Focus to Bastion.** `BastionFocusFilter` is a `SetFocusFilterIntent` that names a
  preset. When its Focus turns on and no session runs, the preset starts; when it turns
  off, a Normal session it started asks to end, after the usual wait
  (`FocusFilterDecision`). A Locked one runs to its end.
- **Raycast** (`Integrations/Raycast/`, off by default). While switched on, the app writes
  `IntegrationStatus` (session, presets and today's limits: names only, never sites, and
  nothing about passes) and a random token to
  `~/Library/Application Support/Bastion/Integration/` (0700, files 0600). The extension
  starts a preset with `bastion://start?preset=<id>&token=<token>` (`IntegrationLink`):
  only a saved preset, as saved, only with the token, and a Locked one opens Now.
  Switching it off deletes the folder.

## First-run onboarding

The first time Bastion is opened, it shows a short setup in a window of its own ("Welcome
to Bastion", 720 × 520 pt, not resizable) instead of the main window. The views are in
`Bastion/Features/Onboarding`; which steps are shown is pure code in `BastionCore`
(`Onboarding/`), and the words built from data are in `BastionWording` (`OnboardingText`).

### The steps

A Welcome, then five steps (`OnboardingStep`). A step whose job is already done is
skipped: `OnboardingPlan.step(after:facts:)` picks the next one from `OnboardingFacts`, read
at the moment of the move.

| Step | What it does | Skipped when |
|---|---|---|
| Protection | Says whether the background service answers. When it does not, it shows the command that starts it (Debug) or installs it (Release), to copy. It installs nothing itself. | the daemon answers with no service problem |
| Browser access | One row for each browser Bastion reads that is installed or running, with Allow, which asks macOS for Automation consent. A browser that was not allowed gets the guide panel. | every browser listed is allowed, or none is present |
| Notifications | A sample banner, and Allow notifications, which shows macOS's prompt. | macOS has an answer |
| First block list | Starter lists from the bundled catalog, and the Adult content preset. | any list, Always-on site or the preset |
| Menu bar | Where Bastion lives. Open Bastion shrinks the window into the menu bar item and opens the main window. | never |

Back goes to the step shown before (a history, not the fixed order), and from the first
one to the Welcome at rest, without its intro. Clicks and Return are ignored for a moment
after each move, so a double click cannot land on the next step's button.

### The gate and the saved key

`OnboardingGate` decides whether opening Bastion shows onboarding or the main window.

- At launch, the onboarding window is presented and the main window is not when the
  launch is not a background one and onboarding is not saved as done. A `--background`
  launch shows it only to resume: when its window was open the last time the app stopped
  (`OnboardingGate.resumesAtLaunch`). It then comes back on the Background protection
  step, not the Welcome.
- **Why resume.** The installer that Background protection tells the person to run stops
  the app and starts it again in the background, and the daemon restarts an app that is
  silent. Either would otherwise end onboarding half-way, with no window. Stopping the app
  does not close its windows, so the flag that the window is open survives; only closing
  the window or finishing clears it.
- Reopening Bastion and the menu bar's Open (`MainWindowOpener.open()`) ask the gate. A
  banner click, a menu command and a refused Open link always go to the main window.
- A Mac that is set up already (any list, schedule, limit, Always-on site or the preset,
  `OnboardingPlan.isAlreadySetUp`) is marked as onboarded without being shown it, once the
  daemon's first snapshot is in. An update restarts the app in the background, so without
  this an install made before onboarding existed would get the Welcome after updating.
  While the onboarding window is open the gate always answers onboarding: the lists the
  First block list step creates are not an earlier setup.
- Onboarding ends (`finish()`, once a run) with Open Bastion, when its window is closed,
  or when the Mac turns out to be set up already. It saves the key, lets the tab watcher
  look at every browser it held, and opens the main window. That open is never dropped:
  the onboarding window hands over its own action for opening windows, in case the menu
  bar item (which usually does) never appears, and an open that cannot happen yet waits
  for one. The Dock counts the onboarding
  window like the main window.
- The key is `onboardingCompleted` in the app's defaults (`onboardingCompleted.development`
  in Debug builds, which talk to another daemon), and `onboardingWindowOpen` beside it
  for resuming. It is a preference, not state: deleting
  it shows the Welcome again and nothing else. A saved key is never renamed; a new name
  reads as "not done".

### Automation consent and the watcher hold

- `AutomationConsentChecker` asks macOS with `AEDeterminePermissionToAutomateTarget`,
  which sends the browser no Apple Event. Without asking, it only reads where consent
  stands; asking shows macOS's prompt. macOS answers "not running" for a browser that is
  not running, whatever was decided, so onboarding's Allow first opens the browser hidden
  and in the background and waits for it to launch. This is the one place Bastion starts a
  browser, and only on that click: when the watcher asks, a browser that has quit meanwhile
  stays quit.
- The check runs off the main actor. While the prompt is up, the call waits for the
  person, and an app whose main actor waits stops answering the daemon, which restarts it
  after 15 seconds of silence (see "App supervision").
- **Why the reading never asks.** The watcher reads tabs on the main actor
  (`NSAppleScript`), and the first Apple Event to a browser nobody was asked about puts the
  prompt up and waits for the answer there. So `BrowserConsents` (owned by the tab
  watcher, and the one place that asks) keeps each browser's answer, and before any look
  `ConsentAction` (in `BastionCore`) says what to do: read the tabs once consent is
  answered either way; otherwise check without asking, ask off the main actor, or wait.
  Until it is answered the browser's look counts as unreadable, so doubt still means
  blocked, and Settings says why: macOS is asking, or, after a few seconds without an answer
  Bastion knows (`ConsentPatience`), that macOS has not said (`ConsentWait`).
- **Why the hold.** Left alone, the watcher asks about a running browser as soon as it
  sees it, so the prompt would come up over the Welcome, before the person has read why.
  So while the onboarding window is open, up to the Browser access step, the flow holds
  every present browser whose consent is not answered yet (`TabWatcher.hold`), and
  Settings names it as a problem ("Bastion asks to control … during setup."). Every held
  browser is released when onboarding ends or its window closes.
- **A hold lasts only while nothing is blocked.** Until a browser's tabs are read none of
  them goes to the shield, and Safari can ignore the hosts file, so a held browser would
  block nothing. Once anything is blocked (a session from the menu bar, the Adult content
  preset turned on after Allow was skipped), a held browser is asked at once, out of
  context: blocking comes first.

### The guide panel

For a browser that was not allowed, Open System Settings shows `SettingsGuidePanel`: a
small floating panel that opens Privacy & Security › Automation, shows a copy of the switch
to turn on, and checks the consent about once a second and whenever Bastion comes to the
front. Once the switch is on, it says so for a second, closes and brings Bastion back. It
is non-activating, so it never takes focus from System Settings. Its × closes it, and so
does leaving the Browser access step.

It goes beside System Settings' window: 16 pt to its right, or to its left when the screen
has no room, top edges aligned. The window is found in the window server's list
(`CGWindowListCopyWindowInfo`), matched by process; other apps' window bounds are listed
without the Screen Recording permission, and only their names are withheld. When the
window is not found within about a second and a half, the panel goes to the right edge of
the screen.

### What the app never decides

- Whether protection is on is the daemon's answer. Onboarding shows it and offers a
  command; it never starts or installs the daemon.
- The first lists and the preset are ordinary `Change`s, sent one at a time through the
  same request as everywhere else. They block more, so the daemon applies them at once
  (see "Policy model"). The daemon may refuse one (the preset, when it has no preset list
  loaded); the step shows the refusal and keeps the lists made before it.
- The sentences that name a policy value take it from where it is decided: the First block
  list step's lede names the loosening cooldown from the daemon's snapshot, and the
  Notifications step names `NotificationDecider`'s warning time.
- Finishing or skipping onboarding unlocks nothing. It only changes which window opens.

## Updates

Bastion updates itself from its GitHub releases. The repository is named in one place in
Swift, `UpdateSource` in `BastionCore`; the release scripts carry it with "Must match"
comments, and `scripts/check-invariants.sh` checks that they agree.

### A release

- One version for both programs: `MARKETING_VERSION` (three parts, such as `0.1.0`) and
  `CURRENT_PROJECT_VERSION`, set at project level. The app carries it in its Info.plist, the
  daemon in the Info.plist embedded in its binary.
- A release is tagged `v<version>` and has two files: `Bastion-<version>.zip` and its
  checksum, `Bastion-<version>.zip.sha256`. The archive holds one folder,
  `Bastion-<version>/`, with `Bastion.app` (which carries the Adult content list),
  `BastionDaemon`, `Support/` (the two launchd job files), `install.sh`, `LICENSE` and
  `THIRD_PARTY_NOTICES.md`.
- `scripts/make-release.sh` builds, checks and packs it (see `docs/DEVELOPMENT.md`).

### The first install

`scripts/get-bastion.sh` is the one-line install. It finds the latest release through
GitHub's API, downloads the archive and the checksum into a temporary folder, checks the
checksum, unpacks the archive with `ditto` and runs the release's own
`install.sh install --from <folder>` with `sudo`.

- Files that `curl` downloads carry no quarantine flag, so Gatekeeper does not hold the app
  back on its first launch. `install.sh` checks every signature, as for a local build.
- `install.sh --from` first copies the release into a new folder inside the state
  directory, which only root can open, and checks and installs from that copy. Checked in
  the user's own folder, the daemon could be swapped between the check and the copy.
- The checksum only catches a damaged download. It sits next to the archive, so it proves
  nothing about who made it; the code signatures do.

### Checking for a new version (the app)

`UpdateChecker` (in `Bastion/Updates`) asks GitHub for the latest release about a minute
after launch and then once a day (an hour after a check that failed), while "Check for
updates automatically" is on, and whenever the person clicks Check Now in Settings.

- The request is an unauthenticated GET to `api.github.com` with the generic User-Agent
  `Bastion-Updater`, no cookies and no cache. It carries nothing about the person, the Mac
  or the lists. GitHub sees the network address, as for any web request.
- The answer is judged in `BastionCore` (`GitHubRelease`, `UpdateCandidate`,
  `UpdateCheckResult`). A 404 means no release yet, which counts as up to date. Settings
  shows `UpdateOffer` and its `UpdatePhase`, built from the check and the daemon's
  `UpdateStatus` in the snapshot; the daemon's progress always wins.
- The app only offers. Update sends `DaemonRequest.installUpdate(version:)` with the version
  it showed, nothing else.

### Installing an update (the daemon)

`installUpdate` is a request, not a `Change`: it does not touch `BlockingState`. The
coordinator admits it (`UpdateAdmission.decide`): one update at a time, and only to a
version newer than the daemon's own. A daemon that cannot read its own version, such as the
development daemon, refuses every update. The update then runs off the request queue
(`DaemonUpdater`), so other requests are answered meanwhile, and its progress shows in every
status. `UpdateInstaller` (in `BastionEngine`) runs the steps (`UpdateStep`) against injected
`UpdateEffects`, so the order and every check are tested without a network or root.

1. **Fetch.** The daemon asks GitHub for the latest release of the pinned repository
   itself; it never takes an address from the app. The release must be exactly the version
   asked for (otherwise "a newer version appeared, check again", and the app checks again)
   and newer than the daemon's own: no downgrade and no reinstall. The archive is chosen by
   its exact name, its address must be exactly the release's download address in the pinned
   repository, and its size must be between 1 byte and 100 MiB.
2. **Download** into `<state directory>/updates/` (0700, so only root can open it), emptied
   before each update. A download that grows past the announced size is stopped, and one of
   another size is refused.
3. **Unpack** there with `/usr/bin/ditto -x -k`, run through `ToolRunner`, without the
   archive's ACLs, extended attributes, resource forks or quarantine information (none is
   covered by a signature). The app, the daemon and the Adult content list must be real
   files and folders, with no symlink on the way to them.
4. **Verify.** The new app must satisfy `DaemonService.clientCodeSigningRequirement` and the
   new daemon `daemonCodeSigningRequirement`, checked with `SecStaticCodeCheckValidity`
   (strict, nested code, all architectures). A debuggable build (`get-task-allow`) is
   refused. Both must carry the version asked for.
5. **Install** the very files checked, from the staging folder, as `install.sh` would:
   - the Adult content list is copied from the new app, still in the staging folder, into
     the state directory (0600). It goes first because `/Applications` is writable by the
     admin group: a list read from the app once it is there may not be the one checked;
   - the installed app moves to `updates/previous/` and the new one into
     `/Applications/Bastion.app` (root:wheel, writable by no one else, with no setuid,
     setgid or sticky bit);
   - last, the new daemon is written next to the installed one and renamed over it
     (root:wheel, 0755). Until then a restart runs the old daemon with the new app.

After a successful install the daemon registers the new app with Launch Services, restarts
the app's launchd job in the session of whoever is at the screen, saves its state and exits.
launchd (`KeepAlive`) starts the new daemon.

What an update never does:

- It never touches the state file or the hosts file, so it cannot loosen any block.
- It never changes the launchd job files. A release that needs new ones says so in its notes,
  and asks people to run the one-line install again.

A failure before step 5 leaves the installed copy as it was. A failure within step 5 leaves
the previous app in place or puts it back; the Adult content list stays the new one once it was copied. If the daemon is stopped in the middle of step 5 (a shutdown between
moving the old app out and the new one in), `/Applications/Bastion.app` can be missing; the
previous app is then only in `updates/previous/`, which the next update empties. Running
the one-line install again repairs it, and blocking is not affected. Either way the status shows the version and a short reason
(`UpdateFailure`), and the log names each step, never a site. The status of an update is kept
in memory only, so the new daemon starts with none.

A Debug build of the daemon can rehearse steps 2 to 5 on a local archive, into a scratch
folder and as the user: `BastionDaemon --rehearse-update <archive> --root <folder>` (see
`docs/DEVELOPMENT.md`).

## Code layout

```
Bastion.xcodeproj        the project, in the JSON format; edited only through `xcrun xcodeproj`
Bastion/                 the app target (a filesystem-synced folder)
  App/                     entry point and lifecycle (BastionLauncher, BastionApp, AppDelegate,
                           DockPresence, MainWindowOpener, the menu commands), AppModel, the
                           app's log, OpenLinkInbox (where bastion:// links land) and
                           LinkFocus, and what the screens share about a request (ActionFailure,
                           ChangeSubmission, EditorSubject)
  Connection/              DaemonConnection (the XPC client's lifecycle, reply order, answer
                           expiry and the connection's wording), the DaemonTransport protocol
                           DaemonClient conforms to, ConnectionTiming
  Window/                  the main window's frame: MainWindow, the sidebar, the title, the
                           backdrop, the connection notice and banner, the protection line,
                           the state the screens start in (ScreenStartState)
  Preferences/             the app's own choices and where they are kept (AppPreferences,
                           ListPreferences and their stores, the shield message choice, the
                           last session's lists, whether onboarding is done or its window
                           open) and the starter
                           catalog it reads at launch
  Watcher/                 TabWatcher (the loop and each pass), TabShielder (a pass's
                           redirects), ScriptableBrowser, AppleScriptRunner, ReadBrowser,
                           ShieldPage, ShieldLeniency, WatchProblem, BrowserPresence,
                           AutomationConsentChecker, BrowserConsents, ScreenUse, the app's
                           copy of the preset
                           list
  Features/                one folder per screen: Now, BlockLists, Schedules, Limits, Settings,
                           Passes (the emergency pass sheet, opened only from Settings),
                           Presets (the preset editor),
                           each with the helpers it uses (status column widths, and the
                           session lengths, which the menu bar also reads), and Onboarding:
                           its window, the gate, the steps, the guide panel and the flight
                           into the menu bar
  Updates/                 UpdateChecker (asks GitHub whether a newer version is out) and
                           GitHubReleaseFetcher; installing is the daemon's
  MenuBar/                 the menu bar item, its glyph and its panel
  Notifications/           posting banners, permission, banner clicks
  Focus/                   macOS Focus: FocusSync and FocusShortcutRunner (Bastion to Focus),
                           BastionFocusFilter, SessionPresetEntity and its query, and
                           FocusFilterBridge (Focus to Bastion)
  Integrations/            LocalIntegration and IntegrationFiles: the Raycast extension's
                           status file, token and start links
  Design/                  colours, type scale, styles and the controls more than one screen
                           uses, among them ListsAndSitesPicker (lists plus sites of their
                           own, for sessions, schedules and limits) and its chips (ListChip,
                           SiteChip, AddSiteChip)
  Extensions/              small additions to standard and BastionCore types (Set.toggle,
                           a session's start and elapsed share)
  Shield/                  shield.html, the page blocked tabs are sent to
  Resources/               starter-lists.json, the bundled copy of THIRD_PARTY_NOTICES.md, and
                           adult-content.txt (generated, not committed)
  Previews/                the offscreen preview renderer, its stand-ins and sample data, the
                           window dump and the Xcode canvas's #Preview blocks (Debug builds only)
  AppIcon.icon             the app icon (written by scripts/make-app-icon.py)
BastionDaemon/           the daemon target: entry point and SIGTERM handling, DNS flushes, app
                         restarts, running tools with a time limit (ToolRunner), logging, and
                         the updater's effects (DaemonUpdater, GitHubReleaseSource,
                         SystemUpdateEffects, AppRegistration; Debug only: UpdateRehearsal,
                         LocalReleaseSource)
Packages/BastionCore/    the local Swift package
  README.md                its three libraries, its folder map and a glossary of the terms used
  Sources/BastionCore/     linked by the app and the daemon: the wire contract, the shared
                           policy functions and the app's pure logic (see "Three libraries")
    Domain/                  Domain, DomainRule, BlockList, list deletion rules; app only:
                             ListDeletionConsequences, ExtraSiteCoverage, SiteEntry,
                             URLComponents.isWebPage
    Matching/                PresetList, DomainMatcher; app only: BlockDecider
    Status/                  StatusSnapshot, ActiveBlocks (and blocksEvery), BlockReason,
                             SessionStatus, PendingChangeStatus, WallTimeJitter (app only)
    Schedule/                ScheduleDefinition, Weekday, WeekMoment, LocalDay; app only:
                             Schedule.nextToOpen
    Limits/                  LimitDefinition, LimitSubject, LimitAllowance, LimitLoosening,
                             DailyLimit, LimitStatus, OpensStatus, OpenAvailability; app
                             only: LimitUsageDecider, LimitMinutesStep, OpensOverlap
    Passes/                  EmergencyPassTarget, EmergencyPassStatus,
                             EmergencyPassAvailability (and the sheet's targets)
    Presets/                 app only: SessionPreset, SessionPresetBook, SessionPresetProblem,
                             PresetSessionMark
    Focus/                   app only: FocusAction, FocusSyncState, FocusSyncDecider,
                             FocusFilterDecision
    Integrations/            app only: IntegrationStatus, IntegrationLink
    Watching/                app only, but for UsageMeasurement: the pure parts of the tab
                             watcher and of usage measurement (UsagePass, UsageReport,
                             UsageMeasurement, ShieldQuery, ShieldClock, ShieldAppearance,
                             ShieldReturn, TabDestination, TabReading, OpenTab, WatchedHost,
                             BrowserLook, BrowserPauses, BrowserWatchStatus, UnreadableBrowser,
                             ConsentAction, ConsentWait, ConsentPatience)
                             and the open link (OpenLink, OpenToken, OpenTokenBook,
                             OpenLinkClaim, ShieldOpens)
    Service/                 Change, ChangeTarget, RuleLocation, PolicyLimits, PolicyError,
                             Cooldowns, DaemonRequest, DaemonReply, DaemonHealth, DaemonXPC,
                             DaemonService; app only: DaemonClient, ReplyOrder,
                             PolicyError.onlySaysAlreadyDone
    Notifications/           app only: NotificationDecider and its baseline, events and kinds
    Preferences/             app only: AccentPreset, ShieldMessage
    Starters/                app only: StarterCatalog and the list suggestion rules
    Onboarding/              app only: OnboardingStep, OnboardingFacts, OnboardingPlan (which
                             steps are shown, and whether a Mac is set up already),
                             AutomationConsent, FirstListChoice
    Coding/                  BastionJSON, the one encoder and decoder configuration
    Update/                  AppVersion, UpdateSource (the pinned repository and the release
                             names), GitHubRelease and its assets, UpdateCandidate,
                             UpdateStatus, UpdateFailure; app only: UpdateCheckResult,
                             UpdateCheckState, UpdateOffer, UpdatePhase
  Sources/BastionEngine/   linked by the daemon only
    Time/                    ClockReading, TrustedClock, TrustedInstant, SystemClockSource
    State/                   BlockingState, BlockConfiguration, FocusSession, PendingChange,
                             DailyUsage, OpenTimer, PassLift, ChangeEffect, StateEvent
    Hosts/                   HostsSection, HostsFileEnforcer
    Store/                   StateFile, StateStore
    Service/                 BlockingCoordinator, the XPC listener and service, AppSupervisor,
                             DaemonEnvironment
    Update/                  UpdateInstaller and its UpdateEffects, UpdateAdmission,
                             UpdateLayout, UpdateStep, UpdateOutcome, the signature checks
                             (CodeSignatureVerifier) and the file steps (UpdateFiles)
  Sources/BastionWording/  linked by the app only: the English wording (WordingContext carries
                           the moment, calendar, time zone and locale a sentence is written for)
    Common/                  WordingContext, CountText, DurationText, NamesText,
                             Date.clockTime(in:)
    Domain/                  SiteCountText, ListNameText, ListDeletionText, SelectionText,
                             list names in sentences
    Schedule/                ScheduleText
    Limits/                  LimitText
    Passes/                  PassText
    Presets/                 PresetText
    Service/                 Change summaries, TakesEffectText, PendingText, CooldownText,
                             PolicyError messages
    Notifications/           NotificationText
    Onboarding/              OnboardingText
    Update/                  UpdateText
  Tests/                   BastionCoreTests, BastionEngineTests, BastionWordingTests,
                           BastionTestSupport (fixtures)
Support/                 the app's entitlements, its partial Info.plist (Bastion-Info.plist,
                         which registers the URL scheme) and the two launchd job files
Integrations/Raycast/    the Raycast extension (TypeScript; never linked by the app or the
                         daemon): the status widget and the Start Preset command
scripts/                 install.sh, get-bastion.sh (the one-line install), make-release.sh,
                         dev-daemon.sh, update-adult-preset.sh, check-invariants.sh,
                         make-app-icon.py, spike-hosts.sh
.github/workflows/       ci.yml: package tests, both builds unsigned, the invariant check and an
                         advisory format lint
docs/                    this file and DEVELOPMENT.md
build/                   derived data and other local output (not committed)
```

Every source file holds one type, in the folder that matches its role.

### Identifiers and signing

The bundle identifiers, the Mach service names, the launchd labels and the Team ID are
written in `DaemonService`, `DaemonEnvironment`, the project file, the two launchd job
files in `Support/` and the scripts. The GitHub repository is in `UpdateSource` and the
release scripts. They must agree. The scripts mark each shared
value with a "Must match" comment. Signing is automatic, the hardened runtime is on, and
the app sandbox is off, because the app scripts other apps and talks to a privileged Mach
service. The only entitlement is `com.apple.security.automation.apple-events`.

The app registers one URL scheme, from the `BASTION_URL_SCHEME` build setting: `bastion`
in Release and `bastion-dev` in Debug (see "The open link").

Signed builds are made by the maintainer. A build signed with another team cannot talk to
a daemon that expects the maintainer's team, and the other way round.

## Known limits

These are accepted. Each one is a trade-off, not a bug.

**Bypass**

- An administrator who uses `sudo` on purpose can remove the daemon. The goal is
  friction, not proof.
- `sudo scripts/install.sh uninstall` removes everything at once, after a typed phrase.
  It does not wait for a cooldown.
- A user with a terminal can freeze the app in a rhythm (`kill -STOP` for nine seconds,
  `kill -CONT` with another app in front). Those seconds are charged only if the limited
  site is in front when the app resumes. A shorter allowance would close this, at the
  price of blocking limited sites on every hiccup.
- The app reports which limits are in use. Anyone who can sign a client with the expected
  team and identifier could build one that under-reports. That is inherent in self-control
  software where the user holds the signing key.

**Updates**

- Whoever controls the GitHub account that publishes releases and the maintainer's signing
  key controls what an update installs. The daemon checks the team, the identifiers and the
  version, not who uploaded the release.
- An update needs the network and GitHub. With either down, Bastion keeps running the
  version it has; the one-line install needs them too.
- Only the previous app is kept, in `updates/previous/`, until the next update. There is no
  way back to an older version through the app; the one-line install always installs the
  latest release.

**Presets, Focus and integrations**

- Bastion turns a Focus on only through a shortcut the person makes; without it, presets
  still start, and the Focus stays as it is. A Focus turned on while the app was not
  running is turned off at its next launch.
- Turning a Focus off by hand asks a Normal session it started to end, after the
  end-early wait; it never ends a Locked one or a session started any other way.
- Any process running as the person can read the integration token and start a saved
  preset. That only ever blocks more.

**The hosts file**

- Hosts entries have no wildcards: subdomains that are not listed are caught only by the
  tab watcher.
- With the tab watcher down, only the hosts layer blocks. For up to 15 seconds after the
  app is killed or frozen, only the hosts file blocks.
- Browsers Bastion cannot script get the hosts layer only: no subdomains, no shield page.
- **Safari and iCloud Private Relay.** On some Macs Safari does not honour `/etc/hosts`,
  probably because of iCloud Private Relay or Safari's privacy proxy. In Safari, only the
  tab watcher then blocks. The watcher is supervised, restarted within 15 seconds, and
  carries the Adult content list.
- The block stops only new name lookups that go through macOS. A browser with its own DNS
  cache (Firefox keeps one for about a minute), its own DNS over HTTPS, or open HTTP/2 and
  HTTP/3 connections can keep loading a site for a while after the hosts file changes.
  Tor Browser looks names up through Tor and never reads the hosts file, so limits cannot
  be enforced in it.
- A line added to `/etc/hosts` outside Bastion's section that maps a blocked name to a
  real address is not detected. How the resolver treats the conflict is untested.
- If the end marker of Bastion's hosts section is deleted, the user's own `0.0.0.0 …`
  lines directly below it are taken for Bastion's and removed on the next rewrite.
- Each switch to or from a browser Bastion cannot read changes the blocked names, so the
  daemon rewrites the hosts file and flushes the DNS cache once each way. With the Adult
  content preset on, that is a 5.6 MB file and a reload of `mDNSResponder` each time,
  during which lookups across the Mac are slow. The first lookup after a large change can
  take a few seconds.

**Daily limits**

- Limits count in every browser Bastion can script, as one budget, and only the front
  window of the frontmost browser while the screen is on and unlocked.
- While a browser Bastion cannot read is in front, usage is unmeasurable: nothing is
  charged, and every limited site is blocked at once through the hosts file, which a page
  already open may outlast. Web apps installed from a browser count as such browsers.
- A browser on neither list (one Bastion has never heard of, or a renamed copy) counts as
  an ordinary app: it is neither measured nor blocked.
- A browser Bastion cannot read that is visible but not frontmost (on a second display,
  or in Picture in Picture) is neither charged nor blocked.
- Up to 60 seconds of counted usage are lost if the daemon dies between two saves.

**Opens limits and the open link**

- Two opens limits on one site each block it except while an open of their own runs, so the
  site opens only while both are open, and two limits on the same sites can never open. The
  limit editor and the Limits rows say so (`OpensOverlap`); the daemon refuses neither limit.
- Any web page or local process can open a `bastion://` link. The token is the only fence:
  a link starts an open only with the token the app put on its own shields. A page that
  can read a shield's address (from the browser's history, say) can spend one open of
  that limit, and only one the daemon would allow anyway.
- The browser may ask "Open Bastion?" before it hands a link over. Bastion cannot answer
  or skip that prompt.
- The tokens live only in the app's memory, so they are lost when the app restarts. A
  click on a shield made before the restart starts nothing; the watcher gives that shield
  the current token once its tab is in front. A link that launches the app still opens its
  window, as any launch does.
- A shield in a background tab is reloaded only when its tab is next in front, so it may
  say "all opens used" for a while after the daily reset gave them back.
- The page wakes its button at the gap's end by its own clock, rounded up to the whole
  second. A wall clock that runs ahead of the daemon's trusted clock can wake it slightly
  early; the daemon then refuses the start, and the app opens Limits.
- The gap and the daily count of opens are only as strong as the trusted clock across a
  restart: setting the date forward while the Mac is off shortens the gap and can bring the
  next day's opens early, as it shortens sessions. The same goes for emergency passes: the
  date set forward while the Mac is off brings a used pass back early.

**Time**

- Changing the system date or the time zone (which needs admin rights) can shift
  schedules and the daily reset. The reset is also held to the trusted clock: a new day
  never starts sooner than 20 hours after the one before. A date set forward brings one
  reset at most four hours early, not a fresh budget for every step. After the date was
  set forward and back, limits reset every 24 real hours instead of at midnight until the
  real date catches up.
- A date set forward clears the day's usage once, and not again for 20 hours.
- Changing the system date and then restarting the Mac skips that much time on session
  and cooldown timers, because the continuous clock does not survive a restart.

**Policy**

- A site removed from a list leaves a schedule's open window as soon as its cooldown is
  over. Only a session keeps the lists it started with.
- "A change took effect" banners are inferred by the app from two statuses in a row. A
  change dropped by the daemon for another reason, or cancelled elsewhere right at its due
  time, could still be announced.

**Onboarding**

- A browser held during onboarding and not allowed on the Browser access step stays held
  until onboarding ends. Until then its tabs are not read: only the hosts file blocks in
  it, and while it is in front, usage counts as unmeasurable, so every limited site is
  blocked.
- Finding System Settings' window for the guide panel relies on the window server listing
  other apps' window bounds without the Screen Recording permission. If a later macOS
  withholds them, the panel goes to the screen edge.
- The menu bar item's position, for the flight into the menu bar, comes from the app's own
  status bar window, which AppKit does not document. Without it the window just fades out.
- macOS can answer "not running" for a browser that has just launched but does not take
  Apple Events yet. Allow asks again for up to 10 seconds; after that, the watcher's own
  first look asks instead.

**Cost**

- The whole configuration crosses XPC every second. That is fine at a few thousand rules.
  At the allowed maximum (100 lists of 2,000 rules) it would be megabytes a second.
- Reading tabs costs Apple Events on the app's main thread: one per browser plus two per
  window, every second. A look over its budget pauses that browser, but only once it is
  over: a browser that answers each request just under the 2-second timeout still stalls
  the app for that one look, up to 2 seconds per request.
