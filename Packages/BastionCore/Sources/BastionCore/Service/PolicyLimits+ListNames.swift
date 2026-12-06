import Foundation

/// The name rule for block lists: the rule for every name (`nameProblem(of:)`), and no two
/// lists with the same name. The daemon refuses a taken name (`PolicyError.nameTaken`) and
/// the app words its hint from the same function, so the two cannot disagree.
extension PolicyLimits {
    /// The form two names are compared in: letter case and every space ignored, so
    /// "Work hours", "work hours" and "Work  Hours" are one name.
    ///
    /// Gotcha: all white space is dropped, not only runs of it, so "Workhours" is taken by
    /// "Work hours" too. Two lists that differ only in spacing could not be told apart in a
    /// menu either.
    public static func nameComparisonKey(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive], locale: nil)
        let kept = folded.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }
        return String(String.UnicodeScalarView(kept))
    }

    /// Whether renaming `list` to `name` keeps the name it has, once trimmed: a rename that
    /// changes nothing.
    ///
    /// Gotcha: the daemon and the rename field both ask this before the name rule. A state
    /// saved before names had to be unique may hold two lists with one name, and keeping a
    /// name as it is must never be refused for that.
    public static func renameKeepsName(_ name: String, of list: BlockList) -> Bool {
        list.name == trimmedName(name)
    }

    /// What is wrong with `name` for a list among `lists`, or `nil` when it can be saved.
    /// `renaming` is the list being renamed: its own name never counts as taken, so a list
    /// can change only the letter case of its name.
    public static func listNameProblem(
        of name: String, among lists: [BlockList], renaming listID: UUID? = nil
    ) -> ListNameProblem? {
        switch nameProblem(of: name) {
        case .missing: return .missing
        case .tooLong: return .tooLong
        case nil: break
        }
        guard let holder = list(named: name, in: lists), holder.id != listID else {
            return nil
        }
        return .taken(listID: holder.id)
    }

    /// The list called `name` (compared as `nameComparisonKey` does), if any. Because names
    /// are unique, this is how the app finds the list an `addList` it sent has created.
    public static func list(named name: String, in lists: [BlockList]) -> BlockList? {
        let key = nameComparisonKey(trimmedName(name))
        return lists.first { nameComparisonKey($0.name) == key }
    }

    /// The list an `addList` for `name` made, when its answer never came or it was refused
    /// as taken: a list with that name that was not among `earlierListIDs`, the lists that
    /// existed before the first attempt. A timed-out request may still have been carried
    /// out, so the app takes such a list over instead of leaving it empty and making another.
    public static func listCreated(
        named name: String, in lists: [BlockList], notAmong earlierListIDs: Set<UUID>
    ) -> BlockList? {
        guard let holder = list(named: name, in: lists), !earlierListIDs.contains(holder.id) else {
            return nil
        }
        return holder
    }

    /// The name a new list called `base` will really get: `base` itself when it is free,
    /// otherwise the first free "`base` 2", "`base` 3"… ("Social 2" while Social exists).
    /// New list shows this name before anything is created, so what is shown is what is made.
    public static func availableListName(for base: String, among lists: [BlockList]) -> String {
        let trimmed = trimmedName(base)
        let taken = Set(lists.map { nameComparisonKey($0.name) })
        guard taken.contains(nameComparisonKey(trimmed)) else {
            return trimmed
        }
        // Gotcha: at most `lists.count` numbers can be taken, so this always ends.
        var number = 2
        while taken.contains(nameComparisonKey("\(trimmed) \(number)")) {
            number += 1
        }
        return "\(trimmed) \(number)"
    }
}
