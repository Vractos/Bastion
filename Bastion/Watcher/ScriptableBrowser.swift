import AppKit
import BastionCore

/// A browser whose tabs Bastion can read and redirect, and the AppleScript wording it needs.
/// Dia and Safari were tested by hand; the Chromium family below was written from its
/// scripting dictionary and has not been tried.
///
/// Gotcha: every script starts with `if application id … is running`. `tell application id …`
/// launches an app that is not running, and a browser can quit between `runningCopies` and the
/// script. Bastion must never start a browser by looking at it.
struct ScriptableBrowser {
    /// What `redirect` answers when the tab still showed the page and was sent away.
    private static let redirectedMarker = "redirected"
    /// How long one request to the browser may take, in seconds, before the script gives up
    /// with `AppleScriptRunner.Failure.timedOut`.
    private static let timeoutSeconds = 2

    let name: String
    let bundleIdentifier: String
    /// The AppleScript term for a window's visible tab.
    private let visibleTabTerm: String
    /// Whether window identifiers are text (quoted in scripts) or numbers.
    private let windowIDsAreText: Bool
    /// The script `readTabs` runs, built once: it is asked for once a second and never
    /// changes for a browser.
    private let readTabsSource: String

    private init(name: String, bundleIdentifier: String, visibleTabTerm: String, windowIDsAreText: Bool) {
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.visibleTabTerm = visibleTabTerm
        self.windowIDsAreText = windowIDsAreText
        readTabsSource = ScriptableBrowser.readTabsScript(
            bundleIdentifier: bundleIdentifier, visibleTabTerm: visibleTabTerm
        )
    }

    static let dia = ScriptableBrowser(
        name: "Dia", bundleIdentifier: "company.thebrowser.dia", visibleTabTerm: "active tab", windowIDsAreText: true
    )
    static let safari = ScriptableBrowser(
        name: "Safari", bundleIdentifier: "com.apple.Safari", visibleTabTerm: "current tab", windowIDsAreText: false
    )

    // The Chromium family. None of these was installed on the Mac they were written on, so
    // none has been tried. The terms are Chromium's scripting dictionary
    // (`chrome/browser/ui/cocoa/applescript/scripting.sdef`): the
    // application's `windows`, "ordered front to back"; a window's `active tab`; a tab's
    // `URL`, which can be set. Gotcha: a window's `id` is `text` from Chromium 120 on
    // (branch 6099); up to Chromium 109 (branch 5615) it was an `integer`. The others build
    // on Chromium and are taken to share its dictionary, and all of them are far past 120.
    static let chrome = chromiumFamily(name: "Google Chrome", bundleIdentifier: "com.google.Chrome")
    /// Arc is by the makers of Dia and is taken to use the same terms. Its window and tab ids
    /// are text (mostly UUIDs), not Chrome's numbers.
    ///
    /// Gotcha: only reading is sourced (`URL of active tab of front window` in community
    /// scripts, text ids in `pokutuna/mcp-chrome-tabs`). No public source shows `set URL of
    /// active tab` working in Arc, and shielding rests on it; if it fails, Settings shows a
    /// tab that could not be replaced and only the hosts file blocks there.
    static let arc = chromiumFamily(name: "Arc", bundleIdentifier: "company.thebrowser.Browser")
    static let brave = chromiumFamily(name: "Brave", bundleIdentifier: "com.brave.Browser")
    static let edge = chromiumFamily(name: "Microsoft Edge", bundleIdentifier: "com.microsoft.edgemac")
    static let vivaldi = chromiumFamily(name: "Vivaldi", bundleIdentifier: "com.vivaldi.Vivaldi")
    static let chromium = chromiumFamily(name: "Chromium", bundleIdentifier: "org.chromium.Chromium")

    /// A browser of the Chromium family: Chromium's terms, and text window ids.
    private static func chromiumFamily(name: String, bundleIdentifier: String) -> ScriptableBrowser {
        ScriptableBrowser(
            name: name, bundleIdentifier: bundleIdentifier, visibleTabTerm: "active tab", windowIDsAreText: true
        )
    }

    /// Every browser the watcher reads, in the order Settings lists them.
    ///
    /// Must match `UnreadableBrowser.readBrowserIdentifiers` (`BastionCore`), which knows
    /// their web apps (`<bundle id>.app.…`) by these bundle identifiers.
    ///
    /// Gotcha: one that is not running costs one look at the list of running applications
    /// a second and nothing else (`runningCopies`); no Apple Event is sent to it. One that
    /// runs costs 1 + 2 × its windows Apple Events a second (`readTabsScript`), on the main
    /// thread, one browser after another; that was never measured with several running. The
    /// watcher marks each look with a signpost (`AppLog.watcherSignposter`), so Instruments
    /// can measure it.
    /// macOS asks the person once for Automation consent for each one, the first time it is
    /// running while Bastion looks; the question is asked apart from the reading, off the main
    /// thread (`BrowserConsents`).
    static let all = [dia, safari, chrome, arc, brave, edge, vivaldi, chromium]

    /// How many copies of the browser are running; 0 when it is not.
    ///
    /// Gotcha: always check this first, and count only an app that has finished launching
    /// and has not quit: one that is on its way in or out does not answer, and asking can
    /// bring it back.
    ///
    /// Gotcha: more than one is possible (`open -n`), and the scripts below reach only one
    /// of them. The tabs of the others are never seen (`BrowserLook.init(reading:runningCopies:)`).
    var runningCopies: Int {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .count { $0.isFinishedLaunching && !$0.isTerminated }
    }

    /// The visible tab of every window, in the form `TabReading` takes apart.
    ///
    /// Gotcha: the separator is set *outside* the `tell` block. Inside it, the word `tab` is
    /// the browser's own "tab" class, not the tab character, and using it there made every
    /// window fail.
    ///
    /// Gotcha: `with timeout` counts per request, not for the whole script, and the `try`
    /// around each window would swallow a timeout too. A browser that stopped answering
    /// half-way would then cost one timeout per window, so a timeout is passed on at once.
    func readTabs() throws(AppleScriptRunner.Failure) -> TabReading {
        TabReading(scriptOutput: try AppleScriptRunner.runCompiledOnce(readTabsSource))
    }

    /// The source of `readTabs` for one browser.
    ///
    /// The separator comes from `TabReading.fieldSeparatorCode`, the constant the parser
    /// splits on, so the script and the parser cannot disagree about it.
    private static func readTabsScript(bundleIdentifier: String, visibleTabTerm: String) -> String {
        let application = AppleScriptRunner.literal(bundleIdentifier)
        return """
            set fieldSeparator to (ASCII character \(TabReading.fieldSeparatorCode))
            if application id \(application) is not running then return \(AppleScriptRunner.literal(TabReading.notRunningMarker))
            with timeout of \(ScriptableBrowser.timeoutSeconds) seconds
                tell application id \(application)
                    set output to ""
                    repeat with aWindow in windows
                        try
                            set output to output & (id of aWindow) & fieldSeparator & (URL of \(visibleTabTerm) of aWindow) & linefeed
                        on error number errorNumber
                            if errorNumber is \(AppleScriptRunner.Failure.timedOut) then error number errorNumber
                            set output to output & \(AppleScriptRunner.literal(TabReading.failureMarker)) & fieldSeparator & errorNumber & linefeed
                        end try
                    end repeat
                    return output
                end tell
            end timeout
            """
    }

    /// Sends the visible tab of one window to another address, and returns whether it did.
    ///
    /// Gotcha: the tab was read a moment ago, and the person may have switched tabs or gone
    /// elsewhere since. The script looks again and leaves a tab alone that no longer shows
    /// the address that was read; the next check reads the window anew.
    func redirect(_ tab: OpenTab, to destination: URL) throws(AppleScriptRunner.Failure) -> Bool {
        guard let window = windowReference(tab.windowID) else {
            throw AppleScriptRunner.Failure(number: 0, message: "Unexpected window identifier from \(name).")
        }
        let application = AppleScriptRunner.literal(bundleIdentifier)
        let output = try AppleScriptRunner.run("""
            if application id \(application) is not running then return ""
            with timeout of \(ScriptableBrowser.timeoutSeconds) seconds
                tell application id \(application)
                    if (URL of \(visibleTabTerm) of \(window)) is \(AppleScriptRunner.literal(tab.pageURL)) then
                        set URL of \(visibleTabTerm) of \(window) to \(AppleScriptRunner.literal(destination.absoluteString))
                        return \(AppleScriptRunner.literal(ScriptableBrowser.redirectedMarker))
                    end if
                end tell
            end timeout
            return ""
            """)
        return output == ScriptableBrowser.redirectedMarker
    }

    /// `nil` when a numeric identifier turns out not to be a number: it is never pasted into
    /// a script as it came.
    private func windowReference(_ windowID: String) -> String? {
        if windowIDsAreText {
            return "(first window whose id is \(AppleScriptRunner.literal(windowID)))"
        }
        guard let number = Int(windowID) else {
            return nil
        }
        return "(first window whose id is \(number))"
    }
}
