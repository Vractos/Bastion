/// The opens a day, the minutes each and the gaps offered with one click in the limit editor.
/// The ranges the daemon accepts are `PolicyLimits.opensPerDay`, `.openMinutes` and
/// `.openGapMinutes`.
enum OpensPresets {
    /// The opens a day a new opens limit starts with.
    static let defaultCount = 5
    static let counts = [3, defaultCount, 10]
    /// The minutes each open lasts, to start with.
    static let defaultMinutesEach = 20
    static let minutesEach = [10, defaultMinutesEach, 30]
    /// The minutes between the end of one open and the start of the next, to start with.
    static let defaultGap = 30
    static let gaps = [15, defaultGap, 60, 120]
}
