import Foundation

/// Today's opens of an opens limit, as the app shows them. The times are wall-clock and for
/// display only; whether each is there is decided by the daemon on its trusted clock.
public struct OpensStatus: Sendable, Codable, Equatable {
    /// Opens started today.
    public let used: Int
    /// When the running open ends; `nil` while none runs.
    public let openEndTime: Date?
    /// When the gap after the last open ends, while it runs; `nil` otherwise (also once every
    /// open is used, the gap may still be given).
    public let nextOpenTime: Date?

    public init(used: Int, openEndTime: Date?, nextOpenTime: Date?) {
        self.used = used
        self.openEndTime = openEndTime
        self.nextOpenTime = nextOpenTime
    }

    /// Whether an open runs right now.
    public var isOpenRunning: Bool {
        openEndTime != nil
    }

    /// The same opens with both times kept as before while they only differ by the daemon
    /// working them out again (`WallTimeJitter`), like `SessionStatus.steadied(after:)`.
    public func steadied(after previous: OpensStatus?) -> OpensStatus {
        guard let previous else {
            return self
        }
        return OpensStatus(
            used: used,
            openEndTime: openEndTime.map { WallTimeJitter.steadied($0, after: previous.openEndTime) },
            nextOpenTime: nextOpenTime.map { WallTimeJitter.steadied($0, after: previous.nextOpenTime) }
        )
    }
}
