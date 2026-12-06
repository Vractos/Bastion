import Foundation

/// One site of a starter list, such as x.com. Some services need more than one domain to be
/// blocked for real (x.com and twitter.com, youtube.com and youtu.be); those are one entry,
/// shown as one chip or checkbox under its main domain, and adding it adds every domain.
public struct StarterSite: Sendable, Equatable, Identifiable {
    /// The scope every starter site is added with: "Includes subdomains".
    public static let scope: DomainRule.Scope = .includingSubdomains

    /// The name shown, and the first rule added.
    public let domain: Domain
    /// The other domains of the same service, added with it.
    public let extraDomains: [Domain]

    public init(domain: Domain, extraDomains: [Domain] = []) {
        self.domain = domain
        self.extraDomains = extraDomains
    }

    public var id: Domain { domain }

    /// Every domain of the entry, the main one first.
    public var domains: [Domain] {
        [domain] + extraDomains
    }

    /// The rules the entry stands for, in the order they are added.
    public var rules: [DomainRule] {
        domains.map { DomainRule(domain: $0, scope: StarterSite.scope) }
    }

    /// The rules still to send to put this site on a list that has `listRules`: each domain
    /// the list does not block yet. For a new, empty list that is all of them. A domain
    /// already blocked is skipped, because the daemon refuses a rule that is already there
    /// ("Nothing to change"), and a second rule for a covered name would only clutter the
    /// list.
    public func rulesToAdd(toListWith listRules: [DomainRule]) -> [DomainRule] {
        let matcher = DomainMatcher(rules: listRules)
        return rules.filter { !matcher.blocks($0.domain) }
    }

    /// The rules a new list made of `sites` starts with, sent in one `addListWithRules`: the
    /// sites in the order given, each with its main domain first. A rule an earlier one
    /// already covers is left out (example.org including subdomains covers news.example.org).
    public static func rules(forNewListOf sites: [StarterSite]) -> [DomainRule] {
        rulesToAdd(sites, toListWith: [])
    }

    /// The rules still to send to put all of `sites` on a list that has `listRules`, in one
    /// `addRules`: what `rules(forNewListOf:)` gives, less what the list already blocks. The
    /// New list sheet sends them after taking over a list an unanswered request made, since
    /// sites may have been ticked since that request.
    public static func rulesToAdd(_ sites: [StarterSite], toListWith listRules: [DomainRule]) -> [DomainRule] {
        var rules: [DomainRule] = []
        for site in sites {
            rules += site.rulesToAdd(toListWith: listRules + rules)
        }
        return rules
    }
}
