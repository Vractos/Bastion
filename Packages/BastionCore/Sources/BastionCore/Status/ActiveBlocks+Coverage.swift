extension ActiveBlocks {
    /// Whether every one of `sites` is blocked by a source other than `reason`. Judged by each
    /// site's own domain (`DomainMatcher`). `false` for no sites.
    ///
    /// Gotcha: the Adult content preset is not a source here (the daemon's state does not hold
    /// its names); `BlockDecider` still names the preset before any opens limit on a shield.
    public func blocksEvery(_ sites: [Domain], besides reason: BlockReason) -> Bool {
        guard !sites.isEmpty else {
            return false
        }
        // One matcher over every other source's rules blocks a site exactly when one of the
        // sources would on its own.
        let others = DomainMatcher(rules: sources.lazy.filter { $0.reason != reason }.flatMap(\.rules))
        return sites.allSatisfy(others.blocks)
    }
}
