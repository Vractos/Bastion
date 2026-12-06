import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// What the Lists and sites picker has chosen, in words.
@Suite struct SelectionTextTests {
    private let tail = " — on top of what is always blocked."

    private func list(_ name: String, _ sites: [String]) throws -> BlockList {
        BlockList(id: UUID(), name: name, rules: try sites.map { try Fixture.rule($0) })
    }

    private func rules(_ sites: [String]) throws -> [DomainRule] {
        try sites.map { try Fixture.rule($0) }
    }

    @Test func aSessionWithNothingChosen() {
        #expect(SelectionText.session(lists: [], extraRules: []) == "Choose lists, add sites, or both.")
        #expect(SelectionText.session(lists: [], extraRules: []) == SelectionText.nothingChosen)
    }

    @Test func aSessionOfListsOnly() throws {
        let social = try list("Social", ["x.com", "reddit.com"])
        let video = try list("Video", ["youtube.com"])
        #expect(SelectionText.session(lists: [social], extraRules: []) == "1 list, 2 sites\(tail)")
        #expect(SelectionText.session(lists: [social, video], extraRules: []) == "2 lists, 3 sites\(tail)")
    }

    @Test func aSessionOfSitesOnly() throws {
        #expect(SelectionText.session(lists: [], extraRules: try rules(["reddit.com"])) == "1 site\(tail)")
        #expect(SelectionText.session(lists: [], extraRules: try rules(["reddit.com", "example.org"]))
            == "2 sites\(tail)")
    }

    @Test func aSessionOfListsAndSites() throws {
        let social = try list("Social", ["x.com", "reddit.com"])
        let video = try list("Video", ["youtube.com"])
        #expect(SelectionText.session(lists: [social, video], extraRules: try rules(["example.org"]))
            == "2 lists and 1 more site, 4 sites\(tail)")
        #expect(SelectionText.session(lists: [social], extraRules: try rules(["example.org", "youtube.com"]))
            == "1 list and 2 more sites, 4 sites\(tail)")
    }

    @Test func aSiteChosenTwiceIsCountedOnce() throws {
        let social = try list("Social", ["x.com", "reddit.com"])
        let more = try list("More", ["reddit.com"])
        #expect(SelectionText.session(lists: [social, more], extraRules: []) == "2 lists, 2 sites\(tail)")
        #expect(SelectionText.session(lists: [social], extraRules: try rules(["reddit.com"]))
            == "1 list and 1 more site, 2 sites\(tail)")
    }

    @Test func aSubjectNamesUpToFour() throws {
        let context = try FixedContext.british()
        let social = try list("Social", ["x.com", "reddit.com"])
        let video = try list("Video", ["youtube.com"])
        #expect(SelectionText.subject(lists: [], extraRules: [], in: context) == SelectionText.nothingChosen)
        #expect(SelectionText.subject(lists: [social, video], extraRules: try rules(["example.org"]), in: context)
            == "4 sites: Social, Video and example.org.")
        #expect(SelectionText.subject(lists: [], extraRules: try rules(["example.org"]), in: context)
            == "1 site: example.org.")
        let news = try list("News", [])
        #expect(SelectionText.subject(lists: [social, video, news], extraRules: try rules(["example.org"]), in: context)
            == "4 sites: Social, Video, News and example.org.")
    }

    @Test func aSubjectOfMoreThanFourNamesTheFirstThree() throws {
        let context = try FixedContext.british()
        let lists = try ["Social", "Video", "News", "Shopping"].map { try list($0, []) }
        let subject = SelectionText.subject(lists: lists, extraRules: try rules(["reddit.com", "example.org"]), in: context)
        #expect(subject == "2 sites: Social, Video, News and 3 more.")
    }

    @Test func aLimitSubjectSaysTheAllowanceIsShared() throws {
        let context = try FixedContext.british()
        let social = try list("Social", ["x.com", "reddit.com"])
        #expect(SelectionText.limitSubject(lists: [], extraRules: [], in: context) == SelectionText.nothingChosen)
        #expect(SelectionText.limitSubject(lists: [social], extraRules: try rules(["youtube.com"]), in: context)
            == "3 sites: Social and youtube.com. Lists and sites chosen here share one allowance.")
    }

    @Test func whileASiteIsTyped() {
        #expect(SelectionText.typing("") == "Type a site and press Return. Esc cancels.")
        #expect(SelectionText.typing("  ") == "Type a site and press Return. Esc cancels.")
        #expect(SelectionText.typing(" reddit.com ") == "Return adds reddit.com. Esc cancels.")
    }

    @Test func whyATypedSiteAddsNothing() {
        #expect(SelectionText.coverage(.alreadyAdded, domain: "x.com") == "x.com is already added.")
        #expect(SelectionText.coverage(.alreadyIn(listName: "Social"), domain: "x.com") == "x.com is already in Social.")
        #expect(SelectionText.coverage(.new, domain: "x.com") == nil)
        #expect(SelectionText.atSiteCap == "That is as many sites of its own as this can have.")
    }

    @Test func theMenuBarLines() throws {
        let context = try FixedContext.british()
        let social = try list("Social", ["x.com"])
        let video = try list("Video", ["youtube.com"])
        let extra = try rules(["reddit.com"])
        #expect(SelectionText.names(lists: [social, video], rules: extra) == "Social, Video, reddit.com")
        #expect(SelectionText.names(lists: [], rules: extra) == "reddit.com")
        #expect(SelectionText.quickStart(lists: [social, video], rules: extra, in: context)
            == "Starts right away: Social, Video and reddit.com, Normal.")
        #expect(SelectionText.quickStart(lists: [social], rules: [], in: context) == "Starts right away: Social, Normal.")
    }
}
