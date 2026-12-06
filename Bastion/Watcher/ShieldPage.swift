import BastionCore
import Foundation

/// Builds the address of the shield page shown instead of a blocked site. The page itself is
/// `shield.html` in the app bundle; everything it shows travels in the query string, which
/// `ShieldQuery` (in the package, where it is tested) puts together and looks up.
enum ShieldPage {
    /// The page's file in the app bundle, without a query; `nil` if it is missing.
    static let fileURL = Bundle.main.url(forResource: "shield", withExtension: "html")

    /// What a shield for `host` and `reason` says now, returning to `returnURL` (the blocked
    /// page, or the page an older shield replaced).
    ///
    /// - Parameters:
    ///   - activeBlocks: what blocks what now, so an opens shield whose host something else
    ///     also blocks shows no button.
    ///   - openToken: the opens limit's current one-time token; `nil` gives no button.
    ///   - linkScheme: the scheme of the button's link (one of `OpenLink.schemes`).
    ///   - clock: the 12- or 24-hour clock the shield writes its times with.
    ///   - now: the moment the countdown is worked out from.
    ///   - timeZone: the local time a schedule closes in.
    static func items(
        returningTo returnURL: String, host: Domain, reason: BlockReason, session: SessionStatus?,
        schedules: [Schedule], limits: [LimitStatus], activeBlocks: ActiveBlocks, openToken: OpenToken?,
        linkScheme: String, appearance: ShieldAppearance, clock: ShieldClock = ShieldPage.clock, now: Date = .now,
        timeZone: TimeZone = .current
    ) -> [URLQueryItem] {
        ShieldQuery.items(
            host: host, reason: reason, session: session, schedules: schedules, limits: limits,
            activeBlocks: activeBlocks, openToken: openToken, linkScheme: linkScheme, clock: clock,
            returnURL: returnURL, appearance: appearance, now: now, timeZone: timeZone
        )
    }

    /// The shield page with `items` as its query; `nil` if the page is missing from the app.
    static func url(items: [URLQueryItem]) -> URL? {
        guard let page = fileURL else {
            return nil
        }
        return url(page: page, items: items)
    }

    /// The clock the app writes its own times with (`Date.clockTime(in:)`), for the shield's end
    /// time. The shield preview names it too.
    ///
    /// Gotcha: read from the hour symbol of the locale's preferred pattern (template `j`),
    /// which carries the 12/24-hour choice from System Settings, not from the length of a
    /// written time, which is longer in some 24-hour regions too ("13 h 00").
    static var clock: ShieldClock {
        ShieldClock(hourPattern: DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "")
    }

    /// `page` with `items` as its query. The shield preview builds its addresses here too.
    static func url(page: URL, items: [URLQueryItem]) -> URL? {
        guard var components = URLComponents(url: page, resolvingAgainstBaseURL: false) else {
            return nil
        }
        // Not `queryItems`: that leaves a `+` in the address to return to, which the page
        // would read as a space (`ShieldQuery`).
        components.percentEncodedQuery = ShieldQuery.percentEncoded(items)
        return components.url
    }
}
