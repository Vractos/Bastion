/// The one thing the Updates section of Settings says about updates (`UpdateOffer.phase`).
/// App only.
public enum UpdatePhase: Sendable, Equatable {
    case notChecked
    case checking
    case upToDate
    case available(version: AppVersion)
    /// The app's own check gave no answer.
    case couldNotCheck(reason: UpdateFailure)
    /// The daemon is installing an update, in one of its three steps (`UpdateStatus`).
    case downloading(version: AppVersion)
    case verifying(version: AppVersion)
    case installing(version: AppVersion)
    /// The daemon's update stopped; nothing installed was touched before the install steps.
    case failed(version: AppVersion, reason: UpdateFailure)

    /// The version the phase is about, if any.
    public var version: AppVersion? {
        switch self {
        case .notChecked, .checking, .upToDate, .couldNotCheck:
            nil
        case .available(let version), .downloading(let version), .verifying(let version),
             .installing(let version), .failed(let version, _):
            version
        }
    }
}
