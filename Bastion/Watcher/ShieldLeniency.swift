import BastionCore

/// Which blocked pages the tab watcher leaves alone in one pass, on the way to the shield and
/// on the way back from it (`TabDestination`).
///
/// Gotcha: the way in may leave open more than the way back does, never less. A page left
/// open stays open and a shield already up stays up, so a tab cannot flip between the two;
/// the reverse would send it to the shield and straight back every second.
/// (`UsagePass.leavesOpen(pageBlockedFor:in:report:isDaemonAnswering:)`.)
struct ShieldLeniency {
    /// The pass, which knows which browser is in front.
    let pass: UsagePass
    /// What the pass tells the daemon about daily limits.
    let report: UsageReport
    /// Whether the daemon's latest snapshot is recent enough to count on its next answer.
    let isDaemonAnswering: Bool

    /// `true` when a page the daemon blocks for that reason, open in the browser with that
    /// bundle identifier, is not sent to the shield. As the pass says.
    func leavesOpenOnTheWayIn(_ reason: BlockReason, in bundleIdentifier: String) -> Bool {
        pass.leavesOpen(
            pageBlockedFor: reason, in: bundleIdentifier, report: report, isDaemonAnswering: isDaemonAnswering
        )
    }

    /// `true` when a shield for a page blocked for that reason goes back to the page. As the
    /// report alone says.
    func leavesOpenOnTheWayBack(_ reason: BlockReason) -> Bool {
        report.leavesOpen(pageBlockedFor: reason, isDaemonAnswering: isDaemonAnswering)
    }
}
