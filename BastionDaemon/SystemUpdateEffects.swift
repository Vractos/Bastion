import BastionEngine
import Foundation
import OSLog

/// The real effects of an update: the release from `source`, `ditto` through `ToolRunner`, the
/// Security framework (`CodeSignatureVerifier`) and the file system (`UpdateFiles`).
/// `UpdateInstaller` decides the order and the checks.
struct SystemUpdateEffects: UpdateEffects {
    private static let ditto = URL(filePath: "/usr/bin/ditto")
    /// Unpacking a release of a few megabytes takes about a second; the largest archive the
    /// updater accepts (`UpdateSource.maximumArchiveBytes`) gets ample time on a slow disk.
    private static let extractionTimeLimit = Duration.seconds(180)

    private let source: any UpdateReleaseSource
    private let files: UpdateFiles
    private let logger: Logger

    init(source: any UpdateReleaseSource, files: UpdateFiles, logger: Logger) {
        self.source = source
        self.files = files
        self.logger = logger
    }

    func fetchLatestRelease() async throws -> (statusCode: Int, body: Data) {
        try await source.fetchLatestRelease()
    }

    func prepareStaging(_ directory: URL) async throws {
        try files.prepareStaging(directory)
    }

    func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int {
        try await source.download(url, to: file, maximumBytes: maximumBytes)
    }

    /// Gotcha: the daemon's job sets a umask of 077, which `ditto` inherits. It still gives
    /// each unpacked file the mode stored in the archive (measured), so the app stays readable
    /// to the user once it is installed.
    ///
    /// Gotcha: as root, `ditto` would also restore what the archive says about ACLs, extended
    /// attributes, resource forks and quarantine, none of which a signature covers; an ACL
    /// could let anyone write into the installed app. The flags drop them all, and
    /// `scripts/make-release.sh` packs without them, so a real release loses nothing. An
    /// archive that does carry them keeps them in "._" entries, which `--norsrc` writes out as
    /// plain files; inside the app they break its seal, so such an archive is refused at the
    /// signature check (measured).
    func extract(_ archive: URL, into directory: URL) async throws {
        let status = await ToolRunner.run(
            Self.ditto,
            arguments: ["-x", "-k", "--norsrc", "--noextattr", "--noacl", "--noqtn", archive.path, directory.path],
            timeLimit: Self.extractionTimeLimit,
            logger: logger
        )
        guard status == 0 else {
            throw UpdateEffectError.toolFailed("ditto")
        }
    }

    func itemExists(at url: URL) async -> Bool {
        files.isPlainItem(at: url)
    }

    func checkSignature(of code: URL, requirement: String) async -> CodeSignatureCheck {
        CodeSignatureVerifier.check(code, requirement: requirement)
    }

    func bundleVersion(ofApp app: URL) async -> String? {
        CodeSignatureVerifier.signedVersion(of: app)
    }

    func embeddedVersion(ofTool tool: URL) async -> String? {
        CodeSignatureVerifier.signedVersion(of: tool)
    }

    func replaceApp(at installed: URL, with newApp: URL, keepingPreviousAt previous: URL) async throws {
        try files.replaceApp(at: installed, with: newApp, keepingPreviousAt: previous)
    }

    func restorePreviousApp(from previous: URL, to installed: URL) async throws {
        try files.restorePreviousApp(from: previous, to: installed)
    }

    func installPresetList(from source: URL, to destination: URL) async throws {
        try files.installPresetList(from: source, to: destination)
    }

    func replaceDaemon(at installed: URL, with newDaemon: URL, copyingThrough incoming: URL) async throws {
        try files.replaceDaemon(at: installed, with: newDaemon, copyingThrough: incoming)
    }
}
