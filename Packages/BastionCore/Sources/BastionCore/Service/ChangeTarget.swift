import Foundation

/// What a change is about. Two changes with the same target contradict or repeat each other,
/// so at most one of them may wait in the queue: the newest request wins.
///
/// Shared with the app, which uses it to find the queued change about one thing (a site, a
/// schedule, a limit, a cooldown) without matching on the shape of every `Change`.
public enum ChangeTarget: Hashable, Sendable {
    case newList
    case listName(listID: UUID)
    case list(listID: UUID)
    case rule(DomainRule, RuleLocation)
    /// Several rules of one list at once (`addRules`). It is about each of them, so it
    /// overlaps `rule` for any one of them (`overlaps(_:)`).
    case rules(Set<DomainRule>, RuleLocation)
    case adultPreset
    case endEarlyWait
    case looseningCooldown
    case newSchedule
    case schedule(scheduleID: UUID)
    case newLimit
    case limit(limitID: UUID)
    case emergencyPasses

    /// Whether the two are about the same thing, so that the newer change withdraws the
    /// queued one. The same target, or rules that share a rule in the same place: adding
    /// x.com and reddit.com withdraws a queued removal of x.com, as adding x.com alone does.
    public func overlaps(_ other: ChangeTarget) -> Bool {
        switch (self, other) {
        case (.rules(let rules, let location), .rule(let rule, let ruleLocation)),
             (.rule(let rule, let ruleLocation), .rules(let rules, let location)):
            location == ruleLocation && rules.contains(rule)
        case (.rules(let rules, let location), .rules(let otherRules, let otherLocation)):
            location == otherLocation && !rules.isDisjoint(with: otherRules)
        default:
            self == other
        }
    }
}

extension Change {
    /// Exhaustive on purpose: a new kind of change cannot be added without saying what it is
    /// about, which is what keeps contradictory changes out of the queue.
    public var target: ChangeTarget {
        switch self {
        case .addList, .addListWithRules:
            .newList
        case .renameList(let listID, _):
            .listName(listID: listID)
        case .deleteList(let listID):
            .list(listID: listID)
        case .addRule(let rule, let location), .removeRule(let rule, let location):
            .rule(rule, location)
        case .addRules(let rules, let location):
            .rules(Set(rules), location)
        case .setAdultPreset:
            .adultPreset
        case .setEndEarlyWait:
            .endEarlyWait
        case .setLooseningCooldown:
            .looseningCooldown
        case .addSchedule:
            .newSchedule
        case .updateSchedule(let scheduleID, _), .deleteSchedule(let scheduleID):
            .schedule(scheduleID: scheduleID)
        case .addLimit:
            .newLimit
        case .updateLimit(let limitID, _), .deleteLimit(let limitID):
            .limit(limitID: limitID)
        case .setEmergencyPasses:
            .emergencyPasses
        }
    }
}
