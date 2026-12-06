/// Where the app's own check for a new version is. App only, and kept in memory only: every
/// launch starts at `.notChecked`.
public enum UpdateCheckState: Sendable, Equatable {
    /// No check has finished since the app started: the first one runs about a minute after
    /// launch, unless automatic checks are off.
    case notChecked
    case checking
    case finished(UpdateCheckResult)

    /// The version a finished check offers, if any.
    public var availableVersion: AppVersion? {
        guard case .finished(.available(let version)) = self else {
            return nil
        }
        return version
    }
}
