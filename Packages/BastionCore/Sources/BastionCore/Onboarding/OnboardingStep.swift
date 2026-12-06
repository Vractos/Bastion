/// One screen of the first-run onboarding, in the order they come.
public enum OnboardingStep: Int, Sendable, CaseIterable, Comparable {
    /// The logo animation, the name and "Get started".
    case welcome
    /// Whether the background service answers.
    case protection
    /// Automation consent for each browser Bastion reads.
    case browsers
    /// Banner permission.
    case notifications
    /// The first lists, from the starters, and the Adult content preset.
    case firstList
    /// "Bastion lives in your menu bar", then the main window.
    case menuBar

    /// The steps the footer's progress line shows, one segment each: every step after the
    /// Welcome, which has no footer.
    public static let progressSteps: [OnboardingStep] = allCases.filter { $0 != .welcome }

    /// How many segments of the progress line are filled on this step: the step itself and
    /// every one before it, skipped or not, so the line only ever grows.
    public var filledProgressSegments: Int {
        OnboardingStep.progressSteps.filter { $0 <= self }.count
    }

    public static func < (lhs: OnboardingStep, rhs: OnboardingStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
