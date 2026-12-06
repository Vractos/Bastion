/// What is wrong with a limit definition, in the order it is checked. The daemon refuses such
/// a definition; the app uses the same check to say what is missing before sending it.
public enum LimitProblem: Sendable, Equatable {
    case missingName
    case nameTooLong
    /// No list and no site of its own.
    case nothingChosen
    /// More sites of its own than `PolicyLimits.maximumRulesPerChange`.
    case tooManySites
    case minutesOutOfRange
    /// Opens a day outside `PolicyLimits.opensPerDay`.
    case opensOutOfRange
    /// Minutes each open lasts outside `PolicyLimits.openMinutes`.
    case openMinutesOutOfRange
    /// The gap between opens outside `PolicyLimits.openGapMinutes`.
    case gapOutOfRange
}
