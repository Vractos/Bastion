import BastionCore
import Foundation

/// Opens limits at work: starting an open, ending it on the trusted clock, and the gap after
/// it. The count of today's opens lives in `usage`; the last open of each limit in
/// `openTimers`.
extension BlockingState {
    /// Starts an open of an opens limit: its sites are unblocked for `minutesEach` minutes on the
    /// trusted clock. Not a `Change`: it changes no configuration and spends only what the limit
    /// itself allows, so it can never unblock more than the limit's own source. Refused by
    /// `OpenAvailability`, the rule the app's button and shield follow too.
    ///
    /// Gotcha: this is the one sanctioned exception to "every loosening is a `Change` that
    /// waits". Spending the allowance is the limit's own rule, set up (and guarded by the
    /// cooldown) when the limit was made, so waiting here would only repeat that rule.
    @discardableResult
    public mutating func startOpen(limitID: UUID, at reading: ClockReading) throws(PolicyError) -> [StateEvent] {
        try transaction(at: reading) { state throws(PolicyError) in
            let limit = try state.configuration.limit(limitID)
            let availability = OpenAvailability.of(
                state.status(of: limit), lists: state.configuration.lists, activeBlocks: state.currentActiveBlocks
            )
            if let refusal = availability.refusal(limitID: limitID) {
                throw refusal
            }
            guard case .opens(_, let minutesEach, _) = limit.definition.allowance else {
                throw .notAnOpensLimit(limitID: limitID)
            }
            state.usage.addOpen(for: limitID)
            let now = state.clock.now
            let timer = OpenTimer(
                limitID: limitID, startedAt: now, plannedEnd: now.adding(Double(minutesEach) * 60), endedAt: nil
            )
            state.openTimers.removeAll { $0.limitID == limitID }
            state.openTimers.append(timer)
            return [.openStarted(limitID: limitID)]
        }
    }

    /// Whether an open of this limit runs right now.
    ///
    /// Gotcha: checks the due end itself rather than trusting `endedAt` alone, so between two
    /// updates an open whose time ran out already counts as ended (fail closed).
    func isOpenRunning(_ limit: DailyLimit) -> Bool {
        runningOpenEnd(of: limit) != nil
    }

    /// When the running open of this limit ends; `nil` while none runs.
    func runningOpenEnd(of limit: DailyLimit) -> TrustedInstant? {
        guard let timer = timer(of: limit), timer.endedAt == nil, let due = dueEnd(of: timer, in: limit),
              !clock.hasReached(due)
        else {
            return nil
        }
        return due
    }

    /// When the gap after the last open of this limit ends, while it runs; `nil` while an open
    /// runs, before the first open and once the gap is over.
    func gapEnd(of limit: DailyLimit) -> TrustedInstant? {
        guard case .opens(_, _, let gapMinutes) = limit.definition.allowance,
              let timer = timer(of: limit),
              let end = recordedEnd(of: timer, in: limit)
        else {
            return nil
        }
        let gapEnd = end.adding(Double(gapMinutes) * 60)
        return clock.hasReached(gapEnd) ? nil : gapEnd
    }

    /// Opens of this limit started today.
    func opensUsed(of limit: DailyLimit) -> Int {
        usage.opens(for: limit.id)
    }

    /// Brings the open timers in line with the configuration and the clock: drops the timers
    /// of limits that are gone or are no longer opens limits, and ends the opens whose time ran
    /// out. A gap ending needs no event: the sites stay blocked.
    ///
    /// An applied deletion or kind change has already returned `changeApplied`, which rewrites
    /// the hosts file, so dropping its timer needs no event of its own.
    ///
    /// Gotcha: a natural end is recorded at its planned end even when the tick (or the wake
    /// after sleep) is late, so the gap counts from the real end. An end brought forward by an
    /// edit is recorded when the edit applied (the site was open until then), never earlier,
    /// so lowering minutes-each cannot bring the next open closer. Across a reboot
    /// `TrustedClock` measures by the wall clock (never negative), so an open ends on time
    /// after a restart; setting the date forward while the Mac is off also shortens the gap
    /// and can bring a new day's opens early, like sessions (Known limits).
    mutating func updateOpens() -> [StateEvent] {
        let limits = configuration.limits
        openTimers.removeAll { timer in
            !(limits.first { $0.id == timer.limitID }?.definition.allowance.isOpens ?? false)
        }
        var events: [StateEvent] = []
        for index in openTimers.indices where openTimers[index].endedAt == nil {
            let timer = openTimers[index]
            guard let limit = limits.first(where: { $0.id == timer.limitID }),
                  let due = dueEnd(of: timer, in: limit),
                  clock.hasReached(due)
            else {
                continue
            }
            openTimers[index].endedAt = min(timer.plannedEnd, clock.now)
            events.append(.openEnded(limitID: timer.limitID))
        }
        return events
    }

    private func timer(of limit: DailyLimit) -> OpenTimer? {
        openTimers.first { $0.limitID == limit.id }
    }

    /// When the open ends by the limit's current minutes-each: a lowered one ends it sooner,
    /// and nothing ever lengthens it past its planned end. `nil` for a limit that is not an
    /// opens limit.
    private func dueEnd(of timer: OpenTimer, in limit: DailyLimit) -> TrustedInstant? {
        guard case .opens(_, let minutesEach, _) = limit.definition.allowance else {
            return nil
        }
        return min(timer.plannedEnd, timer.startedAt.adding(Double(minutesEach) * 60))
    }

    /// When the open ended: as recorded, or, between two updates, as `updateOpens` will
    /// record it. `nil` while it runs.
    private func recordedEnd(of timer: OpenTimer, in limit: DailyLimit) -> TrustedInstant? {
        if let endedAt = timer.endedAt {
            return endedAt
        }
        guard let due = dueEnd(of: timer, in: limit), clock.hasReached(due) else {
            return nil
        }
        return min(timer.plannedEnd, clock.now)
    }
}
