import Foundation

/// The part of a status snapshot that banners are decided from, kept between two snapshots
/// and across app restarts (the app saves it as JSON).
///
/// The daemon's `StateEvent`s never leave the daemon; the app only gets a `StatusSnapshot`
/// once a second. So every banner comes from comparing this baseline, taken from the
/// snapshot before, with the next snapshot (`NotificationDecider`). It holds nothing that
/// counts down, so two snapshots a second apart give the same baseline and the app saves it
/// only when something it cares about changed. The one mark taken against the clock, whether
/// an open is about to end, flips once per open, so it still counts nothing down.
///
/// Gotcha: wall times are rounded to whole seconds. The daemon works them out again for
/// every snapshot, from its trusted clock and the last wall-clock reading, and they differ
/// in the last decimals. Unrounded, the baseline would never compare equal and would be
/// saved every second. A time that sits right on a half second can still flip between
/// two values now and then; that costs one extra save, never a banner.
public struct NotificationBaseline: Codable, Equatable, Sendable {
    /// The running session.
    public struct SessionMark: Codable, Equatable, Sendable {
        public let id: UUID
        public let plannedDuration: TimeInterval
        public let isEndingEarly: Bool
        /// When it ends, rounded; the earlier time while an early end is waiting.
        public let endTime: Date
    }

    /// A change waiting out its cooldown.
    public struct ChangeMark: Codable, Equatable, Sendable {
        public let id: UUID
        public let change: Change
        /// Rounded.
        public let takesEffectAt: Date
        /// Rounded; `nil` from a daemon that did not record it.
        public let requestedAt: Date?
    }

    /// A daily limit, and which side of the two thresholds its usage is on.
    public struct LimitMark: Codable, Equatable, Sendable {
        public let limit: DailyLimit
        /// No more than `NotificationDecider.lowRemaining` seconds are left today (also true
        /// once it is used up). Midnight clears it with the usage.
        public let isLow: Bool
        public let isUsedUp: Bool
        /// The running open ends within `NotificationDecider.openEndingWarning`. Optional so
        /// that a baseline saved before it still decodes; `nil` reads as false.
        public let isOpenEnding: Bool?
    }

    public let session: SessionMark?
    /// In queue order.
    public let pendingChanges: [ChangeMark]
    /// In the user's order.
    public let limits: [LimitMark]
    /// The names of the lists, schedules and limits the waiting changes refer to, as they
    /// were before the change. The banner for a change that deletes or renames a list needs
    /// the name the next snapshot no longer has.
    public let names: [UUID: String]
    /// The emergency passes left, and when the next one comes back, rounded. Optional so that
    /// a baseline saved before passes still decodes; `nil` announces nothing.
    public let passesLeft: Int?
    public let passBackTime: Date?

    /// - Parameter now: the time `snapshot` is looked at, for whether an open is about to end.
    public init(_ snapshot: StatusSnapshot, now: Date) {
        session = snapshot.session.map { session in
            SessionMark(
                id: session.id,
                plannedDuration: session.plannedDuration,
                isEndingEarly: session.isEndingEarly,
                endTime: NotificationBaseline.rounded(session.endTime)
            )
        }
        pendingChanges = snapshot.pendingChanges.map { pending in
            ChangeMark(
                id: pending.id,
                change: pending.change,
                takesEffectAt: NotificationBaseline.rounded(pending.takesEffectAt),
                requestedAt: pending.requestedAt.map(NotificationBaseline.rounded)
            )
        }
        limits = snapshot.limits.map { status in
            LimitMark(
                limit: status.limit,
                isLow: NotificationDecider.isLow(status),
                isUsedUp: status.isUsedUp,
                isOpenEnding: NotificationDecider.isOpenEnding(status, now: now)
            )
        }
        names = NotificationBaseline.names(referredToBy: snapshot.pendingChanges.map(\.change), in: snapshot)
        passesLeft = snapshot.emergencyPasses.left
        passBackTime = snapshot.emergencyPasses.nextBackTime.map(NotificationBaseline.rounded)
    }

    private static func rounded(_ date: Date) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded())
    }

    private static func names(referredToBy changes: [Change], in snapshot: StatusSnapshot) -> [UUID: String] {
        var names: [UUID: String] = [:]
        for id in changes.flatMap(referredIDs(of:)) {
            if let list = snapshot.lists.first(where: { $0.id == id }) {
                names[id] = list.name
            } else if let schedule = snapshot.schedules.first(where: { $0.id == id }) {
                names[id] = schedule.definition.name
            } else if let limit = snapshot.limits.first(where: { $0.id == id }) {
                names[id] = limit.limit.definition.name
            }
        }
        return names
    }

    /// Every list, schedule and limit a change names. Exhaustive on purpose: a new kind of
    /// change cannot be added without saying what its banner may have to name.
    private static func referredIDs(of change: Change) -> [UUID] {
        switch change {
        case .addList, .addListWithRules, .setAdultPreset, .setEndEarlyWait, .setLooseningCooldown,
             .setEmergencyPasses:
            []
        case .renameList(let listID, _), .deleteList(let listID):
            [listID]
        case .addRule(_, let location), .addRules(_, let location), .removeRule(_, let location):
            location.listID.map { [$0] } ?? []
        case .addSchedule(let definition):
            Array(definition.listIDs)
        case .updateSchedule(let scheduleID, let definition):
            [scheduleID] + definition.listIDs
        case .deleteSchedule(let scheduleID):
            [scheduleID]
        case .addLimit(let definition):
            sortedListIDs(of: definition.subject)
        case .updateLimit(let limitID, let definition):
            [limitID] + sortedListIDs(of: definition.subject)
        case .deleteLimit(let limitID):
            [limitID]
        }
    }

    /// The subject's lists in a fixed order, so the names come out the same each time.
    private static func sortedListIDs(of subject: LimitSubject) -> [UUID] {
        subject.listIDs.sorted { $0.uuidString < $1.uuidString }
    }
}
