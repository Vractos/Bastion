import BastionTestSupport
import BastionWording
import Foundation

/// Fixed moments, time zones and regions for the wording tests, so a sentence does not
/// depend on the machine's day, time zone or 12/24-hour setting.
///
/// Gotcha: a 12-hour time is written with a narrow no-break space before AM or PM
/// (`1:42\u{202F}PM`), not a plain space. `twelveHour(_:)` writes the expected text that way.
enum FixedContext {
    struct UnknownTimeZone: Error, CustomStringConvertible {
        let identifier: String
        var description: String { "'\(identifier)' is not a known time zone" }
    }

    /// A Thursday morning, the moment most tests are written at.
    static let thursdayMorning = "2026-11-19T10:00:00Z"

    /// A 24-hour clock without a leading zero, and the day before the month: `9:05`, `13:42`,
    /// `21 Nov`.
    static func british(at iso: String = thursdayMorning, timeZone: String = "UTC") throws -> WordingContext {
        try context(at: iso, timeZone: timeZone, locale: "en_GB")
    }

    /// A 12-hour clock: `1:42 PM`, `Nov 21`.
    static func american(at iso: String = thursdayMorning, timeZone: String = "UTC") throws -> WordingContext {
        try context(at: iso, timeZone: timeZone, locale: "en_US")
    }

    /// `1:42 PM` as the 12-hour clock writes it.
    static func twelveHour(_ time: String, _ period: String) -> String {
        "\(time)\u{202F}\(period)"
    }

    private static func context(at iso: String, timeZone identifier: String, locale: String) throws -> WordingContext {
        guard let timeZone = TimeZone(identifier: identifier) else {
            throw UnknownTimeZone(identifier: identifier)
        }
        return WordingContext(
            now: try Fixture.date(iso),
            calendar: Calendar(identifier: .gregorian),
            timeZone: timeZone,
            locale: Locale(identifier: locale)
        )
    }
}
