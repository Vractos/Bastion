# Contributing to Bastion

Thank you for helping. This file says how to build and test a change, and which rules a
change must keep. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) before you change code,
and [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for every command in detail.

To report a vulnerability, do not open an issue. Follow [SECURITY.md](SECURITY.md).

## Signed builds are the maintainer's

The app and the daemon trust each other only when both are signed by the maintainer's Apple
team. A build signed by anyone else compiles, but the two do not connect, also in the
development setup. So you cannot run a full Bastion from your own build. You can compile
everything and run every test, and that is what a pull request needs.

Do not change the bundle identifiers, the Team ID or the signing settings in a pull request.

## Build and test

Requirements: macOS 27 and Xcode 27.2 or later.

1. Fetch the Adult content list once. The file is generated and never committed.

   ```sh
   scripts/update-adult-preset.sh
   ```

2. Compile both targets without signing:

   ```sh
   xcodebuild -project Bastion.xcodeproj -scheme BastionDaemon -configuration Debug -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
   xcodebuild -project Bastion.xcodeproj -scheme Bastion -configuration Debug -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
   ```

3. Run the tests of the package's three libraries:

   ```sh
   cd Packages/BastionCore && swift test
   ```

The tests use Swift Testing, need no root and no signing, and run against fake clocks and
temporary folders. The app and daemon targets have no test target, so logic that needs a
test belongs in the package.

## Hard rules

[AGENTS.md](AGENTS.md) holds the full rules. It is written for coding agents, but it applies
to humans too. Ask the maintainers before you change one of these. In short:

- macOS 27 only, Swift 6 language mode. No force unwraps, no `try!`, no `@unchecked Sendable`.
- **The app never links `BastionEngine`.** Policy lives only in the daemon, and this keeps
  that true at compile time. CI fails a change that links or imports `BastionEngine` from the
  app target.
- **The daemon never links `BastionWording`.** The wording library is the app's; CI checks
  this too.
- Every state change goes through `BlockingState`'s public calls. Blocking more is instant;
  blocking less is classified in `BlockConfiguration.effect(of:)` and queued. Never add a
  second path.
- A new `Change` case needs three decisions: its effect, how it applies, and its target.
  Exhaustive switches make the compiler ask for each one.
- The app never decides policy. Where it words what the daemon will do, it calls the same
  function in `BastionCore` that the daemon decides by, never a copy of the rule.
- Usage is charged by the daemon from its own clock. Never add a path where the app sends an
  amount of time, or where doubt means "open".
- Saved types use labelled enum payloads. A new saved field gets a default and is added to
  `keysWithDefaults` in `StateFileTests`.
- One type per file, in the folder that matches its role.
- No third-party dependencies without asking first.
- Edit `Bastion.xcodeproj` only through `xcrun xcodeproj` or the Xcode MCP tools, never by
  hand.
- Facts that a script and Swift code both hold carry a "Must match" comment in the script.
  Change both together.

## Wording

The app is in English only. Its strings are plain English in the code; there is no String
Catalog. Wording built from data (durations, times, counts, schedules, limits, waiting
changes, refusals, banners) lives in the `BastionWording` library, with a test, and takes a
`WordingContext` instead of reading the clock or the system settings. Fixed sentences stay
with the code that shows them. Keep sentences short and plain, and use the same word for
the same thing everywhere. Docs and comments follow the same rule. A comment explains
*why*, at the place a gotcha bites, and keeps that reason when the code around it changes.

## Sample domains

Use only neutral sample domains in code, tests, fixtures, docs and issues: youtube.com,
x.com, reddit.com and example.org. Never paste the contents of a real block list. Call the
preset only "Adult content", and never edit, print or commit
`Bastion/Resources/adult-content.txt`.

## Previews

The app's screens can be drawn to PNG files without a window, from a Debug build:

```sh
build/DerivedData/Build/Products/Debug/Bastion.app/Contents/MacOS/Bastion --render-previews "$PWD/build/previews"
```

It shows no window, never talks to the daemon and runs no AppleScript. Render before and
after a change to a screen, and compare the two folders. The steps, and what the pictures
cannot show, are in
[docs/DEVELOPMENT.md, Rendering previews](docs/DEVELOPMENT.md#rendering-previews).

The Xcode canvas shows the `#Preview` blocks in `Bastion/Previews/CanvasPreviews.swift`:
each main screen, the sheets and the menu bar panel, in the same states as the renderer
draws them. Open that file with the Debug scheme selected.

## Code style

The style is set by the `.swift-format` file at the repository root: four-space indent and
lines of about 120 columns. Long `guard` conditions go on separate lines. Check your change
before you send it, with the `swift format` that comes with the toolchain. The house style
differs from its pretty printer in a few places on purpose, so CI only reports its findings;
look for real drift in the lines you changed.

```sh
swift format lint --recursive Bastion BastionDaemon Packages/BastionCore/Sources Packages/BastionCore/Tests Packages/BastionCore/Package.swift
```

Also run `scripts/check-invariants.sh`. It checks the hard rules that the compiler does not
check, and CI runs it on every push and pull request.

## Pull requests

- Keep a pull request to one change, and say why it is needed.
- Build both targets and run `swift test` before you send it.
- If a change touches a screen, attach the rendered previews from before and after.
- If a change touches a rule or a known limit, update `docs/ARCHITECTURE.md` in the same
  pull request.

Bastion is under the [MIT licence](LICENSE).
