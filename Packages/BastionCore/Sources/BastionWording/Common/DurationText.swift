import Foundation

/// How lengths of time are put into words and numerals: countdowns (`37:42`), durations in
/// a sentence (`24 hours`) and short labels (`25 min`).
public enum DurationText {
    /// Remaining time as `37:42`, or `1:17:42` from an hour up.
    public static func text(forSeconds seconds: Double) -> String {
        let (hours, _, _) = clockParts(forSeconds: seconds)
        let rounded = roundedDuration(forSeconds: seconds)
        return hours > 0
            ? clockText(rounded, pattern: .hourMinuteSecond)
            : clockText(rounded, pattern: .minuteSecond)
    }

    /// The same time split for the large numerals: `37:42` alone under an hour; from an hour
    /// up `1:17` with the seconds (`42`) apart, which `CountdownNumeral` draws small.
    ///
    /// Gotcha: the hours and minutes are rounded down, not to the nearest minute, or `1:17`
    /// would read `1:18` from 1:17:30 on while its seconds still say 30.
    public static func numeralParts(forSeconds seconds: Double) -> (main: String, smallSeconds: String?) {
        let (hours, _, rest) = clockParts(forSeconds: seconds)
        let rounded = roundedDuration(forSeconds: seconds)
        guard hours > 0 else {
            return (clockText(rounded, pattern: .minuteSecond), nil)
        }
        let main = clockText(rounded, pattern: .hourMinute(padHourToLength: 1, roundSeconds: .down))
        return (main, rest.formatted(.number.precision(.integerLength(2)).locale(clockLocale)))
    }

    /// Gotcha: countdowns are written the same in every region, with Latin digits and a
    /// colon. The format styles follow the region otherwise ("37.42" in some), which would
    /// differ from the shield's countdown (`countdownText` in `Bastion/Shield/shield.html`)
    /// and break `CountdownNumeral`'s check for a leading "1".
    private static let clockLocale = Locale(identifier: "en_US_POSIX")

    private static func clockText(_ duration: Duration, pattern: Duration.TimeFormatStyle.Pattern) -> String {
        duration.formatted(.time(pattern: pattern).locale(clockLocale))
    }

    /// The same time in words with units, for VoiceOver: `37 minutes 42 seconds`,
    /// `1 hour 17 minutes 42 seconds`, `25 minutes`. Parts that are zero are left out, down
    /// to `0 seconds`.
    ///
    /// Gotcha: the clock string alone may be read as a time of day or as two numbers.
    /// Must match `countdownWords` in `Bastion/Shield/shield.html`.
    public static func spokenText(forSeconds seconds: Double) -> String {
        let (hours, minutes, rest) = clockParts(forSeconds: seconds)
        let parts = [(hours, "hour", "hours"), (minutes, "minute", "minutes"), (rest, "second", "seconds")]
            .filter { count, _, _ in count > 0 }
            .map { count, one, other in CountText.text(count, one: one, other: other) }
        return parts.isEmpty ? "0 seconds" : parts.joined(separator: " ")
    }

    /// Whole hours, minutes and seconds of a time left, rounded to the second and never
    /// below zero.
    private static func clockParts(forSeconds seconds: Double) -> (hours: Int, minutes: Int, seconds: Int) {
        let total = max(0, Int(seconds.rounded()))
        return (total / 3_600, (total % 3_600) / 60, total % 60)
    }

    /// The time left as a `Duration` of whole seconds, never below zero, so the formatted
    /// clock and `clockParts` agree on every second.
    private static func roundedDuration(forSeconds seconds: Double) -> Duration {
        .seconds(max(0, Int(seconds.rounded())))
    }

    /// A duration in words for buttons and labels: `25 min`, `1 h 30`.
    public static func label(forDuration seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 60 {
            return "\(minutes) min"
        }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60)"
    }

    /// A cooldown in words (`24 hours`), or `nil` when it is under a minute: such a wait is
    /// worded as "instant" everywhere. Gotcha: wording only. The daemon queues a change
    /// behind any cooldown above zero.
    public static func waitWords(forDuration seconds: Double) -> String? {
        seconds >= 60 ? words(forDuration: seconds) : nil
    }

    /// The help of an editor's Delete button: `Deletes it at once` when the deletion blocks
    /// nothing (`isInstant`, worked out by the core's rule) or the cooldown is worded as
    /// instant, otherwise `Takes 24 hours`.
    public static func deletionHelp(isInstant: Bool, cooldown seconds: Double) -> String {
        guard !isInstant, let wait = waitWords(forDuration: seconds) else {
            return "Deletes it at once"
        }
        return "Takes \(wait)"
    }

    /// A wait in whole minutes as an adjective, for "after a 10-minute wait", or `nil` when
    /// it is under a minute.
    public static func minuteAdjective(forDuration seconds: Double) -> String? {
        let minutes = Int(seconds / 60)
        return minutes > 0 ? "\(minutes)-minute" : nil
    }

    /// A cooldown in words, for a sentence: `24 hours`, `30 minutes`, `3 days`.
    public static func words(forDuration seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        if minutes < 60 {
            return CountText.text(minutes, one: "minute", other: "minutes")
        }
        if minutes % 60 != 0 {
            return "\(hours) h \(minutes % 60) min"
        }
        // Gotcha: one day stays "24 hours", the wording of the default cooldown.
        if hours >= 48, hours % 24 == 0 {
            return CountText.text(hours / 24, one: "day", other: "days")
        }
        return CountText.text(hours, one: "hour", other: "hours")
    }

    /// A cooldown as the value of a setting: `10 min`, `24 hours`, `7 days`, `No wait`.
    public static func settingValue(forDuration seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes == 0 {
            return "No wait"
        }
        return minutes < 60 ? "\(minutes) min" : words(forDuration: seconds)
    }

    /// Time left on something that waits, coarse on purpose: whole hours rounded down from an
    /// hour up (`23 h`), minutes below (`42 min`).
    ///
    /// Gotcha: minutes are rounded up and never 0, so the label does not promise less time
    /// than is left: 90 seconds are `2 min`, the last minute is `1 min`.
    public static func coarseLabel(forRemaining seconds: Double) -> String {
        if seconds >= 3_600 {
            return "\(Int(seconds / 3_600)) h"
        }
        let minutes = max(1, Int((seconds / 60).rounded(.up)))
        return "\(minutes) min"
    }
}
