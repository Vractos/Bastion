import Foundation

/// Keeps a wall time the app already has when the daemon sends the same one again.
///
/// Gotcha: the daemon works every wall time out again for each status, from its trusted
/// clock and the wall clock it has just read (`TrustedClock.wallTime(of:)`). The two clocks
/// are read a moment apart, and the wall clock is slewed while the trusted one is not, so the
/// same deadline differs in its last decimals from one status to the next. A view that takes
/// such a time would be redrawn every second, though nothing it shows changed. Keeping the
/// earlier value lets the status compare equal.
public enum WallTimeJitter {
    /// Far above the jitter (under a millisecond from one status to the next) and far
    /// below what can be seen: countdowns are drawn in whole seconds. A wall clock set by hand
    /// moves every time by more, so the new times are taken at once.
    public static let tolerance: TimeInterval = 0.1

    /// `previous` while `date` lies within `tolerance` of it, otherwise `date`.
    ///
    /// Gotcha: compared with the value kept, not with the one sent before it, so a slow
    /// drift is taken once it adds up to the tolerance, not left to grow.
    public static func steadied(_ date: Date, after previous: Date?) -> Date {
        guard let previous, abs(date.timeIntervalSince(previous)) < tolerance else {
            return date
        }
        return previous
    }
}
