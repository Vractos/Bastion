import SwiftUI

/// The entry point. Starts the app; a Debug build asked to `--render-previews` writes
/// pictures of the screens to a folder instead and exits (`Bastion/Previews`).
@main
enum BastionLauncher {
    /// `true` when launchd started the app (`--background` in its job): at login, and
    /// again whenever the app was quit or killed. It then shows no window.
    static let isBackgroundLaunch = CommandLine.arguments.contains("--background")
    /// Debug only: `--onboarding` shows onboarding at launch and on reopen, whatever was
    /// saved and however the Mac is set up (`OnboardingGate.isForced`). Always `false` in
    /// Release, so no argument can bring it back there.
    #if DEBUG
        static let isOnboardingForced = CommandLine.arguments.contains("--onboarding")
    #else
        static let isOnboardingForced = false
    #endif

    static func main() {
        FontSmoothing.turnOff()
        #if DEBUG
            if let outputDirectory = PreviewCommand.outputDirectory(in: CommandLine.arguments) {
                PreviewRenderer.run(outputDirectory: outputDirectory)
            }
            WindowDump.scheduleIfAsked()
        #endif
        DockPresence.prepare(isBackgroundLaunch: isBackgroundLaunch)
        BastionApp.main()
    }
}
