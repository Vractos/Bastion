import Foundation

/// A release that passed every check that can be made before downloading it: its version, and
/// the archive to download. The app offers it when its version is newer than its own; the
/// daemon chooses it again from its own fetch before it installs anything.
public struct UpdateCandidate: Sendable, Equatable {
    public let version: AppVersion
    public let archiveURL: URL
    /// What the release announces, in bytes. A download that ends at another size is refused.
    public let archiveSize: Int

    /// The candidate in a release, after these checks, in this order:
    ///
    /// 1. the tag is exactly `v` and a three-part version (`UpdateSource.version(ofTag:)`);
    /// 2. an asset has exactly the archive's name (`UpdateSource.archiveName(for:)`);
    /// 3. it is served from exactly `UpdateSource.downloadAddress(for:)`: the pinned
    ///    repository, that release's own tag, over HTTPS;
    /// 4. its size is above zero and at most `UpdateSource.maximumArchiveBytes`.
    ///
    /// Gotcha: the address must be exactly the expected one, not merely start with the
    /// release's download folder: anything after it (another folder, a query) has no reason
    /// to be there. GitHub's download address redirects to its file storage; following that
    /// redirect is safe because what is installed is judged by its signature, not by where it
    /// came from.
    public static func choose(from release: GitHubRelease) throws(UpdateFailure) -> UpdateCandidate {
        guard let version = UpdateSource.version(ofTag: release.tagName) else {
            throw .releaseUnreadable
        }
        let name = UpdateSource.archiveName(for: version)
        guard let asset = release.assets.first(where: { $0.name == name }) else {
            throw .archiveMissing
        }
        guard asset.downloadAddress == UpdateSource.downloadAddress(for: version),
              let url = URL(string: asset.downloadAddress),
              url.scheme == "https"
        else {
            throw .untrustedDownloadAddress
        }
        guard (1...UpdateSource.maximumArchiveBytes).contains(asset.size) else {
            throw .archiveTooLarge
        }
        return UpdateCandidate(version: version, archiveURL: url, archiveSize: asset.size)
    }

    public init(version: AppVersion, archiveURL: URL, archiveSize: Int) {
        self.version = version
        self.archiveURL = archiveURL
        self.archiveSize = archiveSize
    }
}
