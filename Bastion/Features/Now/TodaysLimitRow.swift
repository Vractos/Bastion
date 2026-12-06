import BastionCore
import BastionWording
import SwiftUI

/// One daily limit in the status column of the idle Now screen: its name, how much of today
/// is used, and the same as a thin line. No Open button here: opens start from the shield or
/// from Limits.
struct TodaysLimitRow: View {
    let status: LimitStatus
    let isUsageMeasured: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // An open that runs counts down, so it is worded again every second.
            if OpenAvailability.of(status).endTime != nil {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    nameLine(in: WordingContext(now: context.date))
                }
            } else {
                nameLine(in: .current)
            }
            UsageBar(fraction: status.usedFraction, height: 3)
        }
        .accessibilityElement(children: .combine)
    }

    /// Gotcha: the column is narrow, and "Blocked until tomorrow" beside a name of two words
    /// left the name cut to a few letters. The name comes first: when both do not fit, the
    /// state is said in fewer words, and only then is the name cut.
    private func nameLine(in context: WordingContext) -> some View {
        ViewThatFits(in: .horizontal) {
            nameLine(with: LimitText.brief(of: status, isUsageMeasured: isUsageMeasured, in: context))
            nameLine(with: LimitText.briefest(of: status, isUsageMeasured: isUsageMeasured, in: context))
        }
    }

    private func nameLine(with state: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(status.limit.definition.name)
                .typeScale(.body, weight: .medium)
                .foregroundStyle(Color.bastionText)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(state)
                .typeScale(.caption)
                .monospacedDigit()
                .foregroundStyle(Color.bastionTextSecondary)
                .fixedSize()
        }
        .lineLimit(1)
    }
}
