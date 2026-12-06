import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct StarterCatalogTests {
    private static let fixture = """
    {
      "about": "A note the reader ignores.",
      "version": 1,
      "starters": [
        { "id": "social", "name": "Social", "sites": [
            { "domain": "x.com", "extraDomains": ["twitter.com"] },
            { "domain": "reddit.com" } ] },
        { "id": "video", "name": "Video", "sites": [
            { "domain": "youtube.com", "extraDomains": ["youtu.be"] },
            { "domain": "vimeo.com" },
            { "domain": "news.example.org" } ] }
      ]
    }
    """

    private func catalog(_ text: String = StarterCatalogTests.fixture) throws(StarterCatalogError) -> StarterCatalog {
        try StarterCatalog(data: Data(text.utf8))
    }

    /// A one-starter file whose single site entry is `site` (JSON text).
    private func catalogError(starter: String) -> StarterCatalogError? {
        do {
            _ = try catalog(#"{ "version": 1, "starters": [\#(starter)] }"#)
            return nil
        } catch {
            return error
        }
    }

    // MARK: - Reading

    @Test func readsStartersAndTheirSitesInTheFilesOrder() throws {
        let catalog = try catalog()
        #expect(catalog.starters.map(\.id) == ["social", "video"])
        #expect(catalog.starters.map(\.name) == ["Social", "Video"])
        let social = try #require(catalog.starter(id: "social"))
        #expect(social.sites.map(\.domain.name) == ["x.com", "reddit.com"])
        #expect(social.sites.first?.domains.map(\.name) == ["x.com", "twitter.com"])
    }

    @Test func everySiteIsAddedWithItsSubdomains() throws {
        let site = try #require(try catalog().starter(id: "social")?.sites.first)
        #expect(site.rules == [try Fixture.rule("x.com"), try Fixture.rule("twitter.com")])
        #expect(site.rules.allSatisfy { $0.scope == .includingSubdomains })
    }

    @Test func refusesAFileThatIsNotACatalog() {
        #expect(throws: StarterCatalogError.self) { try catalog("not json") }
        #expect(throws: StarterCatalogError.self) { try catalog(#"{ "version": 1 }"#) }
        #expect(throws: StarterCatalogError.unsupportedVersion(version: 2)) {
            try catalog(#"{ "version": 2, "starters": [] }"#)
        }
        #expect(throws: StarterCatalogError.noStarters) { try catalog(#"{ "version": 1, "starters": [] }"#) }
    }

    @Test func refusesABadStarter() {
        #expect(catalogError(starter: #"{ "id": "", "name": "A", "sites": [{ "domain": "x.com" }] }"#)
            == .invalidStarterID(text: ""))
        #expect(catalogError(starter: #"{ "id": "a", "name": "  ", "sites": [{ "domain": "x.com" }] }"#)
            == .invalidName(starterID: "a"))
        #expect(catalogError(starter: #"{ "id": "a", "name": "A", "sites": [] }"#) == .noSites(starterID: "a"))
    }

    @Test(arguments: ["not a host", "X.com", "www.x.com", "x.com.", "192.168.1.1", ""])
    func refusesADomainNotWrittenAsItIsStored(text: String) {
        let starter = #"{ "id": "a", "name": "A", "sites": [{ "domain": "\#(text)" }] }"#
        #expect(catalogError(starter: starter) == .invalidDomain(starterID: "a", text: text))
    }

    @Test func refusesABadExtraDomain() {
        let starter = #"{ "id": "a", "name": "A", "sites": [{ "domain": "x.com", "extraDomains": ["Twitter.com"] }] }"#
        #expect(catalogError(starter: starter) == .invalidDomain(starterID: "a", text: "Twitter.com"))
    }

    @Test func refusesADomainTwiceInOneStarter() {
        let twice = #"{ "id": "a", "name": "A", "sites": [{ "domain": "x.com" }, { "domain": "x.com" }] }"#
        #expect(catalogError(starter: twice) == .repeatedDomain(starterID: "a", domain: "x.com"))
        let asExtra = #"{ "id": "a", "name": "A", "sites": [{ "domain": "x.com", "extraDomains": ["x.com"] }] }"#
        #expect(catalogError(starter: asExtra) == .repeatedDomain(starterID: "a", domain: "x.com"))
    }

    @Test func refusesTwoStartersWithOneIDOrOneName() {
        let site = #"[{ "domain": "x.com" }]"#
        #expect(throws: StarterCatalogError.repeatedStarterID(starterID: "a")) {
            try catalog(#"{ "version": 1, "starters": [{ "id": "a", "name": "A", "sites": \#(site) }, { "id": "a", "name": "B", "sites": \#(site) }] }"#)
        }
        #expect(throws: StarterCatalogError.repeatedName(starterID: "b")) {
            try catalog(#"{ "version": 1, "starters": [{ "id": "a", "name": "Social", "sites": \#(site) }, { "id": "b", "name": "social", "sites": \#(site) }] }"#)
        }
    }

    // MARK: - Suggestions

    @Test func suggestsTheCategorysSitesTheListDoesNotHave() throws {
        let catalog = try catalog()
        let suggested = catalog.starter(id: "video")?.suggestions(
            forListWith: [try Fixture.rule("vimeo.com")], removedDomains: []
        ) ?? []
        #expect(suggested.map(\.domain.name) == ["youtube.com", "news.example.org"])
    }

    @Test func aSiteBlockedByAWiderRuleIsOnTheList() throws {
        let catalog = try catalog()
        let suggested = catalog.starter(id: "video")?.suggestions(
            forListWith: [try Fixture.rule("example.org")], removedDomains: []
        ) ?? []
        #expect(suggested.map(\.domain.name) == ["youtube.com", "vimeo.com"])
        // "This domain only" on the parent does not reach the host.
        let parentOnly = catalog.starter(id: "video")?.suggestions(
            forListWith: [try Fixture.rule("example.org", .domainOnly)], removedDomains: []
        ) ?? []
        #expect(parentOnly.map(\.domain.name) == ["youtube.com", "vimeo.com", "news.example.org"])
    }

    @Test func aSiteRemovedFromTheListIsNeverSuggestedAgain() throws {
        let catalog = try catalog()
        let afterRemovingMain = catalog.starter(id: "social")?.suggestions(
            forListWith: [], removedDomains: [try Fixture.domain("x.com")]
        ) ?? []
        #expect(afterRemovingMain.map(\.domain.name) == ["reddit.com"])
        let afterRemovingExtra = catalog.starter(id: "social")?.suggestions(
            forListWith: [], removedDomains: [try Fixture.domain("twitter.com")]
        ) ?? []
        #expect(afterRemovingExtra.map(\.domain.name) == ["reddit.com"])
    }

    /// A category no longer in the catalog has no starter, so the list gets no suggestions.
    @Test func aCategoryNoLongerInTheCatalogMeansNoSuggestions() throws {
        #expect(try catalog().starter(id: "gone") == nil)
    }

    @Test func addingASuggestionSendsOnlyTheRulesStillMissing() throws {
        let site = try #require(try catalog().starter(id: "video")?.sites.first)
        #expect(site.rulesToAdd(toListWith: []) == site.rules)
        #expect(site.rulesToAdd(toListWith: [try Fixture.rule("youtu.be")]) == [try Fixture.rule("youtube.com")])
    }

    @Test func aNewListStartsWithEveryRuleOfEveryTickedSiteInOrder() throws {
        let social = try #require(try catalog().starter(id: "social"))
        #expect(
            StarterSite.rules(forNewListOf: social.sites)
                == [try Fixture.rule("x.com"), try Fixture.rule("twitter.com"), try Fixture.rule("reddit.com")]
        )
        #expect(StarterSite.rules(forNewListOf: []).isEmpty)
    }

    @Test func aRuleOfANewListCoversTheSitesAfterIt() throws {
        let sites = [
            StarterSite(domain: try Fixture.domain("example.org")),
            StarterSite(domain: try Fixture.domain("news.example.org")),
        ]
        #expect(StarterSite.rules(forNewListOf: sites) == [try Fixture.rule("example.org")])
    }

    /// After taking over a list an unanswered request made, only the ticked sites it does
    /// not block yet are sent.
    @Test func sitesTickedSinceAnUnansweredRequestAreTheOnlyOnesSent() throws {
        let sites = [
            StarterSite(domain: try Fixture.domain("x.com")),
            StarterSite(domain: try Fixture.domain("reddit.com")),
            StarterSite(domain: try Fixture.domain("news.example.org")),
        ]
        let listRules = [try Fixture.rule("x.com"), try Fixture.rule("example.org")]
        #expect(StarterSite.rulesToAdd(sites, toListWith: listRules) == [try Fixture.rule("reddit.com")])
        #expect(StarterSite.rulesToAdd(sites, toListWith: []) == StarterSite.rules(forNewListOf: sites))
        #expect(StarterSite.rulesToAdd(Array(sites.prefix(1)), toListWith: listRules).isEmpty)
    }

    // MARK: - Category of an existing list

    @Test(arguments: ["Social", "social", " SOCIAL ", "Social 2", "social2", "Social 10"])
    func aListNamedLikeAStarterGetsItsCategory(name: String) throws {
        #expect(try catalog().category(forListNamed: name)?.id == "social")
    }

    @Test(arguments: ["Social media", "My social", "2", "", "Socials"])
    func anyOtherListGetsNone(name: String) throws {
        #expect(try catalog().category(forListNamed: name) == nil)
    }

    // MARK: - The file that ships

    /// Reads the real catalog in the app's resources. Prints nothing of it.
    @Test func theBundledCatalogIsValid() throws {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent() // BastionCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // BastionCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repository
            .appending(path: "Bastion/Resources/starter-lists.json")
        let catalog = try StarterCatalog(data: try Data(contentsOf: url))
        #expect(catalog.starters.map(\.name) == ["Social", "Video", "News", "Shopping", "Games"])
        #expect(catalog.starters.allSatisfy { !$0.sites.isEmpty })
        // Every name a list made from a starter would get is one the daemon accepts.
        for starter in catalog.starters {
            #expect(PolicyLimits.listNameProblem(of: starter.name, among: []) == nil)
            #expect(catalog.category(forListNamed: starter.name) == starter)
        }
    }
}
