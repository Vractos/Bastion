import BastionCore
import Foundation

/// How a schedule is put into words: its days, its hours and what it is doing right now.
public enum ScheduleText {
    /// `Every day`, `Weekdays`, or the days by their short names: `Sat and Sun`.
    package static func days(_ weekdays: Set<Weekday>, in context: WordingContext = .current) -> String {
        if weekdays.count == Weekday.allCases.count {
            return "Every day"
        }
        if weekdays == Weekday.workdays {
            return "Weekdays"
        }
        if weekdays.isEmpty {
            return "No days"
        }
        let names = Weekday.mondayFirst
            .filter(weekdays.contains)
            .map { shortName(of: $0, in: context) }
        return NamesText.joined(names, in: context)
    }

    public static func shortName(of weekday: Weekday, in context: WordingContext = .current) -> String {
        context.calendar.shortWeekdaySymbols[weekday.rawValue - 1]
    }

    public static func fullName(of weekday: Weekday, in context: WordingContext = .current) -> String {
        context.calendar.weekdaySymbols[weekday.rawValue - 1]
    }

    /// A time of day as the system writes it: `18:00`, or `6:00 PM` with a 12-hour clock.
    public static func time(atMinute minuteOfDay: Int, in context: WordingContext = .current) -> String {
        date(atMinute: minuteOfDay, in: context).clockTime(in: context)
    }

    /// Today at that time of day; what the time pickers of the editor work on.
    public static func date(atMinute minuteOfDay: Int, in context: WordingContext = .current) -> Date {
        let midnight = context.calendar.startOfDay(for: context.now)
        let exact = context.calendar.date(
            bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0, of: midnight
        )
        // Gotcha: on the day the clocks go forward that hour may not exist; then the plain
        // count from midnight is close enough for a label.
        return exact ?? midnight.addingTimeInterval(Double(minuteOfDay) * 60)
    }

    public static func minuteOfDay(of date: Date, in context: WordingContext = .current) -> Int {
        let parts = context.calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// `09:00–18:00`
    package static func hours(of definition: ScheduleDefinition, in context: WordingContext = .current) -> String {
        "\(time(atMinute: definition.startMinute, in: context))–\(time(atMinute: definition.endMinute, in: context))"
    }

    /// `Weekdays · 09:00–18:00`
    public static func daysAndHours(
        of definition: ScheduleDefinition, in context: WordingContext = .current
    ) -> String {
        "\(days(definition.weekdays, in: context)) · \(hours(of: definition, in: context))"
    }

    /// What a schedule does, for its editor: `Blocks these on weekdays from 9:00 to 18:00, on
    /// top of what is always blocked.`, or that it never blocks without days.
    public static func explainer(of definition: ScheduleDefinition, in context: WordingContext = .current) -> String {
        let weekdays = definition.weekdays
        guard !weekdays.isEmpty else {
            return "It has no days, so it never blocks."
        }
        let dayPhrase: String
        if weekdays.count == Weekday.allCases.count {
            dayPhrase = "every day"
        } else if weekdays == Weekday.workdays {
            dayPhrase = "on weekdays"
        } else {
            dayPhrase = "on \(days(weekdays, in: context))"
        }
        let start = time(atMinute: definition.startMinute, in: context)
        let end = time(atMinute: definition.endMinute, in: context)
        return "Blocks these \(dayPhrase) from \(start) to \(end), on top of what is always blocked."
    }

    /// Whether times carry AM or PM: one o'clock in the afternoon is longer than `13:00`.
    public static func usesTwelveHourClock(in context: WordingContext = .current) -> Bool {
        time(atMinute: 13 * 60, in: context).count > 5
    }

    /// The names of the schedule's lists, in the order lists are shown everywhere, then its
    /// sites of its own in the order they were added; `Nothing chosen` without either.
    public static func listNames(of definition: ScheduleDefinition, in lists: [BlockList]) -> String {
        let names = SelectionText.nameList(lists: definition.lists(in: lists), rules: definition.rules)
        return names.isEmpty ? "Nothing chosen" : names.joined(separator: ", ")
    }

    /// Why a schedule cannot be saved, in words. The rule is `ScheduleDefinition.problem`,
    /// the one the daemon applies.
    public static func reason(for problem: ScheduleProblem) -> String {
        switch problem {
        case .missingName: "Give the schedule a name."
        case .nameTooLong: ListNameText.nameTooLong
        case .nothingChosen: "Choose a list or add a site."
        case .tooManySites: "A schedule can block at most \(PolicyLimits.maximumRulesPerChange) sites of its own."
        case .noDays: "Choose at least one day."
        case .minuteOutOfRange, .sameStartAndEnd: "The start and the end have to differ."
        }
    }

    /// Under an open schedule on the Now screen: `Already blocks Social and reddit.com.` (its
    /// lists, then its sites of its own), or that it blocks nothing without either.
    public static func alreadyBlocks(
        _ definition: ScheduleDefinition, in lists: [BlockList], context: WordingContext = .current
    ) -> String {
        let names = SelectionText.nameList(lists: definition.lists(in: lists), rules: definition.rules)
        return names.isEmpty
            ? "It has no lists or sites, so it blocks nothing."
            : "Already blocks \(NamesText.joined(names, in: context))."
    }

    /// The status of an open schedule: `Active until 18:00`.
    public static func activeUntil(of definition: ScheduleDefinition, in context: WordingContext = .current) -> String {
        "Active until \(time(atMinute: definition.endMinute, in: context))"
    }

    /// The status of a closed schedule, when it starts next: `Starts today at 22:00`,
    /// `Starts Saturday at 08:00`, or `Never starts` without days.
    public static func startsNext(
        of definition: ScheduleDefinition, from moment: WeekMoment, in context: WordingContext = .current
    ) -> String {
        let time = time(atMinute: definition.startMinute, in: context)
        switch nextStartDay(of: definition, from: moment, in: context) {
        case .today: return "Starts today at \(time)"
        case .tomorrow: return "Starts tomorrow at \(time)"
        case .weekday(let name): return "Starts \(name) at \(time)"
        case nil: return "Never starts"
        }
    }

    /// What is open, for the top of the Schedules screen: `Work hours, until 18:00`, then
    /// `, and 2 more` when others are open too; otherwise `Nothing active right now`, or
    /// `No schedules yet` when there are none.
    public static func activeHeadline(
        _ active: [Schedule], hasSchedules: Bool, in context: WordingContext = .current
    ) -> String {
        guard let first = active.first else {
            return hasSchedules ? "Nothing active right now" : "No schedules yet"
        }
        let until = "\(first.definition.name), until \(time(atMinute: first.definition.endMinute, in: context))"
        return active.count == 1 ? until : "\(until), and \(active.count - 1) more"
    }

    /// The schedule that opens next, for the top of the Schedules screen:
    /// `Next: Work hours, today at 22:00.`; `nil` without days.
    public static func nextUp(
        _ definition: ScheduleDefinition, from moment: WeekMoment, in context: WordingContext = .current
    ) -> String? {
        let time = time(atMinute: definition.startMinute, in: context)
        switch nextStartDay(of: definition, from: moment, in: context) {
        case .today: return "Next: \(definition.name), today at \(time)."
        case .tomorrow: return "Next: \(definition.name), tomorrow at \(time)."
        case .weekday(let name): return "Next: \(definition.name), \(name) at \(time)."
        case nil: return nil
        }
    }

    /// A change to this schedule (`current`, as it is now) that is waiting out the cooldown:
    /// `Deleted in 23 h`; `Changes in 23 h` for an edit that drops a list or a site of its own
    /// (`ScheduleDefinition.coversEverySite(of:)`, the rule the daemon decides by); otherwise
    /// `Shorter in 23 h`, an edit that only takes hours away.
    public static func pending(
        _ pending: PendingChangeStatus, of current: ScheduleDefinition, in context: WordingContext = .current
    ) -> String {
        let wait = PendingText.wait(of: pending, in: context)
        switch pending.change {
        case .deleteSchedule:
            return "Deleted in \(wait)"
        case .updateSchedule(_, let new) where !new.coversEverySite(of: current):
            return "Changes in \(wait)"
        default:
            return "Shorter in \(wait)"
        }
    }

    /// The day a schedule opens next, as its sentences name it. Each sentence is written out
    /// whole for every day, rather than a day dropped into one sentence.
    private enum StartDay {
        case today
        case tomorrow
        case weekday(String)
    }

    /// `nil` without days. The day is counted from `moment`, the schedule's own week time;
    /// the context only names the weekday.
    private static func nextStartDay(
        of definition: ScheduleDefinition, from moment: WeekMoment, in context: WordingContext
    ) -> StartDay? {
        guard let minutes = definition.minutesUntilNextOpening(from: moment) else {
            return nil
        }
        let daysAhead = (moment.minuteOfDay + minutes) / WeekMoment.minutesPerDay
        switch daysAhead {
        case 0: return .today
        case 1: return .tomorrow
        default: return .weekday(fullName(of: moment.weekday.advanced(by: daysAhead), in: context))
        }
    }
}
