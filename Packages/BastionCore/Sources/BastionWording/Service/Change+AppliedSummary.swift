import BastionCore
import Foundation

extension Change {
    /// What a change did once it took effect, for the title of its banner:
    /// `x.com was removed from Social`.
    ///
    /// Names come from `baseline`, the snapshot from before the change: a deleted list is no
    /// longer in the snapshot after it, and a renamed one already has its new name there.
    /// Exhaustive on purpose, like `summary`: a new kind of change needs its own words.
    public func appliedSummary(before baseline: NotificationBaseline, in context: WordingContext = .current) -> String {
        let names = baseline.names
        switch self {
        case .addList(let name), .addListWithRules(let name, _):
            return "The list “\(name)” was added"
        case .renameList(let listID, let name):
            return names[listID].map { "\($0) was renamed to “\(name)”" } ?? "A list was renamed to “\(name)”"
        case .deleteList(let listID):
            return names[listID].map { "The list \($0) was deleted" } ?? "A list was deleted"
        case .addRule(let rule, let location):
            return "\(rule.domain.name) was added to \(Change.name(of: location, in: names))"
        case .addRules(let rules, let location):
            let added = CountText.form(rules.count, one: "was added", other: "were added")
            return "\(Change.sites(rules)) \(added) to \(Change.name(of: location, in: names))"
        case .removeRule(let rule, let location):
            return "\(rule.domain.name) was removed from \(Change.name(of: location, in: names))"
        case .setAdultPreset(let enabled):
            return enabled ? "Adult content was switched on" : "Adult content was switched off"
        case .setEndEarlyWait(let seconds):
            // Worded as the Cooldowns section words a wait under a minute: instant.
            return DurationText.waitWords(forDuration: seconds).map { "The end-early wait is now \($0)" }
                ?? "Sessions now end early without a wait"
        case .setLooseningCooldown(let seconds):
            return DurationText.waitWords(forDuration: seconds).map { "The cooldown is now \($0)" }
                ?? "Changes now take effect without a cooldown"
        case .addSchedule(let definition):
            return "The schedule “\(definition.name)” was added"
        case .updateSchedule(let scheduleID, let definition):
            // Gotcha: the baseline keeps no schedule definitions, so it cannot tell whether
            // hours or sites went; the words stay neutral on purpose.
            let name = names[scheduleID] ?? definition.name
            return "\(name) was changed to \(ScheduleText.daysAndHours(of: definition, in: context))"
        case .deleteSchedule(let scheduleID):
            return names[scheduleID].map { "The schedule \($0) was deleted" } ?? "A schedule was deleted"
        case .addLimit(let definition):
            return "The limit “\(definition.name)” was added"
        case .updateLimit(let limitID, let definition):
            let old = baseline.limits.first { $0.limit.id == limitID }?.limit.definition
            return Change.appliedSummary(ofUpdateTo: definition, replacing: old)
        case .deleteLimit(let limitID):
            return names[limitID].map { "The \($0) limit was deleted" } ?? "A limit was deleted"
        case .setEmergencyPasses(let perWeek):
            return perWeek == 0
                ? "Emergency passes were turned off"
                : "You now have \(CountText.text(perWeek, one: "emergency pass", other: "emergency passes")) a week"
        }
    }

    /// Only edits that block less wait in the queue: one that drops a list or a site, switches
    /// between time and opens, more minutes, or more or longer opens
    /// (`LimitDefinition.loosening(from:)`).
    private static func appliedSummary(ofUpdateTo new: LimitDefinition, replacing old: LimitDefinition?) -> String {
        guard let old else {
            return "A limit now allows \(allowanceWords(of: new)) a day"
        }
        switch new.loosening(from: old) {
        case .dropsSites:
            let covers = "The \(old.name) limit now covers other sites"
            return new.minutesPerDay == old.minutesPerDay ? covers : "\(covers), with \(new.minutesPerDay) min a day"
        case .changesKind:
            let counts = new.allowance.isOpens ? "opens" : "time"
            return "The \(old.name) limit now counts \(counts)"
        case .raisesMinutes:
            return "The \(old.name) limit was raised to \(new.minutesPerDay) min"
        case .raisesOpens:
            return "The \(old.name) limit now allows more or longer opens"
        case nil:
            return "The \(old.name) limit was changed"
        }
    }

    private static func name(of location: RuleLocation, in names: [UUID: String]) -> String {
        location.nameInSentence(listName: location.listID.flatMap { names[$0] })
    }
}
