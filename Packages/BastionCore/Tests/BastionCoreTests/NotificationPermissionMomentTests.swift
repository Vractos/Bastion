import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Which answered requests are the moment to ask for permission to show banners.
@Suite struct NotificationPermissionMomentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func kind(after request: DaemonRequest, _ answer: StatusPicture) -> NotificationKind? {
        NotificationPermissionMoment.kind(after: request, answeredWith: answer.snapshot)
    }

    private var startSession: DaemonRequest {
        .startSession(listIDs: [UUID()], duration: 25 * 60, strictness: .normal)
    }

    @Test func aStartedSessionAsksForTheSessionBanner() {
        var running = StatusPicture()
        running.session = StatusPicture.session(endingAt: now.addingTimeInterval(25 * 60))
        #expect(kind(after: startSession, running) == .sessionEnded)
    }

    @Test func aStartThatLeftNoSessionAsksNothing() {
        #expect(kind(after: startSession, StatusPicture()) == nil)
    }

    @Test func aSessionWithSitesOfItsOwnAsksLikeAnyOther() throws {
        let start = DaemonRequest.startSessionWithSites(
            listIDs: [], rules: [try Fixture.rule("x.com")], duration: 25 * 60, strictness: .locked
        )
        var running = StatusPicture()
        running.session = StatusPicture.session(endingAt: now.addingTimeInterval(25 * 60))
        #expect(kind(after: start, running) == .sessionEnded)
        #expect(kind(after: start, StatusPicture()) == nil)
    }

    @Test func aQueuedChangeAsksForTheChangeBanner() throws {
        let listID = UUID()
        let change = Change.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: listID))
        var waiting = StatusPicture()
        waiting.pendingChanges = [
            StatusPicture.pending(change, dueAt: now.addingTimeInterval(86_400), requestedAt: now),
        ]
        #expect(kind(after: .submit(change: change), waiting) == .changeTookEffect)
    }

    @Test func aChangeAppliedAtOnceAsksNothing() throws {
        let change = Change.addRule(rule: try Fixture.rule("reddit.com"), to: .alwaysOnList)
        #expect(kind(after: .submit(change: change), StatusPicture()) == nil)
    }

    /// Another change waiting in the queue is not this one: the submit may only have
    /// withdrawn its own earlier request.
    @Test func onlyTheSubmittedChangeCounts() throws {
        let other = Change.setAdultPreset(enabled: false)
        var waiting = StatusPicture()
        waiting.pendingChanges = [
            StatusPicture.pending(other, dueAt: now.addingTimeInterval(86_400), requestedAt: now),
        ]
        #expect(kind(after: .submit(change: .setLooseningCooldown(seconds: 3_600)), waiting) == nil)
    }

    @Test func aStartedOpenAsksForTheLimitBanner() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com"))
        let start = DaemonRequest.startOpen(limitID: limit.id)
        let open = OpensStatus(used: 1, openEndTime: now.addingTimeInterval(1_200), nextOpenTime: nil)
        var running = StatusPicture()
        running.limits = [StatusPicture.limit(limit, opens: open)]
        #expect(kind(after: start, running) == .limitAlmostUsed)

        let none = OpensStatus(used: 0, openEndTime: nil, nextOpenTime: nil)
        var notRunning = StatusPicture()
        notRunning.limits = [StatusPicture.limit(limit, opens: none)]
        #expect(kind(after: start, notRunning) == nil)
        #expect(kind(after: start, StatusPicture()) == nil, "the limit is gone")
    }

    @Test func otherRequestsNeverAsk() {
        var busy = StatusPicture()
        busy.session = StatusPicture.session(endingAt: now.addingTimeInterval(600))
        busy.pendingChanges = [
            StatusPicture.pending(
                .setAdultPreset(enabled: false), dueAt: now.addingTimeInterval(600), requestedAt: nil
            ),
        ]
        let requests: [DaemonRequest] = [
            .status, .cancelPendingChange(id: UUID()), .requestSessionEnd, .cancelSessionEndRequest,
            .reportUsage(limitIDs: [], measurement: .measuring),
        ]
        for request in requests {
            #expect(kind(after: request, busy) == nil)
        }
    }
}
