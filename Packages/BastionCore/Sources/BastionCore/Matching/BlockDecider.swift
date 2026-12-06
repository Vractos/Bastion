/// Answers "should this page be blocked, and why?" quickly enough to ask once a second.
/// Built by the app's tab watcher from the `ActiveBlocks` the daemon sends.
public struct BlockDecider: Sendable {
    private let permanent: [(reason: BlockReason, matcher: DomainMatcher)]
    private let adultPreset: DomainMatcher?
    private let temporary: [(reason: BlockReason, matcher: DomainMatcher)]

    /// - Parameter adultPreset: the preset's matcher; ignored unless the preset is switched on.
    public init(activeBlocks: ActiveBlocks, adultPreset: DomainMatcher? = nil) {
        let matchers = activeBlocks.sources.map { (reason: $0.reason, matcher: DomainMatcher(rules: $0.rules)) }
        permanent = matchers.filter { $0.reason.isPermanent }
        // Opens limits last, whatever the order of the sources: see `reasons(for:)`.
        let others = matchers.filter { !$0.reason.isPermanent && $0.reason.opensLimitID == nil }
        let opensLimits = matchers.filter { $0.reason.opensLimitID != nil }
        temporary = others + opensLimits
        self.adultPreset = activeBlocks.includesAdultPreset ? adultPreset : nil
    }

    /// The reason to show on the shield page, or `nil` when the host is not blocked: the first
    /// of `reasons(for:)`.
    public func reason(for host: Domain) -> BlockReason? {
        reasons(for: host).first
    }

    /// Every reason that blocks the host, most important first; empty when the host is not
    /// blocked.
    ///
    /// Permanent reasons win: a site that is always blocked is reported as such even while a
    /// session also covers it, because the session ending would not unblock it. Then the
    /// preset, then any other temporary source, and an opens limit only when nothing else
    /// blocks the host, whatever the order of `ActiveBlocks`. So the opens shield (and its
    /// button) appears only when an opens limit is the sole reason: an open would unblock
    /// nothing otherwise. This is the one place that precedence is enforced.
    ///
    /// Gotcha: a leniency that leaves a page open for one reason (usage that cannot be
    /// measured right now) must ask about every reason, not only the first. An opens limit
    /// ranks last, so an unmeasured time limit on the same site would otherwise hide a block
    /// that stays (`TabDestination`).
    public func reasons(for host: Domain) -> [BlockReason] {
        var reasons = permanent.filter { $0.matcher.blocks(host) }.map(\.reason)
        if adultPreset?.blocks(host) == true {
            reasons.append(.adultPreset)
        }
        reasons += temporary.filter { $0.matcher.blocks(host) }.map(\.reason)
        return reasons
    }
}
