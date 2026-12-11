import Foundation

/// Why the daemon refused a request. Every refusal is explicit; nothing fails silently.
/// `Codable` because it travels back to the app over XPC.
public enum PolicyError: Error, Sendable, Codable, Equatable {
    case sessionAlreadyRunning
    case noSessionRunning
    case sessionIsLocked
    /// No list and no site was chosen.
    case noListsSelected
    case invalidDuration
    case invalidName
    /// Another list already has this name (`PolicyLimits.listNameProblem`).
    case nameTaken
    /// There are already as many lists, rules in that list, schedules or daily limits as
    /// `PolicyLimits` allows.
    case limitReached
    /// The preset's list of sites is not installed, so switching it on would block nothing.
    case adultPresetUnavailable
    /// A schedule needs a name, at least one list and one day, and two different times.
    case invalidSchedule
    /// A daily limit needs a number of minutes inside `PolicyLimits.dailyLimitMinutes`, or
    /// opens within `opensPerDay`, `openMinutes` and `openGapMinutes`.
    case invalidLimit
    case unknownList(listID: UUID)
    case unknownSchedule(scheduleID: UUID)
    case unknownLimit(limitID: UUID)
    case ruleNotFound(rule: DomainRule)
    case unknownPendingChange(id: UUID)
    case nothingToChange
    /// An open was asked of a limit that counts time a day, not opens.
    case notAnOpensLimit(limitID: UUID)
    /// Every open of today is used.
    case noOpensLeft
    /// An open of that limit runs already.
    case openAlreadyRunning
    /// The gap after the last open is still running.
    case waitingForGap
    /// Something else blocks every site of the limit, so an open would unblock nothing.
    case blockedForAnotherReason
    /// Emergency passes are off (0 a week).
    case emergencyPassesOff
    /// Every emergency pass of the last week is used.
    case noEmergencyPassLeft
    /// The pass was asked for a session, limit or schedule window that is not running.
    case nothingToLift
    /// A number of passes a week outside `PolicyLimits.emergencyPassesPerWeek`.
    case invalidEmergencyPassCount
}
