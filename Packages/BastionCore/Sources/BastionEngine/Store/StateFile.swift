import BastionCore
import Foundation

/// The on-disk form of `BlockingState`: the state wrapped with a schema version.
///
/// Rule for whoever reads the file (the daemon's state store): **a file that fails to decode
/// is never replaced by an empty state.** Keep the last good file and the current hosts
/// section, and report the error. An empty state would unblock everything.
public enum StateFile {
    /// Raise this only for a change that old code cannot read. Adding a field with a default
    /// does not need a new version (see `BlockConfiguration.init(from:)`).
    public static let schemaVersion = 1

    private struct Envelope: Codable {
        let schemaVersion: Int
        let state: BlockingState
    }

    private struct VersionOnly: Decodable {
        let schemaVersion: Int
    }

    public static func encode(_ state: BlockingState) throws -> Data {
        try BastionJSON.makeEncoder().encode(Envelope(schemaVersion: schemaVersion, state: state))
    }

    public static func decode(_ data: Data) throws -> BlockingState {
        let decoder = BastionJSON.makeDecoder()
        let found = try decoder.decode(VersionOnly.self, from: data).schemaVersion
        guard found <= schemaVersion else {
            throw StateFileError.newerSchema(found: found, supported: schemaVersion)
        }
        return try decoder.decode(Envelope.self, from: data).state
    }
}
