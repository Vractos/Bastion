#if DEBUG
    import BastionCore
    import Foundation

    /// The preview model's notifier: it never posts a banner and never asks for permission.
    struct SilentNotifier: BannerNotifier {
        func observe(_ snapshot: StatusSnapshot, answering request: DaemonRequest, now: Date) {}

        func requestSucceeded(_ request: DaemonRequest, answer snapshot: StatusSnapshot) {}
    }
#endif
