import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Whether a shield already in a tab still says what one built now would say.
@Suite struct ShieldQueryCurrentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let page = "https://x.com/home"
    private let limitID = UUID()

    private func built(
        _ reason: BlockReason, end: Date? = nil, opens: ShieldOpens? = nil, limitMinutes: Int? = nil,
        appearance: ShieldAppearance = ShieldAppearance(accent: .amber, message: nil),
        clock: ShieldClock = .twentyFourHour
    ) throws -> [URLQueryItem] {
        ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: reason, countdownEnd: end, clock: clock, scheduleName: nil,
            limitMinutes: limitMinutes, opens: opens, returnURL: page, appearance: appearance, now: now
        )
    }

    private func opens(_ availability: OpenAvailability, left: Int = 2, token: String = "a") throws -> ShieldOpens {
        let openToken: OpenToken = try #require(OpenToken(text: String(repeating: token, count: 32)))
        return ShieldOpens(
            limitID: limitID, availability: availability, opensLeft: left, count: 3, minutesEach: 10, gapMinutes: 45,
            token: openToken, linkScheme: "bastion"
        )
    }

    @Test func aShieldIsCurrentForTheSameBlockWhateverItsLookAndClock() throws {
        let reason = BlockReason.dailyLimit(limitID: limitID)
        let message: ShieldMessage = try #require(ShieldMessage("Later."))
        let shown = try built(
            reason, limitMinutes: 30, appearance: ShieldAppearance(accent: .rose, message: message), clock: .twelveHour
        )
        // Built first: `built` is an autoclosure, which cannot throw.
        let same = try built(reason, limitMinutes: 30)
        let other = try built(reason, limitMinutes: 45)
        #expect(ShieldQuery.isCurrent(shown: shown, for: reason, built: same))
        #expect(!ShieldQuery.isCurrent(shown: shown, for: reason, built: other))
    }

    @Test func anotherReasonIsNotCurrent() throws {
        let shown = try built(.usageUnmeasured(limitID: limitID))
        let reason = BlockReason.dailyLimit(limitID: limitID)
        let current = try built(reason)
        #expect(!ShieldQuery.isCurrent(shown: shown, for: reason, built: current))
    }

    @Test func aCountdownIsComparedByItsReasonAloneAndAcceptsTheAlwaysBlockedWording() throws {
        let session = BlockReason.session(sessionID: UUID(), listID: UUID())
        let running = try built(session, end: now.addingTimeInterval(600))
        let extended = try built(session, end: now.addingTimeInterval(1_200))
        let ended = try built(session, end: now)
        #expect(ShieldQuery.isCurrent(shown: running, for: session, built: extended))
        #expect(ShieldQuery.isCurrent(shown: running, for: session, built: ended))
        #expect(ShieldQuery.isCurrent(shown: ended, for: session, built: running))
        let schedule = BlockReason.schedule(scheduleID: UUID(), listID: UUID())
        let scheduled = try built(schedule, end: now.addingTimeInterval(600))
        #expect(!ShieldQuery.isCurrent(shown: running, for: schedule, built: scheduled))
    }

    @Test func anOpensShieldIsCurrentOnlyWhileItsStateCountsAndTokenAreTheSame() throws {
        let reason = BlockReason.opensLimit(limitID: limitID)
        let ready = try built(reason, opens: try opens(.available))
        let same = try built(reason, opens: try opens(.available))
        #expect(ShieldQuery.isCurrent(shown: ready, for: reason, built: same))
        let changes = [
            try built(reason, opens: try opens(.noneLeft, left: 0)),
            try built(reason, opens: try opens(.available, left: 1)),
            try built(reason, opens: try opens(.available, token: "b")),
            try built(reason, opens: try opens(.blockedElsewhere)),
            try built(reason, opens: try opens(.waitingForGap(until: now.addingTimeInterval(600)))),
        ]
        for change in changes {
            #expect(!ShieldQuery.isCurrent(shown: ready, for: reason, built: change))
        }
    }

    @Test func theGapsEndIsNotComparedSoAStatusAMomentLaterKeepsTheShield() throws {
        let reason = BlockReason.opensLimit(limitID: limitID)
        let shown = try built(reason, opens: try opens(.waitingForGap(until: now.addingTimeInterval(600))))
        let later = try built(reason, opens: try opens(.waitingForGap(until: now.addingTimeInterval(600.6))))
        #expect(ShieldQuery.isCurrent(shown: shown, for: reason, built: later))
    }
}
