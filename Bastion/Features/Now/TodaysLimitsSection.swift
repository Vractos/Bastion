import BastionCore
import SwiftUI

/// In the status column of the idle Now screen: the daily limits and how much of each is
/// used today. Nothing without limits.
///
/// Gotcha: it reads the limits from the model itself, not from the Now screen. Their usage
/// changes every second while one is in use, and a screen that read them would be redrawn
/// whole with it.
struct TodaysLimitsSection: View {
    /// How many limits the column shows. Gotcha: there can be up to
    /// `PolicyLimits.maximumLimits`, and a column that long would make the window's smallest
    /// height grow with it. The rest are on the Limits screen.
    private static let mostRows = 6

    @Environment(AppModel.self) private var model

    var body: some View {
        let limits = model.limits
        if !limits.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionLabel("Today’s limits")
                ForEach(limits.prefix(TodaysLimitsSection.mostRows)) { status in
                    TodaysLimitRow(status: status, isUsageMeasured: model.isUsageMeasured)
                }
                if limits.count > TodaysLimitsSection.mostRows {
                    Text("And \(limits.count - TodaysLimitsSection.mostRows) more under Limits.")
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                }
            }
        }
    }
}
