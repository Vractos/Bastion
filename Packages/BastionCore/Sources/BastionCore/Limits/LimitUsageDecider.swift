import Foundation

/// Answers "which daily limits does a visit to this host use up?". Built by the app's tab
/// watcher from the limits and lists the daemon sends, and asked once a second.
///
/// The matching is the one blocking uses (`DomainMatcher`), so the time counted against a
/// limit is the time spent on exactly the sites the limit will block.
public struct LimitUsageDecider: Sendable {
    private let matchers: [(limitID: UUID, matcher: DomainMatcher)]

    /// Only limits of time a day get a matcher: opens limits count no time (the daemon also
    /// refuses to charge them).
    public init(limits: [DailyLimit], lists: [BlockList]) {
        matchers = limits.filter { !$0.definition.allowance.isOpens }.map { limit in
            (limitID: limit.id, matcher: DomainMatcher(rules: limit.definition.subject.rules(in: lists)))
        }
    }

    /// `true` when there is no limit of time a day, so no page can use one.
    public var isEmpty: Bool {
        matchers.isEmpty
    }

    /// Every limit whose sites include this host. A site under its own limit that is also on
    /// a limited list uses both.
    public func limits(usedBy host: Domain) -> Set<UUID> {
        Set(matchers.filter { $0.matcher.blocks(host) }.map(\.limitID))
    }
}
