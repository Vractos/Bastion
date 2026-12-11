import BastionCore
import Foundation
import OSLog

/// A value kept as JSON in the app's defaults (`BastionJSON`), for the stores that hold more
/// than a flag: the presets, the preset session mark, the Focus state.
///
/// Gotcha: a failure logs the reason only, never the error itself, which can quote a site.
nonisolated enum DefaultsJSON {
    /// The value under `key`, or `nil` when none was saved or it cannot be read (logged).
    static func load<Value: Decodable>(
        _ type: Value.Type, forKey key: String, in defaults: UserDefaults, what: String
    ) -> Value? {
        guard let data = defaults.data(forKey: key) else {
            return nil
        }
        do {
            return try BastionJSON.makeDecoder().decode(type, from: data)
        } catch {
            AppLog.preferences.error(
                "The \(what, privacy: .public) could not be read: \(BastionJSON.reason(for: error), privacy: .public)"
            )
            return nil
        }
    }

    static func save(_ value: some Encodable, forKey key: String, in defaults: UserDefaults, what: String) {
        do {
            defaults.set(try BastionJSON.makeEncoder().encode(value), forKey: key)
        } catch {
            AppLog.preferences.error(
                "Could not save the \(what, privacy: .public): \(BastionJSON.reason(for: error), privacy: .public)"
            )
        }
    }
}
