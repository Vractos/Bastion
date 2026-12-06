import BastionCore
import Foundation

/// GitHub's answer about the latest release, built by hand, for the tests of the update
/// checks (`GitHubRelease`, `UpdateCandidate`) and of the daemon's updater.
public enum ReleaseFixture {
    public struct InvalidVersion: Error, CustomStringConvertible {
        public let text: String
        public var description: String { "'\(text)' is not a version" }
    }

    public static func version(_ text: String) throws -> AppVersion {
        guard let version = AppVersion(text) else {
            throw InvalidVersion(text: text)
        }
        return version
    }

    /// The assets a proper release of `version` has, as `scripts/make-release.sh` publishes
    /// them.
    public static func assets(for version: AppVersion, archiveSize: Int = 4_200_000) -> [GitHubReleaseAsset] {
        [
            GitHubReleaseAsset(
                name: UpdateSource.archiveName(for: version),
                downloadAddress: UpdateSource.downloadAddress(for: version),
                size: archiveSize
            ),
            GitHubReleaseAsset(
                name: UpdateSource.checksumName(for: version),
                downloadAddress: UpdateSource.downloadPrefix(for: version) + UpdateSource.checksumName(for: version),
                size: 82
            ),
        ]
    }

    /// The release's JSON as GitHub writes it, with fields the updater does not read around
    /// the ones it does.
    public static func json(tag: String, assets: [GitHubReleaseAsset]) throws -> Data {
        let assetObjects: [[String: Any]] = assets.map { asset in
            [
                "name": asset.name,
                "browser_download_url": asset.downloadAddress,
                "size": asset.size,
                "content_type": "application/zip",
                "state": "uploaded",
                "download_count": 3,
            ]
        }
        let release: [String: Any] = [
            "tag_name": tag,
            "name": tag,
            "draft": false,
            "prerelease": false,
            "html_url": "https://github.com/\(UpdateSource.owner)/\(UpdateSource.repository)/releases/tag/\(tag)",
            "body": "What's new.",
            "assets": assetObjects,
        ]
        return try JSONSerialization.data(withJSONObject: release, options: [.sortedKeys])
    }

    /// A proper release of `version`.
    public static func json(for version: AppVersion, archiveSize: Int = 4_200_000) throws -> Data {
        try json(tag: UpdateSource.tag(for: version), assets: assets(for: version, archiveSize: archiveSize))
    }
}
