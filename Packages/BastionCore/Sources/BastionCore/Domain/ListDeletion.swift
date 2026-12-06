import Foundation

/// What deleting a block list does, as one rule: the daemon decides and carries out
/// `Change.deleteList` through these functions, and the app words its alert from
/// `ListDeletionConsequences`, which runs the same functions. Neither keeps a copy.
public enum ListDeletion {
    /// Whether deleting the list blocks less, and so waits out the loosening cooldown: it
    /// does whenever the list has sites, whether or not anything uses it right now (a
    /// session could start with it a minute later). An empty list goes at once.
    public static func blocksLess(deleting list: BlockList) -> Bool {
        !list.rules.isEmpty
    }

    /// A schedule once the list is gone: the list is taken out of it. A schedule left
    /// without lists stays, so the user sees it and can give it other lists.
    public static func schedule(_ definition: ScheduleDefinition, afterDeleting listID: UUID) -> ScheduleDefinition {
        var remaining = definition
        remaining.listIDs.remove(listID)
        return remaining
    }

    /// A daily limit once the list is gone, or `nil` when the limit goes with it: a limit on the
    /// whole list, or on lists and sites that named nothing else. A limit on lists plus sites loses
    /// the list and keeps the rest; a limit on one site never changes.
    public static func limit(_ definition: LimitDefinition, afterDeleting listID: UUID) -> LimitDefinition? {
        switch definition.subject {
        case .site:
            return definition
        case .list(let limitListID):
            return limitListID == listID ? nil : definition
        case .listsAndSites(let listIDs, let rules):
            guard listIDs.contains(listID) else {
                return definition
            }
            var remaining = definition
            remaining.subject = .listsAndSites(listIDs: listIDs.subtracting([listID]), rules: rules)
            return remaining.subject.choosesNothing ? nil : remaining
        }
    }
}
