import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct FirstListChoiceTests {
    private func catalog() throws -> StarterCatalog {
        StarterCatalog(starters: [
            StarterList(id: "social", name: "Social", sites: [
                StarterSite(domain: try Fixture.domain("x.com"), extraDomains: [try Fixture.domain("twitter.com")]),
                StarterSite(domain: try Fixture.domain("reddit.com")),
            ]),
            StarterList(id: "video", name: "Video", sites: [StarterSite(domain: try Fixture.domain("youtube.com"))]),
        ])
    }

    @Test func theChosenStartersKeepTheCatalogsOrder() throws {
        let choice = FirstListChoice(chosenIDs: ["video", "social"], in: try catalog(), includesAdultPreset: false)
        #expect(choice.starters.map(\.id) == ["social", "video"])
        // x.com and twitter.com are one site.
        #expect(choice.siteCount == 3)
    }

    @Test func eachStarterBecomesAListWithEveryDomainThenThePresetIsTurnedOn() throws {
        let choice = FirstListChoice(chosenIDs: ["social", "video"], in: try catalog(), includesAdultPreset: true)
        #expect(choice.changes(among: []) == [
            .addListWithRules(name: "Social", rules: [
                try Fixture.rule("x.com"), try Fixture.rule("twitter.com"), try Fixture.rule("reddit.com"),
            ]),
            .addListWithRules(name: "Video", rules: [try Fixture.rule("youtube.com")]),
            .setAdultPreset(enabled: true),
        ])
    }

    @Test func aTakenNameGetsTheNextFreeOne() throws {
        let choice = FirstListChoice(chosenIDs: ["social"], in: try catalog(), includesAdultPreset: false)
        let existing = BlockList(id: UUID(), name: "Social")
        #expect(choice.changes(among: [existing]) == [
            .addListWithRules(name: "Social 2", rules: [
                try Fixture.rule("x.com"), try Fixture.rule("twitter.com"), try Fixture.rule("reddit.com"),
            ]),
        ])
    }

    @Test func nothingChosenSendsNothing() throws {
        let choice = FirstListChoice(chosenIDs: [], in: try catalog(), includesAdultPreset: false)
        #expect(choice.isEmpty)
        #expect(choice.changes(among: []).isEmpty)
    }
}
