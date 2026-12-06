/// Where the daemon is with installing an update, as every status shows it
/// (`StatusSnapshot.update`). Only on the wire: it lives in the daemon's memory, is never
/// saved, and starts as `.idle` whenever the daemon starts, also the new daemon an update has
/// just installed.
///
/// Whether a newer version exists at all is the app's own check, not part of this.
public enum UpdateStatus: Sendable, Codable, Equatable {
    /// No update was asked for since the daemon started.
    case idle
    /// Fetching the release from GitHub and downloading its archive.
    case downloading(version: AppVersion)
    /// Unpacking the archive and checking the signatures and versions of what it holds.
    case verifying(version: AppVersion)
    /// Replacing the installed files. The daemon then restarts the app and itself.
    case installing(version: AppVersion)
    /// The update stopped. Before the install steps, nothing installed was touched.
    case failed(version: AppVersion, reason: UpdateFailure)

    /// Whether an update is under way; another request to install one is then ignored.
    public var isInProgress: Bool {
        switch self {
        case .downloading, .verifying, .installing:
            true
        case .idle, .failed:
            false
        }
    }

    /// The version the update is, or was, about.
    public var version: AppVersion? {
        switch self {
        case .idle:
            nil
        case .downloading(let version), .verifying(let version), .installing(let version),
             .failed(let version, _):
            version
        }
    }
}
