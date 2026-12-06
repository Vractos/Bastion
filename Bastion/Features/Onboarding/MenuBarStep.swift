import SwiftUI

/// The last step: where Bastion lives once the window is gone. Never skipped, so the person
/// always learns it. The footer's Open Bastion flies the window into the menu bar item and
/// opens the main window.
struct MenuBarStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingStepHeader(
                label: "All set",
                title: "Bastion lives\nin your menu bar",
                lede: "Start a focus session from there, any time. Your lists, schedules and limits are in the window."
            )
            VStack(alignment: .trailing, spacing: 10) {
                MenuBarSketch()
                Text("The arch means idle; the solid door, a session.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
                    // About under the glyph.
                    .padding(.trailing, 150)
            }
            .frame(width: 608)
            .padding(.top, 36)
        }
    }
}
