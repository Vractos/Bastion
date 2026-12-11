import BastionCore
import Foundation

/// Emergency passes at work: using one, the limits and schedules it lifted, and passes coming
/// back a week after their use.
extension BlockingState {
    /// Uses an emergency pass on `target`. A session ends now, Normal or Locked. A limit is
    /// lifted for the rest of the usage day: it blocks nothing and counts nothing until the
    /// daily reset. A schedule is lifted until its open window closes, or the daily reset if
    /// that comes first. Refused by `EmergencyPassAvailability`, the rule the app's sheet
    /// follows too.
    ///
    /// Gotcha: this is the second sanctioned exception to "every loosening is a `Change` that
    /// waits", after `startOpen`. The person chose how many passes a week, and raising that
    /// number waited the cooldown (`Change.setEmergencyPasses`); a pass spends only that
    /// allowance, and lifts only its own target. The Always-on list, the Adult content preset
    /// and every other source keep blocking.
    @discardableResult
    public mutating func useEmergencyPass(
        on target: EmergencyPassTarget, at reading: ClockReading
    ) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            if let refusal = EmergencyPassAvailability.of(
                target,
                passes: state.emergencyPassStatus,
                sessionID: state.session?.id,
                limitIDs: Set(state.configuration.limits.map(\.id)),
                activeScheduleIDs: state.activeScheduleIDs
            ).refusal {
                throw refusal
            }
            state.emergencyPassUses.append(state.clock.now)
            var events: [StateEvent] = [.emergencyPassUsed(target: target)]
            switch target {
            case .session(let sessionID):
                state.session = nil
                events.insert(.sessionEnded(sessionID: sessionID), at: 0)
            case .limit(let limitID):
                state.passLifts.append(.limit(limitID: limitID, dayStartedAt: state.usageDayStartedAt))
            case .schedule(let scheduleID):
                state.passLifts.append(.schedule(scheduleID: scheduleID, dayStartedAt: state.usageDayStartedAt))
            }
            return events
        }
    }

    /// The passes as the app sees them.
    var emergencyPassStatus: EmergencyPassStatus {
        let recent = recentPassUses
        let perWeek = configuration.emergencyPassesPerWeek
        return EmergencyPassStatus(
            perWeek: perWeek,
            left: max(0, perWeek - recent.count),
            nextBackTime: recent.first.map { clock.wallTime(of: $0.adding(PolicyLimits.emergencyPassRecharge)) },
            liftedLimitIDs: Set(passLifts.compactMap { lift in
                if case .limit(let limitID, _) = lift { limitID } else { nil }
            }),
            liftedScheduleIDs: Set(passLifts.compactMap { lift in
                if case .schedule(let scheduleID, _) = lift { scheduleID } else { nil }
            })
        )
    }

    /// Whether a pass lifts this limit right now.
    func isLiftedByPass(_ limit: DailyLimit) -> Bool {
        passLifts.contains { $0.target == .limit(limitID: limit.id) }
    }

    /// Whether a pass lifts this schedule right now.
    func isLiftedByPass(scheduleID: UUID) -> Bool {
        passLifts.contains { $0.target == .schedule(scheduleID: scheduleID) }
    }

    /// Brings the lifts in line with the clock and the configuration: a lift ends when the
    /// usage day it was used in ends, a schedule's lift also when its window closes, and a
    /// lift of a deleted limit or schedule goes with it. Forgets uses older than a week.
    ///
    /// Gotcha: runs after `updateActiveSchedules` and `updateUsageDay`, so it sees the window
    /// and the day as they are now. The day is the one the daily reset keeps, which is held
    /// to the trusted clock, so moving the date neither ends a lift early nor stretches it.
    mutating func updatePassLifts() -> [StateEvent] {
        let recharge = PolicyLimits.emergencyPassRecharge
        emergencyPassUses.removeAll { clock.hasReached($0.adding(recharge)) }

        guard !passLifts.isEmpty else {
            return []
        }
        let dayStart = usageDayStartedAt
        let limitIDs = Set(configuration.limits.map(\.id))
        let ended = passLifts.filter { lift in
            guard lift.dayStartedAt == dayStart else {
                return true
            }
            switch lift {
            case .limit(let limitID, _):
                return !limitIDs.contains(limitID)
            case .schedule(let scheduleID, _):
                return !activeScheduleIDs.contains(scheduleID)
            }
        }
        guard !ended.isEmpty else {
            return []
        }
        passLifts.removeAll { ended.contains($0) }
        return ended.map { .passLiftEnded(target: $0.target) }
    }

    /// The uses that have not come back yet, oldest first.
    private var recentPassUses: [TrustedInstant] {
        let recharge = PolicyLimits.emergencyPassRecharge
        return emergencyPassUses.filter { !clock.hasReached($0.adding(recharge)) }.sorted()
    }
}
