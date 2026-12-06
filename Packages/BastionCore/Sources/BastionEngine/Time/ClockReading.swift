import BastionCore
import Foundation

/// One moment, read from the clocks the daemon has. Passed in everywhere, so tests control time.
public struct ClockReading: Sendable, Equatable {
    /// Identifies the current boot (`kern.bootsessionuuid`). Changes on every restart.
    public let bootSession: String
    /// Seconds since boot on the continuous clock, which keeps counting while the Mac sleeps
    /// and cannot be set by the user.
    public let secondsSinceBoot: TimeInterval
    /// The wall clock, which the user *can* change in System Settings.
    public let wallTime: Date
    /// How many seconds local time is ahead of UTC at this moment (daylight saving time
    /// included). Only schedules and the midnight reset of daily limits use it: they follow
    /// the local clock by nature.
    public let utcOffset: Int

    public init(bootSession: String, secondsSinceBoot: TimeInterval, wallTime: Date, utcOffset: Int) {
        self.bootSession = bootSession
        self.secondsSinceBoot = secondsSinceBoot
        self.wallTime = wallTime
        self.utcOffset = utcOffset
    }

    /// Day of the week and time of day on the local clock.
    public var weekMoment: WeekMoment {
        WeekMoment(secondsSince1970: wallTime.timeIntervalSince1970, utcOffset: utcOffset)
    }

    /// The calendar day on the local clock, as a number that goes up by one at midnight.
    public var localDay: Int {
        LocalDay.number(secondsSince1970: wallTime.timeIntervalSince1970, utcOffset: utcOffset)
    }

    /// How long ago local midnight was on the local clock, in seconds.
    public var secondsIntoLocalDay: TimeInterval {
        LocalDay.secondsIntoDay(secondsSince1970: wallTime.timeIntervalSince1970, utcOffset: utcOffset)
    }
}

extension ClockReading: Codable {
    private enum CodingKeys: String, CodingKey {
        case bootSession
        case secondsSinceBoot
        case wallTime
        case utcOffset
    }

    /// Written by hand so a state file from before schedules, which has no offset, still loads.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        bootSession = try container.decode(String.self, forKey: .bootSession)
        secondsSinceBoot = try container.decode(TimeInterval.self, forKey: .secondsSinceBoot)
        wallTime = try container.decode(Date.self, forKey: .wallTime)
        utcOffset = try container.decodeIfPresent(Int.self, forKey: .utcOffset) ?? 0
    }
}
