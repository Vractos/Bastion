import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// The status carries end times, not time left, and the app keeps an end time it already has
/// when the daemon sends the same one again a few microseconds off (`WallTimeJitter`).
@Suite struct SteadiedStatusTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    /// What the daemon's two clocks drift apart by between two statuses, at most.
    private let jitter = 0.000_3

    private func session(id: UUID, endingIn seconds: Double, isEndingEarly: Bool = false) -> SessionStatus {
        StatusPicture.session(id: id, endingAt: now.addingTimeInterval(seconds), isEndingEarly: isEndingEarly)
    }

    private func pending(id: UUID, dueIn seconds: Double, requestedAgo: Double? = 600) -> PendingChangeStatus {
        StatusPicture.pending(
            id: id, .setAdultPreset(enabled: false), dueAt: now.addingTimeInterval(seconds),
            requestedAt: requestedAgo.map { now.addingTimeInterval(-$0) }
        )
    }

    // MARK: - Time left

    @Test func timeLeftIsCountedFromTheEndTimeAndNeverBelowZero() {
        let running = session(id: UUID(), endingIn: 37 * 60 + 42)
        #expect(running.remaining(at: now) == 37 * 60 + 42)
        #expect(running.remaining(at: now.addingTimeInterval(42)) == 37 * 60)
        #expect(running.remaining(at: now.addingTimeInterval(40 * 60)) == 0)

        let waiting = pending(id: UUID(), dueIn: 23 * 3_600)
        #expect(waiting.remaining(at: now) == 23 * 3_600)
        #expect(waiting.remaining(at: now.addingTimeInterval(24 * 3_600)) == 0)
    }

    // MARK: - Wall times

    @Test func aTimeWithinTheToleranceKeepsTheOneAlreadyThere() {
        let kept = now
        #expect(WallTimeJitter.steadied(now.addingTimeInterval(jitter), after: kept) == kept)
        #expect(WallTimeJitter.steadied(now.addingTimeInterval(-jitter), after: kept) == kept)
    }

    @Test func aTimeThatMovedFurtherIsTaken() {
        let moved = now.addingTimeInterval(WallTimeJitter.tolerance)
        #expect(WallTimeJitter.steadied(moved, after: now) == moved)
        #expect(WallTimeJitter.steadied(now, after: nil) == now)
    }

    /// A slow drift is taken once it adds up, because each time is compared with the one
    /// kept, not with the one sent just before it.
    @Test func aSlowDriftIsTakenOnceItAddsUp() {
        var kept = now
        var sent = now
        for _ in 0..<1_000 {
            sent = sent.addingTimeInterval(jitter)
            kept = WallTimeJitter.steadied(sent, after: kept)
        }
        #expect(abs(kept.timeIntervalSince(sent)) < WallTimeJitter.tolerance)
        #expect(kept != now)
    }

    // MARK: - The session

    @Test func theSameSessionSentAgainComparesEqual() {
        let id = UUID()
        let before = session(id: id, endingIn: 30 * 60)
        let again = session(id: id, endingIn: 30 * 60 + jitter)
        #expect(again != before)
        #expect(again.steadied(after: before) == before)
    }

    @Test func anEarlyEndOrAChangedWallClockIsTaken() {
        let id = UUID()
        let before = session(id: id, endingIn: 30 * 60)
        let endingEarly = session(id: id, endingIn: 10 * 60, isEndingEarly: true)
        #expect(endingEarly.steadied(after: before) == endingEarly)
        // The wall clock was set an hour forward: the daemon's deadline is an hour later on it.
        let clockMoved = session(id: id, endingIn: 30 * 60 + 3_600)
        #expect(clockMoved.steadied(after: before) == clockMoved)
    }

    @Test func aSessionsOwnSitesSurviveSteadying() throws {
        let id = UUID()
        let rules = [try Fixture.rule("x.com"), try Fixture.rule("example.org")]
        let before = StatusPicture.session(id: id, endingAt: now.addingTimeInterval(30 * 60), rules: rules)
        let again = StatusPicture.session(id: id, endingAt: now.addingTimeInterval(30 * 60 + jitter), rules: rules)
        let steadied = again.steadied(after: before)
        #expect(steadied.rules == rules)
        #expect(steadied == before)
    }

    @Test func anotherSessionKeepsNothingOfTheOneBefore() {
        let before = session(id: UUID(), endingIn: 30 * 60)
        let next = session(id: UUID(), endingIn: 30 * 60 + jitter)
        #expect(next.steadied(after: before) == next)
        #expect(next.steadied(after: nil) == next)
    }

    // MARK: - Waiting changes

    @Test func waitingChangesSentAgainCompareEqual() {
        let first = UUID()
        let second = UUID()
        let before = [pending(id: first, dueIn: 23 * 3_600), pending(id: second, dueIn: 6 * 3_600, requestedAgo: nil)]
        let again = [
            pending(id: first, dueIn: 23 * 3_600 + jitter, requestedAgo: 600 - jitter),
            pending(id: second, dueIn: 6 * 3_600 - jitter, requestedAgo: nil),
        ]
        #expect(again != before)
        #expect(PendingChangeStatus.steadied(again, after: before) == before)
    }

    @Test func eachChangeIsMatchedByItsIdentifier() {
        let first = UUID()
        let added = pending(id: UUID(), dueIn: 24 * 3_600 + jitter)
        let before = [pending(id: first, dueIn: 23 * 3_600)]
        // A change queued in front, and the earlier one moved behind it.
        let next = [added, pending(id: first, dueIn: 23 * 3_600 + jitter)]
        #expect(PendingChangeStatus.steadied(next, after: before) == [added, before[0]])
        #expect(PendingChangeStatus.steadied(next, after: []) == next)
    }

    @Test func theChangeAboutAThingIsFoundByItsTarget() throws {
        let removal = PendingChangeStatus(
            id: UUID(), change: .removeRule(rule: try Fixture.rule("x.com"), from: .alwaysOnList),
            takesEffectAt: now
        )
        let switchOff = pending(id: UUID(), dueIn: 60)
        let changes = [removal, switchOff]
        #expect(PendingChangeStatus.waiting(about: .adultPreset, in: changes) == switchOff)
        let site = ChangeTarget.rule(try Fixture.rule("x.com"), .alwaysOnList)
        #expect(PendingChangeStatus.waiting(about: site, in: changes) == removal)
        #expect(PendingChangeStatus.waiting(about: .list(listID: UUID()), in: changes) == nil)
    }

    // MARK: - Opens

    private func opensLimit(id: UUID, used: Int = 1, openEndsIn end: Double?, gapEndsIn gap: Double?) throws
        -> LimitStatus
    {
        StatusPicture.limit(
            DailyLimit(id: id, definition: try Fixture.opensLimit("X", site: "x.com")),
            opens: OpensStatus(
                used: used, openEndTime: end.map { now.addingTimeInterval($0) },
                nextOpenTime: gap.map { now.addingTimeInterval($0) }
            )
        )
    }

    @Test func theTimesOfOpensSentAgainCompareEqual() throws {
        let id = UUID()
        let before = try opensLimit(id: id, openEndsIn: 20 * 60, gapEndsIn: 50 * 60)
        let again = try opensLimit(id: id, openEndsIn: 20 * 60 + jitter, gapEndsIn: 50 * 60 - jitter)
        #expect(again != before)
        #expect(again.steadied(after: before) == before)
        #expect(LimitStatus.steadied([again], after: [before]) == [before])
    }

    @Test func aMovedTimeOfAnOpenIsTaken() throws {
        let id = UUID()
        let before = try opensLimit(id: id, openEndsIn: 20 * 60, gapEndsIn: nil)
        let moved = try opensLimit(id: id, openEndsIn: 20 * 60 + 3_600, gapEndsIn: nil)
        #expect(moved.steadied(after: before) == moved)
        let ended = try opensLimit(id: id, openEndsIn: nil, gapEndsIn: 30 * 60)
        #expect(ended.steadied(after: before) == ended)
        let more = try opensLimit(id: id, used: 2, openEndsIn: 20 * 60 + jitter, gapEndsIn: nil)
        #expect(more.steadied(after: before).opens?.used == 2)
    }

    @Test func opensAreSteadiedOnlyByTheSameLimit() throws {
        let before = try opensLimit(id: UUID(), openEndsIn: 20 * 60, gapEndsIn: nil)
        let other = try opensLimit(id: UUID(), openEndsIn: 20 * 60 + jitter, gapEndsIn: nil)
        #expect(other.steadied(after: before) == other)
        let first = try opensLimit(id: UUID(), openEndsIn: 10 * 60, gapEndsIn: nil)
        let firstAgain = try opensLimit(id: first.id, openEndsIn: 10 * 60 + jitter, gapEndsIn: nil)
        #expect(LimitStatus.steadied([other, firstAgain], after: [first, before]) == [other, first])
        #expect(LimitStatus.steadied([other], after: []) == [other])
    }
}
