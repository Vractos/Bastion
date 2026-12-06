import BastionCore
import BastionEngine
import Foundation
import Synchronization

/// A `ClockSource` the test moves by hand, safe to share with the coordinator actor.
final class ManualClockSource: ClockSource {
    private struct Condition {
        var clock = FakeClock()
        var isBroken = false
    }

    private let condition = Mutex(Condition())

    func reading() throws(ClockSourceError) -> ClockReading {
        let (reading, isBroken) = condition.withLock { ($0.clock.reading, $0.isBroken) }
        guard !isBroken else {
            throw .continuousClockUnavailable
        }
        return reading
    }

    /// The wall clock now, to count a status's end times from.
    var wallTime: Date {
        condition.withLock { $0.clock.wallTime }
    }

    func pass(_ seconds: Double) {
        condition.withLock { $0.clock.pass(seconds) }
    }

    func pass(until weekday: Weekday, _ hour: Int, _ minuteOfHour: Int = 0) {
        condition.withLock { _ = $0.clock.pass(until: weekday, hour, minuteOfHour) }
    }

    func passUntilMidnight() {
        condition.withLock { _ = $0.clock.passUntilMidnight() }
    }

    func reboot(after seconds: Double) {
        condition.withLock { $0.clock.reboot(after: seconds) }
    }

    /// Makes every reading fail until switched back.
    func setBroken(_ isBroken: Bool) {
        condition.withLock { $0.isBroken = isBroken }
    }
}
