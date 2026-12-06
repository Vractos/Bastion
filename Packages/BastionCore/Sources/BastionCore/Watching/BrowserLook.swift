/// How one look of the app's tab watcher at one browser went, as far as measuring usage goes.
public enum BrowserLook: Sendable, Equatable {
    /// The browser is not running, so no site is open in it.
    case notRunning
    /// Every window that has a tab was read. `frontPageURL` is the address of the visible tab
    /// of the front window; `nil` when no window has a tab.
    case read(frontPageURL: String?)
    /// The browser is running and its tabs are not known for a moment: it did not answer in
    /// time and is left alone for a while, or a window could not be read.
    case unread
    /// The browser is running and its tabs stay unknown until the person changes something:
    /// Bastion is not allowed to control it (Automation), or a second copy of it is running.
    /// While it is in front it counts like a browser Bastion cannot read at all.
    ///
    /// Gotcha: lasting, unlike `.unread`, so it gets no allowance. With the daemon's allowance,
    /// switching Automation off for Dia in System Settings would let a switch to another app
    /// every 8 to 9 s keep limited sites in Dia open and uncharged for good.
    case unreadable
}

extension BrowserLook {
    /// AppleScript's `errAEEventNotPermitted`: the person has not allowed Bastion to control
    /// the browser (System Settings › Privacy & Security › Automation).
    public static let notPermittedErrorNumber = -1743

    /// How a look counts that failed with this AppleScript error number before any window
    /// was read.
    public init(failureNumber: Int) {
        self = failureNumber == BrowserLook.notPermittedErrorNumber ? .unreadable : .unread
    }

    /// How a look counts that read the windows of a running browser.
    ///
    /// Gotcha: a window that could not be read may show a limited site, so one such window
    /// makes the whole browser unread. So does a second copy of the browser (started with
    /// `open -n`): the watcher's script reaches one process only, and whatever is open in
    /// the other would go unmeasured. The second copy, like a refusal to be controlled,
    /// lasts until the person acts, so it is `.unreadable`.
    ///
    /// - Parameter runningCopies: how many processes of the browser are running.
    public init(reading: TabReading, runningCopies: Int) {
        if runningCopies > 1 || reading.failureNumbers.contains(BrowserLook.notPermittedErrorNumber) {
            self = .unreadable
        } else if !reading.failureNumbers.isEmpty {
            self = .unread
        } else {
            self = .read(frontPageURL: reading.frontTab?.pageURL)
        }
    }
}
