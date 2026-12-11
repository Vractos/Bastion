import BastionCore
import Foundation
import Testing

/// The one rule for whether a pass can be used, which the daemon and the pass sheet share.
@Suite struct EmergencyPassAvailabilityTests {
    private let sessionID = UUID()
    private let limitID = UUID()
    private let scheduleID = UUID()

    private func passes(perWeek: Int = 1, left: Int = 1, limits: Set<UUID> = [], schedules: Set<UUID> = []) -> EmergencyPassStatus {
        EmergencyPassStatus(
            perWeek: perWeek, left: left, nextBackTime: nil, liftedLimitIDs: limits, liftedScheduleIDs: schedules
        )
    }

    private func availability(_ target: EmergencyPassTarget, _ passes: EmergencyPassStatus) -> EmergencyPassAvailability {
        EmergencyPassAvailability.of(
            target, passes: passes, sessionID: sessionID, limitIDs: [limitID], activeScheduleIDs: [scheduleID]
        )
    }

    @Test func eachRunningTargetCanTakeAPass() {
        #expect(availability(.session(sessionID: sessionID), passes()) == .available)
        #expect(availability(.limit(limitID: limitID), passes()) == .available)
        #expect(availability(.schedule(scheduleID: scheduleID), passes()) == .available)
    }

    @Test func offComesBeforeEverythingElse() {
        #expect(availability(.session(sessionID: UUID()), passes(perWeek: 0, left: 0)) == .off)
        #expect(EmergencyPassAvailability.off.refusal == .emergencyPassesOff)
    }

    @Test func noneLeft() {
        #expect(availability(.limit(limitID: limitID), passes(left: 0)) == .noneLeft)
        #expect(EmergencyPassAvailability.noneLeft.refusal == .noEmergencyPassLeft)
    }

    @Test func aTargetThatIsNotRunningHasNothingToLift() {
        #expect(availability(.session(sessionID: UUID()), passes()) == .nothingToLift)
        #expect(availability(.limit(limitID: UUID()), passes()) == .nothingToLift)
        #expect(availability(.schedule(scheduleID: UUID()), passes()) == .nothingToLift)
        #expect(EmergencyPassAvailability.nothingToLift.refusal == .nothingToLift)
    }

    @Test func aLiftedTargetCannotBeLiftedAgain() {
        #expect(availability(.limit(limitID: limitID), passes(limits: [limitID])) == .alreadyLifted)
        #expect(availability(.schedule(scheduleID: scheduleID), passes(schedules: [scheduleID])) == .alreadyLifted)
        #expect(EmergencyPassAvailability.alreadyLifted.refusal == .nothingToChange)
        #expect(EmergencyPassAvailability.available.refusal == nil)
    }

    @Test func aLiftedLimitBlocksNothingInTheAppsRuleToo() {
        let limit = DailyLimit(
            id: limitID, definition: LimitDefinition(name: "X", subject: .list(listID: UUID()), minutesPerDay: 30)
        )
        let used = LimitStatus(limit: limit, usedSeconds: 1_800, isUsedUp: true)
        #expect(used.blockReason(isUsageMeasured: true) != nil)
        let lifted = LimitStatus(limit: limit, usedSeconds: 1_800, isUsedUp: true, liftedByPass: true)
        #expect(lifted.blockReason(isUsageMeasured: false) == nil)
    }

    @Test func theSheetListsWhatCanBeLiftedInOrder() {
        let otherLimit = UUID()
        let targets = EmergencyPassAvailability.targets(
            passes: passes(limits: [limitID]), sessionID: sessionID, limitIDs: [otherLimit, limitID],
            activeScheduleIDs: [scheduleID]
        )
        #expect(targets == [.session(sessionID: sessionID), .schedule(scheduleID: scheduleID), .limit(limitID: otherLimit)])
        #expect(EmergencyPassAvailability.targets(
            passes: passes(left: 0), sessionID: sessionID, limitIDs: [limitID], activeScheduleIDs: []
        ).isEmpty)
    }

    @Test func theChangeIsAboutThePassesAlone() {
        #expect(Change.setEmergencyPasses(perWeek: 2).target == .emergencyPasses)
        #expect(Change.setEmergencyPasses(perWeek: 0).target.overlaps(.emergencyPasses))
    }
}

/// The app keeps steadied copies of the snapshot's parts; a lift must survive that.
@Suite struct EmergencyPassSteadyingTests {
    @Test func aSteadiedLimitStatusKeepsItsLift() {
        let limit = DailyLimit(
            id: UUID(),
            definition: LimitDefinition(
                name: "X", subject: .list(listID: UUID()), minutesPerDay: 30,
                allowance: .opens(count: 3, minutesEach: 10, gapMinutes: 0)
            )
        )
        let opens = OpensStatus(used: 3, openEndTime: nil, nextOpenTime: nil)
        let earlier = LimitStatus(limit: limit, usedSeconds: 0, isUsedUp: true, opens: opens)
        let lifted = LimitStatus(limit: limit, usedSeconds: 0, isUsedUp: true, opens: opens, liftedByPass: true)
        #expect(lifted.steadied(after: earlier).isLiftedByPass)
    }

    @Test func theTimeAPassComesBackIsSteadied() {
        let back = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let first = EmergencyPassStatus(perWeek: 1, left: 0, nextBackTime: back, liftedLimitIDs: [], liftedScheduleIDs: [])
        let jittered = EmergencyPassStatus(
            perWeek: 1, left: 0, nextBackTime: back.addingTimeInterval(0.000_3), liftedLimitIDs: [], liftedScheduleIDs: []
        )
        #expect(jittered.steadied(after: first) == first)
    }
}
