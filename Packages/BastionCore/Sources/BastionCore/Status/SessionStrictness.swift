/// How firmly a focus session holds, chosen when it starts and fixed for its whole length.
public enum SessionStrictness: String, Sendable, Codable, CaseIterable {
    /// Can be ended early, after a wait.
    case normal
    /// Cannot be ended before the timer runs out.
    case locked
}
