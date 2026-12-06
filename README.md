# Bastion

Bastion is a website blocker for macOS 27, written in Swift 6 and SwiftUI. It blocks the
sites you list across browsers, not only in Safari. A root daemon holds the rules, so
loosening a block takes time, and quitting the app does not end it.

## What Bastion is, and what it is not

Bastion adds friction against your own impulses. It makes a block hard to undo on a whim:
anything that blocks less waits behind a cooldown.

It is not proof against a determined administrator. Anyone with admin rights can remove the
daemon with `sudo`, or run the uninstaller, at any time.

It is not a parental control. It limits the person who installs it, on their own Mac. It
does not block Mac apps, and it does not filter other devices on the network.

## Features

- **Always-on list.** Its sites are always blocked.
- **Block lists.** Group sites into lists, or start from a built-in list. There is an
  optional "Adult content" preset.
- **Focus sessions.** A countdown that blocks the lists you choose, plus any sites of its
  own. A **Normal** session can end early after a wait (10 minutes by default). A
  **Locked** session cannot end before its timer runs out. The menu bar item can start a
  Normal session.
- **Schedules.** Lists, plus any sites of their own, blocked on chosen days between two
  times of day.
- **Daily limits.** An allowance a day for lists, plus any sites of its own, shared by all
  of them. Either minutes a day, shared across every browser Bastion reads (when they are
  used up, the sites are blocked until local midnight), or opens a day ("5 opens a day, 20
  minutes each"): the sites stay blocked except while an open runs, and an open starts
  from the Limits screen or from the shield page.
- **Cooldowns before loosening.** Blocking more applies at once. Blocking less (removing a
  site, raising a limit, more or longer opens, turning a preset off) waits for the
  cooldown, 24 hours by default. You can cancel a waiting change.
- **Shield page.** A blocked tab is sent to a local page that says why the site is blocked
  and until when. Its only button starts an open of an opens limit, when one is left; it
  never offers any other way to unblock. When the block ends, Bastion sends the tab back to
  the site.

## How it works

Bastion is two processes. A root daemon keeps the state, decides what is blocked and writes
it into a marked section of `/etc/hosts`. The app shows that state, sends requests, and runs
a tab watcher that reads the front tab of each browser and sends blocked tabs to the shield
page. The two talk over one XPC service, and each checks the other's code signature. The app
cannot link the policy code at all. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for
the full design and its known limits.

## Install

Open Terminal (in Applications > Utilities) and paste this line:

```sh
curl -fsSL https://raw.githubusercontent.com/Vractos/Bastion/main/scripts/get-bastion.sh | bash
```

You need:

- macOS 27 or later, on a Mac with Apple silicon;
- an administrator account. macOS asks for your login password once, because the part of
  Bastion that blocks runs in the background as root.

What the command does:

1. It downloads [`scripts/get-bastion.sh`](scripts/get-bastion.sh) from this repository and
   runs it. You can read it first: it is short and commented.
2. It asks GitHub for the latest release, downloads `Bastion-<version>.zip` and its checksum
   into a temporary folder, and checks the checksum.
3. It unpacks the archive and runs the release's own `install.sh` with `sudo`. That script
   checks that the app and the daemon are signed by the maintainer's team and are not
   debuggable builds, then installs them (the paths are under "Installing from source").
4. It deletes the temporary folder. Bastion then appears in the menu bar.

Install only with the command above. The zip on the Releases page is for this installer
and for the update in the app: downloaded with a browser, macOS marks it as coming from the
internet and refuses to open the app, and it would not install the part that blocks.

Running the command again upgrades or repairs an install. Your lists, schedules, limits and
waiting changes are kept.

## Updating

Open Bastion's window, go to **Settings > Updates** and click **Update** when a new version
is available. Bastion downloads the release, checks its signatures and installs it, then
restarts itself. It asks for no password: the daemon, which already runs as root, does the
install. Bastion's window closes during the install, and Bastion comes back in the menu
bar when it is done. It installs only a newer version than the one you have, and an update
never changes your blocks. **What's new** opens the release's notes on GitHub.

Bastion checks for a new version about a minute after it starts and then once a day. The
check is a plain request to GitHub's public API. It sends no account, no identifier and
nothing about your lists; GitHub sees your network address, as for any web page. To stop
it, switch off **Check for updates automatically** in Settings > Updates. **Check Now**
still works.

Now and then a release's notes may ask you to run the install command again, when a release
changes how macOS starts Bastion. An update in the app cannot change that part.

## Uninstall

Uninstalling removes every block at once, without a cooldown, and deletes all of Bastion's
lists and settings. In Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/Vractos/Bastion/main/scripts/install.sh -o bastion-install.sh
sudo bash bastion-install.sh uninstall
rm bastion-install.sh
```

It asks you to type `uninstall Bastion` to confirm.

## Requirements for building

- macOS 27.
- Xcode 27.2 or later, at `/Applications/Xcode.app`.
- No third-party dependencies.

## Builds and signing

Signed builds are produced only with the maintainer's Apple team. The app and the daemon
trust each other only when both are signed by that team, with the expected bundle
identifiers. A build signed by anyone else will not connect: the app shows that the daemon
cannot be reached, and `scripts/install.sh` refuses to install it. This also holds for the
development daemon.

Anyone can still compile the code and run the tests:

```sh
# Compile both targets without signing.
xcodebuild -project Bastion.xcodeproj -scheme BastionDaemon -configuration Debug -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Bastion.xcodeproj -scheme Bastion -configuration Debug -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build

# Run the logic tests of the package's three libraries.
cd Packages/BastionCore && swift test
```

The tests need no signing and no root. Most of the logic, including all of the policy, lives
in the package, so this covers it.

### The Adult content list

Fetch the list behind the "Adult content" preset before you build:

```sh
scripts/update-adult-preset.sh
```

It writes `Bastion/Resources/adult-content.txt`. The file is generated and is not in the
repository. Without it, the app builds, but the preset cannot be switched on, and
`scripts/install.sh` refuses to install. Its sources and licences are in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

More on building, the development daemon and the preview renderer is in
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Installing from source

Only a build signed by the maintainer's team installs. `scripts/install.sh` checks this
before it changes anything. The one-line install above runs the same script, from a
release.

```sh
scripts/install.sh build            # as yourself, never with sudo
sudo scripts/install.sh install     # install, or upgrade in place
scripts/install.sh status
sudo scripts/install.sh uninstall
```

`install` checks that both products are validly signed by the expected team, are not
debuggable builds, and that the Adult content list is present. Then, as root, it changes
these places (an update in the app changes the same ones, except the two launchd jobs):

| Path | What it is |
|---|---|
| `/Library/PrivilegedHelperTools/` | The daemon binary, named after its bundle identifier (root:wheel, 0755). |
| `/Library/LaunchDaemons/` | The daemon's launchd job (0644). It runs as root, with `KeepAlive`, in the system domain. |
| `/Library/Application Support/Bastion/` | The daemon's state and a copy of the Adult content list (folder 0700, files 0600). |
| `/Applications/Bastion.app` | The app, replaced as a whole and owned by root:wheel. |
| `/Library/LaunchAgents/` | The app's launchd job (0644). It starts the app without a window at every login, and again whenever it is quit. |
| `/etc/hosts` | The daemon writes its blocks between `# >>> Bastion (managed block list, changes are overwritten)` and `# <<< Bastion`. Everything outside that section is kept. |

`install` loads the daemon in the system domain and the app in the session of whoever is at
the screen. An upgrade keeps the state folder, so lists, schedules and waiting changes
survive.

`uninstall` asks you to type `uninstall Bastion`, so it needs a terminal. It does not wait
for a cooldown. It stops the daemon and the app, removes Bastion's section from
`/etc/hosts`, flushes the DNS cache, and deletes every file above, including the state:
every block, list, session, waiting change and setting.

## Browsers

The tab watcher reads the active tab of every window through AppleScript. The first time it
reads a browser, macOS asks once whether Bastion may control it (System Settings > Privacy
& Security > Automation). Allow it for each browser you use.

Bastion reads Dia, Safari, Google Chrome, Arc, Brave, Microsoft Edge, Vivaldi and Chromium.

Other browsers get only the hosts file: no shield page, and no blocking of subdomains that
are not listed. Some browsers are known to Bastion but cannot be read, for example Firefox
and the browsers built on it, Opera, Orion, and the beta channels of the readable ones.
Daily limits cannot be measured while one of them is the frontmost app. So while one is in
front, every site with a daily limit is blocked at once. A readable browser counts the same
way while it is in front and Bastion has no Automation consent for it. Settings lists the
installed browsers and whether Bastion can read each one.

## Design choices you may notice

- **The app is not sandboxed.** The daemon rewrites `/etc/hosts` as root, and the app sends
  Apple Events to browsers and talks to a privileged Mach service. The sandbox allows none
  of this. The app runs with the hardened runtime, and its only entitlement is
  `com.apple.security.automation.apple-events`.
- **Font smoothing is off in the app, on purpose.** The type is thin, and macOS font
  smoothing makes every glyph heavier, so medium weights read as semibold. The app only
  registers a default and saves nothing, so this brings the system's look back:
  `defaults write <app bundle identifier> AppleFontSmoothing -int 2`.

## Known limits

The full list is in [docs/ARCHITECTURE.md, Known limits](docs/ARCHITECTURE.md#known-limits).
The ones you are most likely to meet:

- **Safari and iCloud Private Relay.** On some Macs Safari does not honour `/etc/hosts`,
  probably because of iCloud Private Relay or Safari's privacy proxy. In Safari, only the tab
  watcher then blocks. The watcher is supervised, restarted within 15 seconds, and carries
  its own copy of the Adult content list.
- **The shield's Open button.** Any web page can link to `bastion://`, so the button's link
  carries a one-time token that only the app knows. A page that can read a shield's address
  can still spend one open, and only one the limit would allow anyway. The browser may ask
  "Open Bastion?" first, and after the app restarts, a click on an older shield does nothing
  until that shield is refreshed, a moment after its tab is in front.

## Contributing, security and licence

- [CONTRIBUTING.md](CONTRIBUTING.md): how to build, test and send a change.
- [SECURITY.md](SECURITY.md): how to report a vulnerability, and the trust model.
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md): the sources and licences of the Adult
  content list.
- [LICENSE](LICENSE): Bastion is under the MIT licence.
