import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct ChangeTests {
    private var scenario = Scenario()

    private func addAlwaysOn(_ rule: DomainRule) -> Change { .addRule(rule: rule, to: .alwaysOnList) }
    private func removeAlwaysOn(_ rule: DomainRule) -> Change { .removeRule(rule: rule, from: .alwaysOnList) }

    // MARK: - Blocking more is instant

    @Test mutating func addingASiteBlocksItAtOnce() throws {
        let rule = try Fixture.rule("x.com")
        #expect(try scenario.submit(addAlwaysOn(rule)) == [.changeApplied(change: addAlwaysOn(rule))])
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        #expect(scenario.state.pendingChanges.isEmpty)
    }

    @Test mutating func switchingThePresetOnIsInstant() throws {
        try scenario.submit(.setAdultPreset(enabled: true))
        #expect(scenario.state.configuration.isAdultPresetEnabled)
        #expect(scenario.activeBlocks.includesAdultPreset)
    }

    @Test mutating func lengtheningACooldownIsInstant() throws {
        try scenario.submit(.setEndEarlyWait(seconds: 30 * minute))
        #expect(scenario.state.configuration.cooldowns.endEarlyWait == 30 * minute)
    }

    // MARK: - Blocking less waits

    @Test mutating func removingASiteWaitsForTheCooldown() throws {
        let rule = try Fixture.rule("x.com")
        try scenario.submit(addAlwaysOn(rule))

        let queued = try scenario.submit(removeAlwaysOn(rule))
        let pendingID = try #require(scenario.state.pendingChanges.first?.id)
        #expect(queued == [.changeQueued(pendingChangeID: pendingID)])
        #expect(scenario.snapshot.pendingChanges.first?.remaining(at: scenario.clock.wallTime) == 24 * hour)

        #expect(scenario.pass(23 * hour + 59 * minute) == [])
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        #expect(scenario.pass(1 * minute) == [.changeApplied(change: removeAlwaysOn(rule))])
        #expect(scenario.blockedNames == [])
        #expect(scenario.state.pendingChanges.isEmpty)
    }

    @Test mutating func everyKindOfLooseningIsQueued() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.submit(.setAdultPreset(enabled: true))
        let before = scenario.state.configuration

        try scenario.submit(.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social)))
        try scenario.submit(.deleteList(listID: social))
        try scenario.submit(.setAdultPreset(enabled: false))
        try scenario.submit(.setEndEarlyWait(seconds: 0))
        try scenario.submit(.setLooseningCooldown(seconds: 1 * minute))

        #expect(scenario.state.configuration == before)
        #expect(scenario.state.pendingChanges.count == 5)
    }

    @Test mutating func repeatingARequestDoesNotRestartItsCooldown() throws {
        let rule = try Fixture.rule("x.com")
        try scenario.submit(addAlwaysOn(rule))
        try scenario.submit(removeAlwaysOn(rule))
        scenario.pass(12 * hour)

        #expect(try scenario.submit(removeAlwaysOn(rule)) == [])
        #expect(scenario.state.pendingChanges.count == 1)
        #expect(scenario.snapshot.pendingChanges.first?.remaining(at: scenario.clock.wallTime) == 12 * hour)
    }

    @Test mutating func cancellingAQueuedChangeIsInstant() throws {
        let rule = try Fixture.rule("x.com")
        try scenario.submit(addAlwaysOn(rule))
        try scenario.submit(removeAlwaysOn(rule))
        let pendingID = try #require(scenario.state.pendingChanges.first?.id)

        #expect(try scenario.cancelPendingChange(pendingID) == [.changeCancelled(pendingChangeID: pendingID)])
        #expect(scenario.pass(48 * hour) == [])
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
        #expect(throws: PolicyError.unknownPendingChange(id: pendingID)) {
            try scenario.cancelPendingChange(pendingID)
        }
    }

    // MARK: - The newest wish wins

    @Test mutating func addingASiteBackWithdrawsItsQueuedRemoval() throws {
        let rule = try Fixture.rule("x.com")
        try scenario.submit(addAlwaysOn(rule))
        try scenario.submit(removeAlwaysOn(rule))
        let pendingID = try #require(scenario.state.pendingChanges.first?.id)

        #expect(try scenario.submit(addAlwaysOn(rule)) == [.changeCancelled(pendingChangeID: pendingID)])
        scenario.pass(48 * hour)
        #expect(scenario.blockedNames == ["www.x.com", "x.com"])
    }

    @Test mutating func theSameSiteInAnotherListIsADifferentTarget() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        let rule = try Fixture.rule("x.com")
        try scenario.submit(addAlwaysOn(rule))
        try scenario.submit(.removeRule(rule: rule, from: .list(listID: social)))

        #expect(throws: PolicyError.nothingToChange) { try scenario.submit(addAlwaysOn(rule)) }
        #expect(scenario.state.pendingChanges.count == 1)
    }

    @Test mutating func switchingThePresetBackOnWithdrawsTheQueuedSwitchOff() throws {
        try scenario.submit(.setAdultPreset(enabled: true))
        try scenario.submit(.setAdultPreset(enabled: false))
        try scenario.submit(.setAdultPreset(enabled: true))
        scenario.pass(48 * hour)
        #expect(scenario.state.configuration.isAdultPresetEnabled)
    }

    @Test mutating func aNewValueForASettingReplacesTheQueuedOneWithAFullCooldown() throws {
        try scenario.submit(.setEndEarlyWait(seconds: 2 * minute))
        scenario.pass(23 * hour)
        try scenario.submit(.setEndEarlyWait(seconds: 5 * minute))

        #expect(scenario.state.pendingChanges.map(\.change) == [.setEndEarlyWait(seconds: 5 * minute)])
        #expect(scenario.snapshot.pendingChanges.first?.remaining(at: scenario.clock.wallTime) == 24 * hour)
        scenario.pass(2 * hour)
        #expect(scenario.state.configuration.cooldowns.endEarlyWait == 10 * minute)
    }

    // MARK: - Neutral and invalid requests

    @Test mutating func namingAndEmptyListsNeedNoCooldown() throws {
        let empty = try scenario.addList("  Social  ")
        #expect(scenario.state.configuration.lists.map(\.name) == ["Social"])
        try scenario.submit(.renameList(listID: empty, name: "Social media"))
        try scenario.submit(.deleteList(listID: empty))
        #expect(scenario.state.configuration.lists.isEmpty)
        #expect(scenario.state.pendingChanges.isEmpty)
    }

    @Test mutating func refusesRequestsThatChangeNothing() throws {
        let rule = try Fixture.rule("x.com")
        try scenario.submit(addAlwaysOn(rule))
        #expect(throws: PolicyError.nothingToChange) { try scenario.submit(addAlwaysOn(rule)) }
        #expect(throws: PolicyError.nothingToChange) { try scenario.submit(.setAdultPreset(enabled: false)) }
        #expect(throws: PolicyError.nothingToChange) { try scenario.submit(.setEndEarlyWait(seconds: 10 * minute)) }
    }

    @Test mutating func refusesRequestsAboutThingsThatDoNotExist() throws {
        let unknown = UUID()
        let rule = try Fixture.rule("x.com")
        #expect(throws: PolicyError.unknownList(listID: unknown)) { try scenario.submit(.deleteList(listID: unknown)) }
        #expect(throws: PolicyError.unknownList(listID: unknown)) {
            try scenario.submit(.addRule(rule: rule, to: .list(listID: unknown)))
        }
        #expect(throws: PolicyError.ruleNotFound(rule: rule)) { try scenario.submit(removeAlwaysOn(rule)) }
        #expect(throws: PolicyError.invalidName) { try scenario.submit(.addList(name: "   ")) }
    }

    @Test(arguments: [-1, 31 * 24 * hour, .infinity, .nan] as [Double])
    mutating func refusesCooldownsOutsideTheLimits(seconds: Double) {
        #expect(throws: PolicyError.invalidDuration) { try scenario.submit(.setLooseningCooldown(seconds: seconds)) }
        #expect(throws: PolicyError.invalidDuration) { try scenario.submit(.setEndEarlyWait(seconds: seconds)) }
    }

    @Test mutating func refusesMoreListsOrRulesThanTheLimits() throws {
        for number in 1...PolicyLimits.maximumLists {
            try scenario.submit(.addList(name: "List \(number)"))
        }
        #expect(throws: PolicyError.limitReached) { try scenario.submit(.addList(name: "One too many")) }

        for number in 1...PolicyLimits.maximumRulesPerList {
            try scenario.submit(.addRule(rule: try Fixture.rule("site-\(number).example"), to: .alwaysOnList))
        }
        #expect(throws: PolicyError.limitReached) {
            try scenario.submit(.addRule(rule: try Fixture.rule("one-too-many.example"), to: .alwaysOnList))
        }
    }

    @Test mutating func measuresListNamesInBytesNotCharacters() throws {
        // One "character": a letter carrying two hundred combining accents.
        let oneHugeCharacter = "e" + String(repeating: "\u{301}", count: 200)
        #expect(oneHugeCharacter.count == 1)
        #expect(throws: PolicyError.invalidName) { try scenario.submit(.addList(name: oneHugeCharacter)) }
        try scenario.submit(.addList(name: String(repeating: "a", count: PolicyLimits.maximumNameBytes)))
    }

    @Test mutating func reportsAQueuedChangeThatHasNothingLeftToDo() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(.deleteList(listID: social))
        scenario.pass(1 * hour)
        try scenario.submit(.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social)))
        let removalID = try #require(scenario.state.pendingChanges.last?.id)

        #expect(scenario.pass(23 * hour) == [.changeApplied(change: .deleteList(listID: social))])
        #expect(scenario.pass(1 * hour) == [.changeDropped(pendingChangeID: removalID)])
    }
}
