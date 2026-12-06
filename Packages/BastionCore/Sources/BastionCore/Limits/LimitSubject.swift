import Foundation

/// What a daily limit covers: one site, every site of a block list, or any number of lists
/// plus sites of its own.
///
/// A limit names its lists, not their sites, so it follows a list as sites are added: all of
/// them share the one budget.
public enum LimitSubject: Sendable, Codable, Hashable {
    case site(rule: DomainRule)
    case list(listID: UUID)
    /// Any number of lists plus sites of its own, all sharing the one allowance. What the
    /// editor sends; `.site` and `.list` remain so saved limits and queued edits still
    /// decode.
    case listsAndSites(listIDs: Set<UUID>, rules: [DomainRule])

    /// The rules this subject stands for right now: the sites of its lists, in the user's
    /// order, then its own sites, each once. A list that no longer exists has none.
    ///
    /// The daemon blocks by these rules and the app's watcher counts usage by them, so both
    /// always mean the same sites.
    public func rules(in lists: [BlockList]) -> [DomainRule] {
        switch self {
        case .site(let rule):
            [rule]
        case .list(let listID):
            lists.first { $0.id == listID }?.rules ?? []
        case .listsAndSites(let listIDs, let rules):
            DomainRule.distinct(lists.chosen(listIDs).flatMap(\.rules) + rules)
        }
    }

    /// The lists it names: `.list` one, `.site` none.
    public var listIDs: Set<UUID> {
        switch self {
        case .site:
            []
        case .list(let listID):
            [listID]
        case .listsAndSites(let listIDs, _):
            listIDs
        }
    }

    /// The sites it names on its own: `.site` one, `.list` none.
    public var ownRules: [DomainRule] {
        switch self {
        case .site(let rule):
            [rule]
        case .list:
            []
        case .listsAndSites(_, let rules):
            rules
        }
    }

    /// No list and no site at all (`NamedSelection.choosesNothing(listIDs:rules:)`).
    public var choosesNothing: Bool {
        NamedSelection.choosesNothing(listIDs: listIDs, rules: ownRules)
    }

    /// The one site it names, when it names that site alone: a `.site`, or lists plus sites
    /// with no list and one site. Such a limit is worded by that site.
    public var soleRule: DomainRule? {
        guard listIDs.isEmpty, ownRules.count == 1 else {
            return nil
        }
        return ownRules.first
    }

    /// The one list it names, when it names that list alone: a `.list`, or lists plus sites
    /// with one list and no site. Such a limit is worded as that list.
    public var soleListID: UUID? {
        guard ownRules.isEmpty, listIDs.count == 1 else {
            return nil
        }
        return listIDs.first
    }

    /// Whether this names at least what `old` names: every list and every site of its own
    /// (`NamedSelection.names(listIDs:rules:atLeast:_:)`).
    public func covers(_ old: LimitSubject) -> Bool {
        NamedSelection.names(listIDs: listIDs, rules: ownRules, atLeast: old.listIDs, old.ownRules)
    }
}
