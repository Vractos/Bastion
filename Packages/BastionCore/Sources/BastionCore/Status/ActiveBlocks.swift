/// What is blocked at one moment. The daemon derives it from its state, turns it into the
/// hosts file section, and sends it to the app, whose tab watcher builds a `BlockDecider`.
///
/// Two values are equal exactly when the same things are blocked for the same reasons, so the
/// daemon can compare them to decide whether the hosts file or the app needs an update.
public struct ActiveBlocks: Sendable, Codable, Equatable {
    public struct Source: Sendable, Codable, Equatable {
        public let reason: BlockReason
        public let rules: [DomainRule]

        public init(reason: BlockReason, rules: [DomainRule]) {
            self.reason = reason
            self.rules = rules
        }
    }

    public let sources: [Source]
    public let includesAdultPreset: Bool

    public init(sources: [Source], includesAdultPreset: Bool) {
        self.sources = sources
        self.includesAdultPreset = includesAdultPreset
    }

    /// `true` when nothing at all is blocked: no rule from any source, and not the preset.
    public var isEmpty: Bool {
        !includesAdultPreset && sources.allSatisfy(\.rules.isEmpty)
    }

    /// How many different rules are in force. A site on two lists, or blocked by a session
    /// and a schedule at once, counts once.
    public var distinctRuleCount: Int {
        Set(sources.flatMap(\.rules)).count
    }

    /// Host names for the hosts file from the user's own rules. The preset's names are added
    /// by the daemon, which owns the preset file.
    public var hostsFileNames: Set<Domain> {
        Set(sources.flatMap(\.rules).flatMap(\.hostsFileNames))
    }
}
