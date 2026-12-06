import Foundation

/// The moment and the local conventions a sentence is written for: what "today" and
/// "tomorrow" are counted from, and how times, days and lists are written.
///
/// The helpers never read the clock or the system settings themselves. The app passes
/// `.current` (the default everywhere); tests pass a fixed moment, time zone and locale, so a
/// result does not depend on the machine's day, region or 12/24-hour setting.
public struct WordingContext: Sendable {
    let now: Date
    /// The calendar days are counted in, with `timeZone` and `locale` applied to it.
    let calendar: Calendar
    let timeZone: TimeZone
    /// Carries the 12/24-hour choice from System Settings, and the region's order of day and
    /// month.
    let locale: Locale

    public init(
        now: Date = .now, calendar: Calendar = .current, timeZone: TimeZone = .current, locale: Locale = .current
    ) {
        var localCalendar = calendar
        localCalendar.timeZone = timeZone
        localCalendar.locale = locale
        self.now = now
        self.calendar = localCalendar
        self.timeZone = timeZone
        self.locale = locale
    }

    /// This moment, with the system's calendar, time zone and locale.
    public static var current: WordingContext {
        WordingContext()
    }

    /// The date format style of this context, to which the fields are added:
    /// `dateStyle.weekday(.wide)`.
    var dateStyle: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
    }
}
