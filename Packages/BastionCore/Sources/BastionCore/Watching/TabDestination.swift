import Foundation

/// Where the app's tab watcher sends one visible tab in a pass: nowhere, to the shield, to a
/// newer shield, or back from the shield to the page it replaced.
///
/// The way in and the way back ask the same `BlockDecider`. Each has its own leniency: which
/// blocked pages it leaves alone in this pass (`ShieldLeniency` in the app). The way in may
/// leave open more than the way back does, never less, so a tab never goes to the shield and
/// straight back.
public enum TabDestination: Sendable, Equatable {
    /// The tab stays as it is.
    case stays
    /// The tab's page is blocked: it goes to the shield, which names `host` and `reason`.
    case shield(host: WatchedHost, reason: BlockReason)
    /// The tab shows a shield whose page is still blocked, but no longer for what the shield
    /// says (a session over while an opens limit still blocks the site, an opens shield whose
    /// opens came back or whose token is gone). It goes to a new shield for `reason` that
    /// returns to `returnURL`, the page the old shield replaced.
    case reshield(host: WatchedHost, reason: BlockReason, returnURL: String)
    /// The tab shows the shield of a page that is open now, and goes back to it.
    case back(to: URL)

    /// - Parameters:
    ///   - pageURL: the address the tab shows.
    ///   - shieldPage: the shield page's file, `nil` if it is missing from the app. Without
    ///     it no tab is recognised as a shield, and a blocked page still goes to the shield,
    ///     so the watcher reports the missing file.
    ///   - decider: what is blocked now.
    ///   - leavesOpenOnTheWayIn: `true` when a page blocked for that reason is not sent to the
    ///     shield in this pass.
    ///   - leavesOpenOnTheWayBack: `true` when a shield for a page blocked for that reason
    ///     goes back to the page in this pass.
    ///   - shieldItems: the query a shield for that host and reason, returning to that page,
    ///     would have if it were built now (`ShieldQuery.items`). Asked only about a tab that
    ///     shows the shield of a page that is still blocked.
    ///
    /// Gotcha: a tab that shows the shield is never treated as a page of its own: it goes
    /// back, or to a newer shield for the page it replaced. While one of the reasons that
    /// block that page still says what the shield says (`ShieldQuery.isCurrent`), it stays,
    /// so a shield is reloaded only when what it says has changed, and once.
    ///
    /// Gotcha: this is the only way back. The shield page never opens the site by itself: its
    /// own clock cannot know whether the daemon has really let go (a session's end on the wall
    /// clock, a reset held back until 20 trusted hours have passed), and going too early made
    /// the tab flash to the site and straight back to the shield.
    public init(
        of pageURL: String, shieldPage: URL?, decider: BlockDecider,
        leavesOpenOnTheWayIn: (BlockReason) -> Bool, leavesOpenOnTheWayBack: (BlockReason) -> Bool,
        shieldItems: (WatchedHost, BlockReason, String) -> [URLQueryItem]
    ) {
        if let shieldPage, let back = ShieldReturn.address(in: pageURL, shieldPage: shieldPage) {
            self = TabDestination.wayBack(
                from: pageURL, to: back, decider: decider, leavesOpenOnTheWayIn: leavesOpenOnTheWayIn,
                leavesOpenOnTheWayBack: leavesOpenOnTheWayBack, shieldItems: shieldItems
            )
            return
        }
        guard let host = WatchedHost(pageURL: pageURL),
              let reason = TabDestination.shieldingReason(
                  among: decider.reasons(for: host.checked), leavesOpen: leavesOpenOnTheWayIn
              )
        else {
            self = .stays
            return
        }
        self = .shield(host: host, reason: reason)
    }

    /// `.back` once the page the shield replaced is open by the way back's leniency;
    /// otherwise `.stays` while the shield still says why the page is blocked, and
    /// `.reshield` once it does not.
    private static func wayBack(
        from shownURL: String, to address: String, decider: BlockDecider,
        leavesOpenOnTheWayIn: (BlockReason) -> Bool, leavesOpenOnTheWayBack: (BlockReason) -> Bool,
        shieldItems: (WatchedHost, BlockReason, String) -> [URLQueryItem]
    ) -> TabDestination {
        guard let host = WatchedHost(pageURL: address), let destination = URL(string: address) else {
            return .stays
        }
        // Asked once: the way back, whether the shield is current and the way in all judge the
        // same reasons.
        let reasons = decider.reasons(for: host.checked)
        guard let staying = shieldingReason(among: reasons, leavesOpen: leavesOpenOnTheWayBack) else {
            return .back(to: destination)
        }
        let shown = URLComponents(string: shownURL)?.queryItems ?? []
        let isCurrent = reasons.contains { reason in
            ShieldQuery.isCurrent(shown: shown, for: reason, built: shieldItems(host, reason, address))
        }
        if isCurrent {
            return .stays
        }
        // What a page opened now would get; the way in may leave every reason open in this
        // pass, and then the reason that keeps the shield up is named.
        let reason = shieldingReason(among: reasons, leavesOpen: leavesOpenOnTheWayIn) ?? staying
        return .reshield(host: host, reason: reason, returnURL: address)
    }

    /// Why a page goes to the shield, or `nil` when it stays open: the first of the reasons
    /// that block it (`BlockDecider.reasons(for:)`) that the leniency does not leave open.
    /// Every reason is asked, so a lenient one (usage not measured right now) never hides one
    /// that stays.
    private static func shieldingReason(
        among reasons: [BlockReason], leavesOpen: (BlockReason) -> Bool
    ) -> BlockReason? {
        reasons.first { !leavesOpen($0) }
    }
}
