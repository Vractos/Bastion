import BastionCore
import Foundation

extension Change {
    /// One line describing a queued change, for the pending-changes list.
    public func summary(
        lists: [BlockList], schedules: [Schedule], limits: [DailyLimit], in context: WordingContext = .current
    ) -> String {
        switch self {
        case .addList(let name), .addListWithRules(let name, _):
            "Add the list “\(name)”"
        case .renameList(_, let name):
            "Rename a list to “\(name)”"
        case .deleteList(let listID):
            "Delete the list \(Change.name(of: .list(listID: listID), in: lists))"
        case .addRule(let rule, let location):
            "Add \(rule.domain.name) to \(Change.name(of: location, in: lists))"
        case .addRules(let rules, let location):
            "Add \(Change.sites(rules)) to \(Change.name(of: location, in: lists))"
        case .removeRule(let rule, let location):
            "Remove \(rule.domain.name) from \(Change.name(of: location, in: lists))"
        case .setAdultPreset(let enabled):
            enabled ? "Switch Adult content on" : "Switch Adult content off"
        case .setEndEarlyWait(let seconds):
            // Worded as the Cooldowns menu words the value that was picked ("12 hours").
            "Change the end-early wait to \(DurationText.settingValue(forDuration: seconds))"
        case .setLooseningCooldown(let seconds):
            "Change the cooldown to \(DurationText.settingValue(forDuration: seconds))"
        case .addSchedule(let definition):
            "Add the schedule “\(definition.name)”"
        case .updateSchedule(let scheduleID, let definition):
            Change.summary(
                ofUpdateTo: definition, replacing: schedules.first { $0.id == scheduleID }?.definition,
                named: Change.name(ofSchedule: scheduleID, in: schedules), in: context
            )
        case .deleteSchedule(let scheduleID):
            "Delete the schedule \(Change.name(ofSchedule: scheduleID, in: schedules))"
        case .addLimit(let definition):
            "Add the limit “\(definition.name)”"
        case .updateLimit(let limitID, let definition):
            Change.summary(ofUpdateTo: definition, replacing: limits.first { $0.id == limitID }?.definition)
        case .deleteLimit(let limitID):
            "Delete \(Change.name(ofLimit: limits.first { $0.id == limitID }?.definition))"
        case .setEmergencyPasses(let perWeek):
            perWeek == 0
                ? "Turn emergency passes off"
                : "Allow \(CountText.text(perWeek, one: "emergency pass", other: "emergency passes")) a week"
        }
    }

    /// Only edits that block less wait in the queue: one that drops a list or a site, switches
    /// between time and opens, more minutes, or more or longer opens
    /// (`LimitDefinition.loosening(from:)`).
    private static func summary(ofUpdateTo new: LimitDefinition, replacing old: LimitDefinition?) -> String {
        let name = name(ofLimit: old)
        guard let old else {
            return "Change \(name) to \(allowanceWords(of: new)) a day"
        }
        switch new.loosening(from: old) {
        case .dropsSites:
            let covers = "Change what \(name) covers"
            return new.minutesPerDay == old.minutesPerDay ? covers : "\(covers), with \(new.minutesPerDay) min a day"
        case .changesKind:
            return new.allowance.isOpens ? "Switch \(name) to opens a day" : "Switch \(name) to time a day"
        case .raisesMinutes:
            return "Raise \(name) from \(old.minutesPerDay) to \(new.minutesPerDay) min"
        case .raisesOpens:
            return "Allow more or longer opens on \(name)"
        case nil:
            return "Change \(name)"
        }
    }

    /// `30 min` for time a day, `5 opens` for opens a day.
    static func allowanceWords(of definition: LimitDefinition) -> String {
        switch definition.allowance {
        case .timePerDay:
            "\(definition.minutesPerDay) min"
        case .opens(let count, _, _):
            CountText.text(count, one: "open", other: "opens")
        }
    }

    /// `the YouTube limit`, by the name the limit has now.
    private static func name(ofLimit definition: LimitDefinition?) -> String {
        definition.map { "the \($0.name) limit" } ?? "a deleted limit"
    }

    /// Only edits that block less wait in the queue: one that drops a list or a site of its
    /// own changes what the schedule blocks (and its hours, when those differ too); any other
    /// only takes hours away, so it is called shortening.
    private static func summary(
        ofUpdateTo new: ScheduleDefinition, replacing old: ScheduleDefinition?, named name: String,
        in context: WordingContext
    ) -> String {
        guard let old, !new.coversEverySite(of: old) else {
            return "Shorten \(name) to \(ScheduleText.daysAndHours(of: new, in: context))"
        }
        let sameHours = new.weekdays == old.weekdays && new.startMinute == old.startMinute
            && new.endMinute == old.endMinute
        return sameHours
            ? "Change what \(name) blocks"
            : "Change what \(name) blocks, to \(ScheduleText.daysAndHours(of: new, in: context))"
    }

    private static func name(ofSchedule scheduleID: UUID, in schedules: [Schedule]) -> String {
        schedules.first { $0.id == scheduleID }?.definition.name ?? "a deleted schedule"
    }

    /// `x.com` for one rule, `3 sites` for more.
    static func sites(_ rules: [DomainRule]) -> String {
        if rules.count == 1, let rule = rules.first {
            return rule.domain.name
        }
        return SiteCountText.text(rules.count)
    }

    private static func name(of location: RuleLocation, in lists: [BlockList]) -> String {
        location.nameInSentence(listName: lists.first { $0.id == location.listID }?.name)
    }
}
