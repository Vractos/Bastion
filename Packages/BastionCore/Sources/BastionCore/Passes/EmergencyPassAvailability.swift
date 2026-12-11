import Foundation

/// Whether an emergency pass can be used on a target now, and if not, why. The one rule: the
/// daemon's `useEmergencyPass` and the app's pass sheet both ask it.
public enum EmergencyPassAvailability: Sendable, Equatable {
    case available
    /// Passes are off (0 a week).
    case off
    /// Every pass of the last week is used.
    case noneLeft
    /// The target is not running: no such session, limit, or open schedule window.
    case nothingToLift
    /// A pass already lifted this limit or schedule.
    case alreadyLifted

    /// The rule, in this order: off, none left, nothing to lift, already lifted.
    ///
    /// - Parameters:
    ///   - sessionID: the running session, if any.
    ///   - limitIDs: every daily limit.
    ///   - activeScheduleIDs: the schedules whose window is open now.
    public static func of(
        _ target: EmergencyPassTarget,
        passes: EmergencyPassStatus,
        sessionID: UUID?,
        limitIDs: Set<UUID>,
        activeScheduleIDs: Set<UUID>
    ) -> EmergencyPassAvailability {
        guard passes.isOn else {
            return .off
        }
        guard passes.left > 0 else {
            return .noneLeft
        }
        let isRunning = switch target {
        case .session(let id):
            id == sessionID
        case .limit(let limitID):
            limitIDs.contains(limitID)
        case .schedule(let scheduleID):
            activeScheduleIDs.contains(scheduleID)
        }
        guard isRunning else {
            return .nothingToLift
        }
        return passes.hasLifted(target) ? .alreadyLifted : .available
    }

    /// Every target a pass can be used on now, in the order the sheet lists them: the
    /// session, then the open schedules, then the limits, each in the person's order. The
    /// candidates are all running, so of `of`'s rule only the passes left and the lifts are
    /// left to check.
    public static func targets(
        passes: EmergencyPassStatus, sessionID: UUID?, limitIDs: [UUID], activeScheduleIDs: [UUID]
    ) -> [EmergencyPassTarget] {
        guard passes.isOn, passes.left > 0 else {
            return []
        }
        let candidates: [EmergencyPassTarget] = (sessionID.map { [.session(sessionID: $0)] } ?? [])
            + activeScheduleIDs.map { .schedule(scheduleID: $0) }
            + limitIDs.map { .limit(limitID: $0) }
        return candidates.filter { !passes.hasLifted($0) }
    }

    /// The refusal the daemon answers with, or `nil` when the pass can be used.
    public var refusal: PolicyError? {
        switch self {
        case .available:
            nil
        case .off:
            .emergencyPassesOff
        case .noneLeft:
            .noEmergencyPassLeft
        case .nothingToLift:
            .nothingToLift
        case .alreadyLifted:
            .nothingToChange
        }
    }
}
