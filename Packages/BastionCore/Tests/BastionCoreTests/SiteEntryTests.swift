import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// What Return, Esc and the screen's own button do with a site being typed.
@Suite struct SiteEntryTests {
    private func list(_ name: String, _ sites: [String]) throws -> BlockList {
        BlockList(id: UUID(), name: name, rules: try sites.map { try Fixture.rule($0) })
    }

    private func fullChoice() throws -> [DomainRule] {
        try (0..<PolicyLimits.maximumRulesPerChange).map { try Fixture.rule("site\($0).example.org") }
    }

    /// What the button does: whether it may send, the sites then, and the entry afterwards.
    private func commit(
        _ text: String, lists: [BlockList] = [], added: [DomainRule] = []
    ) -> (maySend: Bool, rules: [DomainRule], entry: SiteEntry) {
        var entry = SiteEntry(text: text)
        var rules = added
        let maySend = entry.commit(into: &rules, chosenLists: lists)
        return (maySend, rules, entry)
    }

    // MARK: - The button

    @Test func aClosedOrEmptyFieldLetsTheButtonGoOn() {
        for text in ["", "  \n"] {
            let result = commit(text)
            #expect(result.maySend)
            #expect(result.rules.isEmpty)
            #expect(result.entry == SiteEntry())
        }
        #expect(!SiteEntry().isTyping)
    }

    @Test func aTypedSiteIsAddedWithItsSubdomainsBeforeSending() throws {
        let reddit = try Fixture.rule("reddit.com")
        let result = commit(" https://www.reddit.com/r/all ", added: [try Fixture.rule("x.com")])
        #expect(result.maySend)
        #expect(result.rules == [try Fixture.rule("x.com"), reddit])
        #expect(!result.entry.isTyping)
        #expect(result.entry.text.isEmpty)
    }

    @Test func committingAgainAddsNothingMore() throws {
        var entry = SiteEntry(text: "reddit.com")
        var rules: [DomainRule] = []
        let first = entry.commit(into: &rules, chosenLists: [])
        let second = entry.commit(into: &rules, chosenLists: [])
        #expect(first && second)
        #expect(rules == [try Fixture.rule("reddit.com")])
    }

    @Test func aSiteAlreadyCoveredLetsTheButtonGoOn() throws {
        let social = try list("Social", ["x.com"])
        let x = try Fixture.rule("x.com")
        let inList = commit("x.com", lists: [social])
        #expect(inList.maySend)
        #expect(inList.rules.isEmpty)
        let alreadyAdded = commit("x.com", added: [x])
        #expect(alreadyAdded.maySend)
        #expect(alreadyAdded.rules == [x])
    }

    @Test func aListNoLongerChosenDoesNotCoverTheSite() throws {
        let social = try list("Social", ["x.com"])
        let entry = SiteEntry(text: "x.com")
        #expect(entry.rules(addingTo: [], chosenLists: [social]).isEmpty)
        #expect(entry.rules(addingTo: [], chosenLists: []) == [try Fixture.rule("x.com")])
    }

    @Test func textThatIsNoSiteStopsTheButtonAndStaysInTheField() {
        let result = commit("abc")
        #expect(!result.maySend)
        #expect(result.rules.isEmpty)
        #expect(result.entry.text == "abc")
        #expect(result.entry.isTyping)
        #expect(result.entry.isRejected)
    }

    @Test func aNewSiteAtTheCapStopsTheButton() throws {
        let full = try fullChoice()
        let result = commit("reddit.com", added: full)
        #expect(!result.maySend)
        #expect(result.rules == full)
        #expect(result.entry.text == "reddit.com")
        #expect(result.entry.isRejected)
    }

    @Test func aCoveredSiteAtTheCapLosesNothing() throws {
        let full = try fullChoice()
        let result = commit("site0.example.org", added: full)
        #expect(result.maySend)
        #expect(result.rules == full)
    }

    // MARK: - What the button counts

    @Test func theTypedSiteCountsBeforeItIsAdded() throws {
        let reddit = try Fixture.rule("reddit.com")
        #expect(SiteEntry(text: "reddit.com").rules(addingTo: [], chosenLists: []) == [reddit])
        #expect(SiteEntry(text: "abc").rules(addingTo: [reddit], chosenLists: []) == [reddit])
        #expect(SiteEntry().rules(addingTo: [reddit], chosenLists: []) == [reddit])
    }

    // MARK: - Return, Esc and editing

    @Test func returnAddsASiteAndKeepsTheFieldOpen() throws {
        var entry = SiteEntry()
        entry.open()
        entry.text = "reddit.com"
        var rules: [DomainRule] = []
        entry.submit(into: &rules, chosenLists: [])
        #expect(rules == [try Fixture.rule("reddit.com")])
        #expect(entry.isTyping)
        #expect(entry.text.isEmpty)
    }

    @Test func returnLeavesACoveredSiteInTheField() throws {
        var entry = SiteEntry(text: "x.com")
        var rules = [try Fixture.rule("x.com")]
        entry.submit(into: &rules, chosenLists: [])
        #expect(rules.count == 1)
        #expect(entry.text == "x.com")
        #expect(!entry.isRejected)
    }

    @Test func everyRefusalCountsUntilTheTextChanges() {
        var entry = SiteEntry(text: "abc")
        var rules: [DomainRule] = []
        entry.submit(into: &rules, chosenLists: [])
        entry.submit(into: &rules, chosenLists: [])
        #expect(entry.isRejected)
        #expect(entry.rejections == 2)
        // A field may write back the text it already has.
        entry.text = "abc"
        #expect(entry.isRejected)
        entry.text = "abc.org"
        #expect(!entry.isRejected)
    }

    @Test func escDropsTheTextAndCloses() {
        var entry = SiteEntry(text: "abc")
        var rules: [DomainRule] = []
        entry.submit(into: &rules, chosenLists: [])
        entry.cancel()
        #expect(entry.text.isEmpty)
        #expect(!entry.isTyping)
        #expect(!entry.isRejected)
    }
}
