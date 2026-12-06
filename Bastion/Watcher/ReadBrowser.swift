import BastionCore

/// A running browser together with what one look of the tab watcher read from it.
struct ReadBrowser {
    let browser: ScriptableBrowser
    let reading: TabReading
    /// How many copies of the browser were running; the reading is of one of them.
    let runningCopies: Int
    /// How long reading the tabs took, the part of the look held to
    /// `BrowserPauses.slowLookBudget`.
    let readingTook: Duration
}
