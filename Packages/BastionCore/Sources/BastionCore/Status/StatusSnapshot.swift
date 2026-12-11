import Foundation

/// Everything the app is allowed to know, as one read-only snapshot. This is the only form in
/// which daemon state crosses to the app.
///
/// Gotcha: do not compare two snapshots to find out whether something changed. The wall
/// times are worked out again for every snapshot and differ in their last decimals
/// (`WallTimeJitter`), and a limit's usage grows every second while it is in use. The daemon
/// decides from the `StateEvent`s it gets back, and compares `activeBlocks`, which only
/// changes when what is blocked changes. The snapshot carries no time left: the app counts
/// down from the end times.
public struct StatusSnapshot: Sendable, Codable, Equatable {
    public let lists: [BlockList]
    public let alwaysOnRules: [DomainRule]
    public let isAdultPresetEnabled: Bool
    public let cooldowns: Cooldowns
    public let session: SessionStatus?
    public let pendingChanges: [PendingChangeStatus]
    public let schedules: [Schedule]
    /// The schedules whose window is open right now, as the daemon sees it.
    public let activeScheduleIDs: Set<UUID>
    /// The daily limits with today's usage, in the user's order.
    public let limits: [LimitStatus]
    /// `false` while the daemon has not heard for a while that usage is being measured.
    /// Every site under a daily limit is then blocked, whatever is left of its budget.
    /// A snapshot built without saying so is not measured: the doubt goes to "blocked".
    public let isUsageMeasured: Bool
    public let activeBlocks: ActiveBlocks
    /// Where the daemon is with installing an update. Not part of the state: the daemon
    /// adds it to every status (`withUpdate(_:)`).
    public let update: UpdateStatus
    /// The emergency passes: how many are left and what they lifted.
    public let emergencyPasses: EmergencyPassStatus

    public init(
        lists: [BlockList],
        alwaysOnRules: [DomainRule],
        isAdultPresetEnabled: Bool,
        cooldowns: Cooldowns,
        session: SessionStatus?,
        pendingChanges: [PendingChangeStatus],
        schedules: [Schedule] = [],
        activeScheduleIDs: Set<UUID> = [],
        limits: [LimitStatus] = [],
        isUsageMeasured: Bool = false,
        activeBlocks: ActiveBlocks,
        update: UpdateStatus = .idle,
        emergencyPasses: EmergencyPassStatus = .off
    ) {
        self.lists = lists
        self.alwaysOnRules = alwaysOnRules
        self.isAdultPresetEnabled = isAdultPresetEnabled
        self.cooldowns = cooldowns
        self.session = session
        self.pendingChanges = pendingChanges
        self.schedules = schedules
        self.activeScheduleIDs = activeScheduleIDs
        self.limits = limits
        self.isUsageMeasured = isUsageMeasured
        self.activeBlocks = activeBlocks
        self.update = update
        self.emergencyPasses = emergencyPasses
    }

    /// The same snapshot with the update's progress in it. The state builds the snapshot
    /// without knowing about updates; the daemon's coordinator, which runs them, adds this.
    public func withUpdate(_ update: UpdateStatus) -> StatusSnapshot {
        StatusSnapshot(
            lists: lists,
            alwaysOnRules: alwaysOnRules,
            isAdultPresetEnabled: isAdultPresetEnabled,
            cooldowns: cooldowns,
            session: session,
            pendingChanges: pendingChanges,
            schedules: schedules,
            activeScheduleIDs: activeScheduleIDs,
            limits: limits,
            isUsageMeasured: isUsageMeasured,
            activeBlocks: activeBlocks,
            update: update,
            emergencyPasses: emergencyPasses
        )
    }

    /// The change waiting in the queue about this thing, if any
    /// (`PendingChangeStatus.waiting(about:in:)`).
    public func pendingChange(about target: ChangeTarget) -> PendingChangeStatus? {
        PendingChangeStatus.waiting(about: target, in: pendingChanges)
    }

    /// Whether anything is blocked regardless of sessions and schedules.
    public var hasPermanentBlocks: Bool {
        StatusSnapshot.hasPermanentBlocks(alwaysOnRules: alwaysOnRules, isAdultPresetEnabled: isAdultPresetEnabled)
    }

    /// The schedules whose window is open right now, in the user's order. From the parts,
    /// because the app keeps the parts of a snapshot apart.
    public static func activeSchedules(of schedules: [Schedule], activeIDs: Set<UUID>) -> [Schedule] {
        schedules.filter { activeIDs.contains($0.id) }
    }

    /// The same as `hasPermanentBlocks`, from the parts.
    public static func hasPermanentBlocks(alwaysOnRules: [DomainRule], isAdultPresetEnabled: Bool) -> Bool {
        !alwaysOnRules.isEmpty || isAdultPresetEnabled
    }
}
