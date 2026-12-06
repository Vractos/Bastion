import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// Where an update is staged and what it replaces. The installed paths must match
/// `scripts/install.sh` and the daemon's environment.
@Suite struct UpdateLayoutTests {
    @Test func theInstalledPathsAreThoseOfTheInstallScript() {
        let layout = UpdateLayout.installed
        #expect(layout.installedApp.path == "/Applications/Bastion.app")
        #expect(layout.installedDaemon.path == "/Library/PrivilegedHelperTools/com.vinicius.Bastion.daemon")
        #expect(layout.stateDirectory.path == DaemonEnvironment.installed.stateDirectory.path)
        #expect(layout.installedPresetList.path == DaemonEnvironment.installed.adultPresetFile.path)
    }

    @Test func stagingLivesInsideTheStateDirectory() throws {
        let layout = UpdateLayout.installed
        let version = try ReleaseFixture.version("0.2.0")
        #expect(layout.stagingDirectory.path == "/Library/Application Support/Bastion/updates")
        #expect(layout.archive(for: version).path == "/Library/Application Support/Bastion/updates/Bastion-0.2.0.zip")
        #expect(layout.newApp(for: version).path
            == "/Library/Application Support/Bastion/updates/extracted/Bastion-0.2.0/Bastion.app")
        #expect(layout.newDaemon(for: version).path
            == "/Library/Application Support/Bastion/updates/extracted/Bastion-0.2.0/BastionDaemon")
        #expect(layout.newPresetList(for: version) == layout.newApp(for: version).appending(
            path: "Contents/Resources/adult-content.txt"
        ))
        #expect(layout.previousApp.path == "/Library/Application Support/Bastion/updates/previous/Bastion.app")
    }

    @Test func theNewDaemonIsCopiedNextToTheInstalledOne() {
        let layout = UpdateLayout.installed
        #expect(layout.incomingDaemon.deletingLastPathComponent() == layout.installedDaemon.deletingLastPathComponent())
        #expect(layout.incomingDaemon != layout.installedDaemon)
    }

    @Test func aRehearsalPutsEveryPathUnderItsRoot() throws {
        let root = URL(filePath: "/Users/someone/Bastion/build/update-rehearsal")
        let layout = UpdateLayout(root: root)
        let version = try ReleaseFixture.version("0.2.0")
        let paths = [
            layout.stateDirectory, layout.installedApp, layout.installedDaemon, layout.stagingDirectory,
            layout.archive(for: version), layout.newApp(for: version), layout.newDaemon(for: version),
            layout.newPresetList(for: version), layout.installedPresetList, layout.previousApp, layout.incomingDaemon,
        ]
        for path in paths {
            #expect(path.path.hasPrefix(root.path + "/"), "\(path.path)")
        }
        #expect(layout.installedApp.path == root.path + "/Applications/Bastion.app")
    }
}
