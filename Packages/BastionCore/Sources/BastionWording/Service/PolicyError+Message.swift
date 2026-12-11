import BastionCore

extension PolicyError {
    /// What to tell the person when the daemon refuses a request.
    public var message: String {
        switch self {
        case .sessionAlreadyRunning:
            "A session is already running."
        case .noSessionRunning:
            "No session is running."
        case .sessionIsLocked:
            "This session is locked. It ends when its timer runs out."
        case .noListsSelected:
            "Choose at least one list or site to block."
        case .invalidDuration:
            "That length of time is not allowed."
        case .invalidName:
            PolicyError.invalidNameMessage
        case .nameTaken:
            "There is already a list with that name."
        case .limitReached:
            // Not "the limit has been reached": a limit is also a thing the person sets up.
            "There is no room for more of these. Remove one first."
        case .adultPresetUnavailable:
            "The Adult content list is not installed yet."
        case .invalidSchedule:
            "A schedule needs at least one day, and a start and an end that differ."
        case .invalidLimit:
            PolicyError.invalidLimitMessage
        case .unknownLimit:
            "That limit no longer exists."
        case .unknownList:
            "That list no longer exists."
        case .unknownSchedule:
            "That schedule no longer exists."
        case .ruleNotFound:
            "That site is not on the list."
        case .unknownPendingChange:
            "That change is no longer waiting."
        case .nothingToChange:
            "Nothing to change: it is already like that."
        case .notAnOpensLimit:
            "That limit counts time, not opens."
        case .noOpensLeft:
            "All of today’s opens are used. They come back at midnight."
        case .openAlreadyRunning:
            "An open is already running."
        case .waitingForGap:
            "The next open can’t start yet: the gap after the last one is still running."
        case .blockedForAnotherReason:
            "Something else blocks these sites right now, so an open would not unblock them."
        case .emergencyPassesOff:
            "Emergency passes are off. Turn them on in Settings."
        case .noEmergencyPassLeft:
            "Every emergency pass of this week is used."
        case .nothingToLift:
            "That isn’t running any more, so there is nothing to lift."
        case .invalidEmergencyPassCount:
            "That number of passes a week is not allowed."
        }
    }

    /// Gotcha: the cap counts UTF-8 bytes, so it is that many characters only for plain ones;
    /// an accented letter or an emoji takes up more of it.
    private static var invalidNameMessage: String {
        "A name is needed, up to \(PolicyLimits.maximumNameBytes) characters. Accented letters and emoji count as more than one."
    }

    private static var invalidLimitMessage: String {
        let bounds = LimitText.budgetBounds
        return "A daily limit needs between \(bounds.lowest) and \(bounds.highest) a day."
    }
}
