/// When the app's tab watcher looks at each running browser again.
///
/// Every look runs AppleScript on the app's main thread and waits for the browser to answer,
/// so for as long as a look lasts the window, the menu bar panel and the reports to the daemon
/// all stand still. Two kinds of look leave a browser alone for `length`: one that did not
/// answer within the script's timeout, and one that answered but took longer than
/// `slowLookBudget`. While a browser is left alone, the watcher counts its look as
/// `BrowserLook.unread`, the same fail-safe trade-off for both.
///
/// Gotcha: the budget is checked once the look is over; a running script cannot be stopped.
/// It keeps a slow browser from stalling the app every second, not the one look that
/// showed it is slow.
public struct BrowserPauses: Sendable, Equatable {
    /// Why a browser is left alone after a look.
    public enum Reason: Sendable, Equatable {
        /// The browser did not answer within the script's timeout.
        case timedOut
        /// The browser answered, but reading its tabs took this long, more than
        /// `slowLookBudget`.
        case slowLook(Duration)
    }

    /// How long a browser is left alone. Each look at a hung or slow browser stalls the app
    /// for about as long as the last one, so not every second.
    public static let length = Duration.seconds(20)

    /// How long reading a browser's tabs may take before the browser is treated like one
    /// that timed out. The redirects in the same pass are not counted: how many there are
    /// depends on what is open, not on how well the browser answers.
    ///
    /// Half a second: a healthy reading is a handful of Apple Events and is expected to take
    /// tens of milliseconds, even with several windows, so this leaves room for a busy browser.
    /// It is a quarter of the two seconds one request may take before it times out, so a
    /// browser that answers every request just in time is caught after one look instead of
    /// stalling the app for seconds every second, and the usage report (fresh for 3 s) and
    /// the daemon's supervision of the app (15 s) keep hearing from the watcher. Going much
    /// lower would pause a healthy browser for 20 s now and then, and a paused browser in
    /// front counts as unread, which soon blocks limited sites.
    public static let slowLookBudget = Duration.milliseconds(500)

    /// Per browser name: when it is looked at again.
    private var resumeTimes: [String: ContinuousClock.Instant] = [:]
    /// The browsers that have had a look since they, or the app, started.
    private var browsersLookedAt: Set<String> = []

    public init() {}

    /// `true` while the browser is left alone.
    public func isPaused(_ browser: String, at now: ContinuousClock.Instant) -> Bool {
        guard let resumeTime = resumeTimes[browser] else {
            return false
        }
        return now < resumeTime
    }

    /// Takes in how a look at a running browser went, and returns why the browser is now left
    /// alone, or `nil` when it is looked at again with the next pass.
    ///
    /// Gotcha: the first look after the browser, or the app, started is never held to the
    /// budget. It compiles the browser's script (`AppleScriptRunner.runCompiledOnce`), which
    /// loads the browser's scripting dictionary, it can wait for the person to answer the
    /// Automation prompt, and a browser that has just launched may still be restoring its
    /// windows. None of that says the browser will be slow on the next look. A timeout still
    /// counts on any look.
    ///
    /// - Parameters:
    ///   - browser: the browser's name.
    ///   - duration: how long reading the browser's tabs took.
    ///   - timedOut: whether the browser did not answer within the script's timeout.
    ///   - now: when the look ended; the pause runs from here.
    public mutating func lookEnded(
        at browser: String, took duration: Duration, timedOut: Bool, now: ContinuousClock.Instant
    ) -> Reason? {
        let isFirstLook = browsersLookedAt.insert(browser).inserted
        let reason: Reason
        if timedOut {
            reason = .timedOut
        } else if !isFirstLook, duration > BrowserPauses.slowLookBudget {
            reason = .slowLook(duration)
        } else {
            return nil
        }
        resumeTimes[browser] = now + BrowserPauses.length
        return reason
    }

    /// Forgets a browser that is not running. A pause from before it quit says nothing about
    /// the next launch, and that launch's first look is not held to the budget.
    public mutating func forget(_ browser: String) {
        resumeTimes[browser] = nil
        browsersLookedAt.remove(browser)
    }
}
