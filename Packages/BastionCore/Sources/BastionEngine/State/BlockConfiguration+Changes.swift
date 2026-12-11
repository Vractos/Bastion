import BastionCore
import Foundation

extension BlockConfiguration {
    /// Classifies a change against the current configuration. This switch is the single place
    /// that decides what counts as loosening; it is exhaustive, so a new kind of change cannot
    /// be added without deciding.
    func effect(of change: Change) throws(PolicyError) -> ChangeEffect {
        switch change {
        case .addList(let name):
            try validateNewList(named: name)
            return .neutral
        case .addListWithRules(let name, let additions):
            try validateNewList(named: name)
            try BlockConfiguration.validateRuleCount(of: additions, joining: [])
            return additions.isEmpty ? .neutral : .blocksMore
        case .renameList(let listID, let name):
            let current = try list(listID)
            // Checked before the name rule, as the app's rename field does.
            if PolicyLimits.renameKeepsName(name, of: current) {
                return .unchanged
            }
            try validateListName(name, renaming: listID)
            return .neutral
        case .deleteList(let listID):
            return ListDeletion.blocksLess(deleting: try list(listID)) ? .blocksLess : .neutral
        case .addRule(let rule, let location):
            let existing = try rules(at: location)
            if existing.contains(rule) {
                return .unchanged
            }
            guard existing.count < PolicyLimits.maximumRulesPerList else {
                throw .limitReached
            }
            return .blocksMore
        case .addRules(let additions, let location):
            let existing = try rules(at: location)
            try BlockConfiguration.validateRuleCount(of: additions, joining: existing)
            // The same answer as `addRule` for rules that are all there: nothing to change.
            if BlockConfiguration.rulesToAdd(additions, to: existing).isEmpty {
                return .unchanged
            }
            return .blocksMore
        case .removeRule(let rule, let location):
            guard try rules(at: location).contains(rule) else {
                throw .ruleNotFound(rule: rule)
            }
            return .blocksLess
        case .setAdultPreset(let enabled):
            if enabled == isAdultPresetEnabled {
                return .unchanged
            }
            return enabled ? .blocksMore : .blocksLess
        case .setEndEarlyWait(let seconds):
            try PolicyLimits.validate(seconds, in: PolicyLimits.endEarlyWait)
            return BlockConfiguration.effect(ofWaiting: seconds, insteadOf: cooldowns.endEarlyWait)
        case .setLooseningCooldown(let seconds):
            try PolicyLimits.validate(seconds, in: PolicyLimits.looseningCooldown)
            return BlockConfiguration.effect(ofWaiting: seconds, insteadOf: cooldowns.loosening)
        case .addSchedule(let definition):
            return try effect(ofAdding: definition)
        case .updateSchedule(let scheduleID, let definition):
            return try effect(ofUpdating: scheduleID, to: definition)
        case .deleteSchedule(let scheduleID):
            return try schedule(scheduleID).definition.blocksNothing ? .neutral : .blocksLess
        case .addLimit(let definition):
            return try effect(ofAdding: definition)
        case .updateLimit(let limitID, let definition):
            return try effect(ofUpdating: limitID, to: definition)
        case .deleteLimit(let limitID):
            return try effect(ofDeleting: limitID)
        case .setEmergencyPasses(let perWeek):
            guard PolicyLimits.emergencyPassesPerWeek.contains(perWeek) else {
                throw .invalidEmergencyPassCount
            }
            if perWeek == emergencyPassesPerWeek {
                return .unchanged
            }
            // More passes is more ways out: it waits, like a longer budget.
            return perWeek > emergencyPassesPerWeek ? .blocksLess : .blocksMore
        }
    }

    /// Carries out a change. Returns `false` when there was nothing left to act on, which
    /// happens when a queued change comes due after its list or rule is already gone.
    mutating func apply(_ change: Change) -> Bool {
        let before = self
        switch change {
        case .addList(let name):
            lists.append(BlockList(id: UUID(), name: PolicyLimits.trimmedName(name)))
        case .addListWithRules(let name, let additions):
            let rules = BlockConfiguration.rulesToAdd(additions, to: [])
            lists.append(BlockList(id: UUID(), name: PolicyLimits.trimmedName(name), rules: rules))
        case .renameList(let listID, let name):
            updateList(listID) { $0.name = PolicyLimits.trimmedName(name) }
        case .deleteList(let listID):
            lists.removeAll { $0.id == listID }
            forgetList(listID)
            forgetListInLimits(listID)
        case .addRule(let rule, let location):
            updateRules(at: location) { rules in
                if !rules.contains(rule) {
                    rules.append(rule)
                }
            }
        case .addRules(let additions, let location):
            updateRules(at: location) { $0 += BlockConfiguration.rulesToAdd(additions, to: $0) }
        case .removeRule(let rule, let location):
            updateRules(at: location) { $0.removeAll { $0 == rule } }
        case .setAdultPreset(let enabled):
            isAdultPresetEnabled = enabled
        case .setEndEarlyWait(let seconds):
            cooldowns.endEarlyWait = seconds
        case .setLooseningCooldown(let seconds):
            cooldowns.loosening = seconds
        case .addSchedule(let definition):
            schedules.append(Schedule(id: UUID(), definition: storedForm(of: definition)))
        case .updateSchedule(let scheduleID, let definition):
            let stored = storedForm(of: definition)
            updateSchedule(scheduleID) { $0.definition = stored }
        case .deleteSchedule(let scheduleID):
            schedules.removeAll { $0.id == scheduleID }
        case .addLimit(let definition):
            limits.append(DailyLimit(id: UUID(), definition: storedForm(of: definition)))
        case .updateLimit(let limitID, let definition):
            replaceDefinition(ofLimit: limitID, with: definition)
        case .deleteLimit(let limitID):
            limits.removeAll { $0.id == limitID }
        case .setEmergencyPasses(let perWeek):
            emergencyPassesPerWeek = perWeek
        }
        return self != before
    }

    private mutating func updateList(_ listID: UUID, _ update: (inout BlockList) -> Void) {
        guard let index = lists.firstIndex(where: { $0.id == listID }) else {
            return
        }
        update(&lists[index])
    }

    private mutating func updateRules(at location: RuleLocation, _ update: (inout [DomainRule]) -> Void) {
        switch location {
        case .alwaysOnList:
            update(&alwaysOnRules)
        case .list(let listID):
            updateList(listID) { update(&$0.rules) }
        }
    }

    /// The rules of `rules` that `existing` does not have, each once, in the order given.
    private static func rulesToAdd(_ rules: [DomainRule], to existing: [DomainRule]) -> [DomainRule] {
        var seen = Set(existing)
        return rules.filter { seen.insert($0).inserted }
    }

    /// The bounds on a change that carries rules: at most `maximumRulesPerChange` of them, and
    /// no more on the list, once they are added, than `maximumRulesPerList`.
    private static func validateRuleCount(
        of rules: [DomainRule], joining existing: [DomainRule]
    ) throws(PolicyError) {
        guard rules.count <= PolicyLimits.maximumRulesPerChange,
              existing.count + rulesToAdd(rules, to: existing).count <= PolicyLimits.maximumRulesPerList
        else {
            throw .limitReached
        }
    }

    /// A new list needs a valid name no other list has, and room among the lists.
    private func validateNewList(named name: String) throws(PolicyError) {
        try validateListName(name, renaming: nil)
        guard lists.count < PolicyLimits.maximumLists else {
            throw .limitReached
        }
    }

    /// The name rule for lists, the same function the app words its hints from: a valid
    /// name that no other list has (letter case and spaces ignored).
    private func validateListName(_ name: String, renaming listID: UUID?) throws(PolicyError) {
        switch PolicyLimits.listNameProblem(of: name, among: lists, renaming: listID) {
        case .missing, .tooLong:
            throw .invalidName
        case .taken:
            throw .nameTaken
        case nil:
            break
        }
    }

    /// For the two cooldowns, a longer wait is the stricter setting.
    private static func effect(ofWaiting seconds: TimeInterval, insteadOf current: TimeInterval) -> ChangeEffect {
        if seconds == current {
            return .unchanged
        }
        return seconds > current ? .blocksMore : .blocksLess
    }
}
