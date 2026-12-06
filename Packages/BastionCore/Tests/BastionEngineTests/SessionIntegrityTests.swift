import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// A running session must never block less than it started with, whatever else happens.
/// Each test here is a bypass that an independent review reproduced against an earlier design.
@Suite struct SessionIntegrityTests {
    private var scenario = Scenario()

    @Test mutating func aListDeletionComingDueDoesNotEmptyALockedSession() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.submit(.deleteList(listID: social))
        scenario.pass(23 * hour + 59 * minute)
        try scenario.startSession([social], for: 2 * hour, .locked)

        #expect(scenario.pass(2 * minute) == [.changeApplied(change: .deleteList(listID: social))])
        #expect(scenario.state.configuration.lists.isEmpty)
        #expect(scenario.blockedNames == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
        #expect(scenario.snapshot.session?.lists.map(\.name) == ["Social"])

        scenario.pass(2 * hour)
        #expect(scenario.blockedNames == [])
    }

    @Test mutating func removingASiteWithNoCooldownLeftDoesNotUnblockItMidSession() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(.setLooseningCooldown(seconds: 0))
        scenario.pass(24 * hour)
        #expect(scenario.state.configuration.cooldowns.loosening == 0)

        try scenario.startSession([social], for: 50 * minute, .locked)
        try scenario.submit(.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social)))
        scenario.pass(1)

        #expect(scenario.state.configuration.lists.first?.rules.isEmpty == true)
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        scenario.pass(50 * minute)
        #expect(scenario.blockedNames == [])
    }

    @Test mutating func aSessionsOwnSitesStayBlockedToTheEnd() throws {
        let social = try scenario.addList("Social", sites: "reddit.com")
        let x = try Fixture.rule("x.com")
        try scenario.submit(.addRule(rule: x, to: .alwaysOnList))
        try scenario.submit(.deleteList(listID: social))
        try scenario.submit(.removeRule(rule: x, from: .alwaysOnList))
        scenario.pass(23 * hour + 59 * minute)
        try scenario.startSession([social], rules: [x], for: 2 * hour, .locked)

        scenario.pass(2 * minute)
        #expect(scenario.state.configuration.lists.isEmpty)
        #expect(scenario.state.configuration.alwaysOnRules.isEmpty)
        #expect(scenario.blockedNames == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
        #expect(scenario.snapshot.session?.rules == [x])

        scenario.pass(2 * hour)
        #expect(scenario.blockedNames == [])
    }

    @Test mutating func aSiteAddedToAListMidSessionIsBlockedAtOnce() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        try scenario.submit(.addRule(rule: try Fixture.rule("reddit.com"), to: .list(listID: social)))
        #expect(scenario.blockedNames == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
    }

    @Test mutating func listsThatAreNotPartOfTheSessionStayUnblocked() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        _ = try scenario.addList("Video", sites: "youtube.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
    }
}
