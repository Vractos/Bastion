import BastionCore
import Foundation

/// Where an update is staged and what it replaces. The staging folder sits inside the daemon's
/// state directory, which only root can open, so nothing another user (or the user's own
/// processes) can write lies between checking the new files and installing them.
///
/// ```
/// <state>/updates/                         staging, root only (0700), emptied before each update
///   Bastion-<version>.zip                    the download
///   extracted/Bastion-<version>/             the unpacked release folder
///     Bastion.app, BastionDaemon               what is checked and then installed
///   previous/Bastion.app                     the app the update replaced
/// ```
///
/// Gotcha: the installed paths must match `scripts/install.sh`, which makes the first install,
/// and the launchd job files in `Support/`, which an update never changes.
public struct UpdateLayout: Sendable, Equatable {
    /// The daemon's state directory, as in `DaemonEnvironment`.
    public let stateDirectory: URL
    /// Must match `installed_app` in `scripts/install.sh`.
    public let installedApp: URL
    /// Must match `installed_daemon` in `scripts/install.sh`.
    public let installedDaemon: URL

    /// The real install: everything under `/`.
    public static let installed = UpdateLayout(root: URL(filePath: "/"))

    /// Every path of the real install, under `root`: what `BASTION_INSTALL_PREFIX` does for
    /// `scripts/install.sh`, for a rehearsal that needs no root.
    public init(root: URL) {
        stateDirectory = root.appending(path: "Library/Application Support/Bastion", directoryHint: .isDirectory)
        installedApp = root.appending(path: "Applications/\(UpdateSource.appFileName)", directoryHint: .isDirectory)
        installedDaemon = root.appending(
            path: "Library/PrivilegedHelperTools/\(DaemonService.daemonIdentifier)", directoryHint: .notDirectory
        )
    }

    /// Root only (0700). Emptied before each update, so nothing of an earlier attempt is used.
    public var stagingDirectory: URL {
        stateDirectory.appending(path: "updates", directoryHint: .isDirectory)
    }

    public func archive(for version: AppVersion) -> URL {
        stagingDirectory.appending(path: UpdateSource.archiveName(for: version), directoryHint: .notDirectory)
    }

    /// Where the archive is unpacked.
    public var extractedDirectory: URL {
        stagingDirectory.appending(path: "extracted", directoryHint: .isDirectory)
    }

    /// The one folder at the top of the archive.
    public func releaseDirectory(for version: AppVersion) -> URL {
        extractedDirectory.appending(path: UpdateSource.releaseFolderName(for: version), directoryHint: .isDirectory)
    }

    public func newApp(for version: AppVersion) -> URL {
        releaseDirectory(for: version).appending(path: UpdateSource.appFileName, directoryHint: .isDirectory)
    }

    public func newDaemon(for version: AppVersion) -> URL {
        releaseDirectory(for: version).appending(path: UpdateSource.daemonFileName, directoryHint: .notDirectory)
    }

    /// The Adult content list the new app carries, which the daemon reads from the state
    /// directory when it starts, as `scripts/install.sh` copies it.
    public func newPresetList(for version: AppVersion) -> URL {
        presetList(in: newApp(for: version))
    }

    /// The Adult content list inside the app bundle at `app`.
    public func presetList(in app: URL) -> URL {
        app.appending(path: "Contents/Resources/\(DaemonEnvironment.adultPresetFileName)", directoryHint: .notDirectory)
    }

    /// Must match `DaemonEnvironment.installed.adultPresetFile`.
    public var installedPresetList: URL {
        stateDirectory.appending(path: DaemonEnvironment.adultPresetFileName, directoryHint: .notDirectory)
    }

    /// Where the replaced app is kept, so a failed install can put it back.
    public var previousApp: URL {
        stagingDirectory.appending(path: "previous/\(UpdateSource.appFileName)", directoryHint: .isDirectory)
    }

    /// The new daemon's name while it is copied, next to the installed one, so that the last
    /// step is a rename within one folder: the installed path holds either the old daemon or
    /// the whole new one, never part of a copy.
    public var incomingDaemon: URL {
        installedDaemon.deletingLastPathComponent().appending(
            path: "\(installedDaemon.lastPathComponent).update", directoryHint: .notDirectory
        )
    }
}
