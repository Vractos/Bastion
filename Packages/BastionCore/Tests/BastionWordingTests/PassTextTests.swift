import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// The words for emergency passes. The context's moment is a Thursday at 10:00 UTC.
@Suite struct PassTextTests {
    private func passes(left: Int, back: Date? = nil) -> EmergencyPassStatus {
        EmergencyPassStatus(perWeek: 1, left: left, nextBackTime: back, liftedLimitIDs: [], liftedScheduleIDs: [])
    }

    @Test func howManyAreLeft() throws {
        let context = try FixedContext.british()
        #expect(PassText.left(passes(left: 1), in: context) == "1 of 1 left this week")
        #expect(PassText.left(.off, in: context) == "Off")
    }

    @Test func whenNoneIsLeftItSaysWhenOneComesBack() throws {
        let context = try FixedContext.british()
        #expect(PassText.left(passes(left: 0, back: try Fixture.date("2026-11-20T14:05:00Z")), in: context)
            == "None left · one comes back tomorrow at 14:05")
        #expect(PassText.left(passes(left: 0, back: try Fixture.date("2026-11-24T14:05:00Z")), in: context)
            == "None left · one comes back on Tuesday at 14:05")
    }

    @Test func whatAPassDoes() throws {
        let context = try FixedContext.british()
        #expect(PassText.sessionEffect(endingAt: try Fixture.date("2026-11-19T10:38:00Z"), in: context)
            == "Ends now, 38 minutes early.")
        #expect(PassText.sessionEffect(endingAt: try Fixture.date("2026-11-19T10:00:30Z"), in: context)
            == "Ends now, 1 minute early.")
        let workHours = Fixture.schedule("Work hours", lists: [], on: Weekday.workdays, from: 9, to: 18)
        #expect(PassText.scheduleEffect(of: workHours, in: context)
            == "Off until this window ends at 18:00. It blocks again next time.")
    }

    @Test func theSheetsSessionRowAndLede() throws {
        let context = try FixedContext.british()
        #expect(PassText.sessionTitle(.locked) == "Locked session")
        #expect(PassText.sessionTitle(.normal) == "Session")
        #expect(PassText.sessionDetail(endingAt: try Fixture.date("2026-11-19T15:32:00Z"), in: context) == "Ends at 15:32")
        #expect(PassText.sheetLede(passes(left: 1)) == "1 of 1 left this week. A pass comes back 7 days after it’s used.")
    }

    @Test func refusals() {
        #expect(PolicyError.emergencyPassesOff.message == "Emergency passes are off. Turn them on in Settings.")
        #expect(PolicyError.noEmergencyPassLeft.message == "Every emergency pass of this week is used.")
    }

    @Test func theChangeInTheQueueAndInItsBanner() throws {
        let change = Change.setEmergencyPasses(perWeek: 2)
        #expect(change.summary(lists: [], schedules: [], limits: [], in: try FixedContext.british())
            == "Allow 2 emergency passes a week")
        #expect(Change.setEmergencyPasses(perWeek: 1).summary(lists: [], schedules: [], limits: [])
            == "Allow 1 emergency pass a week")
        #expect(Change.setEmergencyPasses(perWeek: 0).summary(lists: [], schedules: [], limits: [])
            == "Turn emergency passes off")
    }
}

/// How a limit an emergency pass lifted reads on Limits and on Now.
@Suite struct LiftedLimitTextTests {
    @Test func aLiftedLimitSaysSoWhateverItsUsage() {
        let limit = DailyLimit(
            id: UUID(), definition: LimitDefinition(name: "X", subject: .list(listID: UUID()), minutesPerDay: 30)
        )
        let lifted = LimitStatus(limit: limit, usedSeconds: 1_800, isUsedUp: true, liftedByPass: true)
        #expect(LimitText.state(of: lifted, isUsageMeasured: false) == "Pass · no limit today")
        #expect(LimitText.brief(of: lifted, isUsageMeasured: true) == "No limit today")
    }
}
