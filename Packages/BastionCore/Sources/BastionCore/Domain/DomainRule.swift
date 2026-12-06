/// One blocked site in a list: a domain plus how far the block reaches.
public struct DomainRule: Hashable, Sendable {
    public enum Scope: String, Sendable, Codable, CaseIterable {
        /// "This domain only": the domain itself and its `www.` form.
        case domainOnly
        /// "Includes subdomains": the domain and everything under it.
        case includingSubdomains
    }

    public let domain: Domain
    public let scope: Scope

    /// A leading `www.` is dropped from the domain, wherever the rule comes from (typed in,
    /// received from the app, loaded from the state file).
    ///
    /// Gotcha: a rule on `www.youtube.com` would not cover `youtube.com` itself, and pasting
    /// from the address bar is how most rules get made. Doing this here, not where text is
    /// parsed, means no caller can create an under-blocking rule.
    public init(domain: Domain, scope: Scope) {
        self.domain = domain.withoutWWWPrefix
        self.scope = scope
    }

    /// The names this rule puts into the hosts file.
    ///
    /// Gotcha: the hosts file has no wildcards, so even an `includingSubdomains` rule can only
    /// list the site itself. Other subdomains are caught by the browser tab watcher.
    public var hostsFileNames: [Domain] { domain.siteNames }
}

extension DomainRule: Codable {
    private enum CodingKeys: String, CodingKey {
        case domain
        case scope
    }

    /// Decodes through `init(domain:scope:)` so a saved or received rule is normalised too.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            domain: try container.decode(Domain.self, forKey: .domain),
            scope: try container.decode(Scope.self, forKey: .scope)
        )
    }
}
