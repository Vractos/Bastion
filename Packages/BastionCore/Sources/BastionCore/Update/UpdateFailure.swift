/// Why an update was not installed, as the daemon reports it in `UpdateStatus.failed`, and
/// why the app's own check found nothing to offer. Short and the same every time: no
/// addresses, paths or error texts, and never anything from the user's lists.
///
/// Every failure before the install steps leaves the installed copy untouched.
public enum UpdateFailure: String, Sendable, Codable, Equatable, Error {
    /// The daemon cannot read its own version, so it cannot tell whether a release is newer.
    /// A development daemon answers this too: it has no installed copy to replace.
    case installedVersionUnknown
    /// The version asked for is not newer than the one installed: no downgrades, and no
    /// installing the same version again.
    case notNewer
    /// The repository has no published release (GitHub answered 404).
    case noRelease
    /// GitHub could not be reached, or answered with an error (a rate limit, an outage).
    case releaseCheckFailed
    /// The latest release is not the version asked for: a newer one appeared since the app
    /// checked, or that one was withdrawn. The app checks again and offers what is there.
    case latestReleaseChanged
    /// GitHub's answer was not a release Bastion can read, or its tag is not `v<version>`.
    case releaseUnreadable
    /// The release has no archive named `UpdateSource.archiveName(for:)`.
    case archiveMissing
    /// The archive is not served from `UpdateSource.downloadAddress(for:)`.
    case untrustedDownloadAddress
    /// The archive is empty or larger than `UpdateSource.maximumArchiveBytes`.
    case archiveTooLarge
    /// The download failed, was cut short or grew past the size the release announced.
    case downloadFailed
    /// The archive could not be unpacked, or its release folder lacks the app, the daemon or
    /// the Adult content list inside the app.
    case extractionFailed
    /// The new app or daemon is not validly signed as Bastion by the expected team, or is a
    /// debuggable build.
    case signatureCheckFailed
    /// The new app or daemon carries another version than the release's tag.
    case versionMismatch
    /// Replacing the installed files failed; the previous app was put back.
    case installFailed
    /// A reason this build does not know, from a daemon of another version.
    case unexpected

    /// Gotcha: a value this build does not know is read as `.unexpected` instead of failing,
    /// so one new reason does not make a whole status unreadable.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = UpdateFailure(rawValue: rawValue) ?? .unexpected
    }
}
