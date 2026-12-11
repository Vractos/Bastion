import BastionCore
@testable import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// Emergency passes: turning them on, using one on a session, a limit or a schedule, what a
/// pass lifts and for how long, and passes coming back a week later.
@Suite struct EmergencyPassTests {
    private var scenario = Scenario()

    private static let xNames = ["www.x.com", "x.com"]

    /// Passes on (`perWeek` a week), on a Monday noon, after the cooldown that turning them on
    /// waits.
    private mutating func passesOn(_ perWeek: Int = 1) throws {
        try scenario.submit(.setEmergencyPasses(perWeek: perWeek))
        scenario.pass(24 * hour + 1)
        scenario.pass(until: .monday, 12)
        #expect(scenario.snapshot.emergencyPasses.perWeek == perWeek)
    }

    /// A 30-minute limit on x.com, used up.
    private mutating func usedUpXLimit() throws -> UUID {
        let limit = try scenario.addLimit("X", site: "x.com", minutes: 30)
        scenario.reportUsage()
        scenario.use([limit], for: 30 * 60)
        #expect(scenario.blockedNames == Self.xNames)
        return limit
    }

    // MARK: - Turning passes on and off

    @Test mutating func passesAreOffUntilTheyAreTurnedOn() throws {
        #expect(scenario.snapshot.emergencyPasses == .off)
        try scenario.startSession([], rules: [try Fixture.rule("x.com")], for: 1 * hour, .locked)
        let sessionID = try #require(scenario.snapshot.session?.id)
        #expect(throws: PolicyError.emergencyPassesOff) {
            try scenario.useEmergencyPass(on: .session(sessionID: sessionID))
        }
    }

    @Test mutating func turningPassesOnWaitsTheCooldownAndTurningThemDownIsInstant() throws {
        try scenario.submit(.setEmergencyPasses(perWeek: 2))
        #expect(scenario.state.configuration.emergencyPassesPerWeek == 0, "more passes block less: it waits")
        #expect(scenario.snapshot.pendingChange(about: .emergencyPasses) != nil)
        scenario.pass(24 * hour + 1)
        #expect(scenario.state.configuration.emergencyPassesPerWeek == 2)

        try scenario.submit(.setEmergencyPasses(perWeek: 1))
        #expect(scenario.state.configuration.emergencyPassesPerWeek == 1, "fewer passes block more: at once")
        #expect(throws: PolicyError.invalidEmergencyPassCount) { try scenario.submit(.setEmergencyPasses(perWeek: 4)) }
        #expect(throws: PolicyError.invalidEmergencyPassCount) { try scenario.submit(.setEmergencyPasses(perWeek: -1)) }
    }

    // MARK: - Sessions

    @Test mutating func aPassEndsALockedSession() throws {
        try passesOn()
        try scenario.submit(.addRule(rule: try Fixture.rule("youtube.com"), to: .alwaysOnList))
        try scenario.startSession([], rules: [try Fixture.rule("x.com")], for: 2 * hour, .locked)
        let sessionID = try #require(scenario.snapshot.session?.id)

        let events = try scenario.useEmergencyPass(on: .session(sessionID: sessionID))
        #expect(events.contains(.sessionEnded(sessionID: sessionID)))
        #expect(events.contains(.emergencyPassUsed(target: .session(sessionID: sessionID))))
        #expect(scenario.snapshot.session == nil)
        #expect(scenario.blockedNames == ["www.youtube.com", "youtube.com"], "the Always-on list still blocks")
        #expect(scenario.snapshot.emergencyPasses.left == 0)
    }

    @Test mutating func aPassForASessionThatIsNotRunningIsRefusedAndSpendsNothing() throws {
        try passesOn()
        #expect(throws: PolicyError.nothingToLift) { try scenario.useEmergencyPass(on: .session(sessionID: UUID())) }
        #expect(scenario.snapshot.emergencyPasses.left == 1)
    }

    // MARK: - Limits

    @Test mutating func aLimitPassLiftsTheLimitForTheRestOfTheDayAndChargesNothing() throws {
        try passesOn()
        let limit = try usedUpXLimit()

        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        #expect(scenario.blockedNames.isEmpty)
        let status = try #require(scenario.snapshot.limits.first { $0.id == limit })
        #expect(status.isLiftedByPass)
        #expect(status.blockReason(isUsageMeasured: true) == nil, "the app's rule agrees with the daemon's")

        scenario.use([limit], for: 3 * 60 * 60)
        #expect(scenario.blockedNames.isEmpty, "still lifted hours later")
        #expect(scenario.usedSeconds(of: limit) == 30 * minute, "a lifted limit is not charged")
    }

    @Test mutating func aLimitPassEndsAtTheDailyResetAndTheLimitCountsAgain() throws {
        try passesOn()
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))

        let events = scenario.passUntilMidnight()
        #expect(events.contains(.passLiftEnded(target: .limit(limitID: limit))))
        #expect(scenario.snapshot.emergencyPasses.liftedLimitIDs.isEmpty)
        #expect(scenario.usedSeconds(of: limit) == 0, "a new day")
        scenario.reportUsage()
        scenario.use([limit], for: 30 * 60)
        #expect(scenario.blockedNames == Self.xNames, "the limit counts and blocks again")
    }

    @Test mutating func settingTheDateForwardDoesNotEndALimitPassEarly() throws {
        try passesOn()
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))

        // The daily reset waits for the shortest real day, so the date alone cannot end it.
        scenario.clock.setWallClock(forwardBy: 24 * hour)
        scenario.pass(1)
        #expect(scenario.snapshot.emergencyPasses.liftedLimitIDs == [limit])
        #expect(scenario.blockedNames.isEmpty)
    }

    @Test mutating func aLimitCanBeLiftedOnlyOnceADay() throws {
        try passesOn(2)
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        #expect(throws: PolicyError.nothingToChange) { try scenario.useEmergencyPass(on: .limit(limitID: limit)) }
        #expect(scenario.snapshot.emergencyPasses.left == 1)
    }

    @Test mutating func aPassLiftsOnlyItsOwnLimit() throws {
        try passesOn()
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        let limit = try scenario.addLimit("X", site: "x.com", minutes: 30)
        scenario.reportUsage()
        scenario.use([limit], for: 30 * 60)

        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        #expect(scenario.blockedNames == Self.xNames, "the Always-on list keeps blocking x.com")
    }

    @Test mutating func deletingALiftedLimitEndsItsLift() throws {
        try passesOn()
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        try scenario.submit(.deleteLimit(limitID: limit))
        scenario.pass(24 * hour + 1)
        #expect(scenario.state.passLifts.isEmpty)
    }

    // MARK: - Schedules

    @Test mutating func aSchedulePassLiftsItUntilItsWindowCloses() throws {
        try passesOn()
        let social = try scenario.addList("Social", sites: "x.com")
        let workHours = try scenario.addSchedule("Work hours", lists: [social], on: [.monday, .tuesday], from: 9, to: 18)
        #expect(scenario.blockedNames == Self.xNames)

        try scenario.useEmergencyPass(on: .schedule(scheduleID: workHours))
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.snapshot.emergencyPasses.liftedScheduleIDs == [workHours])
        #expect(scenario.snapshot.activeScheduleIDs.isEmpty, "a lifted schedule is not open for the app")

        let events = scenario.pass(until: .monday, 18)
        #expect(events.contains(.passLiftEnded(target: .schedule(scheduleID: workHours))))
        scenario.pass(until: .tuesday, 9)
        #expect(scenario.blockedNames == Self.xNames, "the next window blocks again")
    }

    @Test mutating func aSchedulePassNeedsAnOpenWindow() throws {
        try passesOn()
        let social = try scenario.addList("Social", sites: "x.com")
        let evenings = try scenario.addSchedule("Evenings", lists: [social], on: [.monday], from: 19, to: 22)
        #expect(throws: PolicyError.nothingToLift) { try scenario.useEmergencyPass(on: .schedule(scheduleID: evenings)) }
    }

    @Test mutating func aSchedulePassEndsAtTheDailyResetEvenIfTheWindowRunsOn() throws {
        try passesOn()
        let social = try scenario.addList("Social", sites: "x.com")
        let lateNight = try scenario.addSchedule(
            "Late night", lists: [social], on: [.monday, .tuesday], from: 12, to: 6
        )
        try scenario.useEmergencyPass(on: .schedule(scheduleID: lateNight))
        #expect(scenario.blockedNames.isEmpty)
        let events = scenario.passUntilMidnight()
        #expect(events.contains(.passLiftEnded(target: .schedule(scheduleID: lateNight))))
        #expect(scenario.blockedNames == Self.xNames)
    }

    // MARK: - Passes coming back

    @Test mutating func aPassComesBackAWeekAfterItWasUsed() throws {
        try passesOn()
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        #expect(scenario.snapshot.emergencyPasses.left == 0)
        #expect(scenario.snapshot.emergencyPasses.nextBackTime != nil)
        #expect(throws: PolicyError.noEmergencyPassLeft) { try scenario.useEmergencyPass(on: .limit(limitID: limit)) }

        scenario.pass(7 * 24 * hour - 60)
        #expect(scenario.snapshot.emergencyPasses.left == 0)
        scenario.pass(60)
        #expect(scenario.snapshot.emergencyPasses.left == 1)
        #expect(scenario.snapshot.emergencyPasses.nextBackTime == nil)
    }

    @Test mutating func settingTheDateForwardDoesNotBringAPassBack() throws {
        try passesOn()
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        scenario.clock.setWallClock(forwardBy: 8 * 24 * hour)
        scenario.pass(1)
        #expect(scenario.snapshot.emergencyPasses.left == 0)
    }

    @Test mutating func aLiftAndTheUsesSurviveARestart() throws {
        try passesOn()
        let limit = try usedUpXLimit()
        try scenario.useEmergencyPass(on: .limit(limitID: limit))

        scenario.state = try StateFile.decode(try StateFile.encode(scenario.state))
        scenario.pass(1)
        #expect(scenario.blockedNames.isEmpty)
        #expect(scenario.snapshot.emergencyPasses.left == 0)
    }
}
