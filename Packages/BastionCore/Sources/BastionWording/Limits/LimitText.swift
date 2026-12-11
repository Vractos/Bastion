import BastionCore
import Foundation

/// How a daily limit is put into words: what it covers, how much is used, and what it is
/// doing right now.
public enum LimitText {
    static let blockedUntilTomorrow = "Blocked until tomorrow"
    /// While usage cannot be measured, every limited site is blocked whatever is left.
    static let blockedForNow = "Blocked for now"
    static let noOpensLeft = "No opens left"

    /// The shortest and the longest daily budget the daemon accepts, in words: `1 minute`
    /// and `24 hours`, from `PolicyLimits.dailyLimitMinutes`.
    public static var budgetBounds: (lowest: String, highest: String) {
        bounds(of: PolicyLimits.dailyLimitMinutes)
    }

    /// The ends of a range of minutes, in words.
    private static func bounds(of range: ClosedRange<Int>) -> (lowest: String, highest: String) {
        (
            DurationText.words(forDuration: Double(range.lowerBound) * 60),
            DurationText.words(forDuration: Double(range.upperBound) * 60)
        )
    }

    /// Today over every limit, for the top of the Limits screen: `42 of 90 minutes used`,
    /// `7 of 12 opens used`, both (`21 of 60 minutes and 7 of 12 opens used`), or
    /// `No limits yet`. Minutes add up over the limits of time a day only, opens over the
    /// opens limits only.
    public static func todayHeadline(of limits: [LimitStatus]) -> String {
        let timeLimits = limits.filter { !$0.limit.definition.allowance.isOpens }
        let opensLimits = limits.filter(\.limit.definition.allowance.isOpens)
        var parts: [String] = []
        if !timeLimits.isEmpty {
            let used = timeLimits.reduce(0) { $0 + $1.usedMinutes }
            let budget = timeLimits.reduce(0) { $0 + $1.limit.definition.minutesPerDay }
            parts.append("\(used) of \(CountText.text(budget, one: "minute", other: "minutes"))")
        }
        if !opensLimits.isEmpty {
            let used = opensLimits.reduce(0) { $0 + $1.opensUsed }
            let count = opensLimits.reduce(0) { $0 + ($1.limit.definition.allowance.opensPerDay ?? 0) }
            parts.append("\(used) of \(CountText.text(count, one: "open", other: "opens"))")
        }
        guard !parts.isEmpty else {
            return "No limits yet"
        }
        return "\(parts.joined(separator: " and ")) used"
    }

    /// What the opens limits are doing, for the Limits screen: `x.com is open until 14:20.`,
    /// `Video has no opens left until tomorrow.`, one sentence each, in order; `nil` when no
    /// open runs and none is used up.
    public static func opensSummary(of statuses: [LimitStatus], in context: WordingContext = .current) -> String? {
        let sentences = statuses.compactMap { status -> String? in
            let name = status.limit.definition.name
            switch OpenAvailability.of(status) {
            case .running(let until):
                return "\(name) is open until \(until.clockTime(in: context))."
            case .noneLeft:
                return "\(name) has no opens left until tomorrow."
            case .available, .notAnOpensLimit, .waitingForGap, .nothingToOpen, .blockedElsewhere:
                return nil
            }
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: " ")
    }

    /// How an opens limit hands out its sites, for a Limits row beside the subject:
    /// `5 opens of 20 min`; `nil` for time a day.
    public static func allowance(of definition: LimitDefinition) -> String? {
        switch definition.allowance {
        case .timePerDay:
            nil
        case .opens(let count, let minutesEach, _):
            "\(CountText.text(count, one: "open", other: "opens")) of \(minutesEach) min"
        }
    }

    /// A Limits row's caption: what it covers (`subject(of:in:)`), and for an opens limit what
    /// each open gives (`allowance(of:)`): `x.com · 5 opens of 20 min`.
    public static func rowCaption(of definition: LimitDefinition, in lists: [BlockList]) -> String {
        let subject = subject(of: definition, in: lists)
        guard let allowance = allowance(of: definition) else {
            return subject
        }
        return "\(subject) · \(allowance)"
    }

    /// The button that starts an open: `Open for 20 min`.
    public static func openButtonTitle(minutesEach: Int) -> String {
        "Open for \(minutesEach) min"
    }

    /// What VoiceOver reads for that button, which also names the limit: `Open YouTube for
    /// 20 min`.
    public static func openButtonAccessibilityLabel(name: String, minutesEach: Int) -> String {
        "Open \(name) for \(minutesEach) min"
    }

    /// Which limits of time a day are used up, while usage is measured: `Nothing is used up
    /// yet.`, the names of one or two (`YouTube and Video are used up and blocked until
    /// tomorrow.`), or from three on how many. An opens limit with every open used is said by
    /// `opensSummary` instead, so it is not named twice; while one is, "nothing" would
    /// contradict it, so the sentence says `No time limit is used up yet.`, or is `nil` when
    /// there is no limit of time a day to speak of.
    public static func usedUpSummary(of limits: [LimitStatus], in context: WordingContext = .current) -> String? {
        // The daemon's rule says which used-up limit is blocked as a spent budget.
        let usedUp = limits.filter { $0.blockReason(isUsageMeasured: true) == .dailyLimit(limitID: $0.id) }
            .map(\.limit.definition.name)
        guard usedUp.isEmpty else {
            return "\(limitsAre("used up and blocked until tomorrow", named: usedUp, in: context))."
        }
        guard limits.contains(where: { OpenAvailability.of($0) == .noneLeft }) else {
            return "Nothing is used up yet."
        }
        guard limits.contains(where: { !$0.limit.definition.allowance.isOpens }) else {
            return nil
        }
        return "No time limit is used up yet."
    }

    /// `YouTube is blocked`, `YouTube and Video are blocked`, or from three on how many:
    /// `3 limits are blocked`.
    private static func limitsAre(_ predicate: String, named names: [String], in context: WordingContext) -> String {
        guard names.count <= 2 else {
            return "\(names.count) limits are \(predicate)"
        }
        let joined = NamesText.joined(names, in: context)
        return CountText.form(names.count, one: "\(joined) is \(predicate)", other: "\(joined) are \(predicate)")
    }

    /// Why limited sites are blocked while usage cannot be measured, or `nil` when no limit is
    /// blocked by that (`LimitStatus.blockReason`, the daemon's rule: an opens limit never is,
    /// and a used-up budget stays blocked as used up). When every limit counts time, all of
    /// them are: `…, so every site with a limit is blocked for now.`; otherwise the ones that
    /// are, by name up to two (`…, so YouTube is blocked for now.`) or how many.
    ///
    /// - Parameter hasBrowserProblem: whether the tab watcher reports a browser it cannot
    ///   read, the usual reason; Settings names the browser and the way out.
    public static func unmeasuredSummary(
        of limits: [LimitStatus], hasBrowserProblem: Bool, in context: WordingContext = .current
    ) -> String? {
        let blocked = limits.filter { $0.blockReason(isUsageMeasured: false) == .usageUnmeasured(limitID: $0.id) }
        guard !blocked.isEmpty else {
            return nil
        }
        // While usage is not measured, a limit of time a day is always blocked (as used up or
        // as unmeasured, `BlockReason.ofLimit`) and an opens limit never by that.
        let countsTime = limits.allSatisfy { !$0.limit.definition.allowance.isOpens }
        let what = countsTime
            ? "every site with a limit is blocked"
            : limitsAre("blocked", named: blocked.map(\.limit.definition.name), in: context)
        return hasBrowserProblem
            ? "Bastion cannot read every browser, so \(what) for now. Settings says why."
            : "Bastion cannot measure usage right now, so \(what) for now."
    }

    /// Why a limit cannot be saved, in words. The rule is `LimitDefinition.problem`, the
    /// one the daemon applies; the range is `PolicyLimits.dailyLimitMinutes`.
    public static func reason(for problem: LimitProblem) -> String {
        switch problem {
        case .missingName:
            return "Give the limit a name."
        case .nameTooLong:
            return ListNameText.nameTooLong
        case .nothingChosen:
            return "Choose lists or add sites."
        case .tooManySites:
            return "A limit can cover at most \(PolicyLimits.maximumRulesPerChange) sites of its own."
        case .minutesOutOfRange:
            let bounds = budgetBounds
            return "Choose between \(bounds.lowest) and \(bounds.highest) a day."
        case .opensOutOfRange:
            let range = PolicyLimits.opensPerDay
            return "Choose between \(range.lowerBound) and \(range.upperBound) opens a day."
        case .openMinutesOutOfRange:
            let bounds = bounds(of: PolicyLimits.openMinutes)
            return "Each open lasts between \(bounds.lowest) and \(bounds.highest)."
        case .gapOutOfRange:
            let longest = DurationText.words(forDuration: Double(PolicyLimits.openGapMinutes.upperBound) * 60)
            return "The gap between opens can be at most \(longest)."
        }
    }

    /// `12 of 30 min`, or for an opens limit `2 of 5 opens`.
    public static func usage(of status: LimitStatus) -> String {
        guard let count = status.limit.definition.allowance.opensPerDay else {
            return "\(status.usedMinutes) of \(status.limit.definition.minutesPerDay) min"
        }
        return "\(status.opensUsed) of \(count) opens"
    }

    /// What the limit covers: `youtube.com`, `List · 8 sites share this limit`, or for lists
    /// plus sites `10 sites share this limit` (one site or one list alone is worded as above).
    public static func subject(of definition: LimitDefinition, in lists: [BlockList]) -> String {
        let subject = definition.subject
        if let rule = subject.soleRule {
            return rule.domain.name
        }
        let shared = sharing(subject.rules(in: lists).count)
        return subject.soleListID != nil ? "List · \(shared)" : shared
    }

    /// Under the limit editor's allowance, how the limit hands out its sites. For time a
    /// day: `Every site here counts against the same 30 minutes a day.` For opens a day: how
    /// an open starts, how long it lasts and when the next can start.
    public static func explainer(of definition: LimitDefinition) -> String {
        switch definition.allowance {
        case .timePerDay:
            let minutes = CountText.text(definition.minutesPerDay, one: "minute", other: "minutes")
            return "\(everySiteHere) counts against the same \(minutes) a day."
        case .opens(_, let minutesEach, let gapMinutes):
            let length = CountText.text(minutesEach, one: "minute", other: "minutes")
            let next = gapMinutes > 0
                ? "the next can start \(DurationText.words(forDuration: Double(gapMinutes) * 60)) after it ends."
                : "the next can start as soon as it ends."
            return "\(explainerSubject(of: definition)) stays blocked until you open it from its shield or from "
                + "Limits. Each open lasts \(length) on the clock; \(next)"
        }
    }

    /// What the opens explainer says stays blocked: the one site a limit names on its own
    /// (`x.com`), or else `Every site here`.
    ///
    /// Gotcha: not `subject(of:in:)`, whose `List · 8 sites share this limit` is a row's
    /// caption and does not read as the start of a sentence.
    private static func explainerSubject(of definition: LimitDefinition) -> String {
        definition.subject.soleRule?.domain.name ?? everySiteHere
    }

    private static let everySiteHere = "Every site here"

    private static func sharing(_ siteCount: Int) -> String {
        guard siteCount > 0 else {
            return "no sites yet"
        }
        return CountText.form(siteCount, one: "1 site has this limit", other: "\(siteCount) sites share this limit")
    }

    /// That an opens limit shares sites with others, and what comes of it: `x.com is also in X
    /// again, another opens limit. Each keeps the other blocked, so neither can open.`, or
    /// `… It opens only while both limits are open.` Up to two sites are named.
    public static func overlap(_ overlap: OpensOverlap, in context: WordingContext = .current) -> String {
        let shared = overlap.shared.map { shared in
            let count = shared.sites.count
            let sites = count > 2
                ? SiteCountText.text(count) : NamesText.joined(shared.sites.map(\.name), in: context)
            let verb = CountText.form(count, one: "is", other: "are")
            return "\(sites) \(verb) also in \(shared.otherName), another opens limit."
        }
        return (shared + [consequence(of: overlap)]).joined(separator: " ")
    }

    /// Gotcha: with one other limit, a limit that can never open means that neither can: that
    /// other is all that keeps it closed, so it is closed itself.
    private static func consequence(of overlap: OpensOverlap) -> String {
        guard overlap.shared.count == 1, let only = overlap.shared.first else {
            return overlap.canEverOpen
                ? "A shared site opens only while every limit on it is open."
                : "They keep each other blocked, so this limit cannot open."
        }
        guard overlap.canEverOpen else {
            return "Each keeps the other blocked, so neither can open."
        }
        let subject = CountText.form(only.sites.count, one: "It opens", other: "They open")
        return "\(subject) only while both limits are open."
    }

    /// What the limit is doing now: `12 min left today`, or that its sites are blocked. For
    /// an opens limit: `Open · 14 min left`, `Can open again at 15:31`, `Blocked until
    /// tomorrow` or `3 of 5 left`.
    public static func state(
        of status: LimitStatus, isUsageMeasured: Bool, in context: WordingContext = .current
    ) -> String {
        if status.isLiftedByPass {
            return PassText.liftedLimitStatus
        }
        if let count = status.limit.definition.allowance.opensPerDay {
            let left = "\(status.opensLeft) of \(count) left"
            switch OpenAvailability.of(status) {
            case .running(let until):
                return "Open · \(timeLeft(until: until, in: context)) left"
            case .noneLeft:
                return blockedUntilTomorrow
            case .waitingForGap(let until):
                return "Can open again at \(until.clockTime(in: context))"
            case .available, .notAnOpensLimit, .nothingToOpen, .blockedElsewhere:
                return left
            }
        }
        return blockedText(for: status, isUsageMeasured: isUsageMeasured) ?? "\(status.remainingMinutes) min left today"
    }

    /// The short form for the Now screen: `12 of 30 min`, or that its sites are blocked. For
    /// an opens limit: `Open · 14 min left · 3 of 5 left`, `Next open at 15:31`,
    /// `No opens left` or `3 of 5 opens left`.
    public static func brief(
        of status: LimitStatus, isUsageMeasured: Bool, in context: WordingContext = .current
    ) -> String {
        if status.isLiftedByPass {
            return "No limit today"
        }
        if let count = status.limit.definition.allowance.opensPerDay {
            let left = "\(status.opensLeft) of \(count)"
            switch OpenAvailability.of(status) {
            case .running(let until):
                return "Open · \(timeLeft(until: until, in: context)) left · \(left) left"
            case .noneLeft:
                return noOpensLeft
            case .waitingForGap(let until):
                return "Next open at \(until.clockTime(in: context))"
            case .available, .notAnOpensLimit, .nothingToOpen, .blockedElsewhere:
                return "\(left) opens left"
            }
        }
        return blockedText(for: status, isUsageMeasured: isUsageMeasured) ?? usage(of: status)
    }

    /// The same in the fewest words, for when the name beside it needs the room:
    /// `Used up` and `Blocked` in place of the two blocked wordings. For an opens limit:
    /// `Open · 14 min left`, `Next at 15:31`, `No opens left` or `3 of 5 left`.
    public static func briefest(
        of status: LimitStatus, isUsageMeasured: Bool, in context: WordingContext = .current
    ) -> String {
        if let count = status.limit.definition.allowance.opensPerDay {
            switch OpenAvailability.of(status) {
            case .running(let until):
                return "Open · \(timeLeft(until: until, in: context)) left"
            case .noneLeft:
                return noOpensLeft
            case .waitingForGap(let until):
                return "Next at \(until.clockTime(in: context))"
            case .available, .notAnOpensLimit, .nothingToOpen, .blockedElsewhere:
                return "\(status.opensLeft) of \(count) left"
            }
        }
        switch status.blockReason(isUsageMeasured: isUsageMeasured) {
        case .dailyLimit:
            return "Used up"
        case .usageUnmeasured:
            return "Blocked"
        case nil, .alwaysOn, .adultPreset, .session, .schedule, .sessionSite, .scheduleSite, .opensLimit:
            return usage(of: status)
        }
    }

    /// Gotcha: which of the two comes first is the daemon's rule (`LimitStatus.blockReason`):
    /// a used-up limit stays blocked when measuring comes back, so "for now" would promise
    /// too much. Time a day only: an opens limit is worded by `OpenAvailability`, never by
    /// whether usage is measured.
    private static func blockedText(for status: LimitStatus, isUsageMeasured: Bool) -> String? {
        switch status.blockReason(isUsageMeasured: isUsageMeasured) {
        case .dailyLimit:
            blockedUntilTomorrow
        case .usageUnmeasured:
            blockedForNow
        case nil, .alwaysOn, .adultPreset, .session, .schedule, .sessionSite, .scheduleSite, .opensLimit:
            nil
        }
    }

    /// `14 min`, from the context's moment to the end of the running open.
    private static func timeLeft(until end: Date, in context: WordingContext) -> String {
        DurationText.coarseLabel(forRemaining: end.timeIntervalSince(context.now))
    }

    /// A change to this limit that is waiting out the cooldown: `Rises to 45 min at 20:55`
    /// when that is today and `Rises to 45 min in 23 h` when it is not, the same for opens
    /// (`More opens at 20:55`, `More opens in 23 h`), `Deleted in 23 h`, or `Changes in 23 h`
    /// when it drops a list or a site, or switches between time and opens
    /// (`LimitDefinition.loosening(from:)`).
    public static func pending(
        _ pending: PendingChangeStatus, on limit: DailyLimit, in context: WordingContext = .current
    ) -> String {
        let wait = PendingText.wait(of: pending, in: context)
        switch pending.change {
        case .deleteLimit:
            return "Deleted in \(wait)"
        case .updateLimit(_, let definition):
            switch definition.loosening(from: limit.definition) {
            case .raisesMinutes:
                if let time = timeIfToday(of: pending, in: context) {
                    return "Rises to \(definition.minutesPerDay) min at \(time)"
                }
                return "Rises to \(definition.minutesPerDay) min in \(wait)"
            case .raisesOpens:
                if let time = timeIfToday(of: pending, in: context) {
                    return "More opens at \(time)"
                }
                return "More opens in \(wait)"
            case .dropsSites, .changesKind, nil:
                return "Changes in \(wait)"
            }
        default:
            return "Changes in \(wait)"
        }
    }

    /// `20:55`, or `nil` when that is not today.
    ///
    /// Gotcha: a time of day without a day reads as today's. With the usual cooldown of 24
    /// hours a raise lands tomorrow for almost all of its wait, at an hour that has
    /// already passed today, so the time is only said on the day it is true.
    private static func timeIfToday(of pending: PendingChangeStatus, in context: WordingContext) -> String? {
        let isToday = context.calendar.isDate(pending.takesEffectAt, inSameDayAs: context.now)
        return isToday ? pending.takesEffectAt.clockTime(in: context) : nil
    }
}
