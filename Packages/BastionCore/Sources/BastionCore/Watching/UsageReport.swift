import Foundation

/// What the app tells the daemon once a second about daily limits: which ones are in use
/// right now, and whether it can see usage at all. The daemon adds the time itself
/// (`DaemonRequest.reportUsage`).
public struct UsageReport: Sendable, Equatable {
    public let limitIDs: Set<UUID>
    public let measurement: UsageMeasurement

    /// Gotcha: a report that does not measure names no limit, whatever is passed: nothing
    /// was seen in use, and the daemon charges nothing for it either way.
    public init(limitIDs: Set<UUID>, measurement: UsageMeasurement) {
        self.limitIDs = measurement == .measuring ? limitIDs : []
        self.measurement = measurement
    }

    /// A report that measures and names these limits as in use.
    public static func measuring(_ limitIDs: Set<UUID>) -> UsageReport {
        UsageReport(limitIDs: limitIDs, measurement: .measuring)
    }

    /// The report whenever the app cannot see for a moment. The daemon then counts nothing
    /// and, after `PolicyLimits.usageSilenceBeforeBlocking`, blocks every site under a limit.
    public static let interrupted = UsageReport(limitIDs: [], measurement: .interrupted)

    /// The report while a browser Bastion cannot read is in front. The daemon counts
    /// nothing and blocks every site under a limit at once.
    public static let unmeasurable = UsageReport(limitIDs: [], measurement: .unmeasurable)

    /// The request that carries this report.
    public var request: DaemonRequest {
        .reportUsage(limitIDs: limitIDs, measurement: measurement)
    }

    /// Whether the watcher leaves a page open in the pass this report comes from, although
    /// the daemon's snapshot says it is blocked for `reason`.
    ///
    /// Gotcha: the snapshot is one answer behind. After a lapse in measuring (a browser that
    /// did not answer, the app starting), the first pass that measures again still holds a
    /// snapshot in which every limited site is blocked. This report lifts that block a second
    /// later, and the shield page for it never goes back to the site: a tab with all of its
    /// minutes left would be replaced for nothing. So such a page is left alone, but only
    /// while the daemon is answering. If it is not, nothing lifts the block, and the page
    /// goes to the shield like any other.
    public func leavesOpen(pageBlockedFor reason: BlockReason, isDaemonAnswering: Bool) -> Bool {
        guard case .usageUnmeasured = reason else {
            return false
        }
        return measurement == .measuring && isDaemonAnswering
    }
}
