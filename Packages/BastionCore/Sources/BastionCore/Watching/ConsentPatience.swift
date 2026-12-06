/// How long each browser's consent has stayed unanswered for no reason Bastion can name, so
/// the tab watcher says so instead of leaving the browser unread without a word.
///
/// Gotcha: the first look at a browser always waits a moment for the first check, and one
/// still starting can answer "not running" a few times. Neither is worth a message, so one
/// is due only after `length`.
///
/// Timed on the suspending clock: hours asleep are not hours of waiting.
public struct ConsentPatience: Sendable {
    /// How long macOS may take before the browser's problem is named.
    public static let length = Duration.seconds(5)

    /// When each browser's wait began.
    private var waits: [String: SuspendingClock.Instant] = [:]

    public init() {}

    /// The browser still waits for an answer, with nothing else to say about it. `true` once
    /// it has waited for `length`; the first call starts the wait.
    public mutating func hasRunOut(for browser: String, now: SuspendingClock.Instant) -> Bool {
        guard let start = waits[browser] else {
            waits[browser] = now
            return false
        }
        return now - start >= ConsentPatience.length
    }

    /// The browser waits no more, or for a reason that is known: the next wait starts afresh.
    public mutating func reset(for browser: String) {
        waits[browser] = nil
    }
}
