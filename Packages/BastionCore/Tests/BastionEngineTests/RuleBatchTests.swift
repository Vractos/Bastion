import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The two changes that carry several rules: a new list with its first sites
/// (`addListWithRules`) and several sites for a list that exists (`addRules`). Both only ever
/// block more, so both apply at once, and each is one transaction.
@Suite struct RuleBatchTests {
    private var scenario = Scenario()

    private func rules(_ names: String...) throws -> [DomainRule] {
        try names.map { try Fixture.rule($0) }
    }

    /// `count` distinct rules, `site-<first>.example` onwards.
    private func numberedRules(_ count: Int, from first: Int = 1) throws -> [DomainRule] {
        try (first..<(first + count)).map { try Fixture.rule("site-\($0).example") }
    }

    private var listRules: [DomainRule] {
        scenario.state.configuration.lists.last?.rules ?? []
    }

    // MARK: - A new list with its sites

    @Test mutating func aListIsCreatedWithItsSitesAtOnce() throws {
        let change = Change.addListWithRules(name: "  Social  ", rules: try rules("x.com", "reddit.com"))
        #expect(try scenario.submit(change) == [.changeApplied(change: change)])

        let list = try #require(scenario.state.configuration.lists.first)
        #expect(scenario.state.configuration.lists.count == 1)
        #expect(list.name == "Social")
        #expect(list.rules == (try rules("x.com", "reddit.com")))
        #expect(scenario.state.pendingChanges.isEmpty)
    }

    @Test mutating func aListWithoutSitesIsCreatedLikeAnEmptyOne() throws {
        try scenario.submit(.addListWithRules(name: "Reading", rules: []))
        #expect(scenario.state.configuration.lists.map(\.name) == ["Reading"])
        #expect(listRules.isEmpty)
    }

    @Test mutating func aRuleGivenTwiceIsPutOnTheNewListOnce() throws {
        try scenario.submit(.addListWithRules(name: "Social", rules: try rules("x.com", "reddit.com", "x.com")))
        #expect(listRules == (try rules("x.com", "reddit.com")))
    }

    @Test mutating func aNewListWithSitesFollowsTheSameNameAndCountRulesAsAnEmptyOne() throws {
        let sites = try rules("x.com")
        #expect(throws: PolicyError.invalidName) { try scenario.submit(.addListWithRules(name: "  ", rules: sites)) }
        _ = try scenario.addList("Social")
        #expect(throws: PolicyError.nameTaken) {
            try scenario.submit(.addListWithRules(name: "social", rules: sites))
        }
        for number in 2...PolicyLimits.maximumLists {
            try scenario.submit(.addList(name: "List \(number)"))
        }
        #expect(throws: PolicyError.limitReached) {
            try scenario.submit(.addListWithRules(name: "One too many", rules: sites))
        }
    }

    @Test mutating func aNewListCarriesAtMostTheRulesOneChangeMay() throws {
        let tooMany = try numberedRules(PolicyLimits.maximumRulesPerChange + 1)
        #expect(throws: PolicyError.limitReached) {
            try scenario.submit(.addListWithRules(name: "Social", rules: tooMany))
        }
        #expect(scenario.state.configuration.lists.isEmpty, "a refused list is not created without its sites")

        try scenario.submit(.addListWithRules(name: "Social", rules: Array(tooMany.dropLast())))
        #expect(listRules.count == PolicyLimits.maximumRulesPerChange)
    }

    // MARK: - Several sites for a list

    @Test mutating func severalSitesAreAddedAtOnceInTheOrderGiven() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        let change = Change.addRules(rules: try rules("youtube.com", "reddit.com"), to: .list(listID: social))
        #expect(try scenario.submit(change) == [.changeApplied(change: change)])
        #expect(listRules == (try rules("x.com", "youtube.com", "reddit.com")))
        #expect(scenario.state.pendingChanges.isEmpty)
    }

    @Test mutating func severalSitesForTheAlwaysOnListBlockAtOnce() throws {
        try scenario.submit(.addRules(rules: try rules("x.com", "reddit.com"), to: .alwaysOnList))
        #expect(scenario.blockedNames == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
    }

    @Test mutating func aSiteAlreadyOnTheListOrGivenTwiceIsSkipped() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(
            .addRules(rules: try rules("x.com", "reddit.com", "reddit.com"), to: .list(listID: social))
        )
        #expect(listRules == (try rules("x.com", "reddit.com")))
    }

    /// The same answer `addRule` gives for one site that is already there.
    @Test mutating func sitesThatAreAllThereAlreadyAreNothingToChange() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        let before = scenario.state
        #expect(throws: PolicyError.nothingToChange) {
            try scenario.submit(.addRules(rules: try rules("reddit.com", "x.com"), to: .list(listID: social)))
        }
        #expect(throws: PolicyError.nothingToChange) {
            try scenario.submit(.addRules(rules: [], to: .list(listID: social)))
        }
        #expect(scenario.state.configuration == before.configuration)
    }

    @Test mutating func addingSitesBackWithdrawsTheirQueuedRemovals() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        let location = RuleLocation.list(listID: social)
        try scenario.submit(.removeRule(rule: try Fixture.rule("x.com"), from: location))
        try scenario.submit(.removeRule(rule: try Fixture.rule("reddit.com"), from: location))
        let queued = scenario.state.pendingChanges.map(\.id)

        // x.com is still on the list: it is not added again, but its removal is withdrawn.
        let change = Change.addRules(rules: try rules("x.com", "youtube.com"), to: location)
        #expect(
            try scenario.submit(change) == [.changeCancelled(pendingChangeID: queued[0]), .changeApplied(change: change)]
        )
        #expect(scenario.state.pendingChanges.map(\.id) == [queued[1]], "the removal of reddit.com still waits")
        #expect(listRules == (try rules("x.com", "reddit.com", "youtube.com")))

        // Only sites that are there: the withdrawal is the whole answer.
        let keep = Change.addRules(rules: try rules("reddit.com"), to: location)
        #expect(try scenario.submit(keep) == [.changeCancelled(pendingChangeID: queued[1])])
        #expect(scenario.state.pendingChanges.isEmpty)
    }

    @Test mutating func addingSitesLeavesAQueuedDeletionOfTheListWaiting() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(.deleteList(listID: social))
        try scenario.submit(.addRules(rules: try rules("reddit.com"), to: .list(listID: social)))
        #expect(scenario.state.pendingChanges.map(\.change) == [.deleteList(listID: social)])
    }

    @Test mutating func refusesSitesForAListThatDoesNotExist() throws {
        let unknown = UUID()
        #expect(throws: PolicyError.unknownList(listID: unknown)) {
            try scenario.submit(.addRules(rules: try rules("x.com"), to: .list(listID: unknown)))
        }
    }

    @Test mutating func carriesAtMostTheRulesOneChangeMay() throws {
        let before = scenario.state
        #expect(throws: PolicyError.limitReached) {
            try scenario.submit(
                .addRules(rules: try numberedRules(PolicyLimits.maximumRulesPerChange + 1), to: .alwaysOnList)
            )
        }
        #expect(scenario.state == before, "a refused change adds none of its sites")
    }

    @Test mutating func aListNeverGrowsPastItsLimit() throws {
        // Filled to one rule short of the limit, in batches.
        let perChange = PolicyLimits.maximumRulesPerChange
        let almostFull = try numberedRules(PolicyLimits.maximumRulesPerList - 1)
        for start in stride(from: 0, to: almostFull.count, by: perChange) {
            let batch = Array(almostFull[start..<min(start + perChange, almostFull.count)])
            try scenario.submit(.addRules(rules: batch, to: .alwaysOnList))
        }
        #expect(scenario.state.configuration.alwaysOnRules.count == PolicyLimits.maximumRulesPerList - 1)

        let before = scenario.state
        #expect(throws: PolicyError.limitReached) {
            try scenario.submit(.addRules(rules: try rules("x.com", "reddit.com"), to: .alwaysOnList))
        }
        #expect(scenario.state == before)

        // A site already there does not count against the limit.
        try scenario.submit(.addRules(rules: [almostFull[0], try Fixture.rule("x.com")], to: .alwaysOnList))
        #expect(scenario.state.configuration.alwaysOnRules.count == PolicyLimits.maximumRulesPerList)
    }
}
