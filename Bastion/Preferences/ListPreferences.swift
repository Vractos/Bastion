import BastionCore
import Foundation
import Observation

/// The app's own settings for each block list, keyed by list ID: which starter its
/// suggestions come from, and which sites were removed from it (never suggested again).
/// Suggestions are a convenience; nothing here changes what is blocked, which only the
/// rules a person sends do (`addRule`, `addRules`, `addListWithRules`). The daemon never sees
/// any of it.
///
/// The decisions are `ListSuggestionState`'s, in `BastionCore`, where they are tested; this
/// keeps the value, saves it when a call changed it, and leaves it alone otherwise (so
/// choosing the category a list already has redraws nothing and writes nothing).
@Observable
final class ListPreferences {
    private(set) var state: ListSuggestionState

    /// `nil` in the fixed settings of the preview renderer, which save nothing.
    @ObservationIgnored private let store: ListPreferencesStore?

    init(store: ListPreferencesStore) {
        self.store = store
        state = ListSuggestionState(settings: store.loadSettings(), isMigrated: store.loadIsMigrated())
    }

    #if DEBUG
        /// Fixed categories for the preview renderer (`Bastion/Previews`): read from nowhere,
        /// saved nowhere, and already migrated, so a preview never changes them.
        init(previewCategories: [UUID: String]) {
            store = nil
            state = ListSuggestionState(
                settings: previewCategories.mapValues { ListSuggestionSettings(categoryID: $0) }, isMigrated: true
            )
        }
    #endif

    /// The starter the list's suggestions come from; `nil` for None.
    func categoryID(of listID: UUID) -> String? {
        state.categoryID(of: listID)
    }

    func removedDomains(of listID: UUID) -> Set<Domain> {
        state.removedDomains(of: listID)
    }

    /// From the menu's Suggestions submenu, from Hide (`nil`), and for a list made from a
    /// starter.
    func setCategory(_ categoryID: String?, for listID: UUID) {
        update { $0.setCategory(categoryID, for: listID) }
    }

    /// Called once the daemon has taken a removal (queued or done): the site is never
    /// suggested for this list again, also if the removal is later kept back.
    func recordRemoval(of domain: Domain, from listID: UUID) {
        update { $0.recordRemoval(of: domain, from: listID) }
    }

    /// Brings the settings in line with the daemon's snapshot (`ListSuggestionState.adopt`):
    /// the one-time migration, the removals it has queued, and forgetting deleted lists.
    func adopt(_ lists: [BlockList], pendingChanges: [Change], catalog: StarterCatalog) {
        update { $0.adopt(lists: lists, pendingChanges: pendingChanges, catalog: catalog) }
    }

    /// Changes a copy, and takes it (and saves it) only when the call says it changed.
    ///
    /// Gotcha: the settings are saved before the migration flag. Stopped in between, the
    /// migration runs again next time, which only fills in lists with no category.
    private func update(_ change: (inout ListSuggestionState) -> Bool) {
        var changed = state
        guard change(&changed) else {
            return
        }
        let hasMigratedNow = changed.isMigrated && !state.isMigrated
        state = changed
        store?.save(changed.settings)
        if hasMigratedNow {
            store?.saveMigrated()
        }
    }
}
