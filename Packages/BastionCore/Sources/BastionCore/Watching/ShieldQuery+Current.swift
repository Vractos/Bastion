import Foundation

extension ShieldQuery {
    /// The items whose values say what a shield says about its block, apart from the
    /// countdowns, which are compared by their reason alone (see `isCurrent`). Must match
    /// the names `blockItems` and `opensItems` write.
    ///
    /// Left out on purpose: `domain` and `url`, which name the page the shield replaced and
    /// do not change; `accent` and `message`, because a shield keeps the look it was opened
    /// with; and the times (`until`, `next`, `clock`), which the page counts down by itself and
    /// which would differ in a rounding from one status to the next.
    private static let comparedNames = [
        "reason", "minutes", "open", "left", "opens", "gap", "limit", "token", "scheme",
    ]

    /// Whether a shield whose address has `shown` as its query still says what one built now
    /// for `reason` would say (`built`, from `items`). The tab watcher reloads a shield only
    /// once no reason that blocks its page passes this. `built` is only asked for a reason
    /// that does not count down.
    ///
    /// Gotcha: a session or schedule is compared by its reason alone, and its own wording and
    /// the "always blocked" one both count. A block whose end has just passed gets that
    /// wording (see `items`) until the daemon's next status lifts it, and reloading the shield
    /// for that moment would show it twice in a row.
    public static func isCurrent(
        shown: [URLQueryItem], for reason: BlockReason, built: @autoclosure () -> [URLQueryItem]
    ) -> Bool {
        if let wording = countdownWording(of: reason) {
            let shownReason = value(of: "reason", in: shown)
            return shownReason == wording.rawValue || shownReason == Wording.alwaysOn.rawValue
        }
        let built = built()
        return comparedNames.allSatisfy { value(of: $0, in: shown) == value(of: $0, in: built) }
    }

    /// The wording of a block that counts down to a known end, or `nil` for any other reason.
    private static func countdownWording(of reason: BlockReason) -> Wording? {
        switch reason {
        case .session: .session
        case .schedule: .schedule
        case .sessionSite: .sessionSite
        case .scheduleSite: .scheduleSite
        case .alwaysOn, .adultPreset, .dailyLimit, .usageUnmeasured, .opensLimit: nil
        }
    }

    private static func value(of name: String, in items: [URLQueryItem]) -> String? {
        items.first { $0.name == name }?.value
    }
}
