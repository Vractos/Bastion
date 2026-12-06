import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The banners the app would post, decided from the pictures a real daemon state gives, the
/// way the app gets them: one picture after another.
@Suite struct NotificationScenarioTests {
    private var scenario = Scenario()
    private var baseline: NotificationBaseline?

    /// The banners due since the last look, then this picture becomes the baseline, as the
    /// app does it.
    private mutating func look() -> [NotificationEvent] {
        let snapshot = scenario.snapshot
        let now = scenario.clock.wallTime
        let events = NotificationDecider.events(after: baseline, in: snapshot, now: now)
        baseline = NotificationBaseline(snapshot, now: now)
        return events
    }

    @Test mutating func aSessionThatRunsOut() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .locked)
        let sessionID = try #require(scenario.state.session?.id)
        #expect(look().isEmpty)
        scenario.pass(49 * minute)
        #expect(look().isEmpty)
        scenario.pass(1 * minute + 1)
        #expect(look() == [.sessionEnded(sessionID: sessionID, plannedDuration: 50 * minute, endedEarly: false)])
        scenario.pass(1)
        #expect(look().isEmpty)
    }

    @Test mutating func aSessionEndedEarlyAfterItsWait() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 2 * hour, .normal)
        let sessionID = try #require(scenario.state.session?.id)
        #expect(look().isEmpty)
        scenario.pass(10 * minute)
        try scenario.requestSessionEnd()
        #expect(look().isEmpty, "asking to end early is not the end")
        scenario.pass(Cooldowns().endEarlyWait)
        #expect(look() == [.sessionEnded(sessionID: sessionID, plannedDuration: 2 * hour, endedEarly: true)])
    }

    @Test mutating func aSessionEndedAtOnceSaysNothing() throws {
        // With an end-early wait of zero the session is gone the moment the person ends it;
        // they did it themselves, and the picture cannot tell it from a reset daemon.
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(.setEndEarlyWait(seconds: 0))
        scenario.pass(Cooldowns().loosening)
        #expect(scenario.state.configuration.cooldowns.endEarlyWait == 0)
        try scenario.startSession([social], for: 50 * minute, .normal)
        #expect(look().isEmpty)
        scenario.pass(10 * minute)
        try scenario.requestSessionEnd()
        #expect(scenario.snapshot.session == nil)
        #expect(look().isEmpty)
    }

    @Test mutating func aScheduleWhoseHoursEnd() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        scenario.pass(until: .monday, 8)
        _ = try scenario.addSchedule("Work hours", lists: [social], on: [.monday], from: 9, to: 17)
        #expect(look().isEmpty)
        scenario.pass(until: .monday, 9)
        #expect(scenario.snapshot.activeScheduleIDs.count == 1)
        #expect(look().isEmpty)
        scenario.pass(until: .monday, 17)
        #expect(scenario.snapshot.activeScheduleIDs.isEmpty)
        #expect(look().isEmpty)
    }

    @Test mutating func aDailyLimitWarnsThenIsUsedUpThenStartsOverAtMidnight() throws {
        let limitID = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        let limit = try #require(scenario.state.configuration.limits.first)
        scenario.reportUsage()
        #expect(look().isEmpty)
        scenario.use([limitID], for: 24 * 60 + 59)
        #expect(look().isEmpty)
        scenario.use([limitID], for: 1)
        #expect(look() == [.limitAlmostUsed(limit)])
        scenario.use([limitID], for: 60)
        #expect(look().isEmpty)
        scenario.use([limitID], for: 4 * 60)
        #expect(look() == [.limitUsedUp(limit)])
        scenario.use([limitID], for: 60)
        #expect(look().isEmpty)

        scenario.passUntilMidnight()
        scenario.reportUsage()
        #expect(look().isEmpty, "the reset says nothing")
        scenario.use([limitID], for: 25 * 60)
        #expect(look() == [.limitAlmostUsed(limit)], "once more on the new day")
    }

    @Test mutating func anOpenWarnsTwoMinutesBeforeItEnds() throws {
        let limitID = try scenario.addOpensLimit("X", site: "x.com", count: 5, minutesEach: 20)
        let limit = try #require(scenario.state.configuration.limits.first)
        #expect(look().isEmpty)
        try scenario.startOpen(limitID)
        #expect(look().isEmpty)
        scenario.pass(17 * minute)
        #expect(look().isEmpty)
        scenario.pass(1 * minute + 1)
        #expect(look() == [.openEnding(limit, opensLeft: 4)])
        scenario.pass(1)
        #expect(look().isEmpty)
    }

    @Test mutating func aWaitingChangeTakesEffect() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        let reddit = try Fixture.rule("reddit.com")
        let askedAt = scenario.clock.wallTime
        try scenario.submit(.removeRule(rule: reddit, from: .list(listID: social)))
        let pendingID = try #require(scenario.snapshot.pendingChanges.first?.id)
        #expect(look().isEmpty)
        scenario.pass(Cooldowns().loosening - 1)
        #expect(look().isEmpty)
        scenario.pass(1)
        #expect(look() == [.changeTookEffect(
            pendingID: pendingID, change: .removeRule(rule: reddit, from: .list(listID: social)), requestedAt: askedAt
        )])
        #expect(look().isEmpty)
    }

    @Test mutating func aChangeWithoutACooldownSaysNothing() throws {
        // "Changes now take effect without a cooldown": the daemon still queues a removal,
        // due at once. The answer to the request is a picture taken after due changes were
        // applied, so the change is never seen waiting: no banner and no permission prompt.
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.submit(.setLooseningCooldown(seconds: 0))
        scenario.pass(Cooldowns().loosening)
        #expect(scenario.state.configuration.cooldowns.loosening == 0)
        _ = look()
        #expect(look().isEmpty)

        let removal = Change.removeRule(rule: try Fixture.rule("reddit.com"), from: .list(listID: social))
        try scenario.submit(removal)
        #expect(scenario.state.pendingChanges.map(\.change) == [removal], "queued, due at once")
        let answer = scenario.snapshot
        #expect(answer.pendingChanges.isEmpty)
        #expect(answer.lists.first?.rules.count == 1, "already applied in the answer")
        #expect(NotificationPermissionMoment.kind(after: .submit(change: removal), answeredWith: answer) == nil)
        #expect(look().isEmpty)
        scenario.pass(1)
        #expect(look().isEmpty)
    }

    @Test mutating func aCancelledChangeSaysNothing() throws {
        let social = try scenario.addList("Social", sites: "x.com", "reddit.com")
        try scenario.submit(.removeRule(rule: try Fixture.rule("reddit.com"), from: .list(listID: social)))
        let pendingID = try #require(scenario.snapshot.pendingChanges.first?.id)
        #expect(look().isEmpty)
        try scenario.cancelPendingChange(pendingID)
        #expect(look().isEmpty)
    }

    @Test mutating func aChangeDroppedBecauseItsListWentFirstSaysNothing() throws {
        // A limit moved to the list "Video" is queued; then "Video" (empty, so at once) is
        // deleted. The edit comes due with nothing to move to and is dropped.
        let video = try scenario.addList("Video")
        let limitID = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        try scenario.submit(
            .updateLimit(limitID: limitID, definition: Fixture.limit("YouTube", list: video, minutes: 30))
        )
        #expect(scenario.snapshot.pendingChanges.count == 1)
        try scenario.submit(.deleteList(listID: video))
        #expect(scenario.snapshot.lists.isEmpty)
        #expect(look().isEmpty)
        scenario.pass(Cooldowns().loosening)
        #expect(scenario.snapshot.pendingChanges.isEmpty)
        #expect(look().isEmpty)
    }

    @Test mutating func nothingIsRepeatedAfterTheAppRestarts() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.startSession([social], for: 50 * minute, .locked)
        #expect(look().isEmpty)
        scenario.pass(50 * minute)
        #expect(look().count == 1)

        // The app quits and starts again: the baseline it saved is read back.
        let saved = try #require(baseline)
        baseline = try Fixture.roundTripped(saved)
        scenario.pass(5)
        #expect(look().isEmpty)
    }
}
