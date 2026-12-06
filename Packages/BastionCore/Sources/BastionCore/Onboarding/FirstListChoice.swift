import Foundation

/// What the first-list step of onboarding will create: whole starters, each its own list with
/// every site on it, and the Adult content preset. No typing and no unticking there; the
/// lists are edited later like any other.
///
/// Everything here blocks more, so the daemon applies it at once.
public struct FirstListChoice: Sendable, Equatable {
    /// The chosen starters, in the catalog's order.
    public let starters: [StarterList]
    public let includesAdultPreset: Bool

    public init(starters: [StarterList], includesAdultPreset: Bool) {
        self.starters = starters
        self.includesAdultPreset = includesAdultPreset
    }

    /// The choice made of the starters with these ids, kept in the catalog's order whatever
    /// order they were picked in.
    public init(chosenIDs: Set<String>, in catalog: StarterCatalog, includesAdultPreset: Bool) {
        self.init(starters: catalog.starters.filter { chosenIDs.contains($0.id) }, includesAdultPreset: includesAdultPreset)
    }

    public var isEmpty: Bool {
        starters.isEmpty && !includesAdultPreset
    }

    /// How many sites the new lists hold together, each starter entry counted once (x.com and
    /// twitter.com are one site).
    public var siteCount: Int {
        starters.reduce(0) { $0 + $1.sites.count }
    }

    /// The changes to send, one at a time: a list per starter, named as New list would name
    /// it among `lists`, then the preset.
    public func changes(among lists: [BlockList]) -> [Change] {
        var taken = lists
        var changes: [Change] = []
        for starter in starters {
            let name = PolicyLimits.availableListName(for: starter.name, among: taken)
            changes.append(.addListWithRules(name: name, rules: StarterSite.rules(forNewListOf: starter.sites)))
            // Only the name matters for the next one, so a stand-in list holds it.
            taken.append(BlockList(id: UUID(), name: name))
        }
        if includesAdultPreset {
            changes.append(.setAdultPreset(enabled: true))
        }
        return changes
    }
}
