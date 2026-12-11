import BastionCore
import Foundation

/// The words of a banner. Titles say the
/// fact, bodies say what follows. A session banner never says a site is open, because
/// other lists, schedules or limits may still block it, and the change banner says the
/// person asked for it, so it never reads as Bastion giving in.
public struct NotificationText: Sendable, Equatable {
    public let title: String
    public let body: String

    /// - Parameters:
    ///   - baseline: the snapshot before the event. A change banner names lists, schedules
    ///     and limits by what they were called then; the change may have deleted or renamed
    ///     them.
    ///   - lists: the lists as they are now, to name a list under a daily limit.
    ///   - context: what "yesterday" is counted from, and how times and days are written.
    public init(
        _ event: NotificationEvent, before baseline: NotificationBaseline, lists: [BlockList],
        in context: WordingContext = .current
    ) {
        switch event {
        case .sessionEnded(_, let plannedDuration, _):
            // An early end is worded the same: the session is over either way.
            title = "Focus session ended"
            body = NotificationText.sessionBody(plannedDuration: plannedDuration)
        case .limitAlmostUsed(let limit):
            title = "\(NotificationText.lowRemainingWords) left on \(NotificationText.subject(of: limit, in: lists))"
            let budget = NotificationText.minutes(limit.definition.minutesPerDay)
            body = limit.definition.subject.soleRule != nil
                ? "Today’s limit is \(budget). After that, it is blocked until tomorrow."
                : "Today’s limit is \(budget). After that, its sites are blocked until tomorrow."
        case .limitUsedUp(let limit):
            title = "\(NotificationText.subject(of: limit, in: lists)) is blocked until tomorrow"
            body = "\(NotificationText.usedUp(minutesPerDay: limit.definition.minutesPerDay)) Limits reset at midnight."
        case .openEnding(let limit, let opensLeft):
            title = "\(NotificationText.subject(of: limit, in: lists)) closes in \(NotificationText.openEndingWords)"
            body = NotificationText.opensLeftBody(opensLeft, of: limit)
        case .changeTookEffect(_, let change, let requestedAt):
            title = change.appliedSummary(before: baseline, in: context)
            body = requestedAt.map { NotificationText.changeBody(requestedAt: $0, in: context) }
                ?? "The change you asked for has taken effect."
        case .passBack(let left, let perWeek):
            title = "An emergency pass is back"
            body = "\(left) of \(perWeek) left this week. Use one from Settings."
        }
    }

    /// How long before the end of a daily limit its warning comes, in words: `5 minutes`.
    /// The threshold is the decider's, so the banner and the setting that names it cannot
    /// say a different number from the one that posts it.
    public static var lowRemainingWords: String {
        DurationText.words(forDuration: NotificationDecider.lowRemaining)
    }

    /// How long before the end of an open its banner comes, in words: `2 minutes`. The
    /// decider's own threshold, like `lowRemainingWords`.
    public static var openEndingWords: String {
        CountText.text(Int(NotificationDecider.openEndingWarning / 60), one: "minute", other: "minutes")
    }

    /// The title of a kind's switch in Settings, saying when its banner comes:
    /// `A focus session ends`, `5 minutes left on a limit, or an open ends soon` (the
    /// decider's own threshold, worded like the banner's title; the open's banner shares the
    /// switch). Gotcha: each title has to fit the one-line switch row at the narrowest
    /// Settings width, about 284 pt of 13 pt text; this one takes about 280.
    public static func settingTitle(of kind: NotificationKind) -> String {
        switch kind {
        case .sessionEnded:
            return "A focus session ends"
        case .limitAlmostUsed:
            return "\(lowRemainingWords) left on a limit, or an open ends soon"
        case .limitUsedUp:
            return "A daily limit is used up"
        case .changeTookEffect:
            return "A waiting change takes effect"
        case .passBack:
            return "An emergency pass comes back"
        }
    }

    /// `The 50-minute session is over.`, `The 2-hour session is over.`
    private static func sessionBody(plannedDuration: Double) -> String {
        let stayBlocked = "Sites on other lists stay blocked."
        guard let adjective = durationAdjective(plannedDuration) else {
            return "The session is over. \(stayBlocked)"
        }
        return "The \(adjective) session is over. \(stayBlocked)"
    }

    /// Whole hours as `2-hour`, anything else in minutes as `50-minute` (90 minutes stay
    /// `90-minute`, which reads better than "1.5-hour").
    private static func durationAdjective(_ seconds: Double) -> String? {
        let minutes = Int(seconds / 60)
        if minutes >= 60, minutes % 60 == 0 {
            return "\(minutes / 60)-hour"
        }
        return DurationText.minuteAdjective(forDuration: seconds)
    }

    /// What the limit covers, as the shield names it: the site's domain when it names one
    /// site alone, the list's name when it names one list alone (the limit's own name if the
    /// list is gone), and the limit's own name otherwise.
    private static func subject(of limit: DailyLimit, in lists: [BlockList]) -> String {
        let subject = limit.definition.subject
        if let rule = subject.soleRule {
            return rule.domain.name
        }
        if let listID = subject.soleListID, let list = lists.first(where: { $0.id == listID }) {
            return list.name
        }
        return limit.definition.name
    }

    /// `2 of 5 opens left today.`, or `That was the last open today.` once none is left.
    private static func opensLeftBody(_ opensLeft: Int, of limit: DailyLimit) -> String {
        guard opensLeft > 0 else {
            return "That was the last open today."
        }
        let count = limit.definition.allowance.opensPerDay ?? opensLeft
        return "\(opensLeft) of \(CountText.text(count, one: "open", other: "opens")) left today."
    }

    /// In minutes, as the shield counts a day's budget: `30 minutes`, `1 minute`.
    private static func minutes(_ count: Int) -> String {
        CountText.text(count, one: "minute", other: "minutes")
    }

    /// The shield's own sentence (`shield.html`, `usedUpText`).
    private static func usedUp(minutesPerDay: Int) -> String {
        CountText.form(
            minutesPerDay,
            one: "Today’s 1 minute is used up.",
            other: "Today’s \(minutesPerDay) minutes are used up."
        )
    }

    /// `The change you asked for at 13:42 has taken effect.`, the same `yesterday at 13:42`,
    /// or `on 18 Nov at 13:42`. The time follows the context's 12/24-hour setting and the
    /// date its region.
    private static func changeBody(requestedAt date: Date, in context: WordingContext) -> String {
        let calendar = context.calendar
        let time = date.clockTime(in: context)
        if calendar.isDate(date, inSameDayAs: context.now) {
            return "The change you asked for at \(time) has taken effect."
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: context.now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "The change you asked for yesterday at \(time) has taken effect."
        }
        let day = date.formatted(context.dateStyle.day().month(.abbreviated))
        return "The change you asked for on \(day) at \(time) has taken effect."
    }
}
