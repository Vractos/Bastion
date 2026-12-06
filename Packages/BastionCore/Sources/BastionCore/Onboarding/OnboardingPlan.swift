/// Which onboarding steps are shown: a step whose job is already done is skipped, and a Mac
/// that is already set up never sees onboarding at all.
public enum OnboardingPlan {
    /// The step that comes after `step`: the next one that is not done yet. `nil` after the
    /// last, the menu bar, which is never skipped, so the person always learns where Bastion
    /// lives.
    public static func step(after step: OnboardingStep, facts: OnboardingFacts) -> OnboardingStep? {
        OnboardingStep.allCases.first { $0 > step && !isDone($0, facts: facts) }
    }

    /// Whether the step has nothing left to do. The Welcome and the menu bar never are.
    public static func isDone(_ step: OnboardingStep, facts: OnboardingFacts) -> Bool {
        switch step {
        case .welcome, .menuBar:
            false
        case .protection:
            facts.isProtectionRunning
        case .browsers:
            // No browser to ask about counts as done too: there is nothing to show.
            facts.browserConsents.allSatisfy { $0 == .allowed }
        case .notifications:
            facts.isNotificationPermissionAnswered
        case .firstList:
            facts.hasBlocks
        }
    }

    /// Whether the daemon's state shows a Mac that was set up before onboarding existed, or
    /// before this copy of the app: any list, schedule, limit, Always-on site or the preset.
    /// Such a Mac is marked as onboarded without being shown it.
    ///
    /// Gotcha: an update restarts the app in the background, so without this the person
    /// would get the Welcome the next time they open Bastion after updating.
    public static func isAlreadySetUp(_ snapshot: StatusSnapshot) -> Bool {
        isAlreadySetUp(
            hasLists: !snapshot.lists.isEmpty, hasSchedules: !snapshot.schedules.isEmpty,
            hasLimits: !snapshot.limits.isEmpty, hasPermanentBlocks: snapshot.hasPermanentBlocks
        )
    }

    /// The same, from the parts, because the app keeps the parts of a snapshot apart.
    public static func isAlreadySetUp(
        hasLists: Bool, hasSchedules: Bool, hasLimits: Bool, hasPermanentBlocks: Bool
    ) -> Bool {
        hasLists || hasSchedules || hasLimits || hasPermanentBlocks
    }
}
