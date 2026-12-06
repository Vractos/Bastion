import BastionCore
import Foundation
import OSLog

/// Where the app keeps each list's suggestion settings (`ListSuggestionSettings`, in
/// `BastionCore`) between launches (`ListPreferences`),
/// and whether the one-time migration has run. In the app's own defaults, never in the
/// daemon's state: none of it changes what is blocked.
///
/// Gotcha: the removed sites are the person's own sites, written to the app's defaults
/// (`~/Library/Preferences`), which anything running as the person can read. Accepted, as
/// for the notification baseline: the daemon keeps the lists themselves in its root-only
/// folder, and this only holds what was taken off them.
///
/// Gotcha: Debug and Release builds share the bundle ID and so the defaults domain, but talk
/// to different daemons whose lists have different IDs. Each build keeps its own settings
/// and its own migration flag, or the development daemon's lists would use up the
/// installed one's migration.
struct ListPreferencesStore {
    #if DEBUG
        private static let settingsKey = "listSuggestions.development"
        private static let migratedKey = "listSuggestionsMigrated.development"
    #else
        private static let settingsKey = "listSuggestions"
        private static let migratedKey = "listSuggestionsMigrated"
    #endif

    let defaults: UserDefaults

    /// Every list's settings by list ID. Empty when none were saved, or when what was saved
    /// cannot be read (logged): lists then show no suggestions until a category is chosen.
    func loadSettings() -> [UUID: ListSuggestionSettings] {
        guard let data = defaults.data(forKey: ListPreferencesStore.settingsKey) else {
            return [:]
        }
        do {
            let saved = try JSONDecoder().decode([String: ListSuggestionSettings].self, from: data)
            var settings: [UUID: ListSuggestionSettings] = [:]
            for (key, value) in saved {
                guard let listID = UUID(uuidString: key) else {
                    AppLog.preferences.error("A list's suggestion settings have a key that is no list ID; skipping it")
                    continue
                }
                settings[listID] = value
            }
            return settings
        } catch {
            AppLog.preferences.error("The lists' suggestion settings could not be read; starting afresh: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    func save(_ settings: [UUID: ListSuggestionSettings]) {
        // Gotcha: string keys. A dictionary keyed by `UUID` is encoded as a flat array of
        // keys and values, not as an object.
        let byKey = Dictionary(uniqueKeysWithValues: settings.map { ($0.key.uuidString, $0.value) })
        do {
            let data = try JSONEncoder().encode(byKey)
            defaults.set(data, forKey: ListPreferencesStore.settingsKey)
        } catch {
            AppLog.preferences.error(
                "The lists' suggestion settings could not be saved: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    func loadIsMigrated() -> Bool {
        defaults.bool(forKey: ListPreferencesStore.migratedKey)
    }

    func saveMigrated() {
        defaults.set(true, forKey: ListPreferencesStore.migratedKey)
    }
}
