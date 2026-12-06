import Foundation

/// What is wrong with a name for a block list (`PolicyLimits.listNameProblem(of:among:renaming:)`):
/// the rule every name follows, and one more, because lists are told apart by their names.
public enum ListNameProblem: Sendable, Equatable {
    case missing
    case tooLong
    /// Another list already has this name, ignoring letter case and spaces. Carries that
    /// list, so the app can name it as it is written ("There's already a list called Video.").
    case taken(listID: UUID)
}
