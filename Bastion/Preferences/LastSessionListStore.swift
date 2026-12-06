import BastionCore
import Foundation
import OSLog

/// Where the app keeps, between launches, what the most recent session blocked: its lists and
/// its sites of its own. The menu bar's quick start reuses them. The daemon's snapshot does
/// not carry this, and it is a convenience only: the daemon still decides what a session may
/// block.
struct LastSessionListStore: LastSessionListStoring {
    /// The lists, as identifier strings. The name is from before sites were kept too.
    private static let listsKey = "lastSessionListIDs"
    /// The sites, as `[DomainRule]` in BastionJSON.
    private static let rulesKey = "lastSessionRules"

    let defaults: UserDefaults

    func load() -> LastSessionChoice {
        let stored = defaults.stringArray(forKey: LastSessionListStore.listsKey) ?? []
        return LastSessionChoice(listIDs: Set(stored.compactMap { UUID(uuidString: $0) }), rules: loadRules())
    }

    func save(_ choice: LastSessionChoice) {
        defaults.set(choice.listIDs.map(\.uuidString).sorted(), forKey: LastSessionListStore.listsKey)
        do {
            let data = try BastionJSON.makeEncoder().encode(choice.rules)
            defaults.set(data, forKey: LastSessionListStore.rulesKey)
        } catch {
            // Gotcha: the reason only, never the error itself, which can quote a site.
            AppLog.preferences.error(
                "Could not save the last session's sites: \(BastionJSON.reason(for: error), privacy: .public)"
            )
        }
    }

    /// No sites when none were saved (a session from before sites, or none at all), and when
    /// what was saved cannot be read; that is logged.
    private func loadRules() -> [DomainRule] {
        guard let data = defaults.data(forKey: LastSessionListStore.rulesKey) else {
            return []
        }
        do {
            return try BastionJSON.makeDecoder().decode([DomainRule].self, from: data)
        } catch {
            AppLog.preferences.error(
                "The last session's sites could not be read: \(BastionJSON.reason(for: error), privacy: .public)"
            )
            return []
        }
    }
}
