import BastionWording
import SwiftUI

/// The status column while no session runs: what is blocked regardless.
struct AlwaysBlockedColumn: View {
    let alwaysOnRuleCount: Int
    let isAdultPresetEnabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatusColumnHeader(
                label: "Always blocked",
                headline: SiteCountText.text(alwaysOnRuleCount, withAdultContent: isAdultPresetEnabled)
            )
            Text("On all the time, with or without a session.")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
