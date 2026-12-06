import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The file operations of an update, on a scratch folder laid out as a real install
/// (`UpdateLayout(root:)`). Nothing is given to root, as in a rehearsal.
@Suite struct UpdateFilesTests {
    private let directory: TemporaryDirectory
    private let layout: UpdateLayout
    private let files: UpdateFiles
    private let version: AppVersion

    init() throws {
        directory = try TemporaryDirectory()
        layout = UpdateLayout(root: directory.url)
        files = UpdateFiles(stagingDirectory: layout.stagingDirectory, handsFilesToRoot: false)
        version = try ReleaseFixture.version("0.2.0")
    }

    // MARK: - Fixtures

    private func write(_ text: String, to url: URL, mode: Int = 0o644) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    private func text(at url: URL) throws -> String {
        String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }

    private func mode(of url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return try #require(attributes[.posixPermissions] as? Int)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// An app bundle with one executable and one resource, each marked with `label`.
    private func makeApp(at app: URL, label: String) throws {
        try write(label, to: app.appending(path: "Contents/MacOS/Bastion"), mode: 0o755)
        try write(label, to: app.appending(path: "Contents/Resources/adult-content.txt"))
    }

    /// The installed copy as `scripts/install.sh` leaves it, and a staged release of `version`.
    private func installAndStage() throws {
        try makeApp(at: layout.installedApp, label: "old app")
        try write("old daemon", to: layout.installedDaemon, mode: 0o755)
        try write("old list", to: layout.installedPresetList, mode: 0o600)
        try files.prepareStaging(layout.stagingDirectory)
        try makeApp(at: layout.newApp(for: version), label: "new app")
        try write("new daemon", to: layout.newDaemon(for: version), mode: 0o755)
    }

    private func replaceWithStagedApp() throws {
        try files.replaceApp(
            at: layout.installedApp, with: layout.newApp(for: version), keepingPreviousAt: layout.previousApp
        )
    }

    // MARK: - Staging

    @Test func stagingStartsEmptyAndOwnerOnly() throws {
        try write("left over", to: layout.stagingDirectory.appending(path: "extracted/old.txt"))
        try files.prepareStaging(layout.stagingDirectory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: layout.stagingDirectory.path).isEmpty)
        #expect(try mode(of: layout.stagingDirectory) == 0o700)
    }

    @Test func onlyRealFilesInsideTheStagingFolderCount() throws {
        try installAndStage()
        #expect(files.isPlainItem(at: layout.newApp(for: version)))
        #expect(files.isPlainItem(at: layout.newDaemon(for: version)))
        #expect(files.isPlainItem(at: layout.newPresetList(for: version)))
        #expect(!files.isPlainItem(at: layout.releaseDirectory(for: version).appending(path: "missing")))
        // The installed copy is outside the staging folder, and so is the folder itself.
        #expect(!files.isPlainItem(at: layout.installedApp))
        #expect(!files.isPlainItem(at: layout.stagingDirectory))
        #expect(!files.isPlainItem(at: layout.stagingDirectory.appending(path: "extracted/../../../..")))
    }

    @Test func aSymbolicLinkOnTheWayIsRefused() throws {
        try installAndStage()
        let release = layout.releaseDirectory(for: version)
        // A link at the end: the daemon points at the installed one.
        try FileManager.default.removeItem(at: layout.newDaemon(for: version))
        try FileManager.default.createSymbolicLink(
            at: layout.newDaemon(for: version), withDestinationURL: layout.installedDaemon
        )
        #expect(!files.isPlainItem(at: layout.newDaemon(for: version)))
        // A link on the way: the app is a link to the installed one, so its contents are too.
        try FileManager.default.removeItem(at: layout.newApp(for: version))
        try FileManager.default.createSymbolicLink(
            at: layout.newApp(for: version), withDestinationURL: layout.installedApp
        )
        #expect(!files.isPlainItem(at: layout.newApp(for: version)))
        #expect(!files.isPlainItem(at: layout.newPresetList(for: version)))
        #expect(files.isPlainItem(at: release))
    }

    // MARK: - Installing

    @Test func theAppIsReplacedAndThePreviousOneKept() throws {
        try installAndStage()
        try replaceWithStagedApp()
        #expect(try text(at: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == "new app")
        #expect(try text(at: layout.previousApp.appending(path: "Contents/MacOS/Bastion")) == "old app")
        #expect(!exists(layout.newApp(for: version)))
        #expect(try mode(of: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == 0o755)

        try files.restorePreviousApp(from: layout.previousApp, to: layout.installedApp)
        #expect(try text(at: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == "old app")
        #expect(!exists(layout.previousApp))
    }

    @Test func aNewAppLosesWriteAccessForGroupAndOthers() throws {
        try installAndStage()
        let executable = layout.newApp(for: version).appending(path: "Contents/MacOS/Bastion")
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: executable.path)
        try replaceWithStagedApp()
        #expect(try mode(of: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == 0o755)
    }

    @Test func aNewAppLosesSetuidSetgidAndStickyBits() throws {
        try installAndStage()
        let executable = layout.newApp(for: version).appending(path: "Contents/MacOS/Bastion")
        let resources = layout.newApp(for: version).appending(path: "Contents/Resources")
        try FileManager.default.setAttributes([.posixPermissions: 0o6755], ofItemAtPath: executable.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o1755], ofItemAtPath: resources.path)
        #expect(try mode(of: executable) == 0o6755)
        try replaceWithStagedApp()
        #expect(try mode(of: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == 0o755)
        #expect(try mode(of: layout.installedApp.appending(path: "Contents/Resources")) == 0o755)
    }

    @Test func aPresetListSwappedForALinkIsRefused() throws {
        try installAndStage()
        let target = directory.url.appending(path: "elsewhere.txt")
        try write("elsewhere", to: target, mode: 0o644)
        let source = layout.newPresetList(for: version)
        try FileManager.default.removeItem(at: source)
        try FileManager.default.createSymbolicLink(at: source, withDestinationURL: target)
        #expect(throws: UpdateFileError.self) {
            try files.installPresetList(from: source, to: layout.installedPresetList)
        }
        #expect(try text(at: layout.installedPresetList) == "old list")
        #expect(try mode(of: target) == 0o644)
        let folder = try FileManager.default.contentsOfDirectory(atPath: layout.stateDirectory.path)
        #expect(!folder.contains { $0.hasSuffix(".update") })
    }

    @Test func aMissingNewAppLeavesTheInstalledOneInPlace() throws {
        try installAndStage()
        let missing = layout.releaseDirectory(for: version).appending(path: "Nothing.app")
        #expect(throws: (any Error).self) {
            try files.replaceApp(at: layout.installedApp, with: missing, keepingPreviousAt: layout.previousApp)
        }
        #expect(try text(at: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == "old app")
    }

    @Test func withoutAPreviousAppThereIsNothingToPutBack() throws {
        try installAndStage()
        #expect(throws: UpdateFileError.self) {
            try files.restorePreviousApp(from: layout.previousApp, to: layout.installedApp)
        }
        #expect(try text(at: layout.installedApp.appending(path: "Contents/MacOS/Bastion")) == "old app")
    }

    @Test func thePresetListIsReplacedOwnerOnly() throws {
        try installAndStage()
        try files.installPresetList(from: layout.newPresetList(for: version), to: layout.installedPresetList)
        #expect(try text(at: layout.installedPresetList) == "new app")
        #expect(try mode(of: layout.installedPresetList) == 0o600)
        let folder = try FileManager.default.contentsOfDirectory(atPath: layout.stateDirectory.path)
        #expect(!folder.contains { $0.hasSuffix(".update") })
    }

    @Test func theDaemonIsRenamedIntoPlaceWithNothingLeftNextToIt() throws {
        try installAndStage()
        try files.replaceDaemon(
            at: layout.installedDaemon, with: layout.newDaemon(for: version), copyingThrough: layout.incomingDaemon
        )
        #expect(try text(at: layout.installedDaemon) == "new daemon")
        #expect(try mode(of: layout.installedDaemon) == 0o755)
        #expect(!exists(layout.incomingDaemon))
    }

    @Test func aFailedDaemonCopyLeavesTheInstalledOne() throws {
        try installAndStage()
        let missing = layout.releaseDirectory(for: version).appending(path: "Nothing")
        #expect(throws: (any Error).self) {
            try files.replaceDaemon(at: layout.installedDaemon, with: missing, copyingThrough: layout.incomingDaemon)
        }
        #expect(try text(at: layout.installedDaemon) == "old daemon")
        #expect(!exists(layout.incomingDaemon))
    }
}
