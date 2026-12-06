/// How a daily limit hands out its sites: minutes a day, or a number of opens a day, each
/// running on the daemon's trusted clock for a fixed time, with a gap after each.
///
/// Gotcha: an enum payload can never grow (saved limits and queued edits would stop
/// decoding), so the gap is in `.opens` from the start.
public enum LimitAllowance: Sendable, Codable, Equatable {
    /// The sites are open until today's minutes (`LimitDefinition.minutesPerDay`) are used.
    case timePerDay
    /// The sites are blocked except while an open runs: `count` opens a day, each lasting
    /// `minutesEach`, the next one starting no sooner than `gapMinutes` after the last ended.
    case opens(count: Int, minutesEach: Int, gapMinutes: Int)

    /// Whether this is a number of opens a day.
    public var isOpens: Bool {
        opensPerDay != nil
    }

    /// The opens a day of an opens limit; `nil` for time a day.
    public var opensPerDay: Int? {
        switch self {
        case .timePerDay: nil
        case .opens(let count, _, _): count
        }
    }
}
