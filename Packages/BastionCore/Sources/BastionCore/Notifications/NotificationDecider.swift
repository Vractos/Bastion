import Foundation

/// Decides which banners to post, by comparing the baseline of the snapshot before with the
/// next snapshot. Pure, so every rule is tested here; the app only words and posts what it
/// returns.
///
/// No duplicates after a restart: the app saves the new baseline before it posts, and the
/// saved baseline outlives the process. The first snapshot after a restart is compared with
/// what was saved, so an event is found once. What happened while the app was not running
/// is announced only if it is recent (`lateness`). Each event also has a fixed identifier,
/// so a banner posted twice replaces itself.
///
/// Schedules never notify: their hours come back every week.
public enum NotificationDecider {
    /// "5 minutes left": the threshold of the warning, in seconds.
    public static let lowRemaining: TimeInterval = 300

    /// Whether so little is left today that the warning is due (`lowRemaining`). Never for
    /// an opens limit, which counts no time.
    static func isLow(_ status: LimitStatus) -> Bool {
        !status.limit.definition.allowance.isOpens && status.remainingSeconds <= lowRemaining
    }

    /// "Closes in 2 minutes": how long before the end of an open its banner comes, in seconds.
    public static let openEndingWarning: TimeInterval = 120

    /// Whether the running open of an opens limit ends within `openEndingWarning` of `now`.
    /// False while no open runs, and once its end has passed.
    static func isOpenEnding(_ status: LimitStatus, now: Date) -> Bool {
        status.opens?.openEndTime.map { $0 > now && $0.timeIntervalSince(now) <= openEndingWarning } ?? false
    }

    /// How far ahead of `now` a session's end may still lie and count as reached. The
    /// snapshot and `now` come from two clocks read a moment apart, and a session is gone
    /// from the snapshot as soon as the daemon's own clock reaches its end.
    public static let arrivalSlack: TimeInterval = 5

    /// The same for a waiting change, kept narrow on purpose. A change that leaves the
    /// queue just before its time was cancelled or withdrawn by someone hesitating at the
    /// last moment, and announcing it would say the opposite of what happened. The daemon
    /// takes a change out only once its own clock reaches the due time, and the baseline's
    /// time comes from the same wall clock one snapshot earlier, so only the rounding to
    /// whole seconds and a little drift lie between them.
    public static let changeArrivalSlack: TimeInterval = 2

    /// An end more than this long ago is not announced any more: the app was not running
    /// when it happened (or the Mac was asleep), and a banner about it would be stale.
    public static let lateness: TimeInterval = 600

    /// The banners due between the snapshot `baseline` was taken from and `snapshot`, in a
    /// fixed order: the session, then the limits in the user's order, then the changes in
    /// queue order.
    ///
    /// With no baseline (the first snapshot after an install or an upgrade) there are none:
    /// that snapshot only becomes the baseline.
    ///
    /// `request` is what `snapshot` answers, when it answers one the person made. A change it
    /// cancelled or withdrew is gone from the snapshot for that reason, even right at its
    /// due time, and gets no banner.
    public static func events(
        after baseline: NotificationBaseline?, in snapshot: StatusSnapshot, now: Date,
        answering request: DaemonRequest? = nil
    ) -> [NotificationEvent] {
        guard let baseline else {
            return []
        }
        return sessionEvents(after: baseline, in: snapshot, now: now)
            + limitEvents(after: baseline, in: snapshot, now: now)
            + changeEvents(after: baseline, in: snapshot, now: now, answering: request)
            + passEvents(after: baseline, in: snapshot, now: now)
    }

    // MARK: - Emergency passes

    /// A pass came back: more are left than before, at the time the baseline said the next
    /// one would come back. More left for any other reason (the person raised the number a
    /// week) gets no banner: the change's own banner says so.
    private static func passEvents(
        after baseline: NotificationBaseline, in snapshot: StatusSnapshot, now: Date
    ) -> [NotificationEvent] {
        let passes = snapshot.emergencyPasses
        guard let leftBefore = baseline.passesLeft, let backTime = baseline.passBackTime,
              passes.left > leftBefore, isJustReached(backTime, now: now)
        else {
            return []
        }
        return [.passBack(left: passes.left, perWeek: passes.perWeek)]
    }

    /// Whether `time` counts as just reached: not more than `slack` in the future, not long
    /// past.
    private static func isJustReached(_ time: Date, now: Date, slack: TimeInterval = arrivalSlack) -> Bool {
        time <= now.addingTimeInterval(slack) && time >= now.addingTimeInterval(-lateness)
    }

    // MARK: - Sessions

    /// The session of the baseline is gone (or replaced by another) at its end time.
    ///
    /// A session that is gone well before its end vanished for some other reason, such as a
    /// development daemon that was reset, and gets no banner. So does a session ended at
    /// once by an end-early wait of zero: the snapshot cannot tell that apart, and the person
    /// has just ended it themselves.
    private static func sessionEvents(
        after baseline: NotificationBaseline, in snapshot: StatusSnapshot, now: Date
    ) -> [NotificationEvent] {
        guard let ended = baseline.session,
              snapshot.session?.id != ended.id,
              isJustReached(ended.endTime, now: now)
        else {
            return []
        }
        return [
            .sessionEnded(sessionID: ended.id, plannedDuration: ended.plannedDuration, endedEarly: ended.isEndingEarly),
        ]
    }

    // MARK: - Daily limits

    /// A limit that crossed a threshold since the baseline, with the same definition on both
    /// sides, so an edit the person has just made never fires a banner (lowering a limit
    /// below what is already used, say).
    ///
    /// "Used up" wins when both thresholds are crossed in one step. "5 minutes left" needs
    /// more than five minutes of budget to start with, and fires once a day per limit
    /// because midnight clears the usage and with it `isLow`. A limit raised later in the
    /// day fires again at its new 5-minute mark, which is accepted.
    ///
    /// Usage that cannot be measured never notifies: it blocks the sites without using
    /// anything up. Opens limits get no 5-minute and no used-up banner, only the one before
    /// an open ends (`openEndingEvent`).
    private static func limitEvents(
        after baseline: NotificationBaseline, in snapshot: StatusSnapshot, now: Date
    ) -> [NotificationEvent] {
        snapshot.limits.compactMap { status in
            guard let before = baseline.limits.first(where: { $0.limit.id == status.id }),
                  before.limit.definition == status.limit.definition
            else {
                return nil
            }
            if case .opens(_, let minutesEach, _) = status.limit.definition.allowance {
                return openEndingEvent(status, minutesEach: minutesEach, before: before, now: now)
            }
            if status.isUsedUp {
                return before.isUsedUp ? nil : .limitUsedUp(status.limit)
            }
            let hasMoreThanTheWarning = status.limit.definition.secondsPerDay > lowRemaining
            guard isLow(status), !before.isLow, hasMoreThanTheWarning else {
                return nil
            }
            return .limitAlmostUsed(status.limit)
        }
    }

    /// The running open of an opens limit came within `openEndingWarning` of its end since
    /// the baseline. Fires once per open: the baseline's mark stays set until the open is
    /// over, and the next open starts with it clear.
    ///
    /// An open that ended while the app was away is not running in the snapshot, so it never
    /// fires late. An open of `openEndingWarning` or less gets none: it would warn as it
    /// starts.
    private static func openEndingEvent(
        _ status: LimitStatus, minutesEach: Int, before: NotificationBaseline.LimitMark, now: Date
    ) -> NotificationEvent? {
        guard Double(minutesEach) * 60 > openEndingWarning,
              isOpenEnding(status, now: now),
              before.isOpenEnding != true
        else {
            return nil
        }
        return .openEnding(status.limit, opensLeft: status.opensLeft)
    }

    // MARK: - Waiting changes

    /// A waiting change that is gone from the snapshot at its due time took effect. Gone
    /// earlier, or taken out by the request this snapshot answers, means it was cancelled or
    /// withdrawn, and nothing is said.
    ///
    /// Gotcha: the daemon also takes a change out of the queue when it comes due with
    /// nothing left to act on (`changeDropped`), which the snapshot cannot show. The sign
    /// used instead: the change names a list, schedule or limit the snapshot no longer has.
    /// Its own deletion is the exception; that is the change itself. So is a deletion of
    /// that thing which left in the same step and came due after it: the daemon applies
    /// due changes in the order of their times, so this change came first and took effect.
    private static func changeEvents(
        after baseline: NotificationBaseline, in snapshot: StatusSnapshot, now: Date, answering request: DaemonRequest?
    ) -> [NotificationEvent] {
        let stillWaiting = Set(snapshot.pendingChanges.map(\.id))
        let departed: [Departure] = baseline.pendingChanges.enumerated().compactMap { index, pending in
            guard !stillWaiting.contains(pending.id),
                  !isTakenOut(pending, by: request),
                  isJustReached(pending.takesEffectAt, now: now, slack: changeArrivalSlack)
            else {
                return nil
            }
            return (index, pending)
        }
        return departed.compactMap { departure in
            guard !isDropped(departure, among: departed, in: snapshot) else {
                return nil
            }
            let pending = departure.pending
            return .changeTookEffect(pendingID: pending.id, change: pending.change, requestedAt: pending.requestedAt)
        }
    }

    /// A waiting change that left the queue since the baseline, with its place in the
    /// baseline's queue.
    private typealias Departure = (index: Int, pending: NotificationBaseline.ChangeMark)

    /// Whether the daemon most likely dropped the change instead of applying it: something
    /// it needs is missing from the snapshot, and no deletion that left in the same step
    /// explains why.
    private static func isDropped(
        _ departure: Departure, among departed: [Departure], in snapshot: StatusSnapshot
    ) -> Bool {
        let missing = subjects(neededBy: departure.pending.change).filter { !has($0, in: snapshot) }
        return missing.contains { !isDeleted($0, after: departure, among: departed) }
    }

    /// Whether a change that left in the same step deleted `subject` and was applied after
    /// `departure`, so the subject was still there when `departure` took effect.
    private static func isDeleted(_ subject: Subject, after departure: Departure, among departed: [Departure]) -> Bool {
        departed.contains { other in
            deletedSubject(of: other.pending.change) == subject && isApplied(other, after: departure)
        }
    }

    /// The order the daemon applies due changes in: by due time, and in queue order for
    /// changes due at the same time.
    private static func isApplied(_ later: Departure, after earlier: Departure) -> Bool {
        guard later.pending.takesEffectAt == earlier.pending.takesEffectAt else {
            return later.pending.takesEffectAt > earlier.pending.takesEffectAt
        }
        return later.index > earlier.index
    }

    /// Whether `request`, which the person made, took the change out of the queue: it
    /// cancelled it, or it is a newer wish about the same thing, which withdraws it
    /// (`BlockingState.handle`).
    private static func isTakenOut(_ pending: NotificationBaseline.ChangeMark, by request: DaemonRequest?) -> Bool {
        switch request {
        case .cancelPendingChange(let id):
            id == pending.id
        case .submit(let change):
            change.target.overlaps(pending.change.target)
        case .status, .startSession, .startSessionWithSites, .requestSessionEnd, .cancelSessionEndRequest, .reportUsage,
             .installUpdate, .startOpen, .useEmergencyPass, nil:
            false
        }
    }

    /// A list, schedule or limit a change acts on.
    private enum Subject: Equatable {
        case list(UUID)
        case schedule(UUID)
        case limit(UUID)
    }

    /// What a change needs to be there to take effect: when one of these is missing from
    /// the snapshot, the change was most likely dropped. Exhaustive on purpose, like
    /// `Change.target`.
    private static func subjects(neededBy change: Change) -> [Subject] {
        switch change {
        case .addList, .addListWithRules, .deleteList, .setAdultPreset, .setEndEarlyWait, .setLooseningCooldown,
             .addSchedule, .deleteSchedule, .addLimit, .deleteLimit, .setEmergencyPasses:
            return []
        case .renameList(let listID, _):
            return [.list(listID)]
        case .addRule(_, let location), .addRules(_, let location), .removeRule(_, let location):
            return location.listID.map { [.list($0)] } ?? []
        case .updateSchedule(let scheduleID, _):
            return [.schedule(scheduleID)]
        case .updateLimit(let limitID, let definition):
            // Must agree with the daemon's `replaceDefinition`, which drops the edit whole when
            // any list it names is gone.
            return [.limit(limitID)] + definition.subject.listIDs.map(Subject.list)
        }
    }

    /// What a change deletes, if it is a deletion.
    private static func deletedSubject(of change: Change) -> Subject? {
        switch change {
        case .deleteList(let listID): .list(listID)
        case .deleteSchedule(let scheduleID): .schedule(scheduleID)
        case .deleteLimit(let limitID): .limit(limitID)
        case .addList, .addListWithRules, .renameList, .addRule, .addRules, .removeRule, .setAdultPreset,
             .setEndEarlyWait, .setLooseningCooldown, .addSchedule, .updateSchedule, .addLimit, .updateLimit,
             .setEmergencyPasses:
            nil
        }
    }

    private static func has(_ subject: Subject, in snapshot: StatusSnapshot) -> Bool {
        switch subject {
        case .list(let listID): hasList(listID, in: snapshot)
        case .schedule(let scheduleID): snapshot.schedules.contains { $0.id == scheduleID }
        case .limit(let limitID): snapshot.limits.contains { $0.id == limitID }
        }
    }

    private static func hasList(_ listID: UUID, in snapshot: StatusSnapshot) -> Bool {
        snapshot.lists.contains { $0.id == listID }
    }
}
