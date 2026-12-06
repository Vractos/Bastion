import SwiftUI

/// How one onboarding step gives way to the next: the whole body moves 24 pt and fades, the
/// old step leaving while the new one arrives. Forward moves to the left (the new step comes
/// in from the right), Back to the right. With Reduce Motion, a crossfade only.
///
/// Gotcha: reads the direction from the flow while it runs, not from a value captured when
/// the step was drawn. A step that leaves keeps the transition it had when it was last
/// drawn, which carries the direction of the move before; after a Back it would leave the
/// wrong way.
struct OnboardingPushTransition: Transition {
    /// How far a step moves in or out.
    static let distance: CGFloat = 24

    let flow: OnboardingFlow
    let reducesMotion: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .offset(x: reducesMotion ? 0 : offset(in: phase))
            .opacity(phase.isIdentity ? 1 : 0)
    }

    /// Before appearing (`value` −1) the step waits on the side it comes from; after
    /// disappearing (`value` 1) it has gone to the other side.
    private func offset(in phase: TransitionPhase) -> CGFloat {
        let forward: CGFloat = flow.direction == .forward ? 1 : -1
        return -CGFloat(phase.value) * forward * OnboardingPushTransition.distance
    }
}
