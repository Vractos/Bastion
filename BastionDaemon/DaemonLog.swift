import BastionCore
import BastionEngine
import OSLog

/// Turns the coordinator's problems, and requests refused as malformed, into log entries.
enum DaemonLog {
    /// Gotcha: a problem's detail is logged in the clear unless it may quote the user's lists
    /// (`detailIsPrivate`). Hiding every detail would leave whoever reads the log with
    /// `<private>` for a full disk; showing every detail could put site names in a log other
    /// tools can read.
    static func record(_ problem: CoordinatorProblem, to logger: Logger) {
        let (summary, detail) = describe(problem)
        if problem.detailIsPrivate {
            logger.error("\(summary, privacy: .public) \(detail, privacy: .private)")
        } else {
            logger.error("\(summary, privacy: .public) \(detail, privacy: .public)")
        }
    }

    /// A request that was refused as malformed, most likely from an app of another version
    /// (`DaemonRequest.reportUsage`).
    ///
    /// Gotcha: the reason is public, unlike a problem's detail that may quote a list. It
    /// names only what failed and where (`BastionJSON.reason(for:)`), never a value.
    static func recordMalformedRequest(reason: String, to logger: Logger) {
        logger.error("Refused a malformed request: \(reason, privacy: .public)")
    }

    /// One step of an update as it starts (`UpdateInstaller`).
    static func recordUpdateStep(_ step: UpdateStep, version: AppVersion, to logger: Logger) {
        logger.notice("Update to \(version, privacy: .public): \(step.rawValue, privacy: .public).")
    }

    /// How an update ended.
    ///
    /// Gotcha: the detail is public. It is an error's text about the release, the staging
    /// folder or the installed files, which name paths and sizes, never anything from the
    /// user's lists (`UpdateEffects`).
    static func recordUpdateOutcome(_ outcome: UpdateOutcome, version: AppVersion, to logger: Logger) {
        switch outcome {
        case .installed:
            logger.notice("Update to \(version, privacy: .public) installed; restarting the app and the daemon.")
        case .failed(let reason, let step, let detail):
            let untouched = step.movesInstalledApp
                ? "the previous app was put back unless said otherwise" : "the app and the daemon were left as they were"
            logger.error(
                """
                Update to \(version, privacy: .public) failed at \(step.rawValue, privacy: .public): \
                \(reason.rawValue, privacy: .public), \(untouched, privacy: .public). \(detail ?? "", privacy: .public)
                """
            )
        }
    }

    private static func describe(_ problem: CoordinatorProblem) -> (summary: String, detail: String) {
        switch problem {
        case .stateUnreadable(let detail):
            ("Saved state is unreadable; refusing requests and holding what the hosts file blocks.", detail)
        case .stateMissingWhileHostsFileHasBlocks:
            ("Saved state is missing but the hosts file has a Bastion section; holding it and refusing requests.", "")
        case .stateRecoveredFromBackup(let detail):
            ("State file was unreadable; continued from the backup.", detail)
        case .stateNotSaved(let detail):
            ("Could not save the state; will retry.", detail)
        case .hostsFileNotEnforced(let detail):
            ("Could not enforce the hosts file; will retry.", detail)
        case .adultPresetListMissing:
            (
                "Adult content is switched on but its list of sites is not installed; none of it is in the hosts file.",
                ""
            )
        case .clockUnavailable(let detail):
            ("Could not read the system clock; doing nothing until it works.", detail)
        }
    }
}
