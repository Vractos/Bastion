import BastionWording
import SwiftUI

/// Notifications: what Bastion's banners are for, with a sample banner that slides in once
/// from the top right when the step appears. The footer's Allow notifications puts up
/// macOS's prompt; Not now moves on without it.
struct NotificationsStep: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    /// Whether the sample banner has come in. In the preview renderer it is there at once.
    @State private var isBannerIn: Bool

    /// - Parameter isFixed: `true` in the preview renderer, which shows the banner in place.
    init(isFixed: Bool) {
        _isBannerIn = State(initialValue: isFixed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingStepHeader(
                label: "Notifications",
                title: "A quiet word\nwhen it matters",
                lede: OnboardingText.notificationsLede
            )
            SampleBanner()
                .offset(x: isBannerIn || reducesMotion ? 0 : 32, y: isBannerIn || reducesMotion ? 0 : -12)
                .opacity(isBannerIn ? 1 : 0)
                .padding(.top, 32)
            Text("macOS asks next. You can switch each kind off in Settings.")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .padding(.top, 16)
        }
        .onAppear {
            guard !isBannerIn else {
                return
            }
            withAnimation(.easeOut(duration: 0.4)) {
                isBannerIn = true
            }
        }
    }
}
