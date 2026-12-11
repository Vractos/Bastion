# BastionCore

The local Swift package that holds Bastion's logic. It has no user interface and imports
neither SwiftUI nor AppKit, so everything in it is tested with `swift test` in this folder.
How the whole product fits together is in `docs/ARCHITECTURE.md` at the top of the
repository; this page is the map of the package and the meaning of its words.

## The three libraries

| Library | Linked by | What it is for |
|---|---|---|
| `BastionCore` | the app and the daemon | Three kinds of code. The wire contract: the request, reply and status types and the values they carry (domains, lists, schedules, limits, changes). The policy functions both sides call, so the app words exactly what the daemon decides: the bounds in `PolicyLimits`, `Change.target`, the schedule and limit checks, the deletion and limit rules. And the app's own pure logic, kept here so it is tested (marked "app only" below). The daemon links all of it but uses only the first two. |
| `BastionEngine` | the daemon only | Where policy is decided and enforced: `BlockingState` and its transactions, the trusted clock, the hosts file, the state file and the daemon's run loop (`BlockingCoordinator`). |
| `BastionWording` | the app only | The English wording of the interface and the banners, Foundation only: durations and counts, times of day, schedules, limits, waiting changes, refusals, the delete alert, the notification texts and onboarding's sentences built from data. The daemon never links it. |

**The app never links `BastionEngine`.** That keeps "policy is enforced only in the
daemon" true at compile time: the app cannot even name `BlockingState`, `FocusSession` or
`ClockReading`. Where the app words what the daemon will do, it calls the same pure function
in `BastionCore` that the daemon decides by, never a copy of the rule.

`BastionWording` never reads the clock or the system settings itself. Every helper that
depends on them takes a `WordingContext` (the moment, the calendar, the time zone and the
locale), which the app leaves at `.current` and tests fix, so a sentence can be tested for
"today", "tomorrow" and both the 12- and the 24-hour clock on any machine.

Two rules hold for every change to the state:

- **Blocking more is instant, blocking less waits.** Every user action is a `Change`.
  `BlockConfiguration.effect(of:)` classifies it; one that blocks less waits out the
  loosening cooldown as a pending change.
- **Every state change is a `BlockingState` transaction.** Each public call takes the
  current `ClockReading`, works on a copy that it commits only if nothing threw, and returns
  the `StateEvent`s it caused. There is no second path.

## Folder map

```
Sources/BastionCore/       linked by the app and the daemon
  Coding/                    BastionJSON: the one encoder and decoder configuration
  Domain/                    Domain, DomainRule (and DomainRule.distinct), BlockList, the
                             list deletion rules; app only: ListDeletionConsequences,
                             ExtraSiteCoverage (what the Lists and sites picker says about
                             a typed site), SiteEntry (the site being typed, and what Return,
                             Esc, Start and Save do with it), URLComponents.isWebPage
  Matching/                  PresetList, DomainMatcher (shared: the daemon matches by it
                             through ActiveBlocks.blocksEvery); app only: BlockDecider
  Status/                    StatusSnapshot and what it holds: ActiveBlocks, BlockReason,
                             SessionStatus, PendingChangeStatus; ActiveBlocks+Coverage
                             (blocksEvery, whether other sources block every site, which
                             OpenAvailability asks); app only: WallTimeJitter
  Schedule/                  ScheduleDefinition, Weekday, WeekMoment, LocalDay; app only:
                             Schedule.nextToOpen
  Limits/                    LimitDefinition, LimitSubject, LimitAllowance, LimitLoosening,
                             DailyLimit, LimitStatus, OpensStatus, and OpenAvailability (the
                             one rule for whether an open can start, which the daemon, the
                             Limits row and the shield all ask); app only:
                             LimitUsageDecider, LimitMinutesStep, OpensOverlap (opens limits
                             that share a site, which the app warns about)
  Presets/                   app only: SessionPreset, SessionPresetBook (the saved presets and
                             the rules for saving one), SessionPresetProblem, PresetSessionMark
  Focus/                     app only: FocusSyncDecider (when Bastion turns a preset's macOS
                             Focus on and off), FocusAction, FocusSyncState, FocusFilterDecision
  Integrations/              app only: IntegrationStatus (what the Raycast extension reads)
                             and IntegrationLink (its start link)
  Passes/                    EmergencyPassTarget, EmergencyPassStatus and
                             EmergencyPassAvailability (the one rule for whether a pass can
                             be used, which the daemon and the app's sheet both ask)
  Watching/                  app only, but for UsageMeasurement (which a usage report
                             carries): the pure parts of the tab watcher (where a tab goes,
                             each browser's status and pauses), of usage measurement, and of
                             the shield's open link (OpenLink, OpenToken, OpenTokenBook,
                             OpenLinkClaim, ShieldOpens)
  Service/                   Change and its target, PolicyLimits, PolicyError, Cooldowns,
                             the request and reply types, DaemonService; app only:
                             DaemonClient, its errors and its reply order, and the
                             refusals the app does not report (PolicyError.onlySaysAlreadyDone)
  Update/                    AppVersion, UpdateSource (the pinned repository and the release
                             names), GitHubRelease and its assets, UpdateCandidate (the checks
                             made before downloading), UpdateStatus and UpdateFailure; app
                             only: UpdateCheckResult, UpdateCheckState, UpdateOffer and
                             UpdatePhase (the app's own check and what Settings shows)
  Notifications/             app only: NotificationDecider, its baseline and its events
  Preferences/               app only: AccentPreset, ShieldMessage
  Starters/                  app only: StarterCatalog and the list suggestion rules
  Onboarding/                app only: OnboardingStep, OnboardingFacts and OnboardingPlan
                             (which steps onboarding shows, and whether a Mac is set up
                             already), AutomationConsent (what macOS answers about a
                             browser), FirstListChoice (the changes the First block list
                             step sends)
Sources/BastionEngine/     linked by the daemon only
  Time/                      ClockReading, TrustedClock, TrustedInstant, SystemClockSource
  State/                     BlockingState, BlockConfiguration, FocusSession, PendingChange,
                             DailyUsage, OpenTimer, PassLift, ChangeEffect, StateEvent
  Hosts/                     HostsSection, HostsFileEnforcer
  Store/                     StateFile, StateStore
  Service/                   BlockingCoordinator, the XPC listener and service, AppSupervisor,
                             DaemonEnvironment
  Update/                    UpdateInstaller (the steps and checks of an update, run against
                             injected UpdateEffects), UpdateAdmission, UpdateLayout, UpdateStep,
                             UpdateOutcome, CodeSignatureCheck, and the real checks and file
                             operations the daemon injects: CodeSignatureVerifier (Security
                             framework), UpdateFiles and UpdateFileError
Sources/BastionWording/    linked by the app only
  Common/                    WordingContext, CountText, DurationText, NamesText,
                             Date.clockTime(in:)
  Domain/                    SiteCountText, ListNameText, ListDeletionText, SelectionText,
                             list names in sentences
  Schedule/                  ScheduleText
  Limits/                    LimitText
  Passes/                    PassText
  Presets/                   PresetText
  Service/                   Change summaries, TakesEffectText, PendingText, CooldownText,
                             PolicyError messages
  Notifications/             NotificationText
  Onboarding/                OnboardingText (two ledes, the First block list summary and
                             its button)
  Update/                    UpdateText (the version, the status line and the update failures)
Tests/
  BastionCoreTests/          tests of BastionCore; Support/ holds a stub daemon
  BastionEngineTests/        tests of BastionEngine; Support/ holds fake clocks, a
                             coordinator harness with its own hosts file, scenarios and
                             temporary folders
  BastionWordingTests/       tests of BastionWording; Support/ holds fixed wording contexts
  BastionTestSupport/        fixtures shared by the test targets
```

Every source file holds one type, in the folder that matches its role. Test-only entry
points are `package`, so the test targets reach them with a plain `import` and the app and
the daemon cannot.

## Glossary

- **Snapshot.** A `StatusSnapshot`: everything the app is allowed to know, read-only, as the
  daemon saw it at one moment. Every successful reply carries a fresh one, and the app shows
  and acts on the latest. It holds end times, never a time left: the app counts down from
  `endTime` and `takesEffectAt` (`remaining(at:)`), keeping a wall time it already has when
  the daemon sends the same one again a few microseconds off (`WallTimeJitter`).
- **Change.** A `Change`: one thing the user asks for that alters what is blocked, such as
  adding a rule or deleting a list. The app sends it; the daemon decides whether it blocks
  more or less and when it applies.
- **Pending change.** A change that blocks less, waiting out the loosening cooldown
  (`PendingChange` in the daemon, `PendingChangeStatus` in a snapshot). It can be cancelled
  until it applies; cancelling only ever keeps the stricter state.
- **Cooldown.** The two waits that give Bastion its friction (`Cooldowns`): the loosening
  cooldown that every pending change waits out (24 hours by default), and the end-early
  wait a Normal session keeps running for after an early end was asked for (10 minutes by
  default). Shortening either one is itself a change that waits.
- **Session.** A focus session: a countdown that blocks the lists it was started with, as
  they were at the start, and its sites of its own. Normal or Locked
  (`SessionStrictness`); a Locked one cannot end before its timer runs out.
- **Schedule.** Lists and sites of its own blocked on chosen days between a start and an
  end minute (`ScheduleDefinition`). It may run past midnight and follows the local wall
  clock.
- **Daily limit.** An allowance a day for lists plus sites of its own (`LimitDefinition`,
  `LimitSubject`), of one of two kinds (`LimitAllowance`). Time a day: when the minutes are
  used up, its sites are blocked until local midnight, held to the trusted clock so a
  changed date cannot hand out a fresh budget. Opens a day: its sites are blocked except
  while an open runs.
- **Open.** One use of an opens limit: its sites are unblocked for its minutes each, on the
  daemon's trusted clock, and the next open waits out the gap after it. Started by
  `DaemonRequest.startOpen`, which is not a `Change`; whether one can start is
  `OpenAvailability`.
- **Shield.** The page a blocked tab is sent to (`shield.html` in the app), and the
  decisions around it: what it says (`ShieldQuery`), how a tab showing it is recognised
  (`ShieldReturn`) and whether a tab goes to it, back from it or stays (`TabDestination`).
- **Measurement.** Whether the app can see the tab in front, sent with each usage report
  (`UsageMeasurement`): measuring, interrupted for a moment, or unmeasurable because a
  browser Bastion cannot read is in front. Usage is charged by the daemon from its own
  clock; whenever it cannot be measured, sites under a limit of time a day are blocked.
  Opens limits count no time, so measurement neither opens nor blocks them.
- **Trusted clock.** `TrustedClock`: the daemon's time, which only moves forward and, within
  one boot, follows only the continuous clock, so changing the system time does not shorten
  a session or a cooldown. Only schedules and the daily reset follow the wall clock.
- **ClockReading.** One moment read from every clock the daemon has: the boot session, the
  continuous clock, the wall clock and the offset of local time from UTC. Every
  `BlockingState` call takes one, which is how tests control time.
