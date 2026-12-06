import BastionCore
import BastionWording
import Foundation

/// A schedule while it is being edited: any combination of fields, valid or not.
struct ScheduleDraft: Equatable {
    var name = ""
    var listIDs: Set<UUID> = []
    /// Sites the schedule blocks on its own. Typed ones always cover their subdomains; the
    /// ones it already had are kept as they are, so they keep their scope.
    var rules: [DomainRule] = []
    var weekdays = Weekday.workdays
    var startMinute = 9 * 60
    var endMinute = 18 * 60

    init() {}

    init(_ definition: ScheduleDefinition) {
        name = definition.name
        listIDs = definition.listIDs
        rules = definition.rules
        weekdays = definition.weekdays
        startMinute = definition.startMinute
        endMinute = definition.endMinute
    }

    var definition: ScheduleDefinition {
        ScheduleDefinition(
            name: PolicyLimits.trimmedName(name),
            listIDs: listIDs, rules: rules, weekdays: weekdays, startMinute: startMinute, endMinute: endMinute
        )
    }

    /// What is still missing, in words, or `nil` when the definition is complete. The check
    /// itself is `ScheduleDefinition.problem`, the one the daemon applies.
    var problem: String? {
        definition.problem.map(ScheduleText.reason(for:))
    }
}
