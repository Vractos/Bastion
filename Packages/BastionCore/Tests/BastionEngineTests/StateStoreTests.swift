import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct StateStoreTests {
    private let directory: TemporaryDirectory
    private let store: StateStore
    private var scenario = Scenario()

    init() throws {
        directory = try TemporaryDirectory()
        store = StateStore(directory: directory.file("state"))
    }

    private var stateFile: URL { directory.file("state/state.json") }
    private var backupFile: URL { directory.file("state/state.backup.json") }

    private mutating func savedState() throws -> BlockingState {
        try scenario.submit(.addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        try store.save(scenario.state)
        return scenario.state
    }

    private func damage(_ file: URL) throws {
        try Data("{ not the state".utf8).write(to: file)
    }

    @Test func reportsAFirstRunWhenNothingWasSaved() throws {
        #expect(try store.load() == .noSavedState)
    }

    @Test mutating func loadsWhatWasSaved() throws {
        let state = try savedState()
        #expect(try store.load() == .loaded(state))
    }

    @Test mutating func writesBothFilesReadableByTheOwnerOnly() throws {
        _ = try savedState()
        for file in [stateFile, backupFile] {
            let permissions =
                try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
            #expect(permissions?.intValue == 0o600)
        }
        #expect(try Data(contentsOf: stateFile) == Data(contentsOf: backupFile))
    }

    @Test mutating func closesTheDirectoryToEveryoneElse() throws {
        let stateDirectory = directory.file("state")
        try FileManager.default.createDirectory(at: stateDirectory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stateDirectory.path)

        _ = try savedState()
        let permissions =
            try FileManager.default.attributesOfItem(atPath: stateDirectory.path)[.posixPermissions] as? NSNumber
        #expect(permissions?.intValue == 0o700)
    }

    @Test mutating func fallsBackToTheBackupWhenTheMainFileIsDamaged() throws {
        let state = try savedState()
        try damage(stateFile)
        guard case .recoveredFromBackup(let recovered, let problem) = try store.load() else {
            Issue.record("expected the backup to be used")
            return
        }
        #expect(recovered == state)
        #expect(!problem.isEmpty)
    }

    @Test mutating func fallsBackToTheBackupWhenTheMainFileWasDeleted() throws {
        let state = try savedState()
        try FileManager.default.removeItem(at: stateFile)
        guard case .recoveredFromBackup(let recovered, _) = try store.load() else {
            Issue.record("expected the backup to be used")
            return
        }
        #expect(recovered == state)
    }

    @Test mutating func neverTurnsUnreadableFilesIntoAnEmptyState() throws {
        _ = try savedState()
        try damage(stateFile)
        try damage(backupFile)
        #expect(throws: StateStoreError.self) { try store.load() }
    }

    @Test mutating func aLaterSaveReplacesBothFiles() throws {
        _ = try savedState()
        try damage(backupFile)
        try scenario.submit(.setAdultPreset(enabled: true))
        try store.save(scenario.state)
        try FileManager.default.removeItem(at: stateFile)

        guard case .recoveredFromBackup(let recovered, _) = try store.load() else {
            Issue.record("expected the backup to be used")
            return
        }
        #expect(recovered.configuration.isAdultPresetEnabled)
    }
}
