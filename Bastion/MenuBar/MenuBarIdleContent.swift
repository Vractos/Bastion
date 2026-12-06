import BastionCore
import BastionWording
import SwiftUI

/// The panel while no session runs: the name and status, the quick start, and what is
/// blocked regardless.
struct MenuBarIdleContent: View {
    let lists: [BlockList]
    let alwaysOnRuleCount: Int
    let isAdultPresetEnabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MenuBarBrandHeader()
            MenuBarQuickStart(lists: lists)
            VStack(spacing: 14) {
                Hairline()
                MenuBarSummaryRow(
                    title: "Always blocked",
                    value: SiteCountText.text(alwaysOnRuleCount, withAdultContent: isAdultPresetEnabled)
                )
            }
        }
    }
}
