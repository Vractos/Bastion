import Foundation

/// The bounds on everything the user can set. One place, so the daemon's validation and the
/// app's pickers cannot disagree.
///
/// Gotcha: these exist because an unbounded value is a trap, not a feature. An infinite
/// cooldown could never be undone, a seconds/minutes mix-up on a Locked session would be
/// permanent, and a state file that grew without limit could one day fail to load.
public enum PolicyLimits {
    public static let sessionDuration: ClosedRange<TimeInterval> = 60...(24 * 60 * 60)

    public static let endEarlyWait: ClosedRange<TimeInterval> = 0...(24 * 60 * 60)
    public static let defaultEndEarlyWait: TimeInterval = 10 * 60

    public static let looseningCooldown: ClosedRange<TimeInterval> = 0...(30 * 24 * 60 * 60)
    public static let defaultLooseningCooldown: TimeInterval = 24 * 60 * 60

    /// The longest name of a list, a schedule or a limit (`nameProblem(of:)`). Counted in
    /// UTF-8 bytes, not characters: one "character" can carry any number of combining marks.
    public static let maximumNameBytes = 120
    public static let maximumLists = 100
    public static let maximumRulesPerList = 2_000
    /// The most rules one change can carry (`addListWithRules`, `addRules`). Gotcha: this is
    /// what keeps the largest request under `DaemonService.maximumRequestBytes`, even with
    /// the longest domain names; a starter or a suggested site needs a handful. It also caps
    /// the sites of its own of one session, schedule or daily limit, which keeps those
    /// requests under the cap too.
    public static let maximumRulesPerChange = 100
    public static let maximumSchedules = 50

    /// The budget of a daily limit, in minutes. The top is a whole day: a limit that can
    /// never be used up.
    public static let dailyLimitMinutes: ClosedRange<Int> = 1...(24 * 60)
    /// How many opens a day an opens limit can hand out.
    public static let opensPerDay: ClosedRange<Int> = 1...50
    /// How long one open lasts, in minutes.
    public static let openMinutes: ClosedRange<Int> = 1...240
    /// The gap after an open before the next can start, in minutes. 0: the next open may
    /// start as soon as one ends.
    public static let openGapMinutes: ClosedRange<Int> = 0...(24 * 60)
    public static let maximumLimits = 50
    /// How long the app may stay silent about usage before limited sites are blocked, in
    /// seconds. Gotcha: well above the app's one-second rhythm, for the same reason as the
    /// daemon's allowance before it restarts the app: one late report must not block sites.
    /// A report that the app cannot see for a moment (`UsageMeasurement.interrupted`) counts
    /// as silence. It does not cover a browser the app cannot read: while one is in front
    /// the report says usage is unmeasurable, and limited sites are blocked at once
    /// (`UsageMeasurement.unmeasurable`).
    public static let usageSilenceBeforeBlocking: TimeInterval = 10
    /// The most time one usage report can add to a limit, in seconds: the whole allowance.
    /// Gotcha: it must not be shorter than the allowance, which would leave seconds that are
    /// neither charged nor blocked; an app frozen in a nine-second rhythm would then cost half.
    public static let longestCreditedUsageGap: TimeInterval = usageSilenceBeforeBlocking
    /// The longest gap between two of the daemon's own updates that still counts as "it
    /// was running", in seconds. A longer one means sleep or a restart, not silence.
    public static let longestGapWhileDaemonRuns: TimeInterval = 5
    /// The least trusted time between two daily resets, in seconds. It is what keeps a date
    /// set forward from handing out a fresh budget each time. Gotcha: under 23 hours, the
    /// length of the day on which summer time starts, so a midnight at home is never held
    /// back. Only after a flight east across more than four time zones does one reset come
    /// a few hours late.
    public static let shortestUsageDay: TimeInterval = 20 * 60 * 60
    /// Emergency passes a week. 0, the default, means passes are off.
    public static let emergencyPassesPerWeek: ClosedRange<Int> = 0...3
    /// How long after its use a pass comes back, on the trusted clock.
    public static let emergencyPassRecharge: TimeInterval = 7 * 24 * 60 * 60

    /// The form a name (of a list, a schedule or a limit) is checked and stored in.
    public static func trimmedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What is wrong with a name once it is trimmed, or `nil` when it can be saved.
    public static func nameProblem(of name: String) -> NameProblem? {
        let trimmed = trimmedName(name)
        if trimmed.isEmpty {
            return .missing
        }
        return trimmed.utf8.count > maximumNameBytes ? .tooLong : nil
    }

    /// Throws `.invalidDuration` unless `seconds` lies in `range`. Infinity and NaN are never
    /// inside a range with finite bounds, so they are refused too.
    public static func validate(_ seconds: TimeInterval, in range: ClosedRange<TimeInterval>) throws(PolicyError) {
        guard range.contains(seconds) else {
            throw .invalidDuration
        }
    }
}
