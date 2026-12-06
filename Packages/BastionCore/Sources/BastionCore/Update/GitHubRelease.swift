import Foundation

/// The newest release as GitHub's API describes it (`UpdateSource.latestReleaseURL`). Only
/// the fields the updater reads; the rest of the JSON is ignored. Read by the app to offer an
/// update, and by the daemon, which fetches it again itself before it installs anything.
public struct GitHubRelease: Sendable, Equatable, Decodable {
    public let tagName: String
    public let assets: [GitHubReleaseAsset]

    public init(tagName: String, assets: [GitHubReleaseAsset]) {
        self.tagName = tagName
        self.assets = assets
    }

    private enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case assets
    }

    /// The release in an answer from `UpdateSource.latestReleaseURL`, or `nil` when the
    /// repository has none yet.
    ///
    /// Gotcha: GitHub answers 404 both when no release has been published and when the
    /// repository does not exist (yet, or any more). Both mean "nothing to update to", not a
    /// failure. Any other status but 200 (a rate limit is 403 or 429) is a failed check.
    public static func latest(statusCode: Int, body: Data) throws(UpdateFailure) -> GitHubRelease? {
        switch statusCode {
        case 200:
            break
        case 404:
            return nil
        default:
            throw .releaseCheckFailed
        }
        guard body.count <= UpdateSource.maximumReleaseInfoBytes else {
            throw .releaseUnreadable
        }
        do {
            return try BastionJSON.makeDecoder().decode(GitHubRelease.self, from: body)
        } catch {
            throw .releaseUnreadable
        }
    }
}
