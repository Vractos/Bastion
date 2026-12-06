import BastionCore
import Foundation

/// Schedules as part of the configuration: finding them, and what adding or editing one does
/// to how much is blocked. The switch that sends each `Change` here is in
/// `BlockConfiguration+Changes.swift`.
extension BlockConfiguration {
    func schedule(_ scheduleID: UUID) throws(PolicyError) -> Schedule {
        guard let schedule = schedules.first(where: { $0.id == scheduleID }) else {
            throw .unknownSchedule(scheduleID: scheduleID)
        }
        return schedule
    }

    /// A new schedule can only add blocks.
    func effect(ofAdding definition: ScheduleDefinition) throws(PolicyError) -> ChangeEffect {
        try validate(definition)
        guard schedules.count < PolicyLimits.maximumSchedules else {
            throw .limitReached
        }
        return .blocksMore
    }

    /// An edit blocks more only when the new definition covers everything the old one did:
    /// every list and every site of its own at every minute of the week. Anything else, a
    /// mixed edit included (say, the same hours moved one hour later), waits as a whole.
    func effect(ofUpdating scheduleID: UUID, to definition: ScheduleDefinition) throws(PolicyError) -> ChangeEffect {
        let current = try schedule(scheduleID).definition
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

    /// The form a definition is saved in: the name trimmed, only lists that exist, and each
    /// site of its own once.
    /// Gotcha: an edit can wait in the queue for a day; a list it names may be gone by then.
    func storedForm(of definition: ScheduleDefinition) -> ScheduleDefinition {
        var stored = definition
        stored.name = PolicyLimits.trimmedName(definition.name)
        stored.listIDs = definition.listIDs.filter { existingList($0) != nil }
        stored.rules = DomainRule.distinct(definition.rules)
        return stored
    }

    mutating func updateSchedule(_ scheduleID: UUID, _ update: (inout Schedule) -> Void) {
        guard let index = schedules.firstIndex(where: { $0.id == scheduleID }) else {
            return
        }
        update(&schedules[index])
    }

    /// Takes a deleted list out of every schedule (`ListDeletion`, which the app's alert
    /// words from too).
    mutating func forgetList(_ listID: UUID) {
        for index in schedules.indices {
            schedules[index].definition = ListDeletion.schedule(schedules[index].definition, afterDeleting: listID)
        }
    }

    private func validate(_ definition: ScheduleDefinition) throws(PolicyError) {
        switch definition.problem {
        case .missingName, .nameTooLong:
            throw .invalidName
        case .nothingChosen:
            throw .noListsSelected
        case .tooManySites:
            throw .limitReached
        case .noDays, .minuteOutOfRange, .sameStartAndEnd:
            throw .invalidSchedule
        case nil:
            break
        }
        _ = try lists(withIDs: definition.listIDs)
    }
}
