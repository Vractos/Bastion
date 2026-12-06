/// Whether the shield page writes times with a 12-hour or a 24-hour clock. The app passes
/// the one it uses itself, so the end of a block reads the same on the shield as in the app.
///
/// Gotcha: the page cannot find this out on its own. It would follow the browser's
/// language, which may not follow the hour cycle chosen in System Settings, and show
/// "6:00 PM" on the shield next to "18:00" in the app.
public enum ShieldClock: String, Sendable, CaseIterable {
    /// The raw values are what the page reads from its address. Gotcha: they must match
    /// the `hourCycles` that `Bastion/Shield/shield.html` accepts.
    case twelveHour = "12"
    case twentyFourHour = "24"

    /// The clock that a date pattern's hour symbol counts with: `h` and `K` count to 12, `H`
    /// and `k` to 24. Pass the locale's preferred hour pattern (the `j` template), which
    /// carries the 12/24-hour choice from System Settings. A pattern without an hour gives
    /// the 24-hour clock.
    ///
    /// Gotcha: text in single quotes is a literal and is skipped, or the "h" of a German
    /// `HH 'Uhr'` or a Canadian French `HH 'h'` would read as a 12-hour clock.
    public init(hourPattern pattern: String) {
        var isQuoted = false
        for character in pattern {
            if character == "'" {
                isQuoted.toggle()
                continue
            }
            if isQuoted {
                continue
            }
            if character == "h" || character == "K" {
                self = .twelveHour
                return
            }
            if character == "H" || character == "k" {
                self = .twentyFourHour
                return
            }
        }
        self = .twentyFourHour
    }
}
