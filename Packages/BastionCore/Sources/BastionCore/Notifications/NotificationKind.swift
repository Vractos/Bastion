/// The kinds of banner the app can post, one switch each in Settings. Their wording lives in
/// the app.
///
/// There is deliberately no kind for a schedule's hours ending: a schedule comes back every
/// week, and a banner each time would only be noise.
///
/// The raw values are what the app saves its switches under, so they must not be renamed.
public enum NotificationKind: String, CaseIterable, Codable, Sendable {
    /// "A focus session ends", also when it was ended early.
    case sessionEnded
    /// "5 minutes left on a limit, or an open ends soon": once a day per time limit, and
    /// once per open of an opens limit (`NotificationEvent.openEnding`).
    case limitAlmostUsed
    /// "A daily limit is used up".
    case limitUsedUp
    /// "A waiting change takes effect".
    case changeTookEffect
    /// "An emergency pass comes back", a week after it was used.
    case passBack

    /// Whether the switch is on in a fresh install. "Used up" and "a pass comes back" start
    /// off: a pass is kept out of the way on purpose.
    public var isOnByDefault: Bool {
        switch self {
        case .sessionEnded, .limitAlmostUsed, .changeTookEffect:
            true
        case .limitUsedUp, .passBack:
            false
        }
    }
}
