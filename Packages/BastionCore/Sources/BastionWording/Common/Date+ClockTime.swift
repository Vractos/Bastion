import Foundation

extension Date {
    /// The time of day as the system writes it: `15:32`, or `3:32 PM` with a 12-hour clock.
    /// The clock, the time zone and the region are the context's.
    public func clockTime(in context: WordingContext = .current) -> String {
        let style = Date.FormatStyle(
            date: .omitted, time: .shortened, locale: context.locale, calendar: context.calendar,
            timeZone: context.timeZone
        )
        return formatted(style)
    }
}
