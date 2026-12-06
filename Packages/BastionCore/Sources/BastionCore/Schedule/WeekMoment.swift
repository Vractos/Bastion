import Foundation

/// A moment as a schedule sees it: which day of the week, and how many minutes after
/// midnight, on the local clock.
public struct WeekMoment: Sendable, Equatable {
    public static let minutesPerDay = 24 * 60

    public let weekday: Weekday
    public let minuteOfDay: Int

    public init(weekday: Weekday, minuteOfDay: Int) {
        self.weekday = weekday
        self.minuteOfDay = minuteOfDay
    }

    /// The local moment of a date in a time zone, as the app works it out for its wording.
    public init(date: Date, timeZone: TimeZone) {
        self.init(secondsSince1970: date.timeIntervalSince1970, utcOffset: timeZone.secondsFromGMT(for: date))
    }

    /// The local moment of a point in time, given how far local time is ahead of UTC then.
    ///
    /// Gotcha: plain arithmetic, no `Calendar`. The daemon and the tests must agree on the
    /// answer whatever the process's own time zone or locale is, and the offset passed in
    /// already carries daylight saving time. 1 January 1970 was a Thursday.
    public init(secondsSince1970: TimeInterval, utcOffset: Int) {
        let day = LocalDay.number(secondsSince1970: secondsSince1970, utcOffset: utcOffset)
        let secondOfDay = LocalDay.secondsIntoDay(secondsSince1970: secondsSince1970, utcOffset: utcOffset)
        weekday = Weekday.thursday.advanced(by: day)
        // Never negative, so cutting off the fraction rounds down.
        minuteOfDay = Int(secondOfDay) / 60
    }
}
