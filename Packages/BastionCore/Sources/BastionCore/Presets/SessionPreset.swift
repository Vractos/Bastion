import Foundation

/// A session saved under a name ("Work"): its lists, its sites of its own, its length and its
/// strictness, and the macOS Focus that goes with it. App only.
///
/// A preset only describes a request. Saving, editing or deleting one blocks nothing and
/// unblocks nothing, so it is no `Change` and waits for no cooldown. Starting one sends the
/// usual `startSessionWithSites`, and the daemon decides as for any session.
public struct SessionPreset: Codable, Sendable, Hashable, Identifiable {
    public let id: UUID
    public var name: String
    public var listIDs: Set<UUID>
    /// In the order they were added.
    public var rules: [DomainRule]
    /// In seconds, within `PolicyLimits.sessionDuration`.
    public var duration: TimeInterval
    public var strictness: SessionStrictness
    /// The macOS Focus the session turns on, by the name it has in System Settings; `nil` for
    /// none.
    public var focusName: String?

    public init(
        id: UUID = UUID(), name: String, listIDs: Set<UUID>, rules: [DomainRule], duration: TimeInterval,
        strictness: SessionStrictness, focusName: String? = nil
    ) {
        self.id = id
        self.name = name
        self.listIDs = listIDs
        self.rules = rules
        self.duration = duration
        self.strictness = strictness
        self.focusName = focusName
    }

    /// The request that starts this preset's session, with only the lists that still exist
    /// in `lists`. A list deleted since would make the daemon refuse the session.
    public func startRequest(lists: [BlockList]) -> DaemonRequest {
        .startSessionWithSites(
            listIDs: listIDs.intersection(lists.map(\.id)), rules: rules, duration: duration, strictness: strictness
        )
    }

    /// Whether the preset still has something to block once deleted lists are left out: the
    /// daemon refuses a session that blocks nothing.
    public func blocksSomething(lists: [BlockList]) -> Bool {
        !NamedSelection.choosesNothing(listIDs: listIDs.intersection(lists.map(\.id)), rules: rules)
    }
}

extension SessionPreset {
    /// Whether a session chosen on Now is this preset as saved: the same lists, sites,
    /// length and strictness. The sites compare as a set; their order is only the order they
    /// were added in.
    public func matches(
        listIDs: Set<UUID>, rules: [DomainRule], duration: TimeInterval, strictness: SessionStrictness
    ) -> Bool {
        self.listIDs == listIDs && Set(self.rules) == Set(rules) && self.duration == duration
            && self.strictness == strictness
    }
}
