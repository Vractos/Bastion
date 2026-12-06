import BastionCore
import Foundation

/// A change waiting out the cooldown, in the short form a row shows beside what it is
/// about: `Removed in 23 h`. Limits and schedules word their own (`LimitText.pending`,
/// `ScheduleText.pending`), from the same wait.
public enum PendingText {
    /// The wait alone, rounded coarsely: `23 h`, `14 min`.
    public static func wait(of pending: PendingChangeStatus, in context: WordingContext = .current) -> String {
        DurationText.coarseLabel(forRemaining: pending.remaining(at: context.now))
    }

    /// A site waiting to leave its list: `Removed in 23 h`.
    public static func siteRemoval(_ pending: PendingChangeStatus, in context: WordingContext = .current) -> String {
        "Removed in \(wait(of: pending, in: context))"
    }

    /// The open list waiting to be deleted: `List deleted in 23 h`.
    public static func listDeletion(_ pending: PendingChangeStatus, in context: WordingContext = .current) -> String {
        "List deleted in \(wait(of: pending, in: context))"
    }

    /// The same for a row in the column of lists, where the wait stands alone and this is
    /// what VoiceOver reads: `Deleted in 23 h`.
    public static func spokenListDeletion(
        _ pending: PendingChangeStatus, in context: WordingContext = .current
    ) -> String {
        "Deleted in \(wait(of: pending, in: context))"
    }

    /// The Adult content preset waiting to switch off: `Off in 23 h`.
    public static func adultPresetSwitchOff(
        _ pending: PendingChangeStatus, in context: WordingContext = .current
    ) -> String {
        "Off in \(wait(of: pending, in: context))"
    }
}
