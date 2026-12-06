# Security policy

Bastion installs a daemon that runs as root and rewrites `/etc/hosts`. Please report any
weakness in it privately.

## Reporting a vulnerability

Use GitHub's private vulnerability reporting on this repository: open the **Security** tab
and choose **Report a vulnerability**. Only the maintainers can see the report.

Please do not open a public issue or pull request for a vulnerability.

A useful report says:

- what an attacker needs first (a normal user account, admin rights, a signed client, and
  so on);
- the steps to reproduce it, with neutral sample domains such as example.org;
- what the attacker gains.

Fixes go into the latest code on the default branch and into the next signed build. Older
builds are not patched.

## Scope

In scope:

- The daemon: anything that makes it run code, read or write files outside its own paths,
  crash, or stop enforcing what it should.
- The XPC interface: a process that gets past the code-signing checks, or a request that
  makes the daemon block less without the cooldown.
- The hosts file: a way to make the daemon write lines it should not, or remove lines
  outside its own section.
- The state folder: a way for another user to read or change it.
- The app: script injection through the AppleScript it sends to browsers, or injection
  through the shield page's address.
- The app's `bastion://` link handling (the Open button of an opens shield): a link that
  starts an open without the app's current one-time token for that limit, one that starts
  more than one open per token, or one that makes the app do anything but start an open
  or show its Limits screen. Like the shield's address, the link is untrusted input.
- `scripts/install.sh`: anything that leaves files with the wrong owner or mode, or leaves
  a root path open to a normal user.
- The updater: a way to make the daemon install code that is not a newer, correctly signed
  release from the pinned repository, to install an older version, or to touch files outside
  the installed app, the daemon binary, the Adult content list and its own staging folder.
- `scripts/get-bastion.sh`, the one-line install: a way to make it install anything other
  than a signed release.

Out of scope:

- The accepted limits below and in
  [docs/ARCHITECTURE.md, Known limits](docs/ARCHITECTURE.md#known-limits).
- Anything that needs admin rights. An administrator can always remove Bastion.
- Which sites the Adult content list contains. It comes from an upstream project; see
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Trust model

Bastion is self-control software. It adds friction against your own impulses. It is not a
parental control and not proof against an administrator.

### Who can talk to the daemon

The daemon listens on one XPC Mach service. It accepts a connection only from a process
signed with an Apple certificate of the maintainer's team, with the app's bundle identifier.
XPC rejects a connection that does not meet this before the daemon's code is asked.

The check is about the signature, not the user. A signed app run by any logged-in user can
connect. Every client gets the same status, so every user who runs the app sees all lists.

The check goes both ways. The app accepts only a daemon signed by the same team with the
daemon's identifier. Without that check, any process of the user could register the same
service name in the user's own launchd domain and tell the app "nothing is blocked".

Both checks pin the Team ID and the bundle identifier, not the certificate's name. The name
changes when a certificate is reissued.

### What a client can make the daemon do

The app is a client, and the daemon treats it as hostile. A client can ask for the status,
submit a change, cancel a waiting change, start a session, ask to end it early, take that
request back, report usage, and start an open of an opens limit. No request sets state
directly.

- Requests over 64 KiB are refused before they are decoded. A request that does not decode
  is refused as malformed.
- The daemon handles requests one at a time, in the order they arrived.
- Durations, counts and name lengths are checked against fixed bounds (`PolicyLimits`).
  Every domain is validated when it is decoded.
- **Blocking more is instant. Blocking less is queued** behind the loosening cooldown (24
  hours by default). Cancelling a waiting change only keeps the stricter state. A Locked
  session cannot be ended early at all.
- **Starting an open** is the one request that blocks less at once, and only as the limit
  itself allows: it spends one of today's opens, unblocks only that limit's own block, and
  is refused while an open runs, during the gap, with no opens left, or when another source
  blocks every site of the limit. The daemon checks all of this itself; the app's token
  plays no part in its decision.

### How usage is measured

Usage is measured by the daemon. Once a second the app names the daily limits in use and
says whether it can see usage at all. It never sends an amount of time. The daemon charges
the time that passed on its own trusted clock, which changing the system time does not move.

When there is doubt, sites under a limit of time a day are blocked:

- the app is silent for more than 10 seconds;
- a browser Bastion cannot read is in front;
- the app's connection ends while it was measuring;
- the app sends a measurement the daemon does not know.

Opens limits are exempt from that rule because they count no time: each open runs on the
daemon's trusted clock, so unmeasured usage neither opens nor blocks them. Their sites are
blocked except while an open runs.

If the daemon cannot read its state while the hosts file has a Bastion section, it keeps
enforcing that section and refuses requests. It never treats "unknown" as "nothing is
blocked".

### Updates

The daemon installs updates itself, as root, when the app asks. That makes it the most
sensitive path in Bastion, so it trusts the app with nothing but a version number.

- **Pinned repository.** The daemon fetches the latest release from the one repository
  named in `UpdateSource`. It never takes an address from the app. The archive must have
  the release's exact name, be downloaded from exactly that release's address in that
  repository, and be at most 100 MiB and exactly the size GitHub announced.
- **The version asked for, and only newer.** The release must be exactly the version the
  app showed, and newer than the running daemon. No downgrade, no reinstall of the same
  version: an update cannot take Bastion back to a release with a known weakness.
- **Signature requirements.** Before anything installed is touched, the new app must meet
  the same code-signing requirement the daemon asks of its clients, and the new daemon the
  requirement the app asks of the daemon: the maintainer's team and the exact identifiers,
  checked strictly, with nested code and every architecture. A debuggable build is refused.
  Both must carry the version asked for.
- **Root-only staging.** The archive is downloaded, unpacked and checked in a folder inside
  the state directory, which only root can open, and the very files checked are installed
  from there. Nothing a user can write lies between the check and the install. The app, the
  daemon and the Adult content list must be real files and folders, with no symlink on the
  way to them. File metadata from the archive is not trusted either: it is unpacked without
  ACLs, extended attributes or quarantine information, and the new app loses any setuid,
  setgid and sticky bit and any write access for group and others, as none of these is
  covered by a signature.
- **What it never touches.** The state file, the hosts file and the launchd job files. An
  update cannot loosen any block.

The first install works the same way: `scripts/get-bastion.sh` downloads over HTTPS from
the same repository, and the release's `install.sh` copies the release into a root-only
folder and checks the signatures there before it installs. The `.sha256` file only catches
a damaged download; it sits next to the archive, so it proves nothing about who made it.

The check for a new version, in the app, is an unauthenticated request to GitHub's public
API with a generic User-Agent. It sends nothing about the person or their lists, and it can
be switched off.

### Accepted limits

These are known and accepted. They are not vulnerabilities.

- **An administrator can always remove the daemon**, with `sudo` or with
  `sudo scripts/install.sh uninstall`. The uninstaller does not wait for a cooldown.
- **A client signed with the team could under-report limits in use.** The daemon trusts the
  app to say which limits are in use. Anyone who can sign a client with the maintainer's
  team and the app's identifier could build one that leaves limits out. That is inherent in
  self-control software where the user holds the signing key.
- **Debug builds.** A Debug build of the app is debuggable (`get-task-allow`) and still meets
  the client check, because the check looks only at the identifier, the certificate chain
  and the team. The daemon does not refuse debuggable clients. `scripts/install.sh` refuses
  to install a debuggable build.
- **Whoever controls the publishing account and the signing key controls updates.** The
  daemon installs any newer release from the pinned GitHub repository that is signed by the
  maintainer's team with the right identifiers. Someone who holds both the GitHub account
  that publishes releases and the signing key could ship code that runs as root on every Mac
  that updates. For the in-app updater, either one alone is not enough. This is the usual
  trust in a software vendor; anyone who cannot accept it can switch off the automatic check
  and never click Update.
- **The GitHub account alone controls the one-line install and the README's uninstall.**
  Both run a script straight from the repository's `main` branch (`scripts/get-bastion.sh`,
  and `scripts/install.sh` for the uninstall), and that script runs with `sudo`. Whoever
  controls the GitHub account can change it, so it could run any code as root on a new
  install, or on a Mac where someone runs the command again to upgrade or repair. Careful
  users can read the script before they run it, or download it from a release tag instead
  of `main`.
- **A page that reads a shield's address can spend one open.** Any page or local process
  can open a `bastion://` link, so the Open button's link carries a one-time token that only
  the app's memory holds. The token is in the shield's address, which the browser's history
  keeps. Whoever reads it can start one open of that limit, and only one the daemon would
  allow anyway; the token is spent when the daemon accepts it.
- **DNS caches in browsers.** The hosts file stops only new name lookups that go through
  macOS. A browser with its own DNS cache, its own DNS over HTTPS, or open connections can
  keep loading a site for a while after a block starts. Tor Browser never reads the hosts
  file.
