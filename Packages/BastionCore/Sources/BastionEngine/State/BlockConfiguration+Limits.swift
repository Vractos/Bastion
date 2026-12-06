import BastionCore
import Foundation

/// Daily limits as part of the configuration: finding them, and what adding, editing or
/// deleting one does to how much is blocked. The switch that sends each `Change` here is in
/// `BlockConfiguration+Changes.swift`. How much of a limit is used is not configuration; it
/// lives in `BlockingState`.
extension BlockConfiguration {
    func limit(_ limitID: UUID) throws(PolicyError) -> DailyLimit {
        guard let limit = limits.first(where: { $0.id == limitID }) else {
            throw .unknownLimit(limitID: limitID)
        }
        return limit
    }

    /// A new limit can only add blocks: without it the sites are open all day.
    func effect(ofAdding definition: LimitDefinition) throws(PolicyError) -> ChangeEffect {
        try validate(definition)
        guard limits.count < PolicyLimits.maximumLimits else {
            throw .limitReached
        }
        return .blocksMore
    }

    /// Fewer minutes, fewer or shorter opens, a longer gap, or more lists or sites, block
    /// more; a rename or a rewrite of the same subject is neutral. More minutes, more or
    /// longer opens, a shorter gap, a switch between time and opens, or a list or a site
    /// dropped, wait (`LimitDefinition.loosening(from:)`).
    func effect(ofUpdating limitID: UUID, to definition: LimitDefinition) throws(PolicyError) -> ChangeEffect {
        let current = try limit(limitID).definition
        try validate(definition)
        let new = storedForm(of: definition)
        if new == current {
            return .unchanged
        }
        if new.blocksLess(than: current) {
            return .blocksLess
        }
        return current.blocksLess(than: new) ? .blocksMore : .neutral
    }

    /// Deleting a limit opens its sites for the whole day, so it waits. A limit that covers
    /// no site (its list is empty) blocks nothing, and goes at once.
    func effect(ofDeleting limitID: UUID) throws(PolicyError) -> ChangeEffect {
        try limit(limitID).definition.blocksNothing(in: lists) ? .neutral : .blocksLess
    }

    /// The form a definition is saved in: the name trimmed, and each site of its own once.
    ///
    /// Gotcha: unlike a schedule's, the list IDs are NOT filtered to lists that exist.
    /// `replaceDefinition` must still drop a queued edit whole when a list it names is gone,
    /// and `NotificationDecider` infers that drop from the same names.
    func storedForm(of definition: LimitDefinition) -> LimitDefinition {
        var stored = definition
        stored.name = PolicyLimits.trimmedName(definition.name)
        if case .listsAndSites(let listIDs, let rules) = definition.subject {
            stored.subject = .listsAndSites(listIDs: listIDs, rules: DomainRule.distinct(rules))
        }
        return stored
    }

    /// Gotcha: an edit can wait in the queue for a day, and a list it names may be gone by
    /// then. Such an edit is dropped whole. Applying it would leave a limit
    /// that covers nothing, which is less than the limit covered before.
    mutating func replaceDefinition(ofLimit limitID: UUID, with definition: LimitDefinition) {
        guard subjectExists(definition.subject), let index = limits.firstIndex(where: { $0.id == limitID }) else {
            return
        }
        limits[index].definition = storedForm(of: definition)
    }

    /// Takes a deleted list out of every limit (`ListDeletion`, which the app's alert words
    /// from too): a limit on the whole list, or on lists and sites left with nothing, goes
    /// with it; a limit on lists plus sites keeps the rest. Deleting a list that still has
    /// sites has waited out the cooldown by the time this runs.
    mutating func forgetListInLimits(_ listID: UUID) {
        limits = limits.compactMap { limit in
            ListDeletion.limit(limit.definition, afterDeleting: listID).map { DailyLimit(id: limit.id, definition: $0) }
        }
    }

    private func subjectExists(_ subject: LimitSubject) -> Bool {
        subject.listIDs.allSatisfy { existingList($0) != nil }
    }

    private func validate(_ definition: LimitDefinition) throws(PolicyError) {
        switch definition.problem {
        case .missingName, .nameTooLong:
            throw .invalidName
        case .nothingChosen:
            throw .noListsSelected
        case .tooManySites:
            throw .limitReached
        case .minutesOutOfRange, .opensOutOfRange, .openMinutesOutOfRange, .gapOutOfRange:
            throw .invalidLimit
        case nil:
            break
        }
        _ = try lists(withIDs: definition.subject.listIDs)
    }
}
