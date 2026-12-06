/// What is wrong with the name of a list, a schedule or a limit
/// (`PolicyLimits.nameProblem(of:)`). A list's name must also be free:
/// `ListNameProblem`.
public enum NameProblem: Sendable, Equatable {
    case missing
    case tooLong
}
