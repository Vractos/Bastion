/// What a browser answered when the app's tab watcher asked for the visible tab of every
/// window. The watcher's script prints text, and this takes it apart:
///
/// - one line per window that was read: identifier, `fieldSeparator`, address;
/// - one line per window that could not be read: `failureMarker`, `fieldSeparator`, the
///   AppleScript error number;
/// - only `notRunningMarker` when the browser had quit, so it was not asked anything.
public struct TabReading: Sendable, Equatable {
    /// The character code of `fieldSeparator`. Public because the watcher's script, in the
    /// app target, builds its separator from it (`ASCII character`, see
    /// `ScriptableBrowser.readTabsScript`), so the two sides cannot drift apart.
    ///
    /// Gotcha: a separator that differs on one side only would not fail loudly. Every line,
    /// failure lines included, would be skipped, and a browser would look as if it had no tab
    /// open instead of reporting an error.
    public static let fieldSeparatorCode: UInt8 = 9
    /// Between the two fields of a line: the tab character.
    public static let fieldSeparator = Character(Unicode.Scalar(fieldSeparatorCode))
    public static let failureMarker = "!"
    public static let notRunningMarker = "-"
    /// AppleScript's "no such object".
    private static let noSuchObject = -1728

    /// `false` when the browser had quit by the time the script ran.
    public let isBrowserRunning: Bool
    public let tabs: [OpenTab]
    /// The error number of each window that should have had a tab and could not be read.
    ///
    /// Gotcha: "no such object" is left out. A browser also lists windows that never have a
    /// tab (its settings, for one), and they answer with that error every second; counting
    /// them would report a problem for as long as such a window is open.
    public let failureNumbers: [Int]

    /// The visible tab of the front window, or `nil` when no window has a tab.
    ///
    /// Gotcha: this rests on the order of the lines. The watcher's script walks the
    /// browser's `windows`, which AppleScript lists from front to back, so the first tab is
    /// the front window's. A window that never has a tab (the browser's settings) is not a
    /// line here, so while it is in front the window behind it counts as the front one.
    public var frontTab: OpenTab? {
        tabs.first
    }

    public init(scriptOutput: String) {
        var tabs: [OpenTab] = []
        var failureNumbers: [Int] = []
        for line in scriptOutput.split(whereSeparator: \.isNewline) {
            // Gotcha: at most one split, because an address may contain the separator itself.
            let fields = line.split(separator: TabReading.fieldSeparator, maxSplits: 1)
            guard fields.count == 2 else {
                continue
            }
            if fields[0] != TabReading.failureMarker {
                tabs.append(OpenTab(windowID: String(fields[0]), pageURL: String(fields[1])))
            } else if let number = TabReading.failureNumber(fields[1]) {
                failureNumbers.append(number)
            }
        }
        // Any line read above holds a separator, so only an answer without one can be the
        // marker; trimming the whole answer, every window's address, is left for that case.
        isBrowserRunning = !tabs.isEmpty || !failureNumbers.isEmpty
            || scriptOutput.trimmingCharacters(in: .whitespacesAndNewlines) != TabReading.notRunningMarker
        self.tabs = tabs
        self.failureNumbers = failureNumbers
    }

    /// `nil` for a window that is expected not to have a tab. A number that cannot be read
    /// still counts as a failure, as error 0.
    private static func failureNumber(_ text: Substring) -> Int? {
        let number = Int(text) ?? 0
        return number == noSuchObject ? nil : number
    }
}
