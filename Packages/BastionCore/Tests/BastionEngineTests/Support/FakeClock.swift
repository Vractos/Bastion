import BastionCore
import BastionEngine
import Foundation

/// A hand-driven clock: tests say exactly how each of the daemon's clocks moves.
struct FakeClock {
    private(set) var bootSession = "boot-1"
    private(set) var secondsSinceBoot: Double = 1_000
    private(set) var wallTime = Date(timeIntervalSinceReferenceDate: 800_000_000)
    /// How far local time is ahead of UTC. Tests change it to travel or to start summer time.
    var utcOffset = 0

    var reading: ClockReading {
        ClockReading(
            bootSession: bootSession, secondsSinceBoot: secondsSinceBoot, wallTime: wallTime, utcOffset: utcOffset
        )
    }

    /// Normal passage of time: both clocks move together.
    mutating func pass(_ seconds: Double) {
        secondsSinceBoot += seconds
        wallTime += seconds
    }

    /// The user changes the date in System Settings: only the wall clock moves.
    mutating func setWallClock(forwardBy seconds: Double) {
        wallTime += seconds
    }

    /// Lets time pass until the local clock next shows this day and time. Returns the seconds
    /// that passed; none if it is that minute already.
    @discardableResult
    mutating func pass(until weekday: Weekday, _ hour: Int, _ minuteOfHour: Int = 0) -> Double {
        let now = reading.weekMoment
        let daysAhead = (weekday.rawValue - now.weekday.rawValue + 7) % 7
        var minutes = daysAhead * WeekMoment.minutesPerDay + hour * 60 + minuteOfHour - now.minuteOfDay
        if minutes < 0 {
            minutes += 7 * WeekMoment.minutesPerDay
        }
        // Lands on the start of the minute: drop the seconds already into the current one.
        let secondsIntoMinute = (wallTime.timeIntervalSince1970 + Double(utcOffset)).truncatingRemainder(dividingBy: 60)
        let seconds = Double(minutes) * 60 - (minutes > 0 ? secondsIntoMinute : 0)
        pass(seconds)
        return seconds
    }

    /// Lets time pass until the next local midnight. Returns the seconds that passed.
    @discardableResult
    mutating func passUntilMidnight() -> Double {
        pass(until: reading.weekMoment.weekday.advanced(by: 1), 0)
    }

    /// A restart after the Mac was off for `seconds`: new boot, continuous clock starts over.
    mutating func reboot(after seconds: Double) {
        bootSession += "+"
        secondsSinceBoot = 5
        wallTime += seconds
    }
}

let minute: Double = 60
let hour: Double = 3_600
