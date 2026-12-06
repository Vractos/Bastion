import Foundation

/// Where releases come from and what they are called: the one place in Swift that names the
/// GitHub repository. The app reads it to check for a new version, and the daemon to fetch and
/// install one; the daemon never takes an address from the app.
///
/// A release is tagged `v<version>` and carries `Bastion-<version>.zip` and its checksum,
/// `Bastion-<version>.zip.sha256`. The archive holds one folder, `Bastion-<version>/`, with
/// `Bastion.app`, `BastionDaemon`, `Support/` (the two launchd job files), `install.sh`,
/// `LICENSE` and `THIRD_PARTY_NOTICES.md`. `scripts/make-release.sh` builds it and
/// `scripts/get-bastion.sh` installs from it; both carry "Must match" comments for these names.
///
/// Gotcha: every name is built from `AppVersion.description`, which always has three parts.
/// A release must use that form (`v0.1.0`, not `v0.1`), or it is not found.
public enum UpdateSource {
    /// The GitHub account that publishes releases.
    public static let owner = "Vractos"
    public static let repository = "Bastion"

    /// Sent with every request to GitHub, which refuses requests without one. Generic on
    /// purpose: it says what asks, not who.
    public static let userAgent = "Bastion-Updater"

    /// A larger archive is refused before it is downloaded, and a download is stopped when it
    /// grows past this. A release is a few megabytes, most of it the Adult content list.
    public static let maximumArchiveBytes = 100 * 1024 * 1024
    /// A larger answer about the latest release is refused unread. A real one is a few KiB.
    public static let maximumReleaseInfoBytes = 1024 * 1024

    /// The app's folder and the daemon's file inside a release folder.
    public static let appFileName = "Bastion.app"
    public static let daemonFileName = "BastionDaemon"

    /// The one-line install from the README, for the app to show when the background service
    /// is missing. Must match README.md ("Install").
    public static var oneLineInstallCommand: String {
        "curl -fsSL https://raw.githubusercontent.com/\(owner)/\(repository)/main/scripts/get-bastion.sh | bash"
    }

    /// GitHub's description of the newest published release (drafts and pre-releases are
    /// never "latest"). Answers 404 while no release has been published.
    public static var latestReleaseURL: URL? {
        URL(string: "https://api.github.com/repos/\(owner)/\(repository)/releases/latest")
    }

    /// The release's page, with its notes, for "What's new".
    public static func releasePageURL(for version: AppVersion) -> URL? {
        URL(string: "https://github.com/\(owner)/\(repository)/releases/tag/\(tag(for: version))")
    }

    public static func tag(for version: AppVersion) -> String {
        "v\(version)"
    }

    /// The version a tag names, or `nil` when it is not exactly `v` and a three-part version.
    public static func version(ofTag tag: String) -> AppVersion? {
        guard tag.hasPrefix("v"), let version = AppVersion(String(tag.dropFirst())),
              self.tag(for: version) == tag
        else {
            return nil
        }
        return version
    }

    public static func archiveName(for version: AppVersion) -> String {
        "Bastion-\(version).zip"
    }

    public static func checksumName(for version: AppVersion) -> String {
        "\(archiveName(for: version)).sha256"
    }

    /// The one folder at the top of the archive.
    public static func releaseFolderName(for version: AppVersion) -> String {
        "Bastion-\(version)"
    }

    /// The release's own download folder in the pinned repository.
    public static func downloadPrefix(for version: AppVersion) -> String {
        "https://github.com/\(owner)/\(repository)/releases/download/\(tag(for: version))/"
    }

    /// The only address the archive of this version may be downloaded from: its name in the
    /// release's download folder, which is what GitHub reports for it.
    public static func downloadAddress(for version: AppVersion) -> String {
        downloadPrefix(for: version) + archiveName(for: version)
    }
}
