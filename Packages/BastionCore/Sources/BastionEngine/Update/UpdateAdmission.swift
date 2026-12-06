import BastionCore

/// Whether a request to install an update may start one (`DaemonRequest.installUpdate`), and
/// whether the release the daemon then fetched is the one to install. Pure, so both rules are
/// tested without a network.
public enum UpdateAdmission: Equatable {
    /// Start the update.
    case start
    /// An update is already under way; the request changes nothing.
    case alreadyRunning
    /// Do not start; the status reports the reason.
    case refuse(UpdateFailure)

    /// What to do with a request to install `requested`, while the daemon is `installed` (or
    /// cannot tell its own version) and its update status is `current`.
    ///
    /// Gotcha: refusing the same version or an older one is what makes an update unable to
    /// take Bastion back to a release with a known weakness.
    public static func decide(
        requested: AppVersion, installed: AppVersion?, current: UpdateStatus
    ) -> UpdateAdmission {
        guard !current.isInProgress else {
            return .alreadyRunning
        }
        guard let installed else {
            return .refuse(.installedVersionUnknown)
        }
        guard requested > installed else {
            return .refuse(.notNewer)
        }
        return .start
    }

    /// Checks the release the daemon fetched itself against what was asked for: it must be
    /// exactly that version, and still newer than the installed one.
    public static func check(
        _ candidate: UpdateCandidate, requested: AppVersion, installed: AppVersion
    ) throws(UpdateFailure) {
        guard candidate.version == requested else {
            throw .latestReleaseChanged
        }
        guard candidate.version > installed else {
            throw .notNewer
        }
    }
}
