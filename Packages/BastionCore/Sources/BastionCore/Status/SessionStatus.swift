import Foundation

/// The running session as the app shows it. Times are wall-clock and for display only; the
/// daemon keeps the real deadline on a clock the user cannot change.
///
/// Gotcha: there is no time left in here on purpose. It would differ on every status, so a
/// view that shows the session would be redrawn every second. The app counts down from
/// `endTime` instead (`remaining(at:)`), which the daemon works out for each status from its
/// trusted deadline and the wall clock it just read, so it stays right when the wall clock
/// is changed.
public struct SessionStatus: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let strictness: SessionStrictness
    public let lists: [BlockList]
    /// The session's own sites, as copied at its start.
    public let rules: [DomainRule]
    public let plannedDuration: TimeInterval
    public let endTime: Date
    /// `true` while an early end is waiting out its delay; `endTime` is then the earlier time.
    public let isEndingEarly: Bool
    /// The end the session was started with. Differs from `endTime` only while ending early.
    public let plannedEndTime: Date

    public init(
        id: UUID,
        strictness: SessionStrictness,
        lists: [BlockList],
        rules: [DomainRule] = [],
        plannedDuration: TimeInterval,
        endTime: Date,
        isEndingEarly: Bool,
        plannedEndTime: Date
    ) {
        self.id = id
        self.strictness = strictness
        self.lists = lists
        self.rules = rules
        self.plannedDuration = plannedDuration
        self.endTime = endTime
        self.isEndingEarly = isEndingEarly
        self.plannedEndTime = plannedEndTime
    }

    /// The time left at `now`, a moment on the wall clock; never below zero.
    public func remaining(at now: Date) -> TimeInterval {
        max(0, endTime.timeIntervalSince(now))
    }

    /// This status with the wall times of `previous` where they only differ by the daemon
    /// working the same deadline out again (`WallTimeJitter`). Only for the same session.
    public func steadied(after previous: SessionStatus?) -> SessionStatus {
        guard let previous, previous.id == id else {
            return self
        }
        return SessionStatus(
            id: id,
            strictness: strictness,
            lists: lists,
            rules: rules,
            plannedDuration: plannedDuration,
            endTime: WallTimeJitter.steadied(endTime, after: previous.endTime),
            isEndingEarly: isEndingEarly,
            plannedEndTime: WallTimeJitter.steadied(plannedEndTime, after: previous.plannedEndTime)
        )
    }
}

extension SessionStatus {
    private enum CodingKeys: String, CodingKey {
        case id, strictness, lists, rules, plannedDuration, endTime, isEndingEarly, plannedEndTime
    }

    /// Gotcha: written by hand only so that `rules` has a default. During an upgrade the app
    /// can briefly talk to a daemon of before, whose status has no `rules`; it still decodes.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        strictness = try container.decode(SessionStrictness.self, forKey: .strictness)
        lists = try container.decode([BlockList].self, forKey: .lists)
        rules = try container.decodeIfPresent([DomainRule].self, forKey: .rules) ?? []
        plannedDuration = try container.decode(TimeInterval.self, forKey: .plannedDuration)
        endTime = try container.decode(Date.self, forKey: .endTime)
        isEndingEarly = try container.decode(Bool.self, forKey: .isEndingEarly)
        plannedEndTime = try container.decode(Date.self, forKey: .plannedEndTime)
    }
}
