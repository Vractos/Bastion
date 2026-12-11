import Foundation

/// What an emergency pass is used on: a running session, a daily limit or a schedule whose
/// window is open. Every associated value is labelled: the labels are the keys on the wire.
public enum EmergencyPassTarget: Sendable, Codable, Hashable {
    /// Ends the session now, Normal or Locked.
    case session(sessionID: UUID)
    /// Lifts the limit for the rest of the usage day: it blocks nothing and counts nothing
    /// until the next daily reset.
    case limit(limitID: UUID)
    /// Lifts the schedule until its current window closes (or the next daily reset, if that
    /// comes first).
    case schedule(scheduleID: UUID)
}
