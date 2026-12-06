import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// What the Lists and sites picker says about a typed site.
@Suite struct ExtraSiteCoverageTests {
    private func list(_ name: String, _ rules: [DomainRule]) -> BlockList {
        BlockList(id: UUID(), name: name, rules: rules)
    }

    @Test func aSubdomainOfASiteInAChosenListIsAlreadyInThatList() throws {
        let video = list("Video", [try Fixture.rule("youtube.com")])
        let typed = try Fixture.rule("m.youtube.com")
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [video], added: []) == .alreadyIn(listName: "Video"))
        #expect(ExtraSiteCoverage.of(try Fixture.rule("youtube.com"), chosenLists: [video], added: [])
            == .alreadyIn(listName: "Video"))
    }

    @Test func aDomainOnlyListRuleDoesNotCoverASiteWithSubdomains() throws {
        let social = list("Social", [try Fixture.rule("x.com", .domainOnly)])
        #expect(ExtraSiteCoverage.of(try Fixture.rule("x.com"), chosenLists: [social], added: []) == .new)
        #expect(ExtraSiteCoverage.of(try Fixture.rule("m.x.com"), chosenLists: [social], added: []) == .new)
    }

    @Test func theIdenticalRuleIsCoveredWhateverItsScope() throws {
        let social = list("Social", [try Fixture.rule("x.com", .domainOnly)])
        #expect(ExtraSiteCoverage.of(try Fixture.rule("x.com", .domainOnly), chosenLists: [social], added: [])
            == .alreadyIn(listName: "Social"))
    }

    @Test func aListThatIsNotChosenDoesNotCover() throws {
        // The unchosen list is simply not passed: only the chosen lists count.
        let social = list("Social", [try Fixture.rule("reddit.com")])
        let news = list("News", [try Fixture.rule("example.org")])
        let typed = try Fixture.rule("reddit.com")
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [], added: []) == .new)
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [news], added: []) == .new)
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [news, social], added: []) == .alreadyIn(listName: "Social"))
    }

    @Test func theFirstChosenListInTheUsersOrderIsNamed() throws {
        let social = list("Social", [try Fixture.rule("reddit.com")])
        let news = list("News", [try Fixture.rule("reddit.com")])
        let typed = try Fixture.rule("reddit.com")
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [news, social], added: []) == .alreadyIn(listName: "News"))
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [social, news], added: []) == .alreadyIn(listName: "Social"))
    }

    @Test func theSameDomainAddedBeforeIsAlreadyAddedInAnyScope() throws {
        let typed = try Fixture.rule("reddit.com")
        let video = list("Video", [try Fixture.rule("reddit.com")])
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [video], added: [try Fixture.rule("reddit.com")])
            == .alreadyAdded, "before any list")
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [], added: [try Fixture.rule("reddit.com", .domainOnly)])
            == .alreadyAdded)
    }

    @Test func anythingElseIsNew() throws {
        let video = list("Video", [try Fixture.rule("youtube.com")])
        let typed = try Fixture.rule("example.org")
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [video], added: [try Fixture.rule("x.com")]) == .new)
        #expect(ExtraSiteCoverage.of(typed, chosenLists: [], added: []) == .new)
        // A parent is not covered by its subdomain.
        let mobile = list("Mobile", [try Fixture.rule("m.youtube.com")])
        #expect(ExtraSiteCoverage.of(try Fixture.rule("youtube.com"), chosenLists: [mobile], added: []) == .new)
    }
}
