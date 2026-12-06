import Foundation

/// Every list's suggestion settings, keyed by list ID, and whether the one-time migration has
/// run. The app keeps it in its own defaults (`ListPreferences`); these are the decisions,
/// pure so they are tested. Each mutating call returns whether anything changed, so the app
/// saves and redraws only then.
///
/// Suggestions are a convenience: nothing here changes what is blocked, which only the
/// `addRule` a person sends does.
public struct ListSuggestionState: Sendable, Equatable {
    public private(set) var settings: [UUID: ListSuggestionSettings]
    /// Whether lists made before suggestions existed have been given their category.
    public private(set) var isMigrated: Bool

    public init(settings: [UUID: ListSuggestionSettings] = [:], isMigrated: Bool = false) {
        self.settings = settings
        self.isMigrated = isMigrated
    }

    /// The starter the list's suggestions come from; `nil` for None.
    public func categoryID(of listID: UUID) -> String? {
        settings[listID]?.categoryID
    }

    public func removedDomains(of listID: UUID) -> Set<Domain> {
        settings[listID]?.removedDomains ?? []
    }

    /// From the menu's Suggestions submenu, from Hide (`nil`), and for a list made from a
    /// starter. A list with no settings yet gets an entry even for None, so it is known.
    public mutating func setCategory(_ categoryID: String?, for listID: UUID) -> Bool {
        if let existing = settings[listID], existing.categoryID == categoryID {
            return false
        }
        settings[listID, default: ListSuggestionSettings()].categoryID = categoryID
        return true
    }

    /// The site is never suggested for this list again, also if the removal is later kept
    /// back.
    public mutating func recordRemoval(of domain: Domain, from listID: UUID) -> Bool {
        guard !removedDomains(of: listID).contains(domain) else {
            return false
        }
        settings[listID, default: ListSuggestionSettings()].removedDomains.insert(domain)
        return true
    }

    /// Brings the settings in line with the daemon's snapshot, each time its lists or its
    /// waiting changes change:
    ///
    /// - Once only, lists made before suggestions existed get a category from their name
    ///   (`StarterCatalog.category(forListNamed:)`; every other list gets None). Never again,
    ///   so it cannot undo a Hide. Not while the catalog is empty (its file failed to load),
    ///   which would give every list None for good. A list that already has a category keeps
    ///   it.
    /// - Every removal the daemon has queued from a list is recorded, so a site is never
    ///   suggested again however its removal reached the daemon: from an earlier version, or
    ///   by a request whose answer never came. (A removal that is carried out at once is
    ///   recorded by the app when the daemon answers it.)
    /// - Settings of lists that are gone are forgotten, but never while the snapshot has no
    ///   lists at all and there is something to forget: deleting the last list is the only
    ///   way that happens, and keeping its settings a little longer costs nothing.
    ///
    /// Gotcha: migration comes before the removals. A removal recorded first would give the
    /// list an entry, and the migration only fills in lists with no category.
    public mutating func adopt(lists: [BlockList], pendingChanges: [Change], catalog: StarterCatalog) -> Bool {
        let before = self
        if !isMigrated, !catalog.starters.isEmpty {
            for list in lists where settings[list.id]?.categoryID == nil {
                settings[list.id, default: ListSuggestionSettings()].categoryID =
                    catalog.category(forListNamed: list.name)?.id
            }
            isMigrated = true
        }
        let listIDs = Set(lists.map(\.id))
        for change in pendingChanges {
            if case .removeRule(let rule, .list(let listID)) = change, listIDs.contains(listID) {
                _ = recordRemoval(of: rule.domain, from: listID)
            }
        }
        if !lists.isEmpty {
            settings = settings.filter { listIDs.contains($0.key) }
        }
        return self != before
    }
}
