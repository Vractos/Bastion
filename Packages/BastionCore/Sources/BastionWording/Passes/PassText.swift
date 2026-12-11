import BastionCore
import Foundation

/// The words for emergency passes: how many are left, what a pass would do to each target,
/// and how a lifted limit reads.
public enum PassText {
    /// The line under "Passes a week": `1 of 1 left this week`, or when none is left, when the
    /// next one comes back: `None left · one comes back Tuesday at 14:05`. `Off` while off.
    public static func left(_ passes: EmergencyPassStatus, in context: WordingContext = .current) -> String {
        guard passes.isOn else {
            return "Off"
        }
        guard passes.left == 0, let back = passes.nextBackTime else {
            return "\(passes.left) of \(passes.perWeek) left this week"
        }
        let time = back.clockTime(in: context)
        return switch TakesEffectText.day(of: back, in: context) {
        case .today: "None left · one comes back today at \(time)"
        case .tomorrow: "None left · one comes back tomorrow at \(time)"
        case .on(let day): "None left · one comes back on \(day) at \(time)"
        }
    }

    /// The sheet's lede: `1 of 1 left this week. A pass comes back 7 days after it’s used.`
    public static func sheetLede(_ passes: EmergencyPassStatus) -> String {
        let recharge = DurationText.words(forDuration: PolicyLimits.emergencyPassRecharge)
        return "\(passes.left) of \(passes.perWeek) left this week. A pass comes back \(recharge) after it’s used."
    }

    /// The session's row in the pass sheet: `Locked session`, `Session`.
    public static func sessionTitle(_ strictness: SessionStrictness) -> String {
        strictness == .locked ? "Locked session" : "Session"
    }

    /// What the session's row says it does now: `Ends at 15:32`.
    public static func sessionDetail(endingAt end: Date, in context: WordingContext = .current) -> String {
        "Ends at \(end.clockTime(in: context))"
    }

    /// What a pass does to the running session: `Ends now, 38 minutes early.`
    public static func sessionEffect(endingAt end: Date, in context: WordingContext = .current) -> String {
        let minutes = Int((end.timeIntervalSince(context.now) / 60).rounded(.up))
        guard minutes > 0 else {
            return "Ends now."
        }
        return "Ends now, \(CountText.text(minutes, one: "minute", other: "minutes")) early."
    }

    /// What a pass does to a limit.
    public static let limitEffect = "No limit for the rest of today. It counts again from tomorrow."

    /// What a pass does to an open schedule: `Off until this window ends at 18:00. It blocks
    /// again next time.`
    public static func scheduleEffect(of definition: ScheduleDefinition, in context: WordingContext = .current) -> String {
        let end = ScheduleText.time(atMinute: definition.endMinute, in: context)
        return "Off until this window ends at \(end). It blocks again next time."
    }

    /// The status of a limit that a pass lifted, on its Limits row.
    public static let liftedLimitStatus = "Pass · no limit today"
}
