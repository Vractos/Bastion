import BastionCore
import Foundation
import OSLog

/// The folder local integrations read: `~/Library/Application Support/Bastion/Integration/`
/// (`Integration-dev` for Debug builds), mode 0700, with `status.json` and `token`, both 0600.
/// Only the person's own processes can read them, which is what makes the token a fence: a
/// web page cannot.
///
/// Must match Integrations/Raycast/src/status.ts (the folder and file names).
nonisolated struct IntegrationFiles {
    #if DEBUG
        static let folderName = "Integration-dev"
    #else
        static let folderName = "Integration"
    #endif

    let folder: URL

    init(fileManager: FileManager = .default) {
        folder = fileManager.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Bastion", directoryHint: .isDirectory)
            .appending(path: IntegrationFiles.folderName, directoryHint: .isDirectory)
    }

    private var statusFile: URL { folder.appending(path: "status.json") }
    private var tokenFile: URL { folder.appending(path: "token") }

    func writeStatus(_ data: Data) throws {
        try write(data, to: statusFile)
    }

    func writeToken(_ token: OpenToken) throws {
        try write(Data(token.text.utf8), to: tokenFile)
    }

    /// The saved token, or `nil` when there is none or it cannot be read.
    func readToken() -> OpenToken? {
        guard let data = FileManager.default.contents(atPath: tokenFile.path) else {
            return nil
        }
        return OpenToken(text: String(decoding: data, as: UTF8.self))
    }

    /// Takes the folder away, token and all: turning the integration off.
    func removeAll() {
        do {
            if FileManager.default.fileExists(atPath: folder.path) {
                try FileManager.default.removeItem(at: folder)
            }
        } catch {
            AppLog.integrations.error("Could not remove the integration folder: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Gotcha: the folder is made 0700 before anything is written into it, so a file is never
    /// readable by others, not even between the atomic write and setting its mode.
    private func write(_ data: Data, to file: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try data.write(to: file, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
