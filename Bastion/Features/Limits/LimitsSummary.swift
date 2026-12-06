import BastionCore
import BastionWording
import SwiftUI

/// The top of the Limits screen: how much of today's minutes and opens is used over all
/// limits, which limits are used up, and which opens run or are all used. While usage cannot
/// be measured it says which limits that blocks instead.
struct LimitsSummary: View {
    let limits: [LimitStatus]
    let isUsageMeasured: Bool
    /// Whether the tab watcher reports a browser it cannot read, the usual reason usage is
    /// not measured. The System column of Settings names the browser and the way out.
    let hasBrowserProblem: Bool

    var body: some View {
        // Gotcha: worked out once per body; each one walks every limit.
        let unmeasured = unmeasuredSentence
        let opens = LimitText.opensSummary(of: limits)
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Today")
            Text(LimitText.todayHeadline(of: limits))
                .typeScale(.title, weight: .medium)
                .foregroundStyle(Color.bastionText)
                .lineLimit(1)
            Text(detail(unmeasured: unmeasured, opens: opens))
                .typeScale(.body)
                .foregroundStyle(unmeasured != nil ? Color.bastionText : Color.bastionTextSecondary)
                // Gotcha: the sentence that says why limited sites are blocked is the longest
                // one here, and in a narrow window one line cut off its end ("Settings says
                // why."). It, and the opens after the used-up sentence, may take a second line.
                .lineLimit(unmeasured != nil || opens != nil ? 2 : 1)
        }
    }

    /// Why limited sites are blocked for now, or `nil` when unmeasured usage blocks none of
    /// them. Which ones it blocks is the daemon's rule (`LimitStatus.blockReason`), in
    /// `LimitText.unmeasuredSummary`.
    private var unmeasuredSentence: String? {
        guard !isUsageMeasured else {
            return nil
        }
        return LimitText.unmeasuredSummary(of: limits, hasBrowserProblem: hasBrowserProblem)
    }

    private func detail(unmeasured: String?, opens: String?) -> String {
        if limits.isEmpty {
            return "Limit sites and lists by time or by opens."
        }
        let first = unmeasured ?? LimitText.usedUpSummary(of: limits)
        return [first, opens].compactMap(\.self).joined(separator: " ")
    }
}
