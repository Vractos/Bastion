import Foundation

/// A ready-made set of well-known sites ("Social", "Video"…): what New list can start a list
/// from, and the category a list's suggestions come from. Read from the catalog file in the
/// app bundle (`StarterCatalog`).
///
/// Suggestions are a convenience of the app: a list's category, whether its suggestions are
/// hidden and which sites were removed from it are app preferences, keyed by list ID. They
/// never change what is blocked; only the `addRule` a person sends does.
public struct StarterList: Sendable, Equatable, Identifiable {
    /// Stable across edits of the file, and what a list's category is saved as.
    public let id: String
    /// The name shown, and the name a list made from it starts with ("Social", or
    /// "Social 2" while Social exists: `PolicyLimits.availableListName(for:among:)`).
    public let name: String
    public let sites: [StarterSite]

    public init(id: String, name: String, sites: [StarterSite]) {
        self.id = id
        self.name = name
        self.sites = sites
    }

    /// The sites to suggest for a list in this category: those the list does not block yet
    /// and that were never removed from it, in the catalog's order.
    ///
    /// - A site counts as on the list when the list blocks its main domain, also through a
    ///   wider rule (a rule on google.com covers news.google.com).
    /// - A site is never suggested again once any of its domains was removed from the list
    ///   (`removedDomains`, recorded by the app): suggesting x.com again after twitter.com was
    ///   removed would put twitter.com back.
    public func suggestions(forListWith listRules: [DomainRule], removedDomains: Set<Domain>) -> [StarterSite] {
        let matcher = DomainMatcher(rules: listRules)
        return sites.filter { site in
            !matcher.blocks(site.domain) && removedDomains.isDisjoint(with: site.domains)
        }
    }
}
