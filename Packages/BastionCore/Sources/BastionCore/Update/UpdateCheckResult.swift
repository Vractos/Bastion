import Foundation

/// What the app's own check for a new version found: GitHub's answer about the latest release
/// (`UpdateSource.latestReleaseURL`) held against the version that is running. App only. The
/// daemon makes the same checks again from its own fetch before it installs anything.
public enum UpdateCheckResult: Sendable, Equatable {
    /// No release is newer than this one, or none has been published yet.
    case upToDate
    /// A newer release passed every check that can be made before downloading it
    /// (`UpdateCandidate.choose(from:)`), so it can be offered.
    case available(version: AppVersion)
    /// The check gave no answer: GitHub could not be reached, or its answer was not a
    /// release that could be offered.
    case failed(reason: UpdateFailure)

    /// Reads one answer from `UpdateSource.latestReleaseURL`.
    ///
    /// - Parameter installed: the running version, or `nil` when it cannot be read; nothing
    ///   can be called newer then.
    ///
    /// Gotcha: the version is compared before the release's files are checked, so a release
    /// that is not newer counts as "up to date" even when its files are wrong: there is
    /// nothing to offer either way.
    public static func of(statusCode: Int, body: Data, installed: AppVersion?) -> UpdateCheckResult {
        guard let installed else {
            return .failed(reason: .installedVersionUnknown)
        }
        do {
            guard let release = try GitHubRelease.latest(statusCode: statusCode, body: body) else {
                return .upToDate
            }
            guard let version = UpdateSource.version(ofTag: release.tagName) else {
                return .failed(reason: .releaseUnreadable)
            }
            guard version > installed else {
                return .upToDate
            }
            let candidate = try UpdateCandidate.choose(from: release)
            return .available(version: candidate.version)
        } catch {
            return .failed(reason: error)
        }
    }
}
