import BastionCore
import SwiftUI

/// The footer's progress through onboarding: one short capsule for each step after the
/// Welcome (`OnboardingStep.progressSteps`), the ones reached so far in the accent fill and
/// the rest in `bastionSurfaceSelected`. Each capsule is 20 × 3, 6 apart.
///
/// A segment that becomes filled fills from its left end with a short ease-out, and empties
/// back towards it on Back; the line itself never moves or changes size. Several segments
/// that fill at once (skipped steps) fill together. With Reduce Motion the accent fades in
/// place instead.
struct OnboardingProgressLine: View {
    private static let segmentSize = CGSize(width: 20, height: 3)
    private static let spacing: CGFloat = 6
    /// Short, so the line is filled by the time the new step has settled.
    private static let fill = Animation.easeOut(duration: 0.3)

    /// How many segments are filled, from the left: `OnboardingStep.filledProgressSegments`.
    private let filled: Int

    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    init(filled: Int) {
        self.filled = filled
    }

    var body: some View {
        HStack(spacing: OnboardingProgressLine.spacing) {
            ForEach(0..<OnboardingStep.progressSteps.count, id: \.self) { index in
                segment(isFilled: index < filled)
            }
        }
        .animation(OnboardingProgressLine.fill, value: filled)
        // Each step's header already says where the person is; a count read out here
        // would be wording built from data, which belongs in `BastionWording`.
        .accessibilityHidden(true)
    }

    private func segment(isFilled: Bool) -> some View {
        let size = OnboardingProgressLine.segmentSize
        return Capsule()
            .fill(Color.bastionSurfaceSelected)
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(.bastionAccentFill)
                    // With Reduce Motion the fill is always full width and only fades;
                    // otherwise it grows from the left end. Gotcha: never narrower than it is
                    // high, so the empty capsule's rounded end never pinches to a point, and
                    // hidden by opacity once empty.
                    .frame(width: isFilled || reducesMotion ? size.width : size.height)
                    .opacity(isFilled ? 1 : 0)
            }
    }
}
