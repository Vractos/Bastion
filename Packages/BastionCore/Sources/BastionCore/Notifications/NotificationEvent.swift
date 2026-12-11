import Foundation

/// Something worth a banner, found by `NotificationDecider` between two status snapshots. The
/// app words it (`NotificationText`) and posts it if its kind is switched on.
public enum NotificationEvent: Sendable, Equatable {
    /// A focus session is over: its time ran out, or an early end finished its wait.
    case sessionEnded(sessionID: UUID, plannedDuration: TimeInterval, endedEarly: Bool)
    /// Five minutes or less are left of a daily limit's budget today.
    case limitAlmostUsed(DailyLimit)
    /// A daily limit's budget is used up: its sites are blocked until local midnight.
    case limitUsedUp(DailyLimit)
    /// An open of an opens limit ends in `NotificationDecider.openEndingWarning` or less.
    /// `opensLeft` counts the opens of today not started yet.
    case openEnding(DailyLimit, opensLeft: Int)
    /// A change that waited out the cooldown has taken effect. `requestedAt` is `nil` for a
    /// change the daemon queued before it recorded request times.
    case changeTookEffect(pendingID: UUID, change: Change, requestedAt: Date?)
    /// An emergency pass came back, a week after it was used. `left` counts the passes that
    /// can be used now.
    case passBack(left: Int, perWeek: Int)

    public var kind: NotificationKind {
        switch self {
        case .sessionEnded: .sessionEnded
        case .limitAlmostUsed: .limitAlmostUsed
        case .limitUsedUp: .limitUsedUp
        // Under the same switch as the 5-minute warning: both say a limit is about to block.
        case .openEnding: .limitAlmostUsed
        case .changeTookEffect: .changeTookEffect
        case .passBack: .passBack
        }
    }

    /// The identifier the banner is posted under. A banner posted again under the same
    /// identifier replaces the earlier one instead of stacking a second, so a repeat after
    /// a crash between saving and posting can never show twice. The limit banners keep one
    /// identifier per limit across days: tomorrow's replaces today's. So does the banner of
    /// an open ending: the next open's replaces the last.
    public var identifier: String {
        switch self {
        case .sessionEnded(let sessionID, _, _):
            "session-ended.\(sessionID.uuidString)"
        case .limitAlmostUsed(let limit):
            "limit-low.\(limit.id.uuidString)"
        case .limitUsedUp(let limit):
            "limit-used-up.\(limit.id.uuidString)"
        case .openEnding(let limit, _):
            "open-ending.\(limit.id.uuidString)"
        case .changeTookEffect(let pendingID, _, _):
            "change.\(pendingID.uuidString)"
        // One at a time: the next one replaces it.
        case .passBack:
            "pass-back"
        }
    }
}
