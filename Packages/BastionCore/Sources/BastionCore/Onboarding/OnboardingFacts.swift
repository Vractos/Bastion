/// What onboarding needs to know about the Mac to decide which steps are already done. Plain
/// values, read by the app from the daemon's status and the system.
public struct OnboardingFacts: Sendable, Equatable {
    /// The background service answers and reports no problem.
    public var isProtectionRunning: Bool
    /// The consent of every browser Bastion reads that is on this Mac.
    public var browserConsents: [AutomationConsent]
    /// The person answered the banner permission prompt, either way.
    public var isNotificationPermissionAnswered: Bool
    /// Something is blocked or set up already: a list, an Always-on site or the preset.
    public var hasBlocks: Bool

    public init(
        isProtectionRunning: Bool, browserConsents: [AutomationConsent], isNotificationPermissionAnswered: Bool,
        hasBlocks: Bool
    ) {
        self.isProtectionRunning = isProtectionRunning
        self.browserConsents = browserConsents
        self.isNotificationPermissionAnswered = isNotificationPermissionAnswered
        self.hasBlocks = hasBlocks
    }
}
