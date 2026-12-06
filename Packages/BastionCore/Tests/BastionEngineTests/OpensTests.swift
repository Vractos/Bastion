import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// Opens limits at work: starting an open, its end on the trusted clock, the count, the gap
/// after it and the refusals. How an opens limit is edited is in `LimitTests`.
@Suite struct OpensTests {
    private var scenario = Scenario()

    private static let xNames = ["www.x.com", "x.com"]

    /// An opens limit on x.com, on a Monday noon (far from midnight): five opens of 20 minutes
    /// with a 30-minute gap unless said otherwise.
    private mutating func xOpensLimit(count: Int = 5, each: Int = 20, gap: Int = 30) throws -> UUID {
        scenario.pass(until: .monday, 12)
        return try scenario.addOpensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap)
    }

    /// An opens limit on lists plus sites of its own.
    private mutating func opensLimit(
        _ name: String, lists: Set<UUID> = [], sites: [String]
    ) throws -> UUID {
        var definition = try Fixture.limit(name, lists: lists, sites: sites, minutes: 30)
        definition.allowance = .opens(count: 5, minutesEach: 20, gapMinutes: 30)
        try scenario.submit(.addLimit(definition: definition))
        return try #require(scenario.state.configuration.limits.last?.id)
    }

    private func opens(of limitID: UUID) -> OpensStatus? {
        scenario.snapshot.limits.first { $0.id == limitID }?.opens
    }

    private func limitStatus(_ limitID: UUID) -> LimitStatus? {
        scenario.snapshot.limits.first { $0.id == limitID }
    }

    private func xOpens(count: Int = 5, each: Int = 20, gap: Int = 30) throws -> LimitDefinition {
        try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: each, gapMinutes: gap)
    }

    /// Sets the loosening cooldown to one minute and waits out the day the change takes.
    private mutating func shortCooldown() throws {
        try scenario.submit(.setLooseningCooldown(seconds: 1 * minute))
        scenario.pass(24 * hour)
    }

    // MARK: - Blocking and unblocking

    @Test mutating func anOpensLimitBlocksItsSitesUntilAnOpenStarts() throws {
        let limit = try xOpensLimit()
        #expect(BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("x.com"))
            == .opensLimit(limitID: limit))
        #expect(scenario.blockedNames == Self.xNames)

        try scenario.startOpen(limit)
        #expect(BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("x.com")) == nil)
        #expect(scenario.blockedNames.isEmpty)
    }

    @Test mutating func anOpenLiftsOnlyItsOwnLimit() throws {
        scenario.pass(until: .monday, 12)
        try scenario.submit(.addRule(rule: try Fixture.rule("youtube.com"), to: .alwaysOnList))
        try scenario.startSession([], rules: [try Fixture.rule("reddit.com")], for: 2 * hour, .locked)
        let limit = try opensLimit("Mixed", sites: ["x.com", "reddit.com"])
        let before = scenario.activeBlocks
        let namesBefore = scenario.blockedNames

        try scenario.startOpen(limit)
        let after = scenario.activeBlocks
        #expect(after.sources == before.sources.filter { $0.reason != .opensLimit(limitID: limit) })
        #expect(after.sources.count == before.sources.count - 1)
        #expect(scenario.blockedNames == namesBefore.filter { !Self.xNames.contains($0) })
        #expect(scenario.blockedNames.contains("reddit.com"), "the Locked session still blocks it")
        #expect(scenario.blockedNames.contains("youtube.com"))
    }

    @Test mutating func anOpenEndsOnTheTrustedClock() throws {
        let limit = try xOpensLimit()
        let startedAt = scenario.clock.wallTime
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
        #expect(opens(of: limit) == OpensStatus(used: 1, openEndTime: startedAt + 20 * minute, nextOpenTime: nil))

        #expect(scenario.pass(5 * minute) == [])
        #expect(opens(of: limit)?.openEndTime.map { $0.timeIntervalSince(scenario.clock.wallTime) } == 15 * minute)

        #expect(scenario.pass(15 * minute - 1) == [])
        #expect(scenario.blockedNames.isEmpty)
        #expect(opens(of: limit)?.openEndTime.map { $0.timeIntervalSince(scenario.clock.wallTime) } == 1)

        #expect(scenario.pass(1) == [.openEnded(limitID: limit)])
        #expect(scenario.blockedNames == Self.xNames)
        #expect(opens(of: limit)?.openEndTime == nil)
    }

    @Test mutating func theCountRunsOut() throws {
        let limit = try xOpensLimit(count: 2, gap: 0)
        try scenario.startOpen(limit)
        scenario.pass(20 * minute)
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
        #expect(limitStatus(limit)?.isUsedUp == false, "not used up while the last open runs")
        #expect(limitStatus(limit)?.opensLeft == 0)

        scenario.pass(20 * minute)
        #expect(limitStatus(limit)?.isUsedUp == true)
        #expect(throws: PolicyError.noOpensLeft) { try scenario.startOpen(limit) }
        #expect(scenario.blockedNames == Self.xNames)
    }

    @Test mutating func theGapCountsFromTheEnd() throws {
        let limit = try xOpensLimit()
        try scenario.startOpen(limit)
        scenario.pass(20 * minute)
        let end = scenario.clock.wallTime
        #expect(opens(of: limit)?.nextOpenTime == end + 30 * minute)

        scenario.pass(10 * minute)
        #expect(throws: PolicyError.waitingForGap) { try scenario.startOpen(limit) }
        scenario.pass(20 * minute - 1)
        #expect(throws: PolicyError.waitingForGap) { try scenario.startOpen(limit) }
        #expect(opens(of: limit)?.nextOpenTime == end + 30 * minute)

        scenario.pass(1)
        #expect(opens(of: limit)?.nextOpenTime == nil)
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
        #expect(opens(of: limit)?.used == 2)
    }

    @Test mutating func aLateTickRecordsTheEndWhenItWasDue() throws {
        let limit = try xOpensLimit()
        try scenario.startOpen(limit)
        let plannedEnd = try #require(scenario.state.openTimers.first?.plannedEnd)

        // The Mac slept through the end: one step of 25 minutes.
        #expect(scenario.pass(25 * minute) == [.openEnded(limitID: limit)])
        #expect(scenario.state.openTimers.first?.endedAt == plannedEnd)

        // The gap counts from the planned end (+20), not from the tick (+25).
        scenario.pass(25 * minute - 1)
        #expect(throws: PolicyError.waitingForGap) { try scenario.startOpen(limit) }
        scenario.pass(1)
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
    }

    // MARK: - Refusals

    @Test mutating func refusals() throws {
        let unknown = UUID()
        #expect(throws: PolicyError.unknownLimit(limitID: unknown)) { try scenario.startOpen(unknown) }

        let limit = try xOpensLimit()
        let time = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        #expect(throws: PolicyError.notAnOpensLimit(limitID: time)) { try scenario.startOpen(time) }

        try scenario.startOpen(limit)
        #expect(throws: PolicyError.openAlreadyRunning) { try scenario.startOpen(limit) }
        #expect(opens(of: limit)?.used == 1, "a refusal spends nothing")
    }

    @Test mutating func aSessionOverEverySiteRefusesAnOpen() throws {
        let limit = try xOpensLimit()
        try scenario.startSession([], rules: [try Fixture.rule("x.com")], for: 1 * hour, .locked)
        #expect(throws: PolicyError.blockedForAnotherReason) { try scenario.startOpen(limit) }
        #expect(opens(of: limit)?.used == 0)
    }

    @Test mutating func alwaysOnOverEverySiteRefusesAnOpen() throws {
        let limit = try xOpensLimit()
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        #expect(throws: PolicyError.blockedForAnotherReason) { try scenario.startOpen(limit) }
    }

    @Test mutating func oneSiteLeftUncoveredIsWorthAnOpen() throws {
        scenario.pass(until: .monday, 12)
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        let limit = try opensLimit("Mixed", sites: ["x.com", "reddit.com"])
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
        #expect(scenario.blockedNames.contains("x.com"))
        #expect(!scenario.blockedNames.contains("reddit.com"))
    }

    @Test mutating func anOpensLimitWithNoSitesHasNothingToOpen() throws {
        scenario.pass(until: .monday, 12)
        let empty = try scenario.addList("Empty")
        let limit = try opensLimit("Empty", lists: [empty], sites: [])
        #expect(throws: PolicyError.nothingToChange) { try scenario.startOpen(limit) }
        #expect(opens(of: limit)?.used == 0)
    }

    /// The app's warning (`OpensOverlap`) says what `startOpen` does.
    @Test mutating func twoOpensLimitsOnOneSiteKeepEachOtherBlocked() throws {
        let first = try xOpensLimit()
        let second = try scenario.addOpensLimit("X again", site: "x.com")
        func canEverOpen(_ limitID: UUID) -> Bool? {
            let configuration = scenario.state.configuration
            return OpensOverlap.all(among: configuration.limits, lists: configuration.lists)[limitID]?.canEverOpen
        }
        #expect(canEverOpen(first) == false)
        #expect(canEverOpen(second) == false)
        #expect(throws: PolicyError.blockedForAnotherReason) { try scenario.startOpen(first) }
        #expect(throws: PolicyError.blockedForAnotherReason) { try scenario.startOpen(second) }

        // With a site of its own a third one opens, and then neither of the first two still.
        let wide = try opensLimit("Wide", sites: ["x.com", "reddit.com"])
        #expect(canEverOpen(wide) == true)
        #expect(canEverOpen(first) == false)
        try scenario.startOpen(wide)
        #expect(throws: PolicyError.blockedForAnotherReason) { try scenario.startOpen(first) }
    }

    @Test mutating func aNarrowLimitOpensOnlyWhileTheWiderOneIsOpen() throws {
        scenario.pass(until: .monday, 12)
        let wide = try opensLimit("Wide", sites: ["x.com", "reddit.com"])
        let narrow = try scenario.addOpensLimit("X", site: "x.com")
        #expect(throws: PolicyError.blockedForAnotherReason) { try scenario.startOpen(narrow) }
        try scenario.startOpen(wide)
        try scenario.startOpen(narrow)
        #expect(!scenario.blockedNames.contains("x.com"), "open while both are")
    }

    @Test mutating func anOpenOfOneLimitLeavesTheOtherLimitsSitesBlocked() throws {
        scenario.pass(until: .monday, 12)
        let wide = try opensLimit("Wide", sites: ["x.com", "reddit.com"])
        let narrow = try scenario.addOpensLimit("X", site: "x.com")
        #expect(try scenario.startOpen(wide) == [.openStarted(limitID: wide)])
        #expect(scenario.blockedNames == Self.xNames, "x.com stays blocked by the other limit")
        #expect(BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("x.com"))
            == .opensLimit(limitID: narrow))
        #expect(BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("reddit.com")) == nil)
    }

    @Test mutating func aSiteAddedDuringAnOpenStaysBlockedWhenSomethingElseBlocksIt() throws {
        scenario.pass(until: .monday, 12)
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        let social = try scenario.addList("Social", sites: "reddit.com")
        let limit = try opensLimit("Social", lists: [social], sites: [])
        try scenario.startOpen(limit)
        #expect(!scenario.blockedNames.contains("reddit.com"))

        // Adding a site to the limit's list blocks more, so it is instant.
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .list(listID: social)))
        #expect(scenario.blockedNames == Self.xNames, "Always-on still blocks it")
        #expect(BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("x.com")) == .alwaysOn)
    }

    // MARK: - Midnight

    @Test mutating func midnightClearsTheCountButNotARunningOpenOrItsGap() throws {
        scenario.pass(until: .monday, 23, 50)
        let limit = try scenario.addOpensLimit("X", site: "x.com", count: 1, minutesEach: 20, gapMinutes: 30)
        try scenario.startOpen(limit)

        #expect(scenario.passUntilMidnight() == [.dailyUsageReset])
        #expect(opens(of: limit)?.used == 0)
        #expect(opens(of: limit)?.isOpenRunning == true, "an open across midnight runs to its end")
        #expect(scenario.blockedNames.isEmpty)

        #expect(scenario.pass(10 * minute) == [.openEnded(limitID: limit)])
        #expect(scenario.blockedNames == Self.xNames)
        let end = scenario.clock.wallTime
        #expect(opens(of: limit)?.nextOpenTime == end + 30 * minute, "the gap carries over")
        #expect(throws: PolicyError.waitingForGap) { try scenario.startOpen(limit) }
        scenario.pass(30 * minute)
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)], "the new day's open")
    }

    @Test mutating func aDateSetForwardBringsTheNewDaysOpensAFewHoursEarlyAndNeverTwice() throws {
        let limit = try xOpensLimit(count: 1, each: 1, gap: 0)
        try scenario.startOpen(limit)
        #expect(scenario.pass(1 * minute) == [.openEnded(limitID: limit)])
        let startOfDay = scenario.state.usageDayStartedAt

        // 12:01 on Monday becomes 12:01 on Tuesday. The shortest day ends at eight in the
        // evening of the real Monday.
        scenario.clock.setWallClock(forwardBy: 24 * hour)
        #expect(scenario.pass(8 * hour - 61) == [])
        #expect(throws: PolicyError.noOpensLeft) { try scenario.startOpen(limit) }
        #expect(scenario.pass(1) == [.dailyUsageReset])
        #expect(scenario.state.usageDayStartedAt.seconds == startOfDay.seconds + PolicyLimits.shortestUsageDay)

        // Another step forward right away: the next day is as far off as the first was.
        try scenario.startOpen(limit)
        #expect(scenario.pass(1 * minute) == [.openEnded(limitID: limit)])
        scenario.clock.setWallClock(forwardBy: 24 * hour)
        #expect(scenario.pass(PolicyLimits.shortestUsageDay - 61) == [])
        #expect(throws: PolicyError.noOpensLeft) { try scenario.startOpen(limit) }
        #expect(scenario.pass(1) == [.dailyUsageReset])
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
    }

    // MARK: - Restarts

    @Test mutating func anOpenEndsOnTimeAfterARestart() throws {
        let limit = try xOpensLimit()
        try scenario.startOpen(limit)
        scenario.pass(5 * minute)

        var restored = try StateFile.decode(try StateFile.encode(scenario.state))
        scenario.clock.reboot(after: 4 * minute)
        restored.advance(to: scenario.clock.reading)
        scenario.state = restored
        #expect(opens(of: limit)?.openEndTime.map { $0.timeIntervalSince(scenario.clock.wallTime) } == 11 * minute)
        #expect(scenario.blockedNames.isEmpty)

        #expect(scenario.pass(11 * minute - 1) == [])
        #expect(scenario.pass(1) == [.openEnded(limitID: limit)])
        #expect(scenario.blockedNames == Self.xNames)

        // The gap is measured from the end.
        scenario.pass(30 * minute - 1)
        #expect(throws: PolicyError.waitingForGap) { try scenario.startOpen(limit) }
        scenario.pass(1)
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
    }

    // MARK: - Edits while an open runs

    @Test mutating func loweringMinutesEachEndsTheOpenSoonerButNotTheGap() throws {
        let limit = try xOpensLimit(each: 20, gap: 60)
        try scenario.startOpen(limit)
        scenario.pass(19 * minute)

        let lowered = try xOpens(each: 1, gap: 60)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: lowered)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: lowered)),
            .openEnded(limitID: limit),
        ])
        #expect(scenario.blockedNames == Self.xNames)

        // Ended at +19, when the edit applied: the next open waits until +79.
        scenario.pass(60 * minute - 1)
        #expect(throws: PolicyError.waitingForGap) { try scenario.startOpen(limit) }
        scenario.pass(1)
        #expect(try scenario.startOpen(limit) == [.openStarted(limitID: limit)])
    }

    @Test mutating func loweringToALaterEndKeepsRunning() throws {
        let limit = try xOpensLimit()
        let startedAt = scenario.clock.wallTime
        try scenario.startOpen(limit)
        scenario.pass(5 * minute)

        let lowered = try xOpens(each: 10)
        #expect(try scenario.submit(.updateLimit(limitID: limit, definition: lowered)) == [
            .changeApplied(change: .updateLimit(limitID: limit, definition: lowered)),
        ])
        #expect(opens(of: limit)?.openEndTime == startedAt + 10 * minute)
        #expect(scenario.pass(5 * minute - 1) == [])
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.pass(1) == [.openEnded(limitID: limit)])
    }

    @Test mutating func aRaiseNeverLengthensARunningOpen() throws {
        try shortCooldown()
        let limit = try xOpensLimit()
        let startedAt = scenario.clock.wallTime
        try scenario.startOpen(limit)

        let raised = try xOpens(each: 40)
        let queued = try scenario.submit(.updateLimit(limitID: limit, definition: raised))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(queued == [.changeQueued(pendingChangeID: pending.id)])
        #expect(scenario.pass(1 * minute) == [.changeApplied(change: .updateLimit(limitID: limit, definition: raised))])
        #expect(opens(of: limit)?.openEndTime == startedAt + 20 * minute)

        #expect(scenario.pass(19 * minute - 1) == [])
        #expect(scenario.pass(1) == [.openEnded(limitID: limit)])
    }

    @Test mutating func aKindChangeWaitsAndDropsTheTimer() throws {
        try shortCooldown()
        let limit = try xOpensLimit()
        try scenario.startOpen(limit)

        let time = try Fixture.limit("X", site: "x.com", minutes: 5)
        let queued = try scenario.submit(.updateLimit(limitID: limit, definition: time))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(queued == [.changeQueued(pendingChangeID: pending.id)])
        #expect(scenario.blockedNames.isEmpty, "the open runs on while the change waits")

        #expect(scenario.pass(1 * minute) == [.changeApplied(change: .updateLimit(limitID: limit, definition: time))])
        #expect(scenario.state.openTimers.isEmpty)
        #expect(scenario.usedSeconds(of: limit) == 0)
        #expect(limitStatus(limit)?.opens == nil)

        let back = try xOpens()
        let queuedBack = try scenario.submit(.updateLimit(limitID: limit, definition: back))
        let pendingBack = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(queuedBack == [.changeQueued(pendingChangeID: pendingBack.id)])
    }

    @Test mutating func deletingTheLimitDropsItsTimer() throws {
        try shortCooldown()
        let limit = try xOpensLimit()
        try scenario.startOpen(limit)
        let queued = try scenario.submit(.deleteLimit(limitID: limit))
        let pending = try #require(scenario.snapshot.pendingChange(about: .limit(limitID: limit)))
        #expect(queued == [.changeQueued(pendingChangeID: pending.id)])
        #expect(scenario.state.openTimers.count == 1)

        #expect(scenario.pass(1 * minute) == [.changeApplied(change: .deleteLimit(limitID: limit))])
        #expect(scenario.state.openTimers.isEmpty)
        #expect(scenario.state.usage.entries.isEmpty)
    }

    // MARK: - Usage measurement

    @Test mutating func unmeasuredUsageNeitherOpensNorBlocksAnOpensLimitedSite() throws {
        let limit = try xOpensLimit()
        let youtube = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        scenario.reportUsage(measurement: .unmeasurable)
        let decider = BlockDecider(activeBlocks: scenario.activeBlocks)
        #expect(decider.reason(for: try Fixture.domain("x.com")) == .opensLimit(limitID: limit))
        #expect(decider.reason(for: try Fixture.domain("youtube.com")) == .usageUnmeasured(limitID: youtube))

        try scenario.startOpen(limit)
        scenario.reportUsage(measurement: .unmeasurable)
        #expect(BlockDecider(activeBlocks: scenario.activeBlocks).reason(for: try Fixture.domain("x.com")) == nil)

        // A measuring report naming the opens limit charges it nothing.
        scenario.use([limit], for: 60)
        #expect(scenario.usedSeconds(of: limit) == 0)
        #expect(scenario.state.usage.opens(for: limit) == 1)
        #expect(!scenario.blockedNames.contains("youtube.com"))
        #expect(!scenario.blockedNames.contains("x.com"))
    }
}
