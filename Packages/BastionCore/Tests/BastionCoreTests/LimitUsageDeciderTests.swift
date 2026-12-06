import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct LimitUsageDeciderTests {
    private let youtubeLimit = UUID()
    private let xLimit = UUID()
    private let newsLimit = UUID()
    private let newsList = UUID()

    private func limit(_ id: UUID, _ subject: LimitSubject) -> DailyLimit {
        DailyLimit(id: id, definition: LimitDefinition(name: "Limit", subject: subject, minutesPerDay: 30))
    }

    /// YouTube with its subdomains, x.com alone, and a News list of reddit.com and example.org.
    private func decider() throws -> LimitUsageDecider {
        let news = BlockList(
            id: newsList, name: "News",
            rules: [try Fixture.rule("reddit.com"), try Fixture.rule("example.org", .domainOnly)]
        )
        return LimitUsageDecider(
            limits: [
                limit(youtubeLimit, .site(rule: try Fixture.rule("youtube.com"))),
                limit(xLimit, .site(rule: try Fixture.rule("x.com", .domainOnly))),
                limit(newsLimit, .list(listID: newsList)),
            ],
            lists: [news]
        )
    }

    @Test func itIsEmptyOnlyWithoutLimits() throws {
        #expect(LimitUsageDecider(limits: [], lists: []).isEmpty)
        #expect(!(try decider().isEmpty))
    }

    private func limits(usedBy host: String) throws -> Set<UUID> {
        try decider().limits(usedBy: try Fixture.domain(host))
    }

    @Test func aSiteLimitIsUsedByTheSiteItsWWWFormAndItsSubdomains() throws {
        #expect(try limits(usedBy: "youtube.com") == [youtubeLimit])
        #expect(try limits(usedBy: "www.youtube.com") == [youtubeLimit])
        #expect(try limits(usedBy: "music.youtube.com") == [youtubeLimit])
    }

    @Test func aDomainOnlyLimitIsNotUsedBySubdomains() throws {
        #expect(try limits(usedBy: "x.com") == [xLimit])
        #expect(try limits(usedBy: "www.x.com") == [xLimit])
        #expect(try limits(usedBy: "api.x.com").isEmpty)
    }

    @Test func aListLimitIsUsedByEverySiteOfTheList() throws {
        #expect(try limits(usedBy: "reddit.com") == [newsLimit])
        #expect(try limits(usedBy: "old.reddit.com") == [newsLimit])
        #expect(try limits(usedBy: "example.org") == [newsLimit])
        #expect(try limits(usedBy: "docs.example.org").isEmpty, "that rule of the list covers the domain only")
    }

    @Test func aMixedLimitIsUsedByEverySiteOfItsListsAndItsOwnSites() throws {
        let mixedLimit = UUID()
        let news = BlockList(id: newsList, name: "News", rules: [try Fixture.rule("reddit.com")])
        let decider = LimitUsageDecider(
            limits: [
                limit(mixedLimit, .listsAndSites(listIDs: [newsList, UUID()], rules: [try Fixture.rule("x.com")])),
            ],
            lists: [news]
        )
        #expect(decider.limits(usedBy: try Fixture.domain("old.reddit.com")) == [mixedLimit])
        #expect(decider.limits(usedBy: try Fixture.domain("x.com")) == [mixedLimit])
        #expect(decider.limits(usedBy: try Fixture.domain("youtube.com")).isEmpty)
    }

    @Test func anOpensLimitIsNeverNamed() throws {
        let opensLimit = UUID()
        let opens = DailyLimit(id: opensLimit, definition: try Fixture.opensLimit("X opens", site: "x.com"))
        let both = LimitUsageDecider(
            limits: [limit(xLimit, .site(rule: try Fixture.rule("x.com"))), opens], lists: []
        )
        #expect(both.limits(usedBy: try Fixture.domain("x.com")) == [xLimit])
        let onlyOpens = LimitUsageDecider(limits: [opens], lists: [])
        #expect(onlyOpens.isEmpty)
        #expect(onlyOpens.limits(usedBy: try Fixture.domain("x.com")).isEmpty)
    }

    @Test func otherSitesAndLookalikesUseNothing() throws {
        #expect(try limits(usedBy: "example.com").isEmpty)
        #expect(try limits(usedBy: "notyoutube.com").isEmpty)
        #expect(try limits(usedBy: "youtube.com.example.com").isEmpty)
    }

    @Test func aSiteUnderTwoLimitsUsesBoth() throws {
        let news = BlockList(id: newsList, name: "News", rules: [try Fixture.rule("youtube.com")])
        let decider = LimitUsageDecider(
            limits: [
                limit(youtubeLimit, .site(rule: try Fixture.rule("youtube.com"))),
                limit(newsLimit, .list(listID: newsList))
            ],
            lists: [news]
        )
        #expect(decider.limits(usedBy: try Fixture.domain("m.youtube.com")) == [youtubeLimit, newsLimit])
    }

    @Test func aLimitOnAListThatIsGoneIsUsedByNothing() throws {
        let decider = LimitUsageDecider(limits: [limit(newsLimit, .list(listID: newsList))], lists: [])
        #expect(decider.limits(usedBy: try Fixture.domain("reddit.com")).isEmpty)
    }

    @Test func itMatchesExactlyWhatTheLimitWillBlock() throws {
        // The same rules, given to the type that decides what is blocked.
        let rules = [try Fixture.rule("youtube.com"), try Fixture.rule("x.com", .domainOnly)]
        let blocks = ActiveBlocks(
            sources: [.init(reason: .dailyLimit(limitID: youtubeLimit), rules: rules)], includesAdultPreset: false
        )
        let blockDecider = BlockDecider(activeBlocks: blocks)
        let usageDecider = LimitUsageDecider(
            limits: rules.map { limit(UUID(), .site(rule: $0)) }, lists: []
        )
        for host in [
            "youtube.com", "www.youtube.com", "tv.youtube.com", "x.com", "www.x.com", "api.x.com", "example.org"
        ] {
            let domain = try Fixture.domain(host)
            #expect(usageDecider.limits(usedBy: domain).isEmpty == (blockDecider.reason(for: domain) == nil), "\(host)")
        }
    }
}
