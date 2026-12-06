import BastionCore

/// How a run of `UpdateInstaller` ended.
public enum UpdateOutcome: Sendable, Equatable {
    /// Every file is in place. The daemon restarts the app, saves the state and exits, so
    /// launchd starts the new daemon.
    case installed(AppVersion)
    /// The update stopped at `step`. Unless that step moves the installed app
    /// (`UpdateStep.movesInstalledApp`), the app and the daemon were left as they were; after
    /// one that does, the previous app was put back, or `detail` says that it could not be.
    /// From `replaceApp` on the Adult content list is the new one. `detail` is for the log
    /// only: an error's text, never shown in the app.
    case failed(UpdateFailure, step: UpdateStep, detail: String?)
}
