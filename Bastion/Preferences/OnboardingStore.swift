import Foundation

/// Where the app keeps whether onboarding is done, and whether its window was open when the
/// app last stopped (`OnboardingGate`). In the app's own
/// defaults, never in the daemon's state: it changes which window opens, not what is blocked.
/// Someone who clears it with `defaults delete` sees the Welcome again, and nothing more.
///
/// Gotcha: Debug and Release builds share the bundle ID and so the defaults domain, but talk
/// to different daemons. Each build keeps its own flag, or finishing onboarding against the
/// development daemon would hide it from the installed app, which may never have been set up.
struct OnboardingStore {
    /// Gotcha: a saved key, never rename it. A new name reads as "not done", and every Mac
    /// that already finished onboarding would be shown it again.
    #if DEBUG
        private static let completedKey = "onboardingCompleted.development"
    #else
        private static let completedKey = "onboardingCompleted"
    #endif
    /// Gotcha: a saved key too. Renaming it only loses one resume, but keep it anyway.
    #if DEBUG
        private static let windowOpenKey = "onboardingWindowOpen.development"
    #else
        private static let windowOpenKey = "onboardingWindowOpen"
    #endif

    let defaults: UserDefaults

    /// Whether onboarding was finished, or skipped because the Mac was already set up.
    /// `false` when nothing was saved.
    func loadIsCompleted() -> Bool {
        defaults.bool(forKey: OnboardingStore.completedKey)
    }

    /// Records that onboarding is done, for good.
    func saveCompleted() {
        defaults.set(true, forKey: OnboardingStore.completedKey)
    }

    /// Whether the onboarding window was on screen when the app last stopped: it was ended
    /// from outside (the installer, the daemon's restart, a crash) and not closed.
    func loadWasWindowOpen() -> Bool {
        defaults.bool(forKey: OnboardingStore.windowOpenKey)
    }

    /// Records whether the onboarding window is on screen.
    func saveIsWindowOpen(_ isOpen: Bool) {
        defaults.set(isOpen, forKey: OnboardingStore.windowOpenKey)
    }
}
