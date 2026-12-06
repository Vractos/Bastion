import Foundation

/// The file operations of an update (`UpdateEffects`): the staging folder, and replacing the
/// installed app, the Adult content list and the daemon with the files checked there. The
/// owners and modes match what `scripts/install.sh` leaves.
///
/// Gotcha: every replacement ends in a rename within one folder, so an installed path holds
/// either the old file or the whole new one, never part of a copy. The new app is handed to
/// root while it is still in the staging folder, before it is moved into place.
public struct UpdateFiles: Sendable {
    /// Where the release is unpacked and checked (`UpdateLayout.stagingDirectory`).
    public let stagingDirectory: URL
    /// Whether files are given to root:wheel. Off for a rehearsal as the user, which cannot
    /// give anything to root, as with `BASTION_INSTALL_PREFIX` for `scripts/install.sh`.
    public let handsFilesToRoot: Bool

    /// Must match `scripts/install.sh` (the daemon 0755, the Adult content list 0600, the
    /// state directory 0700).
    static let daemonMode: mode_t = 0o755
    static let presetListMode: mode_t = 0o600
    static let stagingMode: mode_t = 0o700

    public init(stagingDirectory: URL, handsFilesToRoot: Bool) {
        self.stagingDirectory = stagingDirectory
        self.handsFilesToRoot = handsFilesToRoot
    }

    // MARK: - Staging

    /// Makes `directory` an empty folder only its owner can open, removing what an earlier
    /// attempt left there.
    public func prepareStaging(_ directory: URL) throws {
        try removeIfPresent(directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try own(directory, mode: Self.stagingMode)
    }

    /// Whether a real file or folder is at `url`, inside the staging folder, with no symbolic
    /// link anywhere on the way there from the staging folder.
    ///
    /// Gotcha: a link in the unpacked release (the release folder, the app, a file in it)
    /// could point at anything on the disk, and what is checked and installed would then be
    /// that. `ditto` itself keeps an archive's entries inside the folder it unpacks to (it
    /// clamps `..` and absolute paths, and does not write through a link it unpacked).
    public func isPlainItem(at url: URL) -> Bool {
        let base = stagingDirectory.standardizedFileURL
        let baseComponents = base.pathComponents
        let components = url.standardizedFileURL.pathComponents
        guard components.count > baseComponents.count,
              Array(components.prefix(baseComponents.count)) == baseComponents
        else {
            return false
        }
        var path = base
        var type = mode_t(0)
        for component in components.dropFirst(baseComponents.count) {
            path = path.appending(path: component)
            guard let found = fileType(at: path), found != S_IFLNK else {
                return false
            }
            type = found
        }
        return type == S_IFDIR || type == S_IFREG
    }

    // MARK: - Installing

    /// Moves the installed app to `previous` and `newApp` into its place. If the second move
    /// fails, the installed app is put back before this throws.
    public func replaceApp(at installed: URL, with newApp: URL, keepingPreviousAt previous: URL) throws {
        try handTreeToRoot(newApp)
        try removeIfPresent(previous)
        let previousFolder = previous.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: previousFolder, withIntermediateDirectories: true)
        try own(previousFolder, mode: Self.stagingMode)

        let hadInstalledApp = fileType(at: installed) != nil
        if hadInstalledApp {
            try FileManager.default.moveItem(at: installed, to: previous)
        }
        do {
            try FileManager.default.moveItem(at: newApp, to: installed)
        } catch {
            if hadInstalledApp {
                try FileManager.default.moveItem(at: previous, to: installed)
            }
            throw error
        }
        // Gotcha: the bundle keeps the dates it was built with, so Launch Services would see
        // an unchanged app and keep the icon it cached (as in `scripts/install.sh`). Only the
        // icon depends on this, so a failure here does not fail the update.
        _ = utimes(installed.path, nil)
    }

    /// Puts the app that `replaceApp` kept at `previous` back in its place.
    public func restorePreviousApp(from previous: URL, to installed: URL) throws {
        guard fileType(at: previous) != nil else {
            throw UpdateFileError("no previous app at", previous.path)
        }
        try removeIfPresent(installed)
        try FileManager.default.moveItem(at: previous, to: installed)
    }

    /// Copies the Adult content list over the one the daemon reads (root:wheel 0600).
    public func installPresetList(from source: URL, to destination: URL) throws {
        let incoming = destination.deletingLastPathComponent().appending(
            path: "\(destination.lastPathComponent).update", directoryHint: .notDirectory
        )
        try copy(source, through: incoming, over: destination, mode: Self.presetListMode)
    }

    /// Copies the new daemon to `incoming`, next to the installed one, and renames it over
    /// the installed one (root:wheel 0755). The running daemon keeps running from the file it
    /// was started from until it exits.
    public func replaceDaemon(at installed: URL, with newDaemon: URL, copyingThrough incoming: URL) throws {
        try copy(newDaemon, through: incoming, over: installed, mode: Self.daemonMode)
    }

    // MARK: - Helpers

    private func copy(_ source: URL, through incoming: URL, over destination: URL, mode: mode_t) throws {
        try removeIfPresent(incoming)
        try FileManager.default.copyItem(at: source, to: incoming)
        do {
            try own(incoming, mode: mode)
            guard rename(incoming.path, destination.path) == 0 else {
                throw UpdateFileError("rename over", destination.path, code: errno)
            }
        } catch {
            try removeIfPresent(incoming)
            throw error
        }
    }

    /// Gives the whole app to root:wheel and takes away write access for group and others, and
    /// the setuid, setgid and sticky bits, as `scripts/install.sh` leaves a bundle.
    ///
    /// Gotcha: the modes come from the archive, so they are reset here instead of trusted. A
    /// signature covers the files' contents, not their modes: a setuid bit survives
    /// `codesign --verify --strict` (measured). `lchown` also clears setuid and setgid, but a
    /// rehearsal never calls it, and this does not rely on it.
    private func handTreeToRoot(_ app: URL) throws {
        let subpaths = try FileManager.default.subpathsOfDirectory(atPath: app.path)
        let removed: mode_t = S_ISUID | S_ISGID | S_ISVTX | S_IWGRP | S_IWOTH
        for item in [app] + subpaths.map({ app.appending(path: $0) }) {
            guard let type = fileType(at: item) else {
                throw UpdateFileError("no file at", item.path)
            }
            if type != S_IFLNK {
                try setMode(of: item) { $0 & ~removed }
            }
            try handToRoot(item)
        }
    }

    private func own(_ url: URL, mode: mode_t) throws {
        try setMode(of: url) { _ in mode }
        try handToRoot(url)
    }

    /// Gotcha: refuses a symbolic link, because `chmod` would change whatever it points at. A
    /// copy (`copy(_:through:over:mode:)`) of a source that was swapped for a link is one.
    private func setMode(of url: URL, _ change: (mode_t) -> mode_t) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            throw UpdateFileError("read the mode of", url.path, code: errno)
        }
        guard info.st_mode & S_IFMT != S_IFLNK else {
            throw UpdateFileError("refuse a symbolic link at", url.path)
        }
        let permissions = info.st_mode & 0o7777
        guard chmod(url.path, change(permissions)) == 0 else {
            throw UpdateFileError("set the mode of", url.path, code: errno)
        }
    }

    /// Without following a symbolic link: the link itself is given to root.
    private func handToRoot(_ url: URL) throws {
        guard handsFilesToRoot else {
            return
        }
        guard lchown(url.path, 0, 0) == 0 else {
            throw UpdateFileError("give to root:wheel", url.path, code: errno)
        }
    }

    /// The type bits (`S_IFDIR`, `S_IFREG`, `S_IFLNK`, …) of what is at `url`, without
    /// following a symbolic link at its end; `nil` when nothing is there.
    private func fileType(at url: URL) -> mode_t? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            return nil
        }
        return info.st_mode & S_IFMT
    }

    private func removeIfPresent(_ url: URL) throws {
        guard fileType(at: url) != nil else {
            return
        }
        try FileManager.default.removeItem(at: url)
    }
}
