import BastionCore
import Foundation

/// When a queued change applies, as one line: `Takes effect tomorrow at 13:42 · in 23 h`.
public enum TakesEffectText {
    private static let daysFrom: Double = 48 * 60 * 60

    public static func text(for pending: PendingChangeStatus, in context: WordingContext = .current) -> String {
        let time = pending.takesEffectAt.clockTime(in: context)
        let wait = remaining(pending.remaining(at: context.now))
        switch day(of: pending.takesEffectAt, in: context) {
        case .today: return "Takes effect today at \(time) · in \(wait)"
        case .tomorrow: return "Takes effect tomorrow at \(time) · in \(wait)"
        case .on(let day): return "Takes effect on \(day) at \(time) · in \(wait)"
        }
    }

    /// The day a change applies, as the line names it. The line is written out whole for
    /// each, rather than a day dropped into one sentence. Also used for when a pass comes back.
    enum EffectDay {
        case today
        case tomorrow
        /// A weekday within a week (`Saturday`), then a date (`21 Nov`).
        case on(String)
    }

    static func day(of date: Date, in context: WordingContext) -> EffectDay {
        let calendar = context.calendar
        if calendar.isDate(date, inSameDayAs: context.now) {
            return .today
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: context.now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return .tomorrow
        }
        let daysAway = calendar.dateComponents([.day], from: calendar.startOfDay(for: context.now), to: date).day ?? 0
        // Gotcha: seven days away has today's weekday name, which would read as today.
        return daysAway < 7
            ? .on(date.formatted(context.dateStyle.weekday(.wide)))
            : .on(date.formatted(context.dateStyle.day().month(.abbreviated)))
    }

    /// The cooldown can be up to 30 days, and `in 720 h` says little: whole days from two up.
    private static func remaining(_ seconds: Double) -> String {
        seconds >= daysFrom
            ? "\(Int(seconds / Double(LocalDay.secondsPerDay))) d"
            : DurationText.coarseLabel(forRemaining: seconds)
    }
}
