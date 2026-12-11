import BastionCore
import Foundation

/// Daily limits at work: counting usage, clearing it at local midnight, and noticing when
/// usage can no longer be measured.
///
/// The app only says *which* limits are in use; the time comes from the daemon's own clock.
/// And the direction of every doubt is fixed: when the daemon does not know how long a
/// limited site is being used, the site is blocked, never open.
extension BlockingState {
    /// Takes in the app's once-a-second report.
    ///
    /// - `.measuring`: every limit in `limitIDs` is charged the trusted time since the
    ///   report before, at most `PolicyLimits.longestCreditedUsageGap`, and usage counts as
    ///   measured again. An unknown ID is ignored: the limit may have been deleted a moment
    ///   ago.
    /// - `.interrupted`: nothing at all. The app cannot see for a moment, which proves
    ///   nothing was measured, so it is no sign that usage is being measured either; after
    ///   `PolicyLimits.usageSilenceBeforeBlocking` of it limited sites are blocked.
    /// - `.unmeasurable`: usage is unmeasured at once, so limited sites are blocked in this
    ///   very answer, and the count starts again from here: the time up to this report is
    ///   never charged, now or by the measured report that ends it.
    ///
    /// Gotcha: the app sends no amount of time on purpose. A report that is sent twice
    /// charges the second time for the instant between the two, and a late one is capped,
    /// so no way of sending reports adds usage that did not happen or takes any back.
    ///
    /// Gotcha: switching between a browser Bastion cannot read and any other app blocks
    /// and unblocks limited sites each time, and so may rewrite the hosts file and flush
    /// the DNS cache each time (the daemon writes only when the blocked names change). The
    /// unmeasurable seconds are never free: they are blocked from the first report. The
    /// measured ones are charged as always, from the report before, whichever kind it was.
    @discardableResult
    public mutating func reportUsage(
        limitIDs: Set<UUID>, measurement: UsageMeasurement, at reading: ClockReading
    ) -> [StateEvent] {
        transaction(at: reading) { state in
            switch measurement {
            case .measuring:
                let events = state.chargeUsage(to: limitIDs)
                state.lastMeasuredUsageReport = state.clock.now
                state.isUsageUnmeasurable = false
                return events
            case .interrupted:
                return []
            case .unmeasurable:
                // Moving the start of the count here is what keeps this time uncharged: the
                // next measured report charges only the time after it.
                state.lastMeasuredUsageReport = state.clock.now
                state.isUsageUnmeasurable = true
                return []
            }
        }
    }

    func usedSeconds(of limit: DailyLimit) -> TimeInterval {
        usage.seconds(for: limit.id)
    }

    func isUsedUp(_ limit: DailyLimit) -> Bool {
        switch limit.definition.allowance {
        case .timePerDay:
            usedSeconds(of: limit) >= limit.definition.secondsPerDay
        case .opens(let count, _, _):
            // The last open still runs until its end: only then is the day used up.
            opensUsed(of: limit) >= count && !isOpenRunning(limit)
        }
    }

    /// Brings the usage counted in line with the configuration and the clock: forgets
    /// deleted limits and starts a new day after local midnight.
    mutating func updateUsageDay() -> [StateEvent] {
        usage.keepOnly(Set(configuration.limits.map(\.id)))
        return startNewDayIfNeeded()
    }

    /// Called with the trusted time between two updates of the state.
    ///
    /// Gotcha: the trusted clock keeps counting while the Mac sleeps and while the daemon is
    /// restarted. A gap this long means the daemon itself was not running, and the app could
    /// not have reported to it. Without moving the last report forward, every wake would
    /// look like hours of silence and block all limited sites until the app's next report.
    mutating func skipUsageSilence(whileNotRunningFor elapsed: TimeInterval) {
        guard elapsed > PolicyLimits.longestGapWhileDaemonRuns, let lastReport = lastMeasuredUsageReport else {
            return
        }
        lastMeasuredUsageReport = lastReport.adding(elapsed)
    }

    private mutating func chargeUsage(to limitIDs: Set<UUID>) -> [StateEvent] {
        // The first measured report only starts the count: there is no earlier one to
        // measure from.
        guard let lastReport = lastMeasuredUsageReport else {
            return []
        }
        let charge = min(clock.now.seconds - lastReport.seconds, PolicyLimits.longestCreditedUsageGap)
        guard charge > 0 else {
            return []
        }
        var events: [StateEvent] = []
        // The daemon must not trust the app's IDs: an opens limit is never charged, whatever
        // the report names, and neither is a limit an emergency pass lifted for the day.
        for limit in configuration.limits
        where limitIDs.contains(limit.id) && !limit.definition.allowance.isOpens && !isUsedUp(limit)
            && !isLiftedByPass(limit) {
            usage.setSeconds(min(usedSeconds(of: limit) + charge, limit.definition.secondsPerDay), for: limit.id)
            if isUsedUp(limit) {
                events.append(.limitReached(limitID: limit.id))
            }
        }
        return events
    }

    /// The reset follows the local wall clock by nature ("until tomorrow"), like schedules.
    /// The wall clock can be set by the user, so the trusted clock has a say as well.
    ///
    /// Gotcha: only a day that is *later* than the stored one starts afresh. Setting the
    /// date back must not clear usage, and must not lower the stored day either: otherwise
    /// setting it back and forward again would clear usage each time.
    ///
    /// Gotcha: a later day alone is not enough. Each step of the date further forward is a
    /// later day again, so the new day also has to wait until the shortest real day has
    /// passed on the trusted clock since the day before started.
    ///
    /// Gotcha: after the date was set forward and back, the stored day is ahead of the
    /// clock, and no midnight would clear usage until the real date caught up. While that
    /// lasts, a new day starts once 24 hours of trusted time have passed since the last one
    /// started. It is the passing of a real day that clears usage then, never the date.
    private mutating func startNewDayIfNeeded() -> [StateEvent] {
        let today = clock.lastReading.localDay
        let sinceDayStarted = clock.now.seconds - usageDayStartedAt.seconds
        if today > usage.day, sinceDayStarted >= PolicyLimits.shortestUsageDay {
            return startNewDay(today, startedAt: startOfDayReached())
        }
        if today < usage.day, sinceDayStarted >= Double(LocalDay.secondsPerDay) {
            return startNewDay(usage.day, startedAt: clock.now)
        }
        return []
    }

    /// When the local day that the clock has reached started: at its midnight, not now.
    /// A Mac that slept through midnight clears usage on waking, and the midnight after
    /// that must not be held back for coming less than a day later.
    ///
    /// Gotcha: the midnight is only as true as the wall clock, so it is never taken to be
    /// sooner than the shortest day after the day before. A date set to one second before
    /// midnight would otherwise place the start a day back and let the next step forward
    /// through at once.
    private func startOfDayReached() -> TrustedInstant {
        max(clock.lastLocalMidnight, usageDayStartedAt.adding(PolicyLimits.shortestUsageDay))
    }

    private mutating func startNewDay(_ day: Int, startedAt start: TrustedInstant) -> [StateEvent] {
        let hadUsage = !usage.isEmpty
        usage = DailyUsage(day: day)
        usageDayStartedAt = start
        return hadUsage ? [.dailyUsageReset] : []
    }

    mutating func updateUsageMeasurement() -> [StateEvent] {
        let isReportRecent = lastMeasuredUsageReport.map {
            clock.now.seconds - $0.seconds <= PolicyLimits.usageSilenceBeforeBlocking
        } ?? false
        let isMeasured = isReportRecent && !isUsageUnmeasurable
        guard isMeasured != isUsageMeasured else {
            return []
        }
        isUsageMeasured = isMeasured
        return [isMeasured ? .usageMeasurementRestored : .usageMeasurementLost]
    }
}
