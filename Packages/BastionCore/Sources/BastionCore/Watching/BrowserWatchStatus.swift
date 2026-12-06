/// How the app's tab watcher's latest look at each scriptable browser went: the problem it
/// found, whether the browser's tabs were read, and when it is looked at again. Settings and
/// the protection summary read this; the watcher keeps it up to date.
///
/// Browsers are named by their display name (`ScriptableBrowser.name` in the app), the name
/// the views look them up by.
///
/// Gotcha: the watcher keeps a working copy, compares it with the one views read once per
/// pass and hands it over only when the two differ, so a pass that changes nothing redraws
/// nothing. Comparing is by value: `BrowserPauses` writes on every look, so the first pass
/// after a hand-over copies its small storage once, and the next comparison reads the
/// contents rather than seeing the same storage.
public struct BrowserWatchStatus: Sendable, Equatable {
    /// Per browser name: why its tabs cannot be watched right now. Empty when all is well.
    public private(set) var problems: [String: String] = [:]
    /// The names of the browsers whose tabs the latest look read, which only works once the
    /// person has allowed Bastion to control them. A browser that is not running is never in
    /// it: Bastion does not look at one, so nothing is known about it.
    public private(set) var readableBrowsers: Set<String> = []
    /// When a browser that did not answer in time, or answered too slowly, is looked at again.
    private var pauses = BrowserPauses()

    /// - Parameter readableBrowsers: browsers shown as read before any look, for previews.
    public init(readableBrowsers: Set<String> = []) {
        self.readableBrowsers = readableBrowsers
    }

    /// `true` while the browser is left alone after a timeout or a slow look.
    public func isPaused(_ browser: String, at now: ContinuousClock.Instant) -> Bool {
        pauses.isPaused(browser, at: now)
    }

    /// Takes in how long a look at a running browser took and whether it timed out, and
    /// returns why the browser is now left alone, or `nil` when it is looked at again with
    /// the next pass (`BrowserPauses.lookEnded(at:took:timedOut:now:)`).
    public mutating func lookEnded(
        at browser: String, took duration: Duration, timedOut: Bool, now: ContinuousClock.Instant
    ) -> BrowserPauses.Reason? {
        pauses.lookEnded(at: browser, took: duration, timedOut: timedOut, now: now)
    }

    /// Records what a look at a running browser found: whether its tabs count as read, and
    /// the problem's wording, `nil` when there was none.
    ///
    /// - Returns: `true` when the problem's wording changed, so the watcher logs it once
    ///   when it starts, changes or goes away, not with every pass.
    @discardableResult
    public mutating func record(problem: String?, tabsRead: Bool, for browser: String) -> Bool {
        setReadable(tabsRead, for: browser)
        return setProblem(problem, for: browser)
    }

    /// Forgets a browser that is not running. It has no problem and is not readable: nothing
    /// is known about it, and a problem or a pause from before it quit says nothing about the
    /// next launch.
    ///
    /// - Returns: `true` when this cleared a problem.
    @discardableResult
    public mutating func forget(_ browser: String) -> Bool {
        pauses.forget(browser)
        setReadable(false, for: browser)
        return setProblem(nil, for: browser)
    }

    /// Shows no browser as read, while the watcher has nothing to check tabs against and so
    /// reads none. Problems and pauses stay as they were.
    public mutating func forgetWhatWasRead() {
        guard !readableBrowsers.isEmpty else {
            return
        }
        readableBrowsers = []
    }

    private mutating func setReadable(_ isReadable: Bool, for browser: String) {
        guard readableBrowsers.contains(browser) != isReadable else {
            return
        }
        if isReadable {
            readableBrowsers.insert(browser)
        } else {
            readableBrowsers.remove(browser)
        }
    }

    private mutating func setProblem(_ problem: String?, for browser: String) -> Bool {
        guard problems[browser] != problem else {
            return false
        }
        problems[browser] = problem
        return true
    }
}
