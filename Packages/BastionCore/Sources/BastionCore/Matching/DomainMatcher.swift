/// Answers "is this host blocked?" for a fixed set of rules.
///
/// Lookups cost a few set probes regardless of how many rules there are, so the same matcher
/// works for a handful of user rules and for the tens of thousands of names in a preset.
public struct DomainMatcher: Sendable {
    /// Names blocked exactly: the site names of every `domainOnly` rule.
    private let exactNames: Set<String>
    /// Names blocked together with everything under them.
    private let subtreeRoots: Set<String>

    public init(rules: some Sequence<DomainRule>) {
        var exact: Set<String> = []
        var roots: Set<String> = []
        for rule in rules {
            switch rule.scope {
            case .domainOnly:
                exact.formUnion(rule.domain.siteNames.map(\.name))
            case .includingSubdomains:
                roots.insert(rule.domain.name)
            }
        }
        exactNames = exact
        subtreeRoots = roots
    }

    /// A matcher for a preset: every name is blocked together with everything under it.
    public init(blockingWithSubdomains domains: some Sequence<Domain>) {
        exactNames = []
        subtreeRoots = Set(domains.map(\.name))
    }

    public func blocks(_ host: Domain) -> Bool {
        if exactNames.contains(host.name) {
            return true
        }
        return host.selfAndParents.contains(where: subtreeRoots.contains)
    }
}
