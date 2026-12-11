# Developing Bastion

How to build, test, run and install Bastion. How it works is in `docs/ARCHITECTURE.md`.
Run every command from the repository root unless it says otherwise.

## Requirements

- macOS 27 and Xcode 27.2 or later at `/Applications/Xcode.app`.
- Swift 6 (it comes with Xcode). The package needs swift-tools-version 6.4.
- For a build that runs: an Apple development team to sign with. The app and the daemon
  check each other's signature (see "ARCHITECTURE.md, IPC"), so an unsigned or
  differently signed pair builds but does not connect. Signed builds are made by the
  maintainer.
- No third-party dependencies.

## Before the first build: the Adult content list

```sh
scripts/update-adult-preset.sh
```

The script downloads the list behind the "Adult content" preset and writes it to
`Bastion/Resources/adult-content.txt`, one host name per line. The list comes from the
StevenBlack/hosts project (`alternates/porn-only`); its sources keep their own licences.

- Run it before you build. The app bundles the file for its tab watcher, and
  `scripts/install.sh` and `scripts/dev-daemon.sh` hand a copy to the daemon. Without it
  the daemon refuses to switch the preset on, and `install.sh` refuses to install.
- The file is generated and is not committed (it is in `.gitignore`). Run the script
  again to refresh it.
- Never edit the file by hand and never print its contents.
- A download with fewer than 50,000 names is taken for a broken one, and the old file is
  kept.

## Building

The project has two schemes: `Bastion` (the app) and `BastionDaemon` (the daemon). Derived
data goes in `build/DerivedData`, which the scripts expect.

```sh
xcodebuild -project Bastion.xcodeproj -scheme BastionDaemon -configuration Debug -derivedDataPath build/DerivedData build
xcodebuild -project Bastion.xcodeproj -scheme Bastion -configuration Debug -derivedDataPath build/DerivedData build
```

Use `-configuration Release` for the builds that get installed. The products land in
`build/DerivedData/Build/Products/<Debug|Release>/`.

Debug and Release differ:

- The Debug app talks to the development daemon's Mach service; the Release app talks to
  the installed daemon's.
- The Debug daemon honours `BASTION_DEV_ROOT` and works on scratch files (see "Running in
  development"). The Release daemon exits when it is not root.
- Only Debug builds contain the preview renderer and the window dump.
- Release builds are not signed with `get-task-allow`, so they cannot be debugged, and
  `install.sh` installs nothing else.

Gotchas:

- SourceKit diagnostics shown for single package files ("Cannot find type 'Domain'", "No
  such module 'BastionCore'") are stale. Trust `swift test` and `xcodebuild`.
- Debug and Release share the bundle identifier, and so the app's defaults domain. The
  accent and the shield message are shared between them. The notification baseline, the
  per-list suggestion settings and whether onboarding is done have a key per build, because
  the two builds talk to different daemons with different lists.

## Tests

```sh
cd Packages/BastionCore && swift test
```

This runs every test of the three libraries (`BastionCoreTests`, `BastionEngineTests` and
`BastionWordingTests`). They use Swift Testing, need no root, and run against fake clocks
and temporary folders, including a real XPC round trip through an anonymous listener. The
wording tests fix the moment, time zone and locale in a `WordingContext`, so they pass on
any machine.

The app and daemon targets have no test target. Logic that needs tests belongs in
`BastionCore` or `BastionEngine`, and the words the app shows in `BastionWording`. To look
at the app's screens, render them (see "Rendering previews").

Gotchas:

- Swift Testing: a parameter list that mixes integer and floating-point literals is
  inferred as `[Any]`. Write `[…] as [Double]`.
- Swift Testing: `#expect` cannot call a mutating method, because its expansion passes the
  value as an immutable `$0`. Call the method first and expect on the result.
- To simulate "cannot save" in a test, put a file where the state directory belongs.
  Making the directory read-only does not work: `StateStore` resets its permissions on
  purpose.

## Checks and CI

```sh
scripts/check-invariants.sh
swift format lint --recursive Bastion BastionDaemon Packages/BastionCore/Sources Packages/BastionCore/Tests Packages/BastionCore/Package.swift
```

`scripts/check-invariants.sh` takes no arguments and exits with 1 when a rule is broken. It
checks the hard rules in `AGENTS.md` that the compiler does not:

- no Swift file under `Bastion/` imports `BastionEngine`, and the app target does not link
  it;
- no Swift file under `BastionDaemon/` imports `BastionWording`, and the daemon target does
  not link it;
- the `BastionWording` sources import neither SwiftUI, AppKit nor `BastionEngine`;
- no `try!`, `@unchecked Sendable`, force unwrap or force cast in the app, the daemon or the
  package;
- `scripts/make-release.sh` and `scripts/get-bastion.sh` name the same GitHub repository as
  `UpdateSource`, and the one-line install in the README and in `get-bastion.sh` fetches from
  it;
- `scripts/install.sh` and `scripts/get-bastion.sh` hold the same terminal output block.

The Swift checks skip comments and string literals, so a comment that names a rule does not
fail them. It
reads the linked products with `xcrun xcodeproj pkg list`, or from the project file when the
tool is missing.

The style is set by `.swift-format` at the repository root (four-space indent, lines of 120
columns). Its pretty printer lays out some constructs differently from the house style on
purpose (aligned multi-line `guard` conditions, modifiers under a closing parenthesis), so
treat its findings as advice and look for real drift in new code.

`.github/workflows/ci.yml` runs on every push and pull request, on GitHub's `xcode-27` image
with Xcode 27.2: `swift test` in the package, both schemes built in Debug without signing,
`scripts/check-invariants.sh`, and the format lint, which may fail without failing the run.
CI does not fetch the Adult content list; the build does not need it, because a missing
file in a synced folder is simply not bundled.

Gotcha: the project uses the Xcode 27 project format (`project.xcproj`). The `Bastion` and
`BastionDaemon` schemes are created automatically and have no `.xcscheme` file, and ticking
"Shared" does not write one. A fresh clone and CI get the two schemes because
`project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings` turns on "Autocreate
schemes". Leave that setting on unless both schemes exist as files. `xcrun xcodeproj`
cannot write schemes. Git ignores the package schemes that Xcode writes under
`Packages/BastionCore/.swiftpm/`, and `swift test` does not need them.

## Running in development

The development daemon is the Debug daemon running as your user, as a launch agent. It
never touches `/etc/hosts` and needs no root.

```sh
scripts/dev-daemon.sh start
open build/DerivedData/Build/Products/Debug/Bastion.app
```

`scripts/dev-daemon.sh` has these modes:

| Mode | What it does |
|---|---|
| `start` | Writes a launch agent to `~/Library/LaunchAgents` and loads it in your `gui/` domain. The daemon works on scratch files under `build/dev-daemon`: `hosts` stands in for `/etc/hosts`, `state/` for the state folder, and `adult-content.txt` is a copy of the preset list. Needs a Debug build of `BastionDaemon`. |
| `stop` | Runs `app-stop`, stops the daemon and removes its launch agent. |
| `reset` | Runs `stop`, then deletes the development state and puts back an empty scratch hosts file. This is the only way around the 24-hour cooldown while developing. |
| `status` | Shows whether the daemon is loaded and how many names the scratch hosts file blocks. |
| `app-start` | Runs the Debug app under launchd too, the way the installed app runs: started without a window, started again when it is quit, and restarted by the development daemon when it goes silent. Stops any copy started by hand first. |
| `app-stop` | Stops that job and goes back to starting the app by hand. |

In this mode only the tab watcher blocks for real, because the "hosts file" is a scratch
file. macOS asks once for each browser whether Bastion may control it, the first time
the app sees it running.

**Onboarding.** A Debug app shows onboarding until it is finished once, and on a
`--background` launch only to resume one whose window was open when the app stopped, so
`app-start` does not show it at launch otherwise. To see it again, quit
the app and launch it with `--onboarding`:

```sh
open -n build/DerivedData/Build/Products/Debug/Bastion.app --args --onboarding
```

- The flag shows onboarding at launch and on every reopen, whatever was saved and however
  the development daemon is set up. Release builds ignore it.
- Steps whose job is done are still skipped: a running daemon skips Protection, lists skip
  First block list, and so on. To see them, run `scripts/dev-daemon.sh reset` (then
  `start`, or leave it stopped to see Protection's command), and reset the Automation
  answers with `tccutil reset AppleEvents "$app_id"` (`app_id` as below; this forgets the
  consent for every browser). Notifications is skipped once macOS has any answer, and
  macOS offers no way to ask again.
- Without the flag, onboarding comes back once its key is deleted:
  `defaults delete "$app_id" onboardingCompleted.development`. A development daemon with
  any list, schedule, limit or Always-on site skips it again at once.
- `open` without `-n` only brings a running copy to the front, and the flag is not passed.

After a rebuild with `app-start` in use, load the new binary with:

```sh
app_id="$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' build/DerivedData/Build/Products/Debug/Bastion.app/Contents/Info.plist)"
launchctl kickstart -k "gui/$(id -u)/$app_id.app.dev"
```

`open` on the app then shows its window. The window's comings and goings are in the log
(category `window`).

To read the log:

```sh
/usr/bin/log show --last 5m --predicate "subsystem BEGINSWITH \"$app_id\""
```

Gotchas:

- In zsh, `log` is a built-in. Use `/usr/bin/log`; the built-in fails quietly and looks
  like "no log entries".
- The development daemon restarts the app only while the job file
  `build/dev-daemon/<app job>.plist` exists. `app-stop` deletes that file first, so the
  daemon stops bringing the app back.
- `launchctl disable` survives a `bootout` and makes a later `bootstrap` fail. Run
  `launchctl enable` first; both scripts do.
- After the hosts file changes, lookups can keep the old answer for a few seconds even
  after a cache flush, and the first lookup after a large change is slow.

## Rendering previews

Agents cannot take screenshots of the app (that needs Screen Recording permission), so a
Debug build can draw its own screens to PNG files:

```sh
build/DerivedData/Build/Products/Debug/Bastion.app/Contents/MacOS/Bastion --render-previews "$PWD/build/previews"
```

- It shows no window, Dock icon or menu bar item, never talks to the daemon and runs no
  AppleScript. It is safe while the real app is open.
- It writes one PNG per scene and appearance at 2x, prints their paths and exits with 0.
  Names are `<screen>-<state>-<dark|light>.png`. Screen pictures are a screen alone at
  812 × 640 pt; `window-…` pictures show the whole window at 1040 × 700 pt; there are also
  sheets, alerts, the menu bar panel, the menu bar glyph, `onboarding-…` pictures of each
  onboarding step at the window's 720 × 520 pt (without the window buttons), the
  `guide-panel-…` pictures of the panel shown beside System Settings, and `shield-…`
  snapshots of `shield.html` drawn in an offscreen web view.
- The opens shield whose gap runs (`shield-opens-gap-…`) is also a self-check. Its gap is a
  few seconds long: the picture shows the button waiting, then the renderer waits for the
  gap to end and checks that the page gave the button its link and enabled it by itself.
  If not, the renderer prints why and exits with 1.
- The onboarding scenes are `onboarding-welcome` (at rest), `-welcome-arch` and
  `-welcome-door` (the intro frozen at 0.35 s and 0.8 s), `-protection` (running),
  `-protection-checking`, `-protection-missing` (not answering, with the command),
  `-browsers` (one browser allowed, one waiting for macOS, one with Allow),
  `-browsers-denied`, `-browsers-many` (every browser Bastion reads, so the list scrolls),
  `-notifications`, `-first-list`, `-first-list-refused` (the preset
  refused) and `-menu-bar`. The guide panel's are `guide-panel` (waiting for the switch)
  and `guide-panel-done`, drawn alone with the room its window leaves for the shadow. None
  of them asks the system anything, and browser icons are a plain placeholder square.
- Read the PNGs after every change to a screen.

**Comparing two runs.** The pictures are the same from run to run, except where they show
a clock time. To prove that a refactor changed nothing, render before and after into two
folders and compare them file by file:

```sh
for f in build/previews-before/*.png; do
    cmp -s "$f" "build/previews-after/${f##*/}" || echo "differs: ${f##*/}"
done
```

Open every file that differs and check that only clock times moved. Two other changes are
not regressions: the app icon in the delete alert pictures follows the Mac's own light or
dark appearance, not the picture's, so it changes when the Mac switches; and a text field's
placeholder or field editor is now and then drawn a point or two off, differently from run
to run.

**How it works.** The code is in `Bastion/Previews`, all inside `#if DEBUG`; Release builds
contain none of it. The sample data is `PreviewSampleData`. To add a state, add a case to
`PreviewScene` with its `screen` and `snapshot(at:)`. To add a screen, also add a case to
`ScreenPreview`. Times are counted from the moment of rendering, so "Ends at" follows the
clock while the countdowns are fixed. The renderer draws the layer tree with `CARenderer`
in a window that is never shown; `NSView.cacheDisplay` drops all Liquid Glass.

Feature code has no preview branches. The renderer builds the model from the same parts as
the app, with stand-ins: a `DaemonConnection` over `FixedAnswerTransport`, which answers with
the scene's snapshot and never leaves the process, a `SilentNotifier` and a
`FixedLastSessionListStore`. The parts that would otherwise read the system or the defaults
have a Debug-only preview initializer that fixes what they show: `AppModel(fixedSnapshot:…)`,
`DaemonConnection(previewTransport:state:)`, `TabWatcher(previewReadableBrowsers:)`,
`BrowserPresence(previewPresent:)`, `NotificationAuthorization(previewStatus:)`,
`AppPreferences(previewAccent:…)`, `ListPreferences(previewCategories:)` and
`OnboardingFlow(previewStep:…)`, a fixed onboarding step that asks the system nothing. A screen that
has to start in a given state (lists chosen, a list open, a rename under way) takes it as an
init parameter whose default is what the app uses, handed on from `MainWindow` as
`ScreenStartState`, as `NewListSheet` takes its draft.

**The Xcode canvas.** `CanvasPreviews.swift` holds `#Preview` blocks for the main screens,
the whole window on Now, the sheets, the menu bar panel, three onboarding steps (the
Welcome, Browser access and First block list) and the guide panel, built from the same
`PreviewScene` cases through `PreviewRenderer.prepared(_:for:)`, so the canvas (and the
Xcode tools' `RenderPreview`) shows what the renderer draws. A new scene worth seeing in the
canvas gets a block there too. Like the renderer, it is inside `#if DEBUG`.

**What the pictures cannot show:**

- A tint on glass. A tinted button comes out as neutral grey glass, and a tinted switch
  that is on has a grey track. Shape, size and position are right; check the colour in the
  running app. Untinted glass is drawn, but flatter than on screen.
- The active window look. The title and the window buttons are grey, because the process
  is never the active application. The title bar band has the system's colour, because
  the hidden toolbar background works only in a SwiftUI window scene.
- The real window scene. `window-…` pictures use a plain window with a hosting view.
  Treat them as a guide for the frame, and the screen pictures as the reference.
- The real menu bar. The item is drawn by the system as a template image, and the panel
  sits on the system's popover material.
- Anything interactive: hover, focus rings, pressed states, open menus, alerts in the
  window, animations. A screen that scrolls shows only its top.

## Measuring the real window

The renderer cannot draw the real title bar or glass. To get positions in the real window,
quit the running app, then:

```sh
open -n --env BASTION_DUMP_WINDOW="$PWD/build/window-dump.txt" build/DerivedData/Build/Products/Debug/Bastion.app
```

After four seconds the app writes every window's view tree (class names and frames, origin
at the bottom left) to that file and quits. Start the app again afterwards. Debug builds
only.

## Installing

`scripts/install.sh` installs the Release builds for real.

```sh
scripts/install.sh build            # as yourself, never with sudo
sudo scripts/install.sh install     # install, or upgrade in place
sudo scripts/install.sh install --from build/release/Bastion-<version>   # from a release folder
scripts/install.sh status
sudo scripts/install.sh uninstall
```

| Mode | What it changes |
|---|---|
| `build` | Builds both schemes in Release into `build/DerivedData`. What `xcodebuild` says goes to `build/install-<scheme>.log`; it is shown if the build fails, and otherwise only the compiler's warnings. Changes nothing outside the repository. Refuses to run as root. |
| `install` | Checks first: both products validly signed, with the expected identifier and team, and not debuggable (`get-task-allow`); both launchd job files valid; the Adult content list present. Then, as root: stops the daemon and the app; copies the daemon to `/Library/PrivilegedHelperTools/` (root:wheel 0755) and its job to `/Library/LaunchDaemons/` (0644); creates `/Library/Application Support/Bastion/` (0700) if needed and copies the preset list into it (0600); replaces `/Applications/Bastion.app` (owned by root:wheel) and copies its job to `/Library/LaunchAgents/` (0644); re-registers the app with Launch Services so Finder and the Dock show its current icon; loads the daemon in the system domain and the app in the session of whoever is at the screen. An upgrade keeps the state folder, so lists, schedules and waiting changes survive. |
| `install --from <folder>` | The same, from an unpacked release folder (`Bastion-<version>/`) instead of `build/DerivedData`. It first copies the folder into a new folder inside the state folder, which only root can open, and checks and installs from that copy; the Adult content list comes from the app inside it. This is what `scripts/get-bastion.sh` runs. |
| `status` | Shows what the daemon is doing, the owner and mode of each installed file, and how many names `/etc/hosts` blocks. |
| `uninstall` | Asks you to type `uninstall Bastion`, so it needs a terminal. Then stops the daemon and the app, removes Bastion's section from `/etc/hosts` and flushes the DNS cache, and deletes every installed file and the state folder: every block, list, session, waiting change and setting. |

The order in `uninstall` matters. A running daemon would write the hosts section back at
once, and blocks left behind without state would be held by the next install.

**Output.** In a Terminal window each step is one line that ticks off in place, and `build`
counts its seconds. Into a pipe or a log, or with `TERM=dumb`, the same steps are plain lines;
`NO_COLOR` turns only the colours off (`sudo` drops it; write `sudo NO_COLOR=1 …`). `get-bastion.sh` looks the same, from a copy of the same
block of helpers that `scripts/check-invariants.sh` compares.

**Rehearsal.** Set `BASTION_INSTALL_PREFIX` to a scratch folder to try `install` or
`uninstall` without root. Every path lands under that folder, nothing is given to root,
launchd and the DNS cache are left alone, and `uninstall` does not ask.

```sh
BASTION_INSTALL_PREFIX="$PWD/build/install-rehearsal" scripts/install.sh install
```

Notes:

- Install the app and the daemon together. When the request format changes, an older app
  and a newer daemon do not understand each other.
- The development setup keeps working next to an installed copy.
- `sudo` cannot ask for a password without a terminal. From a tool without one, use
  `osascript -e 'do shell script "…" with administrator privileges'` for a password
  dialog; its `PATH` is only `/usr/bin:/bin:/usr/sbin:/sbin`.

## Versions and releases

How updates work is in "ARCHITECTURE.md, Updates". This section is about making a release.

**Versions.** One version for the app and the daemon: `MARKETING_VERSION` (three parts,
such as `0.1.0`; a release tag needs all three) and `CURRENT_PROJECT_VERSION`, both at
project level and at no target. Set them only with `xcrun xcodeproj`:

```sh
xcrun xcodeproj setting set --project Bastion.xcodeproj MARKETING_VERSION 0.2.0
xcrun xcodeproj setting set --project Bastion.xcodeproj CURRENT_PROJECT_VERSION 2
```

The daemon carries the version in an Info.plist embedded in its binary
(`CREATE_INFOPLIST_SECTION_IN_BINARY`). The updater installs only a newer version, so every
release needs a higher `MARKETING_VERSION`.

**Making a release.**

```sh
scripts/make-release.sh                       # fetches the Adult content list first
scripts/make-release.sh --skip-preset-fetch   # uses the list already in Bastion/Resources
```

It builds both schemes in Release into `build/release/DerivedData`, checks both signatures
the way `install.sh` does (valid, the same code-signing requirement as the daemon's, the
expected identifier and team, not debuggable), checks
that the app and the daemon carry the same three-part version and that the app bundles the
Adult content list, and writes into `build/release/`:

- `Bastion-<version>/`, the release folder;
- `Bastion-<version>.zip`, packed with `ditto` without extended attributes;
- `Bastion-<version>.zip.sha256`, as `shasum -a 256` writes it.

It then unpacks the archive again and checks the copy, and prints a summary.
`BASTION_VERSION_OVERRIDE=<x.y.z>` builds as that version instead of the project's, to
rehearse an update; such a build is never published.

**Publishing.** Only the maintainer publishes, as the GitHub account that owns the
repository (`UpdateSource.owner`). The repository must be public, named exactly as in
`UpdateSource` (the same letters and case: GitHub writes download addresses with the
repository's own spelling, and the updater compares them exactly), with a default branch
named `main`, because the one-line install and the app's check read it without logging in.
Log in with `gh auth login`, or pick the account with `gh auth switch`. From a clean
checkout of a pushed commit:

```sh
scripts/make-release.sh --publish
```

`--publish` needs the GitHub CLI (`gh`). Before the build, it stops unless
`gh api user --jq .login` is that account, unless the repository's name is exactly the
pinned one, and unless the checkout is clean. After the build, it stops when the tag or the
release already exists, or when GitHub's answer is anything but "not found".
Then it runs `gh release create v<version>` with both files, the commit that was built as
the target, and generated notes. The installed apps see the release at their next daily
check. A release whose launchd job files changed must say in its notes that people run the
one-line install again: an update never changes them.

Agents never publish, push or create tags (see `AGENTS.md`).

**Rehearsals.** None of these needs root or touches the installed copy. Keep the folders
under `build/`.

```sh
# Two releases, the second as a newer version.
scripts/make-release.sh --skip-preset-fetch
BASTION_VERSION_OVERRIDE=0.1.1 scripts/make-release.sh --skip-preset-fetch

# The one-line install, from the local archive, into a scratch folder.
BASTION_ZIP="$PWD/build/release/Bastion-0.1.0.zip" \
BASTION_SHA256="$PWD/build/release/Bastion-0.1.0.zip.sha256" \
BASTION_INSTALL_PREFIX="$PWD/build/rehearsal-install" bash scripts/get-bastion.sh

# The daemon's update, with the real checks and install steps, over that scratch install.
build/DerivedData/Build/Products/Debug/BastionDaemon \
    --rehearse-update "$PWD/build/release/Bastion-0.1.1.zip" --root "$PWD/build/rehearsal-install"
```

- `get-bastion.sh` honours `BASTION_ZIP` (a local archive, named `Bastion-<x.y.z>.zip`;
  nothing is downloaded), `BASTION_SHA256` (its checksum file; without it the check is
  skipped) and `BASTION_INSTALL_PREFIX` (passed to `install.sh`, which then needs no sudo).
- `--rehearse-update` exists in Debug builds of the daemon only. It runs everything after
  the download as the installed daemon would, with every path under `--root` and nothing
  given to root, and prints each step. It never touches launchd and does not restart
  anything. `--installed-version <x.y.z>` pretends another installed version; without it,
  the daemon's own version counts. The archive must keep its release name.
- An older version, the same version, or an archive changed after signing must be refused
  (`notNewer`, `signatureCheckFailed`), leaving the scratch install as it was.

Gotchas:

- The Debug app and daemon are signed with `get-task-allow`, so a release made from them
  would be refused by `install.sh` and by the updater. `make-release.sh` builds Release.
- macOS's bash is version 3.2, and `curl … | bash` runs `get-bastion.sh` with it. Keep the
  script free of newer bash features; an empty array under `set -u` needs the
  `${array[@]+"${array[@]}"}` form.

## The app icon

```sh
python3 scripts/make-app-icon.py Bastion/AppIcon.icon
```

The script writes the app icon as an Icon Composer document. It needs only the Python
standard library. Its colours must match `Bastion/Design/Theme.swift`. The document opens
in Icon Composer for hand edits. Check every appearance (Default, Dark, ClearLight,
ClearDark, TintedLight, TintedDark) with Icon Composer's `ictool`; the script's docstring
has the command. The app target uses it as `AppIcon`, and the build also writes an
`AppIcon.icns` fallback.

## The Raycast extension

```sh
cd Integrations/Raycast
npm install
npm run dev      # loads it into Raycast
npm run lint     # manifest, icon, ESLint and Prettier
npm run build
```

It needs Node and Raycast, and nothing from the Swift build. Turn on **Settings ›
Integrations › Raycast** in the app first; a Debug build writes `Integration-dev`, which
the extension reads when the installed app's folder is missing. The Swift types it reads
carry the matching TypeScript files in their "Must match" comments.

`Integrations/Raycast/README.md` is the extension's Store page, so it stays written for
people who install it; development notes belong here.

### Publishing to the Raycast Store

Publishing is the maintainer's to do. It opens a pull request in Raycast's public
`raycast/extensions` repository, which Raycast's team reviews.

1. Set `author` in `package.json` to the maintainer's Raycast username.
2. Take screenshots with Raycast's **Capture Window** command, with **Save to Metadata**
   ticked, and keep them in `metadata/`.
3. Add a `## [Title] - {PR_MERGE_DATE}` entry at the top of `CHANGELOG.md` for every change
   people will notice.
4. `npm run build` and `npm run lint`, then try the built extension in Raycast.
5. `npm run publish`, which asks to sign in to GitHub and opens the pull request, or adds
   to the one already open.

Every later update is published the same way, from `Integrations/Raycast`.

## The hosts-file spike

`scripts/spike-hosts.sh` is a test tool, not part of Bastion. It adds a clearly marked test
section to a hosts file (`add`, with an optional number of extra made-up `.invalid` names),
takes it out again (`remove`) or shows it (`status`), to try how browsers and the resolver
take a block and a large list. It blocks only example.org and the made-up names. On
`/etc/hosts` it needs `sudo`; with `BASTION_SPIKE_HOSTS_FILE` set to a copy it needs no root
and leaves the DNS cache alone.

## Editing the project file

Edit `Bastion.xcodeproj` only through `xcrun xcodeproj` or the Xcode MCP tools, never by
hand. The app and daemon folders are filesystem-synced, so a new source file needs no
project edit.

Gotchas:

- `xcrun xcodeproj target add` creates a target with no build phases. Add `sources` and
  `frameworks` (and `resources` for an app) before you include a synced folder or link a
  package. A project created this way also has no Debug/Release differences until you set
  them (`setting set … --config Debug`).
- `xcrun xcodeproj help <a> <b>`: pass the words as separate arguments. zsh does not split
  an unquoted variable.
- The app's Info.plist is generated and merged with the partial one in
  `Support/Bastion-Info.plist` (`INFOPLIST_FILE`). That file registers the URL scheme from
  the `BASTION_URL_SCHEME` build setting, set per configuration: `bastion-dev` for Debug,
  `bastion` for Release. Change it with
  `xcrun xcodeproj setting set … BASTION_URL_SCHEME <scheme> --config <configuration>`,
  and keep `OpenLink.schemes` in step.

## Xcode tools for agents

- The Xcode MCP server is declared in `.mcp.json` (`xcrun mcpbridge`). When it is
  connected, use `BuildProject`, `RunAllTests`, `GetBuildLog` and `RenderPreview`. The
  agent has to be approved once in Xcode.
- Apple's agent skills can be exported with
  `xcrun agent skills export --replace-existing "$PWD/build/xcode-skills"`. The path must
  be absolute; a relative one resolves against `/`.
