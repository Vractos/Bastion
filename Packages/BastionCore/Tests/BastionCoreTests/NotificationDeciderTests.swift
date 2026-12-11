import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Which banners two status pictures in a row call for.
@Suite struct NotificationDeciderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let minute: Double = 60

    private func events(
        after before: StatusPicture?, _ after: StatusPicture, at moment: Date? = nil,
        answering request: DaemonRequest? = nil
    ) -> [NotificationEvent] {
        NotificationDecider.events(after: before?.baseline, in: after.snapshot, now: moment ?? now, answering: request)
    }

    private func youtube(minutes: Int = 30) throws -> DailyLimit {
        DailyLimit(id: youtubeID, definition: try Fixture.youtubeLimit(minutes: minutes))
    }

    private let youtubeID = UUID()

    // MARK: - No baseline

    @Test func theFirstPictureOnlyBecomesTheBaseline() throws {
        var picture = StatusPicture()
        picture.limits = [StatusPicture.limit(try youtube(), used: 30 * minute)]
        #expect(events(after: nil, picture).isEmpty)
        #expect(events(after: nil, StatusPicture()).isEmpty)
    }

    // MARK: - Sessions

    @Test func aSessionThatRunsOutIsAnnouncedOnce() throws {
        let sessionID = UUID()
        var running = StatusPicture()
        running.session = StatusPicture.session(id: sessionID, endingAt: now)
        let over = StatusPicture()

        #expect(events(after: running, over, at: now.addingTimeInterval(1)) == [
            .sessionEnded(sessionID: sessionID, plannedDuration: 50 * minute, endedEarly: false),
        ])
        #expect(events(after: over, over, at: now.addingTimeInterval(2)).isEmpty, "the next picture says nothing more")
    }

    @Test func aSessionEndedEarlyIsAnnouncedAsEndedEarly() {
        let sessionID = UUID()
        var ending = StatusPicture()
        ending.session = StatusPicture.session(
            id: sessionID, planned: 2 * 3_600, endingAt: now, isEndingEarly: true
        )
        #expect(events(after: ending, StatusPicture()) == [
            .sessionEnded(sessionID: sessionID, plannedDuration: 2 * 3_600, endedEarly: true),
        ])
    }

    @Test func aSessionStillRunningSaysNothing() {
        var running = StatusPicture()
        running.session = StatusPicture.session(endingAt: now.addingTimeInterval(600))
        #expect(events(after: running, running).isEmpty)
    }

    @Test func aSessionGoneLongBeforeItsEndSaysNothing() {
        // A development daemon that was reset, or an end-early wait of zero: the person has
        // just ended it themselves.
        var running = StatusPicture()
        running.session = StatusPicture.session(endingAt: now.addingTimeInterval(40 * minute))
        #expect(events(after: running, StatusPicture()).isEmpty)
    }

    @Test(arguments: [
        (-600, true), (-599, true), (0, true), (5, true), (-601, false), (6, false),
    ] as [(Double, Bool)])
    func anEndIsAnnouncedOnlyIfItIsJustReached(endOffset: Double, isAnnounced: Bool) {
        var running = StatusPicture()
        running.session = StatusPicture.session(
            endingAt: now.addingTimeInterval(endOffset)
        )
        #expect(events(after: running, StatusPicture()).count == (isAnnounced ? 1 : 0))
    }

    @Test func aSessionReplacedByTheNextOneIsStillAnnounced() {
        let first = UUID()
        var running = StatusPicture()
        running.session = StatusPicture.session(id: first, endingAt: now)
        var next = StatusPicture()
        next.session = StatusPicture.session(endingAt: now.addingTimeInterval(50 * minute))
        #expect(events(after: running, next) == [
            .sessionEnded(sessionID: first, plannedDuration: 50 * minute, endedEarly: false),
        ])
    }

    // MARK: - Schedules

    @Test func aScheduleWhoseHoursEndSaysNothing() {
        let schedule = Schedule(
            id: UUID(), definition: Fixture.schedule("Work hours", lists: [], on: [.monday], from: 9, to: 17)
        )
        var open = StatusPicture()
        open.schedules = [schedule]
        open.activeScheduleIDs = [schedule.id]
        var closed = open
        closed.activeScheduleIDs = []
        #expect(events(after: open, closed).isEmpty)
        #expect(events(after: closed, open).isEmpty)
    }

    // MARK: - Daily limits

    private func pictures(_ limit: DailyLimit, used: Double...) -> [StatusPicture] {
        used.map { seconds in
            var picture = StatusPicture()
            picture.limits = [StatusPicture.limit(limit, used: seconds)]
            return picture
        }
    }

    @Test func fiveMinutesLeftIsAnnouncedOnceWhenTheMarkIsCrossed() throws {
        let limit = try youtube()
        let steps = pictures(limit, used: 24 * minute + 59, 25 * minute + 1, 26 * minute, 29 * minute)
        #expect(events(after: steps[0], steps[1]) == [.limitAlmostUsed(limit)])
        #expect(events(after: steps[1], steps[2]).isEmpty)
        #expect(events(after: steps[2], steps[3]).isEmpty)
    }

    @Test func exactlyFiveMinutesLeftCounts() throws {
        let limit = try youtube()
        let steps = pictures(limit, used: 24 * minute, 25 * minute)
        #expect(events(after: steps[0], steps[1]) == [.limitAlmostUsed(limit)])
    }

    @Test func aLimitOfFiveMinutesOrLessNeverWarns() throws {
        for minutes in [1, 5] {
            let limit = try youtube(minutes: minutes)
            let steps = pictures(limit, used: 0, 30)
            #expect(events(after: steps[0], steps[1]).isEmpty, "\(minutes) min")
        }
        let six = try youtube(minutes: 6)
        let steps = pictures(six, used: 59, 61)
        #expect(events(after: steps[0], steps[1]) == [.limitAlmostUsed(six)])
    }

    @Test func usedUpIsAnnouncedOnce() throws {
        let limit = try youtube()
        let steps = pictures(limit, used: 29 * minute + 59, 30 * minute, 30 * minute + 1)
        #expect(events(after: steps[0], steps[1]) == [.limitUsedUp(limit)])
        #expect(events(after: steps[1], steps[2]).isEmpty)
    }

    @Test func crossingBothMarksInOneStepIsOnlyUsedUp() throws {
        let limit = try youtube()
        let steps = pictures(limit, used: 20 * minute, 30 * minute)
        #expect(events(after: steps[0], steps[1]) == [.limitUsedUp(limit)])
    }

    @Test func anOpensLimitNeverWarnsNorSaysItIsUsedUp() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com"))
        let steps = pictures(limit, used: 0, 24 * minute, 25 * minute + 1, 30 * minute, 31 * minute)
        for (before, after) in zip(steps, steps.dropFirst()) {
            #expect(events(after: before, after).isEmpty)
        }
        let opens = [4, 5].map { used in
            var picture = StatusPicture()
            picture.limits = [StatusPicture.limit(limit, opens: OpensStatus(used: used, openEndTime: nil, nextOpenTime: nil))]
            return picture
        }
        #expect(opens[1].limits.first?.isUsedUp == true)
        #expect(events(after: opens[0], opens[1]).isEmpty)
    }

    @Test func anEditOfTheLimitNeverFires() throws {
        // Twenty minutes used, then the limit is lowered to 22 minutes, then to 15.
        let thirty = try youtube(minutes: 30)
        let lowered = try youtube(minutes: 22)
        let usedUp = try youtube(minutes: 15)
        var before = StatusPicture()
        before.limits = [StatusPicture.limit(thirty, used: 20 * minute)]
        var low = StatusPicture()
        low.limits = [StatusPicture.limit(lowered, used: 20 * minute)]
        var gone = StatusPicture()
        gone.limits = [StatusPicture.limit(usedUp, used: 20 * minute)]
        #expect(events(after: before, low).isEmpty)
        #expect(events(after: low, gone).isEmpty)
        #expect(events(after: before, gone).isEmpty)
    }

    @Test func aRaisedLimitWarnsAgainAtItsNewMark() throws {
        let thirty = try youtube(minutes: 30)
        let raised = try youtube(minutes: 45)
        var low = StatusPicture()
        low.limits = [StatusPicture.limit(thirty, used: 27 * minute)]
        let steps = pictures(raised, used: 27 * minute, 39 * minute, 41 * minute)
        #expect(events(after: low, steps[0]).isEmpty, "the edit itself says nothing")
        #expect(events(after: steps[0], steps[1]).isEmpty)
        #expect(events(after: steps[1], steps[2]) == [.limitAlmostUsed(raised)])
    }

    @Test func midnightClearsTheMarksSoEachDayWarnsOnce() throws {
        let limit = try youtube()
        let steps = pictures(limit, used: 30 * minute, 0, 24 * minute, 26 * minute, 30 * minute)
        #expect(events(after: steps[0], steps[1]).isEmpty, "the reset says nothing")
        #expect(events(after: steps[1], steps[2]).isEmpty)
        #expect(events(after: steps[2], steps[3]) == [.limitAlmostUsed(limit)])
        #expect(events(after: steps[3], steps[4]) == [.limitUsedUp(limit)])
    }

    @Test func aNewLimitOrAGoneOneSaysNothing() throws {
        let limit = try youtube()
        let none = StatusPicture()
        let usedUp = pictures(limit, used: 30 * minute)[0]
        #expect(events(after: none, usedUp).isEmpty)
        #expect(events(after: usedUp, none).isEmpty)
    }

    @Test func usageThatCannotBeMeasuredNeverNotifies() throws {
        let limit = try youtube()
        var measured = pictures(limit, used: 10 * minute)[0]
        var unmeasured = measured
        unmeasured.isUsageMeasured = false
        #expect(events(after: measured, unmeasured).isEmpty)
        measured.isUsageMeasured = true
        #expect(events(after: unmeasured, measured).isEmpty)
    }

    @Test func eachLimitIsAnnouncedOnItsOwnInTheUsersOrder() throws {
        let video = try youtube()
        let social = DailyLimit(id: UUID(), definition: try Fixture.limit("Social", site: "x.com", minutes: 20))
        let news = DailyLimit(id: UUID(), definition: try Fixture.limit("News", site: "reddit.com", minutes: 10))
        var before = StatusPicture()
        before.limits = [
            StatusPicture.limit(social, used: 19 * minute), StatusPicture.limit(news, used: 1 * minute),
            StatusPicture.limit(video, used: 24 * minute),
        ]
        var after = StatusPicture()
        after.limits = [
            StatusPicture.limit(social, used: 20 * minute), StatusPicture.limit(news, used: 2 * minute),
            StatusPicture.limit(video, used: 25 * minute),
        ]
        #expect(events(after: before, after) == [.limitUsedUp(social), .limitAlmostUsed(video)])
    }

    // MARK: - An open about to end

    private func xOpens(count: Int = 5, minutesEach: Int = 20) throws -> DailyLimit {
        DailyLimit(
            id: youtubeID, definition: try Fixture.opensLimit("X", site: "x.com", count: count, minutesEach: minutesEach)
        )
    }

    /// A picture of an opens limit with `used` opens today and the running one ending at
    /// `end` (none running when `nil`).
    private func opensPicture(_ limit: DailyLimit, used: Int = 1, endingAt end: Date?) -> StatusPicture {
        var picture = StatusPicture()
        let opens = OpensStatus(used: used, openEndTime: end, nextOpenTime: nil)
        picture.limits = [StatusPicture.limit(limit, opens: opens)]
        return picture
    }

    /// The banners due when `after` is looked at `moment`, with the baseline of `before`
    /// taken when it was looked at `lookedAt`.
    private func events(
        after before: StatusPicture, lookedAt: Date, _ after: StatusPicture, at moment: Date
    ) -> [NotificationEvent] {
        NotificationDecider.events(after: before.baseline(at: lookedAt), in: after.snapshot, now: moment)
    }

    @Test func anOpenAboutToEndIsAnnouncedOnceWhenTheMarkIsCrossed() throws {
        let limit = try xOpens()
        let end = now.addingTimeInterval(2 * minute + 1)
        let running = opensPicture(limit, used: 2, endingAt: end)
        #expect(events(after: running, lookedAt: now.addingTimeInterval(-1), running, at: now).isEmpty)
        #expect(events(after: running, lookedAt: now, running, at: now.addingTimeInterval(1)) == [
            .openEnding(limit, opensLeft: 3),
        ])
        #expect(
            events(after: running, lookedAt: now.addingTimeInterval(1), running, at: now.addingTimeInterval(2)).isEmpty,
            "the next picture says nothing more"
        )
        #expect(
            events(after: running, lookedAt: now.addingTimeInterval(1), running, at: end.addingTimeInterval(-1)).isEmpty
        )
    }

    @Test func anOpenFoundWithLessThanTwoMinutesLeftIsAnnounced() throws {
        // The app was away and comes back during the last two minutes: the open still runs.
        let limit = try xOpens()
        let closed = opensPicture(limit, used: 0, endingAt: nil)
        let running = opensPicture(limit, endingAt: now.addingTimeInterval(30))
        #expect(events(after: closed, lookedAt: now.addingTimeInterval(-20 * minute), running, at: now) == [
            .openEnding(limit, opensLeft: 4),
        ])
    }

    @Test func anOpenOfTwoMinutesOrLessNeverWarns() throws {
        for minutesEach in [1, 2] {
            let limit = try xOpens(minutesEach: minutesEach)
            let closed = opensPicture(limit, used: 0, endingAt: nil)
            let started = opensPicture(limit, endingAt: now.addingTimeInterval(Double(minutesEach) * minute))
            #expect(events(after: closed, lookedAt: now, started, at: now).isEmpty, "\(minutesEach) minutes")
            #expect(events(after: closed, lookedAt: now, started, at: now.addingTimeInterval(10)).isEmpty)
        }
    }

    @Test func anEditOfTheOpensLimitNeverFires() throws {
        let limit = try xOpens(count: 5)
        let edited = try xOpens(count: 6)
        let end = now.addingTimeInterval(1 * minute)
        let before = opensPicture(limit, endingAt: end)
        let after = opensPicture(edited, endingAt: end)
        #expect(events(after: before, lookedAt: now.addingTimeInterval(-5 * minute), after, at: now).isEmpty)
    }

    @Test func anOpenThatEndedWhileTheAppWasAwaySaysNothing() throws {
        let limit = try xOpens()
        let running = opensPicture(limit, endingAt: now.addingTimeInterval(3 * minute))
        let over = opensPicture(limit, endingAt: nil)
        #expect(events(after: running, lookedAt: now, over, at: now.addingTimeInterval(4 * minute)).isEmpty)
        #expect(events(after: running, lookedAt: now, over, at: now.addingTimeInterval(2 * minute)).isEmpty)
    }

    @Test func theFirstPictureWithAnOpenEndingOnlyBecomesTheBaseline() throws {
        let running = opensPicture(try xOpens(), endingAt: now.addingTimeInterval(1 * minute))
        #expect(NotificationDecider.events(after: nil, in: running.snapshot, now: now).isEmpty)
    }

    @Test func theLastOpenSaysNoneIsLeft() throws {
        let limit = try xOpens(count: 3)
        let closed = opensPicture(limit, used: 2, endingAt: nil)
        let last = opensPicture(limit, used: 3, endingAt: now.addingTimeInterval(1 * minute))
        #expect(events(after: closed, lookedAt: now, last, at: now) == [.openEnding(limit, opensLeft: 0)])
    }

    @Test func aBaselineSavedBeforeTheOpenMarkReadsAsNotEnding() throws {
        let limit = try xOpens()
        let running = opensPicture(limit, endingAt: now.addingTimeInterval(1 * minute))
        let saved = try BastionJSON.makeEncoder().encode(running.baseline(at: now))
        var json = try #require(try JSONSerialization.jsonObject(with: saved) as? [String: Any])
        let limits = try #require(json["limits"] as? [[String: Any]])
        #expect(limits.allSatisfy { $0["isOpenEnding"] != nil })
        json["limits"] = limits.map { mark in mark.filter { $0.key != "isOpenEnding" } }
        let old = try BastionJSON.makeDecoder().decode(
            NotificationBaseline.self, from: try JSONSerialization.data(withJSONObject: json)
        )
        #expect(old.limits.first?.isOpenEnding == nil)
        #expect(NotificationDecider.events(after: old, in: running.snapshot, now: now) == [
            .openEnding(limit, opensLeft: 4),
        ])
    }

    // MARK: - Waiting changes

    private let socialID = UUID()

    private func social() -> BlockList {
        BlockList(id: socialID, name: "Social", rules: [])
    }

    private func waiting(_ change: Change, id: UUID = UUID(), dueIn seconds: Double = 1) -> StatusPicture {
        var picture = StatusPicture()
        picture.lists = [social()]
        picture.pendingChanges = [StatusPicture.pending(
            id: id, change, dueAt: now.addingTimeInterval(seconds),
            requestedAt: now.addingTimeInterval(seconds - 86_400)
        )]
        return picture
    }

    private func done(keepingSocial: Bool = true) -> StatusPicture {
        var picture = StatusPicture()
        picture.lists = keepingSocial ? [social()] : []
        return picture
    }

    @Test func aChangeGoneAtItsDueTimeTookEffect() throws {
        let pendingID = UUID()
        let change = Change.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: socialID))
        let before = waiting(change, id: pendingID, dueIn: 0)
        #expect(events(after: before, done(), at: now.addingTimeInterval(1)) == [
            .changeTookEffect(pendingID: pendingID, change: change, requestedAt: now.addingTimeInterval(-86_400)),
        ])
        #expect(events(after: done(), done(), at: now.addingTimeInterval(2)).isEmpty)
    }

    @Test func aChangeWithoutARequestTimeStillTakesEffect() {
        let pendingID = UUID()
        var before = StatusPicture()
        before.pendingChanges = [StatusPicture.pending(
            id: pendingID, .setAdultPreset(enabled: false), dueAt: now, requestedAt: nil
        )]
        #expect(events(after: before, StatusPicture()) == [
            .changeTookEffect(pendingID: pendingID, change: .setAdultPreset(enabled: false), requestedAt: nil),
        ])
    }

    @Test func aChangeCancelledBeforeItsTimeSaysNothing() {
        let before = waiting(.setLooseningCooldown(seconds: 3_600), dueIn: 3 * 3_600)
        #expect(events(after: before, done()).isEmpty)
    }

    @Test func aChangeStillWaitingSaysNothing() {
        let pendingID = UUID()
        let before = waiting(.setEndEarlyWait(seconds: 0), id: pendingID, dueIn: 60)
        #expect(events(after: before, waiting(.setEndEarlyWait(seconds: 0), id: pendingID, dueIn: 59)).isEmpty)
    }

    /// Narrower than for a session: a change that leaves a few seconds early was cancelled.
    @Test(arguments: [(2, true), (3, false), (5, false), (-600, true), (-601, false)] as [(Double, Bool)])
    func aChangeIsAnnouncedOnlyIfItIsJustDue(dueIn seconds: Double, isAnnounced: Bool) {
        let before = waiting(.setAdultPreset(enabled: false), dueIn: seconds)
        #expect(events(after: before, done()).count == (isAnnounced ? 1 : 0))
    }

    @Test func aChangeCancelledAtTheLastMomentSaysNothing() throws {
        // Due at `now`; the person clicks Cancel, or adds the site back, a moment before.
        let pendingID = UUID()
        let rule = try Fixture.rule("x.com")
        let removal = Change.removeRule(rule: rule, from: .list(listID: socialID))
        let before = waiting(removal, id: pendingID, dueIn: 0)
        let moment = now.addingTimeInterval(-1)
        #expect(events(after: before, done(), at: moment, answering: .cancelPendingChange(id: pendingID)).isEmpty)
        #expect(events(
            after: before, done(), at: moment,
            answering: .submit(change: .addRule(rule: rule, to: .list(listID: socialID)))
        ).isEmpty)
        #expect(events(
            after: before, done(), at: moment,
            answering: .submit(
                change: .addRules(rules: [try Fixture.rule("reddit.com"), rule], to: .list(listID: socialID))
            )
        ).isEmpty, "adding it back with other sites withdraws it too")
        #expect(events(
            after: before, done(), at: moment, answering: .reportUsage(limitIDs: [], measurement: .measuring)
        ).count == 1)
        #expect(
            events(after: before, done(), at: moment, answering: .cancelPendingChange(id: UUID())).count == 1,
            "cancelling another change is not this one"
        )
        #expect(events(
            after: before, done(), at: moment,
            answering: .startSessionWithSites(
                listIDs: [socialID], rules: [rule], duration: 25 * minute, strictness: .normal
            )
        ).count == 1, "a session on the site takes no waiting change out")
        #expect(events(
            after: before, done(), at: moment, answering: .startOpen(limitID: UUID())
        ).count == 1, "an open takes no waiting change out")
    }

    @Test func aChangeThatCameDueBeforeItsListWasDeletedTookEffect() throws {
        // Both came due while the Mac was asleep: the site's removal first, then the list's
        // deletion. The daemon applies them in that order.
        let removalID = UUID()
        let deletionID = UUID()
        let removal = Change.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: socialID))
        func before(removalDue: Double, deletionDue: Double) -> StatusPicture {
            var picture = StatusPicture()
            picture.lists = [social()]
            picture.pendingChanges = [
                StatusPicture.pending(
                    id: removalID, removal, dueAt: now.addingTimeInterval(removalDue), requestedAt: nil
                ),
                StatusPicture.pending(
                    id: deletionID, .deleteList(listID: socialID), dueAt: now.addingTimeInterval(deletionDue),
                    requestedAt: nil
                ),
            ]
            return picture
        }
        let woken = now.addingTimeInterval(5 * minute)
        #expect(events(after: before(removalDue: 0, deletionDue: 60), done(keepingSocial: false), at: woken) == [
            .changeTookEffect(pendingID: removalID, change: removal, requestedAt: nil),
            .changeTookEffect(pendingID: deletionID, change: .deleteList(listID: socialID), requestedAt: nil),
        ])
        #expect(events(after: before(removalDue: 0, deletionDue: 0), done(keepingSocial: false), at: woken).count == 2,
                "same time: queue order")
        #expect(
            events(after: before(removalDue: 60, deletionDue: 0), done(keepingSocial: false), at: woken) == [
                .changeTookEffect(pendingID: deletionID, change: .deleteList(listID: socialID), requestedAt: nil),
            ],
            "the list went first, so the removal was dropped"
        )
    }

    @Test func aChangeWhoseListIsGoneWasDroppedAndSaysNothing() throws {
        let rule = try Fixture.rule("x.com")
        let limitID = UUID()
        let dropped: [Change] = [
            .removeRule(rule: rule, from: .list(listID: socialID)),
            .renameList(listID: socialID, name: "Fun"),
            .updateLimit(limitID: limitID, definition: Fixture.limit("Social", list: socialID, minutes: 40)),
        ]
        for change in dropped {
            #expect(events(after: waiting(change, dueIn: 0), done(keepingSocial: false)).isEmpty, "\(change)")
        }
    }

    @Test func aQueuedMixedEditWhoseListIsGoneWasDroppedAndSaysNothing() throws {
        let limitID = UUID()
        let old = DailyLimit(
            id: limitID,
            definition: try Fixture.limit("Mixed", lists: [socialID], sites: ["x.com", "reddit.com"], minutes: 30)
        )
        let edit = Change.updateLimit(
            limitID: limitID, definition: try Fixture.limit("Mixed", lists: [socialID], sites: ["x.com"], minutes: 30)
        )
        var withoutList = done(keepingSocial: false)
        withoutList.limits = [StatusPicture.limit(old, used: 0)]
        #expect(events(after: waiting(edit, dueIn: 0), withoutList).isEmpty, "the daemon drops it whole")
        var withList = done()
        withList.limits = [StatusPicture.limit(old, used: 0)]
        #expect(events(after: waiting(edit, dueIn: 0), withList).map(\.kind) == [.changeTookEffect])
    }

    @Test func aChangeWhoseScheduleOrLimitIsGoneWasDroppedAndSaysNothing() throws {
        let schedule = Fixture.schedule("Work hours", lists: [socialID], on: [.monday], from: 10, to: 16)
        let limit = try Fixture.limit("YouTube", site: "youtube.com", minutes: 45)
        for change: Change in [
            .updateSchedule(scheduleID: UUID(), definition: schedule), .updateLimit(limitID: UUID(), definition: limit),
        ] {
            #expect(events(after: waiting(change, dueIn: 0), done()).isEmpty, "\(change)")
        }
    }

    @Test func aDeletionTookEffectEvenThoughItsThingIsGone() throws {
        let deletions: [Change] = [
            .deleteList(listID: socialID), .deleteSchedule(scheduleID: UUID()), .deleteLimit(limitID: UUID()),
        ]
        for change in deletions {
            #expect(
                events(after: waiting(change, dueIn: 0), done(keepingSocial: false)).map(\.kind) == [.changeTookEffect]
            )
        }
    }

    @Test func anEditOfAThingThatIsStillThereTookEffect() throws {
        let scheduleID = UUID()
        let limitID = UUID()
        let definition = Fixture.schedule("Work hours", lists: [socialID], on: [.monday], from: 10, to: 16)
        let limit = Fixture.limit("Social", list: socialID, minutes: 40)
        var after = done()
        after.schedules = [Schedule(id: scheduleID, definition: definition)]
        after.limits = [StatusPicture.limit(DailyLimit(id: limitID, definition: limit), used: 0)]
        for change: Change in [
            .updateSchedule(scheduleID: scheduleID, definition: definition),
            .updateLimit(limitID: limitID, definition: limit),
            .addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList),
        ] {
            #expect(events(after: waiting(change, dueIn: 0), after).map(\.kind) == [.changeTookEffect], "\(change)")
        }
    }

    @Test func theBaselineKeepsTheNamesAChangeNeeds() throws {
        let scheduleID = UUID()
        let limitID = UUID()
        let videoID = UUID()
        var picture = StatusPicture()
        picture.lists = [social(), BlockList(id: videoID, name: "Video")]
        picture.schedules = [Schedule(
            id: scheduleID,
            definition: Fixture.schedule("Work hours", lists: [socialID], on: [.monday], from: 9, to: 17)
        )]
        picture.limits = [StatusPicture.limit(
            DailyLimit(id: limitID, definition: Fixture.limit("Social", list: socialID, minutes: 20)), used: 0
        )]
        picture.pendingChanges = [
            StatusPicture.pending(.deleteList(listID: socialID), dueAt: now, requestedAt: nil),
            StatusPicture.pending(.deleteSchedule(scheduleID: scheduleID), dueAt: now, requestedAt: nil),
            StatusPicture.pending(
                .updateLimit(limitID: limitID, definition: Fixture.limit("Social", list: videoID, minutes: 30)),
                dueAt: now, requestedAt: nil
            ),
        ]
        #expect(picture.baseline.names == [
            socialID: "Social", scheduleID: "Work hours", limitID: "Social", videoID: "Video",
        ])

        picture.pendingChanges = []
        #expect(picture.baseline.names.isEmpty, "only what a waiting change names is kept")
    }

    // MARK: - Together

    @Test func everythingAtOnceComesOutInAFixedOrder() throws {
        let sessionID = UUID()
        let limit = try youtube()
        let first = UUID()
        let second = UUID()
        var before = StatusPicture()
        before.session = StatusPicture.session(id: sessionID, endingAt: now)
        before.limits = [StatusPicture.limit(limit, used: 29 * minute)]
        before.pendingChanges = [
            StatusPicture.pending(id: first, .setAdultPreset(enabled: false), dueAt: now, requestedAt: nil),
            StatusPicture.pending(
                id: second, .setEndEarlyWait(seconds: 0), dueAt: now.addingTimeInterval(-1), requestedAt: nil
            ),
        ]
        var after = StatusPicture()
        after.limits = [StatusPicture.limit(limit, used: 30 * minute)]

        #expect(events(after: before, after) == [
            .sessionEnded(sessionID: sessionID, plannedDuration: 50 * minute, endedEarly: false),
            .limitUsedUp(limit),
            .changeTookEffect(pendingID: first, change: .setAdultPreset(enabled: false), requestedAt: nil),
            .changeTookEffect(pendingID: second, change: .setEndEarlyWait(seconds: 0), requestedAt: nil),
        ])
    }

    // MARK: - The baseline across ticks and restarts

    @Test func twoPicturesASecondApartGiveTheSameBaseline() throws {
        let sessionID = UUID()
        let pendingID = UUID()
        let limit = try youtube()
        // The daemon works the wall times out again each second; they drift in the last
        // decimals.
        func picture(at moment: Date, drift: Double, used: Double) -> StatusPicture {
            var picture = StatusPicture()
            picture.session = StatusPicture.session(
                id: sessionID, endingAt: now.addingTimeInterval(1_200 + drift)
            )
            picture.pendingChanges = [StatusPicture.pending(
                id: pendingID, .setAdultPreset(enabled: false), dueAt: now.addingTimeInterval(7_200 + drift),
                requestedAt: now.addingTimeInterval(-3_600 + drift)
            )]
            picture.limits = [StatusPicture.limit(limit, used: used)]
            return picture
        }
        let first = picture(at: now, drift: 0.000_3, used: 10 * minute)
        let second = picture(at: now.addingTimeInterval(1), drift: -0.000_2, used: 10 * minute + 1)
        #expect(first.snapshot != second.snapshot)
        #expect(first.baseline == second.baseline)
    }

    @Test func aBaselineSavedAndLoadedAgainRepeatsNothing() throws {
        let limit = try youtube()
        var before = StatusPicture()
        before.session = StatusPicture.session(endingAt: now)
        before.limits = [StatusPicture.limit(limit, used: 24 * minute)]
        before.pendingChanges = [StatusPicture.pending(
            .setAdultPreset(enabled: false), dueAt: now, requestedAt: now.addingTimeInterval(-3_600)
        )]
        var after = StatusPicture()
        after.limits = [StatusPicture.limit(limit, used: 26 * minute)]
        #expect(events(after: before, after).count == 3)

        // The app saves the new baseline before it posts. After a restart, the first picture
        // is compared with what was saved.
        let saved = try Fixture.roundTripped(after.baseline)
        #expect(saved == after.baseline)
        #expect(NotificationDecider.events(after: saved, in: after.snapshot, now: now.addingTimeInterval(30)).isEmpty)
    }

    @Test func whatHappenedWhileTheAppWasNotRunningIsAnnouncedOnlyIfRecent() throws {
        var before = StatusPicture()
        before.session = StatusPicture.session(endingAt: now)
        let saved = try Fixture.roundTripped(before.baseline)
        let afterRestart = StatusPicture().snapshot
        #expect(NotificationDecider.events(
            after: saved, in: afterRestart, now: now.addingTimeInterval(3 * minute)
        ).count == 1)
        #expect(
            NotificationDecider.events(after: saved, in: afterRestart, now: now.addingTimeInterval(2 * 3_600)).isEmpty
        )
    }

    // MARK: - Events and kinds

    @Test func eachEventHasItsKindAndAStableIdentifier() throws {
        let id = try #require(UUID(uuidString: "0B6F1C3E-2D7A-4B8E-9F10-112233445566"))
        let limit = DailyLimit(id: id, definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30))
        let cases: [(NotificationEvent, NotificationKind, String)] = [
            (
                .sessionEnded(sessionID: id, plannedDuration: 60, endedEarly: false), .sessionEnded,
                "session-ended.\(id.uuidString)"
            ),
            (.limitAlmostUsed(limit), .limitAlmostUsed, "limit-low.\(id.uuidString)"),
            (.limitUsedUp(limit), .limitUsedUp, "limit-used-up.\(id.uuidString)"),
            (.openEnding(limit, opensLeft: 2), .limitAlmostUsed, "open-ending.\(id.uuidString)"),
            (
                .changeTookEffect(pendingID: id, change: .addList(name: "Social"), requestedAt: nil), .changeTookEffect,
                "change.\(id.uuidString)"
            ),
            (.passBack(left: 1, perWeek: 1), .passBack, "pass-back"),
        ]
        for (event, kind, identifier) in cases {
            #expect(event.kind == kind)
            #expect(event.identifier == identifier)
        }
        #expect(Set(cases.map(\.1)) == Set(NotificationKind.allCases), "every kind is covered")
        #expect(Set(cases.map(\.2)).count == cases.count, "no two events share an identifier")
    }

    @Test func onlyUsedUpAndPassesStartSwitchedOff() {
        #expect(NotificationKind.allCases.filter { !$0.isOnByDefault } == [.limitUsedUp, .passBack])
        #expect(NotificationKind.allCases.map(\.rawValue) == [
            "sessionEnded", "limitAlmostUsed", "limitUsedUp", "changeTookEffect", "passBack",
        ])
    }
}
