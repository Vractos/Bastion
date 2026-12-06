import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// A whole update on real files in a scratch install (`StagedReleaseEffects`): what ends up
/// where, and what a failed install step leaves behind.
@Suite struct UpdateInstallOnDiskTests {
    private let directory: TemporaryDirectory
    private let layout: UpdateLayout
    private let installed: AppVersion
    private let offered: AppVersion

    init() throws {
        directory = try TemporaryDirectory()
        layout = UpdateLayout(root: directory.url)
        installed = try ReleaseFixture.version("0.1.0")
        offered = try ReleaseFixture.version("0.2.0")
        try StagedReleaseEffects.write("old app", to: installedExecutable)
        try StagedReleaseEffects.write("old list", to: layout.presetList(in: layout.installedApp))
        try StagedReleaseEffects.write("old daemon", to: layout.installedDaemon)
        try StagedReleaseEffects.write("old list", to: layout.installedPresetList)
        try StagedReleaseEffects.write("the state", to: stateFile)
    }

    private var installedExecutable: URL {
        layout.installedApp.appending(path: "Contents/MacOS/Bastion")
    }

    private var stateFile: URL {
        layout.stateDirectory.appending(path: "state.json")
    }

    private func text(at url: URL) throws -> String {
        String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }

    private func install(swappedList: String? = nil) async -> UpdateOutcome {
        let files = UpdateFiles(stagingDirectory: layout.stagingDirectory, handsFilesToRoot: false)
        let effects = StagedReleaseEffects(version: offered, layout: layout, files: files, swappedList: swappedList)
        return await UpdateInstaller(effects: effects, layout: layout).install(
            offered, over: installed, report: { _ in }
        )
    }

    @Test func everyNewFileEndsUpInItsInstalledPlace() async throws {
        #expect(await install() == .installed(offered))
        #expect(try text(at: installedExecutable) == "new app")
        #expect(try text(at: layout.installedPresetList) == "new list")
        #expect(try text(at: layout.installedDaemon) == "new daemon")
        #expect(try text(at: layout.previousApp.appending(path: "Contents/MacOS/Bastion")) == "old app")
        #expect(try text(at: stateFile) == "the state", "an update never touches the state")
    }

    @Test func aListSwappedInTheInstalledAppIsNeverInstalled() async throws {
        #expect(await install(swappedList: "another list") == .installed(offered))
        #expect(try text(at: layout.presetList(in: layout.installedApp)) == "another list")
        #expect(try text(at: layout.installedPresetList) == "new list", "the list that was checked")
    }

    @Test func aDaemonThatCannotBeReplacedPutsThePreviousAppBack() async throws {
        // Gotcha: a folder its owner cannot write stops the copy next to the installed daemon.
        let helpers = layout.installedDaemon.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: helpers.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helpers.path)
        }
        let outcome = await install()
        guard case .failed(.installFailed, .replaceDaemon, _) = outcome else {
            Issue.record("expected the daemon step to fail, got \(outcome)")
            return
        }
        #expect(try text(at: installedExecutable) == "old app")
        #expect(try text(at: layout.installedDaemon) == "old daemon")
        #expect(try text(at: stateFile) == "the state")
    }
}
