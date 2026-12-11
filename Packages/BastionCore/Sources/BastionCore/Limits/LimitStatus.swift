import Foundation

/// A daily limit together with how much of today's allowance is used, as the app shows it.
public struct LimitStatus: Sendable, Codable, Equatable, Identifiable {
    public let limit: DailyLimit
    public let usedSeconds: TimeInterval
    /// Time a day: the budget is used; opens a day: every open of today is used and none
    /// runs. Decided by the daemon: `true` means the sites are blocked until local midnight.
    public let isUsedUp: Bool
    /// Today's opens, for an opens limit; `nil` for time a day. Optional so that a status
    /// without it (from a daemon of before) still decodes.
    public let opens: OpensStatus?
    /// `true` while an emergency pass lifts the limit for the rest of today: it blocks nothing
    /// and counts nothing. Optional so that a status without it still decodes; missing reads
    /// as not lifted, which keeps the sites blocked.
    public let liftedByPass: Bool?

    public init(
        limit: DailyLimit, usedSeconds: TimeInterval, isUsedUp: Bool, opens: OpensStatus? = nil,
        liftedByPass: Bool = false
    ) {
        self.limit = limit
        self.usedSeconds = usedSeconds
        self.isUsedUp = isUsedUp
        self.opens = opens
        self.liftedByPass = liftedByPass
    }

    /// Whether an emergency pass lifts the limit for the rest of today.
    public var isLiftedByPass: Bool { liftedByPass ?? false }

    public var id: UUID { limit.id }

    /// Why the limit's sites are blocked right now, or `nil` while they are open: the
    /// daemon's own rule (`BlockReason.ofLimit`, `BlockReason.ofOpensLimit`). An opens limit
    /// does not depend on whether usage is measured.
    public func blockReason(isUsageMeasured: Bool) -> BlockReason? {
        if isLiftedByPass {
            return nil
        }
        return switch limit.definition.allowance {
        case .timePerDay:
            BlockReason.ofLimit(id, isUsedUp: isUsedUp, isUsageMeasured: isUsageMeasured)
        case .opens:
            BlockReason.ofOpensLimit(id, isOpenRunning: opens?.isOpenRunning ?? false)
        }
    }

    /// Opens started today, never more than the count; 0 for time a day. A missing opens
    /// status reads as all used (fail closed).
    public var opensUsed: Int {
        guard let count = limit.definition.allowance.opensPerDay else {
            return 0
        }
        return min(count, opens?.used ?? count)
    }

    /// Opens of today not started yet; 0 for time a day. A missing opens status reads as none
    /// left (`opensUsed`).
    public var opensLeft: Int {
        guard let count = limit.definition.allowance.opensPerDay else {
            return 0
        }
        return max(0, count - opensUsed)
    }

    /// How full the usage bar is, from 0 to 1: of the time, or of the opens.
    public var usedFraction: Double {
        switch limit.definition.allowance {
        case .timePerDay:
            let budget = limit.definition.secondsPerDay
            guard budget > 0 else {
                return 1
            }
            return min(1, max(0, usedSeconds / budget))
        case .opens(let count, _, _):
            guard count > 0 else {
                return 1
            }
            return min(1, max(0, Double(opensUsed) / Double(count)))
        }
    }

    /// Time a day only. Whole minutes used, for "12 of 30 min".
    ///
    /// Gotcha: never more than the budget. A limit lowered below what was already used
    /// today keeps the real usage (raising it again must not hand time back), and "20 of 15
    /// min" would read as a mistake.
    public var usedMinutes: Int {
        min(limit.definition.minutesPerDay, max(0, Int(usedSeconds / 60)))
    }

    /// Time a day only. Seconds of today's budget not used yet; never below zero, also for a
    /// limit lowered below what was already used.
    public var remainingSeconds: TimeInterval {
        max(0, limit.definition.secondsPerDay - usedSeconds)
    }

    /// Time a day only. Whole minutes left, for "18 min left today". A started minute counts
    /// as left, so it reaches zero exactly when the limit is used up.
    public var remainingMinutes: Int {
        limit.definition.minutesPerDay - usedMinutes
    }

    /// The same status with the times of its opens kept as before while they only differ by
    /// the daemon working them out again (`WallTimeJitter`). Only for the same limit.
    public func steadied(after previous: LimitStatus?) -> LimitStatus {
        guard let previous, previous.id == id, let opens else {
            return self
        }
        return LimitStatus(
            limit: limit, usedSeconds: usedSeconds, isUsedUp: isUsedUp, opens: opens.steadied(after: previous.opens),
            liftedByPass: isLiftedByPass
        )
    }

    /// Each status steadied after the one with the same limit in `previous`.
    public static func steadied(_ statuses: [LimitStatus], after previous: [LimitStatus]) -> [LimitStatus] {
        guard !previous.isEmpty else {
            return statuses
        }
        let previousByID = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return statuses.map { $0.steadied(after: previousByID[$0.id]) }
    }
}
