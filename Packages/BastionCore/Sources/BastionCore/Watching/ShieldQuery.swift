import Foundation

/// The query string of the shield page's address, which the page reads with the browser's
/// `URLSearchParams`.
public enum ShieldQuery {
    /// The wording the page uses. Gotcha: the raw values must match the `reason` values that
    /// `Bastion/Shield/shield.html` tests for.
    enum Wording: String {
        case alwaysOn
        case adultPreset
        case session
        case schedule
        case sessionSite
        case scheduleSite
        case dailyLimit
        case usageUnmeasured
        case opens
    }

    /// Whether an opens shield's button can start an open: the value of its `open` item.
    /// Must match Bastion/Shield/shield.html.
    enum OpensState: String {
        /// An open can start now: the button is enabled.
        case ready
        /// The gap after the last open runs: the button waits for the time in `next`.
        case gap
        /// Every open of today is used.
        case used
        /// No open would help from here: one runs already, or something else blocks the
        /// site, or the limit has nothing to open.
        case elsewhere
    }

    /// What the page needs to know.
    ///
    /// - Parameters:
    ///   - countdownEnd: when the session or the schedule's window ends (for their lists and
    ///     their sites of their own alike); ignored for blocks that have no end, and for daily
    ///     limits, which end at midnight without a countdown.
    ///   - clock: how the page writes the end of a block that counts down, so it matches the
    ///     app. Sent only with that end.
    ///   - scheduleName: named on the page when a schedule blocks the site, through one of its
    ///     lists or as a site of its own.
    ///   - limitMinutes: the daily budget, named on the page when it is used up. Left out of
    ///     the query when `nil` (the limit was deleted a moment ago).
    ///   - opens: what an opens shield says about its limit: its state, the opens left, and
    ///     the link its button follows while an open can start (now or after the gap). `nil`
    ///     gives the plain opens wording (the limit was deleted a moment ago). Every other
    ///     reason ignores it.
    ///   - returnURL: the page the tab goes back to once the block is over. The page itself
    ///     never goes there: the tab watcher does, as soon as the daemon says the site is open
    ///     (`ShieldReturn`), so the tab cannot flash between the site and the shield.
    ///     Permanent blocks never go back, so they leave it out.
    ///   - appearance: the accent, always named, and the message, named when there is one.
    ///     Both go on every shield, the permanent ones included: they are how the page
    ///     looks, not what it says about the block. The page reads them as plain text
    ///     (`textContent`) and accepts only the accents it knows.
    ///
    /// Gotcha: a block with an end that is not in the future gets the "always blocked"
    /// wording, but keeps its way back. This happens while the daemon cannot be reached and
    /// the last known session stays blocked past its end; a countdown to the past would
    /// read "0:00" for as long as that lasts.
    public static func items(
        host: Domain,
        reason: BlockReason,
        countdownEnd: Date?,
        clock: ShieldClock,
        scheduleName: String?,
        limitMinutes: Int?,
        opens: ShieldOpens? = nil,
        returnURL: String,
        appearance: ShieldAppearance,
        now: Date
    ) -> [URLQueryItem] {
        blockItems(
            host: host, reason: reason, countdownEnd: countdownEnd, clock: clock, scheduleName: scheduleName,
            limitMinutes: limitMinutes, opens: opens, returnURL: returnURL, now: now
        ) + appearanceItems(appearance)
    }

    /// What the page says about the block, case by case.
    private static func blockItems(
        host: Domain,
        reason: BlockReason,
        countdownEnd: Date?,
        clock: ShieldClock,
        scheduleName: String?,
        limitMinutes: Int?,
        opens: ShieldOpens?,
        returnURL: String,
        now: Date
    ) -> [URLQueryItem] {
        let domain = URLQueryItem(name: "domain", value: host.name)
        let back = URLQueryItem(name: "url", value: returnURL)
        switch reason {
        case .alwaysOn:
            return [domain, item(.alwaysOn)]
        case .adultPreset:
            return [domain, item(.adultPreset)]
        case .usageUnmeasured:
            return [domain, item(.usageUnmeasured), back]
        case .opensLimit:
            guard let opens else {
                return [domain, item(.opens), back]
            }
            return [domain, item(.opens)] + opensItems(opens, clock: clock, now: now) + [back]
        case .dailyLimit:
            var items = [domain, item(.dailyLimit)]
            if let limitMinutes {
                items.append(URLQueryItem(name: "minutes", value: String(limitMinutes)))
            }
            return items + [back]
        case .session:
            return [domain] + countdownItems(.session, name: nil, end: countdownEnd, clock: clock, back: back, now: now)
        case .schedule:
            return [domain]
                + countdownItems(.schedule, name: scheduleName, end: countdownEnd, clock: clock, back: back, now: now)
        case .sessionSite:
            return [domain]
                + countdownItems(.sessionSite, name: nil, end: countdownEnd, clock: clock, back: back, now: now)
        case .scheduleSite:
            let items = countdownItems(
                .scheduleSite, name: scheduleName, end: countdownEnd, clock: clock, back: back, now: now
            )
            return [domain] + items
        }
    }

    /// The items of an opens shield between its reason and its way back. Each name must match
    /// Bastion/Shield/shield.html:
    ///
    /// - `open`: the `OpensState`.
    /// - `left`: the opens of today not started yet.
    /// - `opens`: opens a day.
    /// - `minutes`: the minutes each open lasts. Gotcha: for a used-up `dailyLimit` the same
    ///   key is the daily budget; inside the opens case it is the minutes each.
    /// - `next`, `clock` and `gap`: while the gap runs, when it ends (in whole seconds), how
    ///   the page writes that time, and the gap's length in minutes. Gotcha: rounded up,
    ///   unlike `until`. The page enables its button at that second, and rounded to the
    ///   nearest it could come half a second before the daemon's gap is over, which refuses
    ///   the click.
    /// - `limit`, `token` and `scheme`: the parts of the button's `OpenLink`, only while an
    ///   open can start now or after the gap, and only with a token.
    private static func opensItems(_ opens: ShieldOpens, clock: ShieldClock, now: Date) -> [URLQueryItem] {
        let state: OpensState
        var gapEnd: Date?
        switch opens.availability {
        case .available:
            state = .ready
        case .waitingForGap(let until):
            if until > now {
                state = .gap
                gapEnd = until
            } else {
                // The status is a moment old; the daemon still decides when the click arrives.
                state = .ready
            }
        case .noneLeft:
            state = .used
        case .running, .notAnOpensLimit, .nothingToOpen, .blockedElsewhere:
            state = .elsewhere
        }
        var items = [
            URLQueryItem(name: "open", value: state.rawValue),
            URLQueryItem(name: "left", value: String(opens.opensLeft)),
            URLQueryItem(name: "opens", value: String(opens.count)),
            URLQueryItem(name: "minutes", value: String(opens.minutesEach)),
        ]
        if let gapEnd {
            items.append(URLQueryItem(name: "next", value: String(Int(gapEnd.timeIntervalSince1970.rounded(.up)))))
            items.append(URLQueryItem(name: "clock", value: clock.rawValue))
            items.append(URLQueryItem(name: "gap", value: String(opens.gapMinutes)))
        }
        if state == .ready || state == .gap, let token = opens.token {
            items.append(URLQueryItem(name: OpenLink.limitKey, value: opens.limitID.uuidString))
            items.append(URLQueryItem(name: OpenLink.tokenKey, value: token.text))
            items.append(URLQueryItem(name: "scheme", value: opens.linkScheme))
        }
        return items
    }

    /// Gotcha: the names must match what `Bastion/Shield/shield.html` reads (`accent`,
    /// `message`).
    private static func appearanceItems(_ appearance: ShieldAppearance) -> [URLQueryItem] {
        var items = [URLQueryItem(name: "accent", value: appearance.accent.rawValue)]
        if let message = appearance.message {
            items.append(URLQueryItem(name: "message", value: message.text))
        }
        return items
    }

    private static func item(_ wording: Wording) -> URLQueryItem {
        URLQueryItem(name: "reason", value: wording.rawValue)
    }

    /// The items of a block that ends at a known time, or the plain wording when that time
    /// is missing or already over (see the gotcha on `items`). Gotcha: the names must match
    /// what `Bastion/Shield/shield.html` reads (`name`, `until`, `clock`).
    private static func countdownItems(
        _ wording: Wording, name: String?, end: Date?, clock: ShieldClock, back: URLQueryItem, now: Date
    ) -> [URLQueryItem] {
        guard let end, end > now else {
            return [item(.alwaysOn), back]
        }
        var items = [item(wording)]
        if let name {
            items.append(URLQueryItem(name: "name", value: name))
        }
        items.append(URLQueryItem(name: "until", value: String(Int(end.timeIntervalSince1970.rounded()))))
        items.append(URLQueryItem(name: "clock", value: clock.rawValue))
        items.append(back)
        return items
    }

    /// The items as a percent-encoded query, without the leading `?`.
    ///
    /// Gotcha: `URLComponents` leaves `+` as it is, and `URLSearchParams` reads a `+` as a
    /// space. An address to return to would come out changed (`?q=a+b` as `?q=a b`), so
    /// every `+` is encoded here.
    public static func percentEncoded(_ items: [URLQueryItem]) -> String {
        var components = URLComponents()
        components.queryItems = items
        return (components.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
    }
}
