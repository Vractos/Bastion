import BastionCore
import Foundation

/// Everything the daemon knows, plus the only ways to change it.
///
/// The rule the whole product rests on is enforced here: **blocking more is instant, blocking
/// less waits.** Requests arrive as `Change` values or session calls; the state decides what
/// they are allowed to do.
///
/// Three properties of the API keep that rule honest:
/// - Every call takes the current `ClockReading` and brings the state up to date first, so no
///   decision is ever made on stale timers.
/// - Every call is a transaction: if it throws, the state is exactly as it was before.
/// - Every call returns the `StateEvent`s it caused, including timers that ran out meanwhile.
///
/// Gotcha: this type must never cross to the app. It is `Codable` only for the state file;
/// decoding one from a client would let that client invent any state. The app receives a
/// `StatusSnapshot` instead, and cannot link this module at all.
public struct BlockingState: Sendable, Equatable {
    public internal(set) var clock: TrustedClock
    public internal(set) var configuration: BlockConfiguration
    public internal(set) var session: FocusSession?
    public internal(set) var pendingChanges: [PendingChange]
    /// The schedules whose window was open at the last update. Kept so that a window
    /// opening or closing shows up as an event, which is what makes the daemon rewrite the
    /// hosts file.
    public internal(set) var activeScheduleIDs: Set<UUID>
    /// How long each daily limit has been used today.
    public internal(set) var usage: DailyUsage
    /// When the day that `usage` counts started, on the trusted clock. The next day cannot
    /// start sooner than `PolicyLimits.shortestUsageDay` after it, whatever the date says.
    public internal(set) var usageDayStartedAt: TrustedInstant
    /// Where usage is counted from: when the app last reported usage while it could measure
    /// it, or said that usage cannot be measured at all (`UsageMeasurement.unmeasurable`).
    /// `nil` until it first does either.
    ///
    /// Gotcha: the saved name is older than the second meaning. An unmeasurable report sets
    /// it too, so that the time before it is never charged; `isUsageUnmeasurable` is what
    /// keeps that report from counting as measured.
    public internal(set) var lastMeasuredUsageReport: TrustedInstant?
    /// `true` from a report that usage cannot be measured (a browser Bastion cannot read is
    /// in front) until the next one that measures. While it is, usage is not measured,
    /// however recent the last report.
    public internal(set) var isUsageUnmeasurable: Bool
    /// Whether that report is recent enough to trust the usage counted. While it is not,
    /// every site under a daily limit is blocked. Kept so that losing and regaining it shows
    /// up as an event, which is what makes the daemon rewrite the hosts file.
    public internal(set) var isUsageMeasured: Bool
    /// The last open of each opens limit, at most one per limit: running, or ended with its
    /// gap counted from its end. Kept until the limit is deleted or stops being an opens limit.
    public internal(set) var openTimers: [OpenTimer]
    /// When each emergency pass of the last week was used, oldest first. A pass comes back
    /// `PolicyLimits.emergencyPassRecharge` after its use, on the trusted clock.
    public internal(set) var emergencyPassUses: [TrustedInstant]
    /// The limits and schedules that a pass lifted and that are still lifted.
    var passLifts: [PassLift]

    /// A fresh state with nothing blocked, whose clock starts now.
    public init(startingAt reading: ClockReading) {
        clock = TrustedClock(startingAt: reading)
        configuration = BlockConfiguration()
        session = nil
        pendingChanges = []
        activeScheduleIDs = []
        usage = DailyUsage(day: reading.localDay)
        usageDayStartedAt = clock.lastLocalMidnight
        lastMeasuredUsageReport = nil
        isUsageUnmeasurable = false
        isUsageMeasured = false
        openTimers = []
        emergencyPassUses = []
        passLifts = []
    }

    /// Moves time forward: ends a finished session, applies the changes that came due, ends
    /// the opens whose time ran out, opens or closes schedule windows, clears usage after
    /// local midnight and notices when usage is no longer being reported.
    /// The daemon calls this on every tick and once right after loading the state file.
    @discardableResult
    public mutating func advance(to reading: ClockReading) -> [StateEvent] {
        moveTimeForward(to: reading) + updateUsageMeasurement()
    }

    /// Runs one request against an up-to-date copy and keeps the result only if it succeeds.
    ///
    /// Gotcha: whether usage is still measured is decided once, after the request, not when
    /// time is moved forward. A usage report that arrives just past the silence allowance
    /// would otherwise be answered with "measurement lost" and "measurement restored" in
    /// one go, for a moment in which nothing was ever unmeasured.
    mutating func transaction<Failure: Error>(
        at reading: ClockReading,
        _ request: (inout BlockingState) throws(Failure) -> [StateEvent]
    ) throws(Failure) -> [StateEvent] {
        var next = self
        var events = next.moveTimeForward(to: reading)
        events += try request(&next)
        // A lowered minutes-each or an applied kind change ends or drops the open in the same
        // answer.
        events += next.updateOpens()
        // A schedule that was just added or edited may be open, or closed, right now.
        events += next.updateActiveSchedules()
        // A limit that was just deleted takes its usage with it.
        events += next.updateUsageDay()
        events += next.updatePassLifts()
        events += next.updateUsageMeasurement()
        self = next
        return events
    }

    /// Everything `advance` does except deciding whether usage is still measured.
    private mutating func moveTimeForward(to reading: ClockReading) -> [StateEvent] {
        let elapsed = clock.advance(to: reading)
        skipUsageSilence(whileNotRunningFor: elapsed)
        return endSessionIfFinished() + applyDueChanges() + updateOpens() + updateActiveSchedules()
            + updateUsageDay() + updatePassLifts()
    }

    private mutating func endSessionIfFinished() -> [StateEvent] {
        guard let running = session, clock.hasReached(running.end) else {
            return []
        }
        session = nil
        return [.sessionEnded(sessionID: running.id)]
    }

    /// Schedules follow the local wall clock by nature ("weekdays, 09:00 to 18:00"), unlike
    /// every other timer here, which runs on the trusted clock.
    private mutating func updateActiveSchedules() -> [StateEvent] {
        let moment = clock.lastReading.weekMoment
        let open = configuration.schedules.filter { $0.definition.isOpen(at: moment) }.map(\.id)
        let before = activeScheduleIDs
        let nowOpen = Set(open)
        guard nowOpen != before else {
            return []
        }
        activeScheduleIDs = nowOpen
        let ended = before.subtracting(open).sorted { $0.uuidString < $1.uuidString }
        let started = open.filter { !before.contains($0) }
        return ended.map { StateEvent.scheduleEnded(scheduleID: $0) }
            + started.map { StateEvent.scheduleStarted(scheduleID: $0) }
    }

    /// Takes the matching changes out of the queue and returns them, in queue order.
    mutating func removePendingChanges(where matches: (PendingChange) -> Bool) -> [PendingChange] {
        let removed = pendingChanges.filter(matches)
        pendingChanges.removeAll(where: matches)
        return removed
    }

    private mutating func applyDueChanges() -> [StateEvent] {
        let clock = clock
        let due = removePendingChanges(where: { clock.hasReached($0.appliesAt) })
            .sorted { $0.appliesAt < $1.appliesAt }

        var events: [StateEvent] = []
        for pending in due {
            let changedSomething = configuration.apply(pending.change)
            events.append(
                changedSomething ? .changeApplied(change: pending.change) : .changeDropped(pendingChangeID: pending.id)
            )
        }
        return events
    }
}

extension BlockingState: Codable {
    private enum CodingKeys: String, CodingKey {
        case clock
        case configuration
        case session
        case pendingChanges
        case activeScheduleIDs
        case usage
        case usageDayStartedAt
        case lastMeasuredUsageReport
        case isUsageUnmeasurable
        case isUsageMeasured
        case openTimers
        case emergencyPassUses
        case passLifts
    }

    /// Written by hand so that fields added later get a default instead of failing the whole
    /// file (see `BlockConfiguration.init(from:)`).
    ///
    /// Gotcha: the clock and the configuration are required. A file without its configuration
    /// is damaged, not old, and loading it as "nothing blocked" would be the worst outcome.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        clock = try container.decode(TrustedClock.self, forKey: .clock)
        configuration = try container.decode(BlockConfiguration.self, forKey: .configuration)
        session = try container.decodeIfPresent(FocusSession.self, forKey: .session)
        pendingChanges = try container.decodeIfPresent([PendingChange].self, forKey: .pendingChanges) ?? []
        activeScheduleIDs = try container.decodeIfPresent(Set<UUID>.self, forKey: .activeScheduleIDs) ?? []
        // A file from before daily limits has no usage: it starts on the day it was saved.
        usage = try container.decodeIfPresent(DailyUsage.self, forKey: .usage)
            ?? DailyUsage(day: clock.lastReading.localDay)
        // A file from before this was saved: the day is taken to have started at the last
        // local midnight, as it does for a state that is new.
        usageDayStartedAt = try container.decodeIfPresent(TrustedInstant.self, forKey: .usageDayStartedAt)
            ?? clock.lastLocalMidnight
        lastMeasuredUsageReport = try container.decodeIfPresent(TrustedInstant.self, forKey: .lastMeasuredUsageReport)
        // A file saved before this field existed (no report could say this): as it was then.
        // `isUsageMeasured` below still keeps limited sites blocked until the app reports.
        isUsageUnmeasurable = try container.decodeIfPresent(Bool.self, forKey: .isUsageUnmeasurable) ?? false
        // Not measured unless the file says so: limited sites stay blocked until the app
        // reports again.
        isUsageMeasured = try container.decodeIfPresent(Bool.self, forKey: .isUsageMeasured) ?? false
        // A file from before opens: none was ever started.
        openTimers = try container.decodeIfPresent([OpenTimer].self, forKey: .openTimers) ?? []
        // A file from before passes: none was ever used.
        emergencyPassUses = try container.decodeIfPresent([TrustedInstant].self, forKey: .emergencyPassUses) ?? []
        passLifts = try container.decodeIfPresent([PassLift].self, forKey: .passLifts) ?? []
    }
}
