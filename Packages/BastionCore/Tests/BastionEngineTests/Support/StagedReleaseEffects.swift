import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation

/// The real file operations of an update (`UpdateFiles`) on a scratch install, with the
/// network, `ditto` and the signature checks scripted: a proper release of `version` that
/// "unpacks" into a small app and daemon whose files say "new …". So `UpdateInstaller` runs its
/// install steps on real files, in their real order.
struct StagedReleaseEffects: UpdateEffects {
    static let archiveSize = 1_000

    let version: AppVersion
    let layout: UpdateLayout
    let files: UpdateFiles
    /// Written over the Adult content list of the installed app right after it was replaced,
    /// as someone who can write to /Applications could.
    var swappedList: String?

    func fetchLatestRelease() async throws -> (statusCode: Int, body: Data) {
        (200, try ReleaseFixture.json(for: version, archiveSize: Self.archiveSize))
    }

    func prepareStaging(_ directory: URL) async throws {
        try files.prepareStaging(directory)
    }

    func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int {
        try Data(count: Self.archiveSize).write(to: file)
        return Self.archiveSize
    }

    func extract(_ archive: URL, into directory: URL) async throws {
        try Self.write("new app", to: layout.newApp(for: version).appending(path: "Contents/MacOS/Bastion"))
        try Self.write("new list", to: layout.newPresetList(for: version))
        try Self.write("new daemon", to: layout.newDaemon(for: version))
    }

    func itemExists(at url: URL) async -> Bool {
        files.isPlainItem(at: url)
    }

    func checkSignature(of code: URL, requirement: String) async -> CodeSignatureCheck {
        .valid
    }

    func bundleVersion(ofApp app: URL) async -> String? {
        version.description
    }

    func embeddedVersion(ofTool tool: URL) async -> String? {
        version.description
    }

    func replaceApp(at installed: URL, with newApp: URL, keepingPreviousAt previous: URL) async throws {
        try files.replaceApp(at: installed, with: newApp, keepingPreviousAt: previous)
        if let swappedList {
            try Self.write(swappedList, to: layout.presetList(in: installed))
        }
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

    static func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}
