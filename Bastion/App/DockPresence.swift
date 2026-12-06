import AppKit
import OSLog

/// Bastion runs all the time, mostly as a menu bar item only. It is in the Dock and the app
/// switcher just while one of its windows is open: the main window or onboarding.
enum DockPresence {
    /// The names of the windows open now, as the log says them.
    ///
    /// Gotcha: tracked by name, not as one flag. Finishing onboarding opens the main window,
    /// and SwiftUI does not promise whether the main window's appearing or onboarding's
    /// disappearing comes first. With one flag, onboarding's close could come second and take
    /// the Dock icon away from the open main window. When onboarding's close comes first,
    /// the main window is already counted, from the moment it was asked for
    /// (`mainWindowWillOpen`).
    private static var openWindows: Set<String> = []

    private static let mainWindow = "Main"
    private static let onboardingWindow = "Onboarding"

    /// Call before the app starts. Started by launchd (after login, or after it was quit),
    /// the app has no window, so it must not appear in the Dock either.
    static func prepare(isBackgroundLaunch: Bool) {
        if isBackgroundLaunch {
            NSApplication.shared.setActivationPolicy(.accessory)
            AppLog.window.notice("Started in the background, without a window.")
        }
    }

    /// The main window appeared.
    static func windowDidOpen() {
        didOpen(mainWindow)
    }

    /// The main window was asked for and is on its way. It counts as open from now on, so a
    /// window that closes before it appears does not take Bastion out of the Dock for a
    /// moment. Changes nothing else: its appearing (`windowDidOpen`) brings Bastion forward.
    ///
    /// Gotcha: SwiftUI runs the new window's `onAppear` in a later update, not inside
    /// `openWindow`, so without this the set is empty in between.
    static func mainWindowWillOpen() {
        openWindows.insert(mainWindow)
    }

    /// The main window went away.
    static func windowDidClose() {
        didClose(mainWindow)
    }

    /// The onboarding window appeared.
    static func onboardingWindowDidOpen() {
        didOpen(onboardingWindow)
    }

    /// The onboarding window went away.
    static func onboardingWindowDidClose() {
        didClose(onboardingWindow)
    }

    private static func didOpen(_ window: String) {
        openWindows.insert(window)
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
        AppLog.window.notice("\(window, privacy: .public) window opened.")
    }

    /// Leaves the Dock only once no window of Bastion's is open.
    private static func didClose(_ window: String) {
        openWindows.remove(window)
        if openWindows.isEmpty {
            NSApplication.shared.setActivationPolicy(.accessory)
        }
        AppLog.window.notice("\(window, privacy: .public) window closed.")
    }
}
