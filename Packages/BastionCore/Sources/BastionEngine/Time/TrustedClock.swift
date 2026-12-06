import Foundation

/// The single clock all of Bastion's timers run on. It only moves forward, and changing the
/// system time does not move it.
///
/// Within one boot it only trusts the continuous clock. Gotcha: that clock restarts at zero on
/// reboot, so across a restart the wall clock is the only thing left to measure with. Setting
/// the date forward *and* restarting therefore does skip time; that is an accepted limit
/// (docs/ARCHITECTURE.md, "Known limits"). A wall clock set to the past counts as no time
/// at all.
public struct TrustedClock: Sendable, Codable, Equatable {
    public private(set) var now: TrustedInstant
    public private(set) var lastReading: ClockReading

    init(startingAt reading: ClockReading) {
        now = TrustedInstant(seconds: 0)
        lastReading = reading
    }

    /// Returns how much trusted time passed since the reading before.
    @discardableResult
    mutating func advance(to reading: ClockReading) -> TimeInterval {
        let elapsed = TrustedClock.elapsed(from: lastReading, to: reading)
        now = now.adding(elapsed)
        lastReading = reading
        return elapsed
    }

    func hasReached(_ instant: TrustedInstant) -> Bool {
        now >= instant
    }

    /// Where an instant falls on the wall clock, for display only.
    func wallTime(of instant: TrustedInstant) -> Date {
        lastReading.wallTime.addingTimeInterval(instant.seconds - now.seconds)
    }

    /// Where the last local midnight falls on this clock, taking the wall clock's word for
    /// how long ago it was. Before the state existed it is an instant below zero.
    var lastLocalMidnight: TrustedInstant {
        now.adding(-lastReading.secondsIntoLocalDay)
    }

    private static func elapsed(from earlier: ClockReading, to later: ClockReading) -> TimeInterval {
        if earlier.bootSession == later.bootSession {
            return max(0, later.secondsSinceBoot - earlier.secondsSinceBoot)
        }
        return max(0, later.wallTime.timeIntervalSince(earlier.wallTime))
    }
}
