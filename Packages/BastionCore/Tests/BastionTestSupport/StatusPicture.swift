import BastionCore
import Foundation

/// A status picture built by hand, one piece at a time, for tests that need a snapshot or a
/// baseline (`NotificationDeciderTests`, the wording tests). What is not set is empty.
public struct StatusPicture {
    public var lists: [BlockList] = []
    public var cooldowns = Cooldowns()
    public var session: SessionStatus?
    public var pendingChanges: [PendingChangeStatus] = []
    public var schedules: [Schedule] = []
    public var activeScheduleIDs: Set<UUID> = []
    public var limits: [LimitStatus] = []
    public var isUsageMeasured = true
    public var emergencyPasses = EmergencyPassStatus.off

    public init(
        lists: [BlockList] = [],
        cooldowns: Cooldowns = Cooldowns(),
        session: SessionStatus? = nil,
        pendingChanges: [PendingChangeStatus] = [],
        schedules: [Schedule] = [],
        activeScheduleIDs: Set<UUID> = [],
        limits: [LimitStatus] = [],
        isUsageMeasured: Bool = true,
        emergencyPasses: EmergencyPassStatus = .off
    ) {
        self.lists = lists
        self.cooldowns = cooldowns
        self.session = session
        self.pendingChanges = pendingChanges
        self.schedules = schedules
        self.activeScheduleIDs = activeScheduleIDs
        self.limits = limits
        self.isUsageMeasured = isUsageMeasured
        self.emergencyPasses = emergencyPasses
    }

    public var snapshot: StatusSnapshot {
        StatusSnapshot(
            lists: lists, alwaysOnRules: [], isAdultPresetEnabled: false, cooldowns: cooldowns, session: session,
            pendingChanges: pendingChanges, schedules: schedules, activeScheduleIDs: activeScheduleIDs, limits: limits,
            isUsageMeasured: isUsageMeasured, activeBlocks: ActiveBlocks(sources: [], includesAdultPreset: false),
            emergencyPasses: emergencyPasses
        )
    }

    /// The baseline of this picture, for pictures without an open about to end: it is looked
    /// at so long ago that no open counts as ending.
    public var baseline: NotificationBaseline {
        NotificationBaseline(snapshot, now: .distantPast)
    }

    /// The baseline of this picture looked at `now`, for pictures with an open running.
    public func baseline(at now: Date) -> NotificationBaseline {
        NotificationBaseline(snapshot, now: now)
    }

    /// A session as the daemon reports it.
    public static func session(
        id: UUID = UUID(), planned: Double = 50 * 60, endingAt end: Date, isEndingEarly: Bool = false,
        rules: [DomainRule] = []
    ) -> SessionStatus {
        SessionStatus(
            id: id, strictness: .normal, lists: [], rules: rules, plannedDuration: planned,
            endTime: end, isEndingEarly: isEndingEarly,
            plannedEndTime: isEndingEarly ? end.addingTimeInterval(20 * 60) : end
        )
    }

    /// A waiting change as the daemon reports it.
    public static func pending(
        id: UUID = UUID(), _ change: Change, dueAt due: Date, requestedAt: Date?
    ) -> PendingChangeStatus {
        PendingChangeStatus(
            id: id, change: change, takesEffectAt: due,
            requestedAt: requestedAt
        )
    }

    /// A daily limit with this much used today; used up once the whole budget is.
    public static func limit(_ limit: DailyLimit, used seconds: Double) -> LimitStatus {
        LimitStatus(
            limit: limit, usedSeconds: seconds, isUsedUp: seconds >= limit.definition.secondsPerDay, opens: nil
        )
    }

    /// An opens limit with these opens today; used up once every open is used and none runs.
    public static func limit(_ limit: DailyLimit, opens: OpensStatus) -> LimitStatus {
        let count: Int
        switch limit.definition.allowance {
        case .timePerDay: count = 0
        case .opens(let opensPerDay, _, _): count = opensPerDay
        }
        return LimitStatus(
            limit: limit, usedSeconds: 0, isUsedUp: opens.used >= count && !opens.isOpenRunning, opens: opens
        )
    }
}
