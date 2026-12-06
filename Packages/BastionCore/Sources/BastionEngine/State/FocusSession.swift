import BastionCore
import Foundation

/// A running focus session. Created and changed only by `BlockingState`.
public struct FocusSession: Sendable, Codable, Equatable {
    public let id: UUID
    public let strictness: SessionStrictness
    /// The chosen lists **as they were when the session started**.
    ///
    /// Gotcha: this is a copy on purpose. If the session only remembered list IDs, a queued
    /// "delete list" or "remove site" coming due mid-session would quietly empty a Locked
    /// session. With the copy, a session never blocks less than it started with.
    public let lists: [BlockList]
    /// The session's own sites, copied at the start like `lists` and never shrunk. Nothing is
    /// ever added to them later: they belong to no list.
    public let rules: [DomainRule]
    public let plannedDuration: TimeInterval
    public let plannedEnd: TrustedInstant
    /// Set while an early end is waiting out its delay.
    public internal(set) var earlyEnd: TrustedInstant?

    init(
        strictness: SessionStrictness,
        lists: [BlockList],
        rules: [DomainRule],
        duration: TimeInterval,
        startingAt start: TrustedInstant
    ) {
        id = UUID()
        self.strictness = strictness
        self.lists = lists
        self.rules = rules
        plannedDuration = duration
        plannedEnd = start.adding(duration)
    }

    /// Whichever comes first: the planned end or a requested early end.
    public var end: TrustedInstant {
        min(plannedEnd, earlyEnd ?? plannedEnd)
    }

    public var isEndingEarly: Bool { earlyEnd != nil }
}

extension FocusSession {
    private enum CodingKeys: String, CodingKey {
        case id, strictness, lists, rules, plannedDuration, plannedEnd, earlyEnd
    }

    /// Gotcha: written by hand only so that `rules` has a default. A state file saved before
    /// sessions had sites of their own has none, and its session still decodes.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        strictness = try container.decode(SessionStrictness.self, forKey: .strictness)
        lists = try container.decode([BlockList].self, forKey: .lists)
        rules = try container.decodeIfPresent([DomainRule].self, forKey: .rules) ?? []
        plannedDuration = try container.decode(TimeInterval.self, forKey: .plannedDuration)
        plannedEnd = try container.decode(TrustedInstant.self, forKey: .plannedEnd)
        earlyEnd = try container.decodeIfPresent(TrustedInstant.self, forKey: .earlyEnd)
    }
}
