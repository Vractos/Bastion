import BastionCore
import Foundation

/// What `AppModel` tells about the daemon's answers so banners can follow: every live
/// snapshot, and each request of the person's that worked. `Notifier` posts the banners; the
/// preview renderer's model has one that posts nothing and never asks for permission.
protocol BannerNotifier {
    /// A live snapshot from the daemon, with the request it answers, taken in at `now`.
    func observe(_ snapshot: StatusSnapshot, answering request: DaemonRequest, now: Date)
    /// A request of the person's that the daemon carried out, with its answer.
    func requestSucceeded(_ request: DaemonRequest, answer snapshot: StatusSnapshot)
}
