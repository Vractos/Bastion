/// What the Updates section of Settings shows and allows, from the app's own check and the
/// daemon's update status (`StatusSnapshot.update`). App only.
///
/// The daemon's status comes first: while it installs, that is all there is to say. A failed
/// update is shown until a check finds another version than the one that failed; the same
/// version can be tried again.
public struct UpdateOffer: Sendable, Equatable {
    public let phase: UpdatePhase
    /// The version the Update button installs, or `nil` when there is none to offer.
    public let installableVersion: AppVersion?
    /// Whether Check Now can be used: not while a check runs or the daemon installs.
    public let canCheck: Bool
    /// Whose release notes "What's new" opens: the version the phase is about, else the
    /// running one.
    public let notesVersion: AppVersion?

    public init(check: UpdateCheckState, update: UpdateStatus, installed: AppVersion?) {
        let available = check.availableVersion
        let phase = UpdateOffer.phase(check: check, update: update, available: available)
        self.phase = phase
        notesVersion = phase.version ?? installed
        installableVersion = update.isInProgress ? nil : available
        canCheck = check != .checking && !update.isInProgress
    }

    /// Whether this status from the daemon means the app should check again: the latest
    /// release changed between the app's check and the daemon's own fetch, so what the app
    /// offers is out of date.
    public static func callsForNewCheck(_ update: UpdateStatus) -> Bool {
        guard case .failed(_, .latestReleaseChanged) = update else {
            return false
        }
        return true
    }

    private static func phase(check: UpdateCheckState, update: UpdateStatus, available: AppVersion?) -> UpdatePhase {
        switch update {
        case .downloading(let version):
            return .downloading(version: version)
        case .verifying(let version):
            return .verifying(version: version)
        case .installing(let version):
            return .installing(version: version)
        case .failed(let version, let reason):
            if let available, available != version {
                return .available(version: available)
            }
            return .failed(version: version, reason: reason)
        case .idle:
            return phase(of: check)
        }
    }

    private static func phase(of check: UpdateCheckState) -> UpdatePhase {
        switch check {
        case .notChecked:
            .notChecked
        case .checking:
            .checking
        case .finished(.upToDate):
            .upToDate
        case .finished(.available(let version)):
            .available(version: version)
        case .finished(.failed(let reason)):
            .couldNotCheck(reason: reason)
        }
    }
}
