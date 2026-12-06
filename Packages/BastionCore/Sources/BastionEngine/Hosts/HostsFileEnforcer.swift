import Foundation

/// Keeps one hosts file in line with a `HostsSection`. The path is injected, so tests and
/// development runs work on a copy and only the installed daemon touches `/etc/hosts`.
public struct HostsFileEnforcer: Sendable {
    public enum Outcome: Equatable, Sendable {
        case alreadyApplied
        case rewritten
    }

    /// Enough of the file's metadata to tell "nobody touched it" without reading it.
    ///
    /// Gotcha: the change time is what makes this trustworthy. The modification time can be
    /// set back by whoever edits the file; the change time cannot.
    public struct Fingerprint: Equatable, Sendable {
        let fileNumber: UInt64
        let size: Int64
        let modified: TimeInterval
        let changed: TimeInterval
    }

    /// What a system without Bastion has in `/etc/hosts`; used when the file is missing.
    static let defaultContents = "127.0.0.1\tlocalhost\n255.255.255.255\tbroadcasthost\n::1             localhost\n"

    private static let immutableFlags = UInt32(UF_IMMUTABLE | UF_APPEND | SF_IMMUTABLE | SF_APPEND)

    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `nil` when there is no ordinary file at the path: it is missing, or it is a symlink,
    /// a directory or something else. In all of those cases the caller must enforce again.
    ///
    /// Gotcha: this looks at the path itself and does not follow a symlink. A link to a file
    /// in the user's folder would otherwise look unchanged while its target is edited.
    public func fingerprint() -> Fingerprint? {
        guard let status = status(), isRegularFile(status) else {
            return nil
        }
        return Fingerprint(
            fileNumber: UInt64(status.st_ino),
            size: Int64(status.st_size),
            modified: seconds(status.st_mtimespec),
            changed: seconds(status.st_ctimespec)
        )
    }

    /// Makes the file contain exactly this section, leaving the user's own lines alone.
    ///
    /// - A missing file is created with the system's default lines plus the section.
    /// - A symlink at the path is replaced by a real file, not followed.
    /// - The write is atomic (new file, then rename), so a crash never leaves half a file.
    ///   That means a new inode on every rewrite, which is why callers watch the path through
    ///   `fingerprint()` and not an open file descriptor.
    ///
    /// Gotcha: the file is read and written as ISO Latin-1, not UTF-8. Latin-1 maps every
    /// byte to one character and back, so a file with bytes that are invalid UTF-8 can still
    /// be repaired, and those bytes are written back unchanged. With UTF-8, one stray byte
    /// would have switched enforcement off for good.
    public func enforce(_ section: HostsSection) throws -> Outcome {
        let current = try currentContents()
        // A symlink is replaced even when its target looks right: the target could be a file
        // the user can edit without privileges.
        if section.isApplied(in: current), !isSymbolicLinkAtPath() {
            return .alreadyApplied
        }
        guard let bytes = section.applied(to: current).data(using: .isoLatin1) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        try clearImmutableFlags()
        try bytes.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fileURL.path)
        return .rewritten
    }

    /// The Bastion section the file holds right now, whatever wrote it.
    public func existingSection() throws -> HostsSection {
        HostsSection(existingIn: try currentContents())
    }

    // MARK: - Reading

    private func isSymbolicLinkAtPath() -> Bool {
        status().map(isSymbolicLink) ?? false
    }

    private func currentContents() throws -> String {
        guard let status = status() else {
            return HostsFileEnforcer.defaultContents
        }
        guard isRegularFile(status) || isSymbolicLink(status) else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: fileURL.path])
        }
        // Reading through a symlink is fine; the rewrite replaces the link itself.
        let bytes = try Data(contentsOf: fileURL)
        guard let text = String(data: bytes, encoding: .isoLatin1) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return text
    }

    private func status() -> stat? {
        var status = stat()
        return lstat(fileURL.path, &status) == 0 ? status : nil
    }

    private func isRegularFile(_ status: stat) -> Bool {
        status.st_mode & S_IFMT == S_IFREG
    }

    private func isSymbolicLink(_ status: stat) -> Bool {
        status.st_mode & S_IFMT == S_IFLNK
    }

    private func seconds(_ time: timespec) -> TimeInterval {
        TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000
    }

    // MARK: - Writing

    /// A file marked immutable (`chflags uchg`) cannot be replaced, not even by root, until
    /// the flag is cleared. Clearing it is the same act as repairing the contents.
    private func clearImmutableFlags() throws {
        guard let status = status(),
              isRegularFile(status),
              status.st_flags & HostsFileEnforcer.immutableFlags != 0
        else {
            return
        }
        guard chflags(fileURL.path, status.st_flags & ~HostsFileEnforcer.immutableFlags) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EPERM)
        }
    }
}
