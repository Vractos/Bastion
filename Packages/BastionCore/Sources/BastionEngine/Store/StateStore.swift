import Foundation

/// Reads and writes the daemon's state on disk: `state.json` plus an identical
/// `state.backup.json`, so damage to one file does not lose the state.
///
/// Gotcha: there is no "could not read it, start empty" path. An empty state blocks nothing,
/// so an unreadable pair of files is an error the caller has to handle, never a silent reset.
public struct StateStore: Sendable {
    public enum LoadResult: Equatable {
        /// Neither file exists.
        case noSavedState
        case loaded(BlockingState)
        /// The main file was missing or damaged and the backup was used instead.
        case recoveredFromBackup(BlockingState, primaryProblem: String)
    }

    private let directory: URL
    private let stateFile: URL
    private let backupFile: URL

    public init(directory: URL) {
        self.directory = directory
        stateFile = directory.appending(path: "state.json")
        backupFile = directory.appending(path: "state.backup.json")
    }

    public func load() throws(StateStoreError) -> LoadResult {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: stateFile.path) || fileManager.fileExists(atPath: backupFile.path) else {
            return .noSavedState
        }
        do {
            return .loaded(try read(stateFile))
        } catch let primaryProblem {
            do {
                return .recoveredFromBackup(
                    try read(backupFile), primaryProblem: ProblemText.describing(primaryProblem)
                )
            } catch let backupProblem {
                throw .unreadable(
                    primaryProblem: ProblemText.describing(primaryProblem),
                    backupProblem: ProblemText.describing(backupProblem)
                )
            }
        }
    }

    /// Writes both files, each atomically.
    ///
    /// Gotcha: the directory is closed to everyone but the owner (0700) before anything is
    /// written. An atomic write creates its file with the default mode first and only then
    /// gets the 0600 below, so without the closed directory the lists, which are private,
    /// would be readable by any user for a moment.
    public func save(_ state: BlockingState) throws {
        let data = try StateFile.encode(state)
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        for file in [stateFile, backupFile] {
            try data.write(to: file, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        }
    }

    private func read(_ file: URL) throws -> BlockingState {
        try StateFile.decode(try Data(contentsOf: file))
    }
}
