import BastionCore
import Foundation
import OSLog

/// Sends the blocked tabs of a browser to the shield page, shields of blocks that are over
/// back to their pages, and shields that no longer say why their page is blocked to a newer
/// shield. The tab watcher builds one per pass from what that pass knows; where each tab goes
/// is decided by `TabDestination`, in the package, and only the AppleScript and the shield
/// page's address are done here.
struct TabShielder {
    /// What is blocked, as the daemon last said.
    let decider: BlockDecider
    /// Which blocked pages this pass leaves alone.
    let leniency: ShieldLeniency
    /// The session and schedules as the daemon last described them, for the shield page's
    /// countdown and wording.
    let session: SessionStatus?
    let schedules: [Schedule]
    /// The daily limits with today's usage as the daemon last described them, for the
    /// shield page's wording and an opens shield's button.
    let limits: [LimitStatus]
    /// What blocks what now, so an opens shield whose host something else also blocks
    /// shows no button.
    let activeBlocks: ActiveBlocks
    /// The accent and message from Settings, read each time a tab is sent to the shield.
    ///
    /// Gotcha: the preferences, not their `ShieldAppearance`. Working the appearance out
    /// cleans up the message text, which is worth doing for a tab that goes to the shield,
    /// not once a second for passes that send none.
    ///
    /// Gotcha: a shield already open keeps the look it was opened with. Changing it would
    /// mean reloading tabs the person is not looking at. A shield is reloaded only when what
    /// it says about the block has changed (`ShieldQuery.isCurrent`).
    let preferences: AppPreferences
    /// The one-time tokens and the link scheme for an opens shield's button.
    let openLinks: OpenLinkInbox

    /// Sends the blocked tabs of one browser to the shield page and back, and returns the
    /// problem to record for that: the timeout if there was one, otherwise the first failure.
    ///
    /// Gotcha: a tab that cannot be replaced must not end the loop, or one stubborn window
    /// would leave the blocked pages in the windows after it open. A timeout does end it:
    /// the browser has stopped answering, and every further tab would wait just as long.
    func shieldBlockedTabs(of readBrowser: ReadBrowser) -> WatchProblem? {
        let signposter = AppLog.watcherSignposter
        let interval = signposter.beginInterval(
            "Shield tabs", id: signposter.makeSignpostID(), "\(readBrowser.browser.name, privacy: .public)"
        )
        defer {
            signposter.endInterval("Shield tabs", interval)
        }
        var firstProblem: WatchProblem?
        for tab in readBrowser.reading.tabs {
            do {
                try send(tab, in: readBrowser.browser)
            } catch {
                if error.isTimeout {
                    // The timeout is the problem to report, whatever came before it: it
                    // is what leaves the browser alone for a while.
                    return error
                }
                firstProblem = firstProblem ?? error
            }
        }
        return firstProblem
    }

    /// Sends one tab to the shield if its page is blocked, back to its page if it shows the
    /// shield of a block that is over, or to a new shield if the one it shows no longer says
    /// why its page is blocked.
    private func send(_ tab: OpenTab, in browser: ScriptableBrowser) throws(WatchProblem) {
        let bundleIdentifier = browser.bundleIdentifier
        let destination = TabDestination(
            of: tab.pageURL, shieldPage: ShieldPage.fileURL, decider: decider,
            leavesOpenOnTheWayIn: { reason in leniency.leavesOpenOnTheWayIn(reason, in: bundleIdentifier) },
            leavesOpenOnTheWayBack: leniency.leavesOpenOnTheWayBack,
            shieldItems: { host, reason, returnURL in
                // Only to compare with a shield already in a tab, which `ShieldQuery.isCurrent`
                // does without the look and the times: the accent, the message and the clock
                // are never worked out for that.
                shieldItems(
                    host: host, reason: reason, returnURL: returnURL,
                    appearance: ShieldAppearance(accent: preferences.accent, message: nil), clock: .twentyFourHour
                )
            }
        )
        switch destination {
        case .stays:
            return
        case .back(let page):
            try redirect(tab, to: page, in: browser, done: "sent a tab back from the shield page")
        case .shield(let host, let reason):
            try shield(
                tab, host: host, reason: reason, returnURL: tab.pageURL, in: browser,
                done: "sent a blocked tab to the shield page"
            )
        case .reshield(let host, let reason, let returnURL):
            // Gotcha: back to the page the old shield replaced, not to `tab.pageURL`, which is
            // that shield.
            try shield(
                tab, host: host, reason: reason, returnURL: returnURL, in: browser,
                done: "sent a tab to a newer shield page"
            )
        }
    }

    /// Sends one tab to the shield for `host` and `reason`, which returns to `returnURL`.
    private func shield(
        _ tab: OpenTab, host: WatchedHost, reason: BlockReason, returnURL: String, in browser: ScriptableBrowser,
        done: String
    ) throws(WatchProblem) {
        let items = shieldItems(
            host: host, reason: reason, returnURL: returnURL, appearance: preferences.shieldAppearance
        )
        guard let shield = ShieldPage.url(items: items) else {
            throw .shieldPageMissing
        }
        try redirect(tab, to: shield, in: browser, done: done)
    }

    /// The query of a shield for `host` and `reason` from what this pass knows.
    private func shieldItems(
        host: WatchedHost, reason: BlockReason, returnURL: String, appearance: ShieldAppearance,
        clock: ShieldClock = ShieldPage.clock
    ) -> [URLQueryItem] {
        ShieldPage.items(
            returningTo: returnURL, host: host.shown, reason: reason, session: session, schedules: schedules,
            limits: limits, activeBlocks: activeBlocks, openToken: reason.opensLimitID.map(openLinks.token(for:)),
            linkScheme: openLinks.linkScheme, appearance: appearance, clock: clock
        )
    }

    /// Sends one tab to `url`, and logs `done` when the tab still showed the page it had.
    private func redirect(
        _ tab: OpenTab, to url: URL, in browser: ScriptableBrowser, done: String
    ) throws(WatchProblem) {
        do {
            if try browser.redirect(tab, to: url) {
                AppLog.watcher.notice("\(browser.name, privacy: .public): \(done, privacy: .public).")
            }
        } catch {
            throw .redirectFailed(error)
        }
    }
}
