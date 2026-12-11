import BastionCore
import Foundation

/// Something that happened to the state. Every call that changes `BlockingState` returns the
/// events it caused, so the daemon knows when to save, rewrite the hosts file or notify the
/// app without comparing whole states. The coordinator rewrites the hosts file only when a
/// call returns events.
public enum StateEvent: Sendable, Equatable {
    case sessionStarted(sessionID: UUID)
    case sessionEnded(sessionID: UUID)
    case sessionEarlyEndRequested(sessionID: UUID)
    case sessionEarlyEndCancelled(sessionID: UUID)
    /// A schedule's window opened or closed, or an edit made it open or closed right now.
    case scheduleStarted(scheduleID: UUID)
    case scheduleEnded(scheduleID: UUID)
    /// A change took effect, either at once or after its cooldown.
    case changeApplied(change: Change)
    case changeQueued(pendingChangeID: UUID)
    case changeCancelled(pendingChangeID: UUID)
    /// A queued change came due but had nothing left to act on (its list or rule was gone).
    case changeDropped(pendingChangeID: UUID)
    /// Today's budget of a daily limit was used up just now: its sites are blocked.
    case limitReached(limitID: UUID)
    /// An open started: its limit's sites are unblocked.
    case openStarted(limitID: UUID)
    /// An open's time ran out (or an edit ended it): its limit's sites are blocked again.
    case openEnded(limitID: UUID)
    /// Local midnight passed and the usage counted so far was cleared.
    case dailyUsageReset
    /// The app has been silent about usage for too long: limited sites are blocked.
    case usageMeasurementLost
    /// The app reports usage again: limited sites follow their budgets again.
    case usageMeasurementRestored
    /// An emergency pass was used on this target. A session pass also returns `sessionEnded`.
    case emergencyPassUsed(target: EmergencyPassTarget)
    /// What a pass lifted blocks again: the day ended, or the schedule's window closed.
    case passLiftEnded(target: EmergencyPassTarget)
}
