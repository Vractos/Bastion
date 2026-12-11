/// App only: the refusals the app does not report.
extension PolicyError {
    /// `true` when this refusal of `request` only says the request had been carried out
    /// before.
    ///
    /// Gotcha: "Keep session", "Keep" and "Cancel" stay on screen until the next snapshot
    /// arrives, so a second click sends the same request again. The daemon refuses it, and
    /// the person would get an alert for something that worked. The same goes for choosing
    /// the cooldown that is already in force from its menu.
    public func onlySaysAlreadyDone(_ request: DaemonRequest) -> Bool {
        switch (request, self) {
        case (.cancelPendingChange, .unknownPendingChange), (.cancelSessionEndRequest, .nothingToChange),
             (.submit(.setEndEarlyWait), .nothingToChange), (.submit(.setLooseningCooldown), .nothingToChange),
             // A double click on the shield's button or on the Limits row's.
             (.startOpen, .openAlreadyRunning),
             (.submit(.setEmergencyPasses), .nothingToChange),
             // A second click on Use pass, for a limit or schedule the first one lifted.
             (.useEmergencyPass, .nothingToChange):
            true
        default:
            false
        }
    }
}
