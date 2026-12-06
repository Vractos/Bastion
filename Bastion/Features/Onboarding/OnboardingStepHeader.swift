import SwiftUI

/// The top of every step after the Welcome: a caps label, a large light title of one or two
/// lines, and the lede under it, 460 pt wide.
struct OnboardingStepHeader: View {
    /// Gotcha: macOS draws SF Pro at 34 pt with tracking of its own, about 0.37 pt a letter
    /// wider than the type drawn without it; −0.03 em alone made every title about 7 pt too
    /// wide (measured). At 56 pt (the Welcome's name) the difference is small enough to leave.
    private static let titleTrackingOffset: CGFloat = 0.37

    private let label: String
    private let title: String
    private let lede: String

    /// `title` may hold a line break ("Bastion keeps watch,\neven when it’s closed").
    init(label: String, title: String, lede: String) {
        self.label = label
        self.title = title
        self.lede = lede
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(label)
            Text(title)
                // SF Pro at 34 pt is drawn with its Display cut; −0.03 em of tracking.
                .font(.system(size: 34, weight: .light))
                .tracking(-0.03 * 34 - OnboardingStepHeader.titleTrackingOffset)
                .lineHeight(.exact(points: 40))
                .foregroundStyle(Color.bastionText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            Text(lede)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 460, alignment: .leading)
                .padding(.top, 12)
        }
    }
}
