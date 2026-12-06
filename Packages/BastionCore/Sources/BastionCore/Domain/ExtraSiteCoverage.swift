/// What the Lists and sites picker says about a site being typed: new, already added, or
/// already in one of the chosen lists ("x.com is already in Social."). App only: the daemon
/// takes whatever sites it is sent.
public enum ExtraSiteCoverage: Sendable, Equatable {
    case new
    case alreadyAdded
    case alreadyIn(listName: String)

    /// - Parameters:
    ///   - rule: the typed site (the picker always builds it with subdomains).
    ///   - chosenLists: the chosen lists in the user's order (not Always-on, not unchosen
    ///     lists).
    ///   - added: the sites of its own already added.
    ///
    /// Gotcha: a domain-only list rule does not cover a typed site that includes subdomains
    /// (it leaves the subdomains open), so that site is added. Only the list's rules with
    /// subdomains, or the identical rule, cover it.
    public static func of(_ rule: DomainRule, chosenLists: [BlockList], added: [DomainRule]) -> ExtraSiteCoverage {
        if added.contains(where: { $0.domain == rule.domain }) {
            return .alreadyAdded
        }
        // Asked several times for each key typed, so without a matcher for every list.
        let names = rule.domain.selfAndParents
        let coveringList = chosenLists.first { list in
            list.rules.contains {
                $0 == rule || ($0.scope == .includingSubdomains && names.contains($0.domain.name))
            }
        }
        guard let coveringList else {
            return .new
        }
        return .alreadyIn(listName: coveringList.name)
    }
}
