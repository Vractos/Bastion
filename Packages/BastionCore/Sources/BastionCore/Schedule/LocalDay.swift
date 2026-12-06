import Foundation

/// Calendar days on the local clock, counted from 1 January 1970. Daily limits use the
/// number to notice that local midnight has passed.
public enum LocalDay {
    public static let secondsPerDay = 24 * 60 * 60

    /// The day a point in time falls on, given how far local time is ahead of UTC then.
    ///
    /// Gotcha: plain arithmetic, no `Calendar`, for the same reason as in `WeekMoment`: the
    /// daemon and the tests must agree whatever the process's own time zone is.
    public static func number(secondsSince1970: TimeInterval, utcOffset: Int) -> Int {
        let localSeconds = Int(secondsSince1970.rounded(.down)) + utcOffset
        return Int((Double(localSeconds) / Double(secondsPerDay)).rounded(.down))
    }

    /// How long ago local midnight was at a point in time, in seconds: from 0 up to, but
    /// never reaching, a whole day.
    public static func secondsIntoDay(secondsSince1970: TimeInterval, utcOffset: Int) -> TimeInterval {
        let day = number(secondsSince1970: secondsSince1970, utcOffset: utcOffset)
        return secondsSince1970 + Double(utcOffset) - Double(day * secondsPerDay)
    }
}
