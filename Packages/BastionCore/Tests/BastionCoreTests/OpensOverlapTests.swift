import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Opens limits that share a site, as the Limits screen and the editor warn about them.
@Suite struct OpensOverlapTests {
    private func limit(_ name: String, _ sites: [String], lists: Set<UUID> = []) throws -> DailyLimit {
        var definition = try Fixture.limit(name, lists: lists, sites: sites, minutes: 30)
        definition.allowance = .opens(count: 5, minutesEach: 20, gapMinutes: 30)
        return DailyLimit(id: UUID(), definition: definition)
    }

    private func overlap(_ shared: [(String, [String])], canEverOpen: Bool) throws -> OpensOverlap {
        OpensOverlap(
            shared: try shared.map { OpensOverlap.Shared(otherName: $0.0, sites: try $0.1.map(Fixture.domain)) },
            canEverOpen: canEverOpen
        )
    }

    @Test func limitsOnDifferentSitesDoNotOverlap() throws {
        let limits = [try limit("X", ["x.com"]), try limit("Reddit", ["reddit.com"])]
        #expect(OpensOverlap.all(among: limits, lists: []).isEmpty)
        #expect(OpensOverlap.all(among: [limits[0]], lists: []).isEmpty)
    }

    @Test func theSameSiteInBothKeepsBothClosed() throws {
        let first = try limit("X", ["x.com"])
        let second = try limit("X again", ["x.com"])
        #expect(OpensOverlap.all(among: [first, second], lists: []) == [
            first.id: try overlap([("X again", ["x.com"])], canEverOpen: false),
            second.id: try overlap([("X", ["x.com"])], canEverOpen: false),
        ])
    }

    @Test func aWiderLimitCanOpenFirst() throws {
        let wide = try limit("Wide", ["x.com", "reddit.com"])
        let narrow = try limit("X", ["x.com"])
        #expect(OpensOverlap.all(among: [wide, narrow], lists: []) == [
            wide.id: try overlap([("X", ["x.com"])], canEverOpen: true),
            narrow.id: try overlap([("Wide", ["x.com"])], canEverOpen: true),
        ])
    }

    @Test func aThirdLimitCanCloseAllThree() throws {
        let wide = try limit("Wide", ["x.com", "reddit.com"])
        let x = try limit("X", ["x.com"])
        let reddit = try limit("Reddit", ["reddit.com"])
        #expect(OpensOverlap.all(among: [wide, x, reddit], lists: []) == [
            wide.id: try overlap([("X", ["x.com"]), ("Reddit", ["reddit.com"])], canEverOpen: false),
            x.id: try overlap([("Wide", ["x.com"])], canEverOpen: false),
            reddit.id: try overlap([("Wide", ["reddit.com"])], canEverOpen: false),
        ])
    }

    @Test func aSharedSiteOfAListCounts() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        let byList = try limit("Social", [], lists: [social.id])
        let bySite = try limit("X", ["x.com"])
        #expect(OpensOverlap.all(among: [byList, bySite], lists: [social])[bySite.id]
            == (try overlap([("Social", ["x.com"])], canEverOpen: false)))
        #expect(OpensOverlap.all(among: [byList, bySite], lists: []).isEmpty, "the list is gone")
    }

    @Test func subdomainsOverlapBothWays() throws {
        let site = try limit("YouTube", ["youtube.com"])
        let mobile = try limit("Mobile", ["m.youtube.com"])
        #expect(OpensOverlap.all(among: [site, mobile], lists: []) == [
            site.id: try overlap([("Mobile", ["m.youtube.com"])], canEverOpen: true),
            mobile.id: try overlap([("YouTube", ["m.youtube.com"])], canEverOpen: true),
        ])
        var siteOnly = try limit("YouTube only", [])
        siteOnly.definition.subject = .site(rule: try Fixture.rule("youtube.com", .domainOnly))
        #expect(OpensOverlap.all(among: [siteOnly, mobile], lists: []).isEmpty)
        #expect(OpensOverlap.all(among: [siteOnly, site], lists: [])[site.id]
            == (try overlap([("YouTube only", ["youtube.com"])], canEverOpen: false)))
    }

    @Test func aLimitOfTimeADayNeverOverlaps() throws {
        let opens = try limit("X", ["x.com"])
        let time = DailyLimit(id: UUID(), definition: try Fixture.limit("X time", site: "x.com", minutes: 30))
        #expect(OpensOverlap.all(among: [opens, time], lists: []).isEmpty)
        #expect(OpensOverlap.of(time, among: [opens], lists: []) == nil)
    }

    @Test func aLimitWithNoSiteKeepsNothingClosed() throws {
        let limits = [try limit("X", ["x.com"]), try limit("Empty", [])]
        #expect(OpensOverlap.all(among: limits, lists: []).isEmpty)
    }

    @Test func anEditedLimitStandsInForTheSavedOne() throws {
        let saved = try limit("X", ["x.com"])
        let other = try limit("Reddit", ["reddit.com"])
        #expect(OpensOverlap.of(saved, among: [saved, other], lists: []) == nil, "never against itself")
        var edited = saved
        edited.definition.subject = .listsAndSites(listIDs: [], rules: [try Fixture.rule("reddit.com")])
        #expect(OpensOverlap.of(edited, among: [saved, other], lists: [])
            == (try overlap([("Reddit", ["reddit.com"])], canEverOpen: false)))
        let new = try limit("X again", ["x.com"])
        #expect(OpensOverlap.of(new, among: [saved, other], lists: [])
            == (try overlap([("X", ["x.com"])], canEverOpen: false)))
    }
}
