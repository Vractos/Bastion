import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct StatusTests {
    private var scenario = Scenario()

    @Test mutating func theSnapshotIsTheAppsWholePicture() throws {
        scenario.pass(until: .monday, 10)
        let social = try scenario.addList("Social", sites: "x.com")
        let alwaysOn = try Fixture.rule("reddit.com")
        try scenario.submit(.addRule(rule: alwaysOn, to: .alwaysOnList))
        try scenario.submit(.setAdultPreset(enabled: true))
        try scenario.submit(.removeRule(rule: alwaysOn, from: .alwaysOnList))
        let youtube = try Fixture.rule("youtube.com")
        let workHours = try scenario.addSchedule(
            "Work hours", lists: [social], rules: [youtube], on: Weekday.workdays, from: 9, to: 18
        )
        let example = try Fixture.rule("example.org")
        try scenario.startSession([social], rules: [example], for: 50 * minute, .locked)
        let sessionID = try #require(scenario.state.session?.id)

        let snapshot = scenario.snapshot
        #expect(snapshot.lists.map(\.name) == ["Social"])
        #expect(snapshot.alwaysOnRules == [alwaysOn])
        #expect(snapshot.isAdultPresetEnabled)
        #expect(snapshot.cooldowns == Cooldowns())
        #expect(snapshot.session?.strictness == .locked)
        #expect(snapshot.session?.rules == [example])
        #expect(snapshot.pendingChanges.map(\.change) == [.removeRule(rule: alwaysOn, from: .alwaysOnList)])
        #expect(snapshot.pendingChanges.first?.takesEffectAt == scenario.clock.wallTime + 24 * hour)
        #expect(snapshot.activeBlocks == ActiveBlocks(
            sources: [
                .init(reason: .alwaysOn, rules: [alwaysOn]),
                .init(reason: .session(sessionID: sessionID, listID: social), rules: [try Fixture.rule("x.com")]),
                .init(reason: .sessionSite(sessionID: sessionID), rules: [example]),
                .init(reason: .schedule(scheduleID: workHours, listID: social), rules: [try Fixture.rule("x.com")]),
                .init(reason: .scheduleSite(scheduleID: workHours), rules: [youtube]),
            ],
            includesAdultPreset: true
        ))
        #expect(snapshot.activeScheduleIDs == [workHours])
    }

    @Test mutating func theSnapshotAnswersWhatIsWaitingAboutOneThing() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        let reddit = try Fixture.rule("reddit.com")
        try scenario.submit(.removeRule(rule: reddit, from: .list(listID: social)))
        try scenario.submit(.setEndEarlyWait(seconds: 5 * minute))

        let snapshot = scenario.snapshot
        #expect(snapshot.pendingChange(about: .rule(reddit, .list(listID: social)))?.change
            == .removeRule(rule: reddit, from: .list(listID: social)))
        #expect(snapshot.pendingChange(about: .endEarlyWait)?.change == .setEndEarlyWait(seconds: 5 * minute))
        #expect(snapshot.pendingChange(about: .rule(try Fixture.rule("x.com"), .list(listID: social))) == nil)
        #expect(snapshot.pendingChange(about: .adultPreset) == nil)
    }

    @Test mutating func aWaitingChangeSaysWhenItWasAskedFor() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        let reddit = try Fixture.rule("reddit.com")
        scenario.pass(5 * minute)
        let askedAt = scenario.clock.wallTime
        try scenario.submit(.removeRule(rule: reddit, from: .list(listID: social)))
        scenario.pass(2 * hour)
        // Asking again changes nothing, so the first request's time stands.
        try scenario.submit(.removeRule(rule: reddit, from: .list(listID: social)))

        let pending = try #require(scenario.snapshot.pendingChanges.first)
        #expect(pending.requestedAt == askedAt)
        #expect(pending.takesEffectAt == askedAt + 24 * hour)
    }

    @Test mutating func aChangeSavedBeforeRequestTimesWereKeptShowsNone() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.submit(.removeRule(rule: try Fixture.rule("reddit.com"), from: .list(listID: social)))
        var file = try #require(
            try JSONSerialization.jsonObject(with: try StateFile.encode(scenario.state)) as? [String: Any]
        )
        var state = try #require(file["state"] as? [String: Any])
        var pendingChanges = try #require(state["pendingChanges"] as? [[String: Any]])
        #expect(pendingChanges[0].removeValue(forKey: "requestedAt") != nil)
        state["pendingChanges"] = pendingChanges
        file["state"] = state

        let loaded = try StateFile.decode(try JSONSerialization.data(withJSONObject: file))
        let pending = try #require(loaded.snapshot(at: scenario.clock.reading).pendingChanges.first)
        #expect(pending.requestedAt == nil)
        #expect(pending.takesEffectAt == scenario.clock.wallTime + 24 * hour, "the policy is untouched")
    }

    @Test mutating func aSiteBlockedTwiceCountsOnce() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        #expect(scenario.snapshot.hasPermanentBlocks)
        // x.com is also one of the session's own sites: still one site.
        try scenario.startSession([social], rules: [try Fixture.rule("x.com")], for: 25 * minute, .normal)
        #expect(scenario.activeBlocks.sources.count == 3)
        #expect(scenario.activeBlocks.distinctRuleCount == 2)
    }

    @Test mutating func aSchedulesOwnSiteThatIsAlsoInItsListCountsOnce() throws {
        scenario.pass(until: .monday, 10)
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        _ = try scenario.addSchedule(
            "Work hours", lists: [social], rules: [try Fixture.rule("x.com")], on: Weekday.workdays, from: 9, to: 18
        )
        #expect(scenario.activeBlocks.sources.count == 2)
        #expect(scenario.activeBlocks.distinctRuleCount == 2)
    }

    @Test mutating func aLongListInASessionKeepsWhatItStartedWithAndWhatWasAdded() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.startSession([social], for: 25 * minute, .locked)
        try scenario.submit(.addRule(rule: try Fixture.rule("youtube.com"), to: .list(listID: social)))
        try scenario.submit(.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social)))
        scenario.pass(20 * minute)
        let names = scenario.snapshot.session?.lists.first?.rules.map(\.domain.name)
        #expect(names == ["x.com", "reddit.com", "youtube.com"])
    }

    @Test mutating func activeBlocksOnlyChangeWhenWhatIsBlockedChanges() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .normal)
        let atStart = scenario.activeBlocks

        // Ticking every second with odd fractions must not make the value look different,
        // or the daemon would rewrite the hosts file on every tick.
        for _ in 0..<600 {
            scenario.pass(1.013)
            #expect(scenario.activeBlocks == atStart)
        }
    }

    @Test mutating func readingTheStatusDoesNotChangeTheState() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 1 * minute, .locked)
        let before = scenario.state
        scenario.clock.pass(10 * minute)

        #expect(scenario.snapshot.session == nil)
        #expect(scenario.state == before)
    }
}
