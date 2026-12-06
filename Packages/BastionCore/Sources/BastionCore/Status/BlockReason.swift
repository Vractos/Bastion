import Foundation

/// Why a site is blocked. The shield page shows a different message for each.
///
/// Gotcha: no end time in here on purpose. Reasons are compared to decide whether anything
/// changed, and a wall-clock time recomputed every second differs in its last decimals. The
/// session's end time travels in `SessionStatus`.
public enum BlockReason: Sendable, Codable, Equatable {
    case alwaysOn
    case adultPreset
    case session(sessionID: UUID, listID: UUID)
    case schedule(scheduleID: UUID, listID: UUID)
    /// A site the running session blocks on its own, outside its lists.
    case sessionSite(sessionID: UUID)
    /// A site a schedule blocks on its own, outside its lists, while its window is open.
    case scheduleSite(scheduleID: UUID)
    /// Today's budget of a daily limit is used; blocked until local midnight.
    case dailyLimit(limitID: UUID)
    /// The site has a daily limit and the daemon cannot tell how long it is being used (the
    /// app is not running, or cannot read a browser), so it stays blocked for now.
    case usageUnmeasured(limitID: UUID)
    /// An opens limit with no open running: its sites are blocked until one starts (also while
    /// the gap after one runs, or when every open is used; `LimitStatus.opens` says which).
    case opensLimit(limitID: UUID)

    /// Why the sites of a daily limit are blocked, or `nil` while they are open. The daemon
    /// blocks by this, and the app words a limit's state by it.
    ///
    /// Gotcha: unmeasured usage blocks every limit, also one with its whole budget left.
    /// Usage that cannot be counted must never mean "open all day". A budget that is
    /// spent is named first, though: the wording for "cannot measure" says the site opens
    /// again once measuring is back, and that is not true of a limit that is used up.
    public static func ofLimit(_ limitID: UUID, isUsedUp: Bool, isUsageMeasured: Bool) -> BlockReason? {
        if isUsedUp {
            return .dailyLimit(limitID: limitID)
        }
        return isUsageMeasured ? nil : .usageUnmeasured(limitID: limitID)
    }

    /// Why the sites of an opens limit are blocked, or `nil` while an open runs. The daemon
    /// blocks by this and the app words by it.
    ///
    /// Gotcha: no usage measurement here, on purpose. An opens limit
    /// counts no time: each open runs on the daemon's trusted clock, so "unmeasured means
    /// blocked" has nothing to guard, and unmeasured usage neither opens nor blocks it
    /// (docs/ARCHITECTURE.md, Fail-closed rules; AGENTS.md).
    public static func ofOpensLimit(_ limitID: UUID, isOpenRunning: Bool) -> BlockReason? {
        isOpenRunning ? nil : .opensLimit(limitID: limitID)
    }

    /// Permanent blocks stay when a session or a schedule's window ends, and at midnight.
    public var isPermanent: Bool {
        switch self {
        case .alwaysOn, .adultPreset: true
        case .session, .schedule, .sessionSite, .scheduleSite, .dailyLimit, .usageUnmeasured, .opensLimit: false
        }
    }

    /// The schedule behind this reason, for the shield's name and closing time; `nil` for
    /// every other reason.
    public var scheduleID: UUID? {
        switch self {
        case .schedule(let scheduleID, _), .scheduleSite(let scheduleID): scheduleID
        case .alwaysOn, .adultPreset, .session, .sessionSite, .dailyLimit, .usageUnmeasured, .opensLimit: nil
        }
    }

    /// The opens limit behind this reason; `nil` for every other reason.
    public var opensLimitID: UUID? {
        switch self {
        case .opensLimit(let limitID): limitID
        case .alwaysOn, .adultPreset, .session, .schedule, .sessionSite, .scheduleSite, .dailyLimit,
             .usageUnmeasured:
            nil
        }
    }
}
