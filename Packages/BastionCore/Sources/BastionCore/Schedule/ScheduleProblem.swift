/// What is wrong with a schedule definition, in the order it is checked. The daemon refuses
/// such a definition; the app uses the same check to say what is missing before sending it.
public enum ScheduleProblem: Sendable, Equatable {
    case missingName
    case nameTooLong
    /// No list and no site of its own.
    case nothingChosen
    /// More sites of its own than `PolicyLimits.maximumRulesPerChange`.
    case tooManySites
    case noDays
    case minuteOutOfRange
    case sameStartAndEnd
}
