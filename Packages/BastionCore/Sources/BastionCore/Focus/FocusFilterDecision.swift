import Foundation

/// What Bastion does when a macOS Focus with Bastion's Focus filter turns on or off
/// (`SetFocusFilterIntent`). The filter names a preset; the system calls it with the preset
/// when the Focus turns on and with none when it turns off.
public enum FocusFilterDecision: Sendable, Equatable {
    /// Start the preset's session.
    case start(presetID: UUID)
    /// Ask the running session to end, after the usual end-early wait.
    case requestEnd
    case nothing

    /// - Parameters:
    ///   - presetID: the filter's preset; `nil` when the Focus turned off.
    ///   - session: the session running now.
    ///   - mark: which preset started the most recent preset session.
    public static func decide(presetID: UUID?, session: SessionStatus?, mark: PresetSessionMark?) -> Self {
        guard let presetID else {
            // Off: only a Normal session this Focus started, and only by asking. Blocking less
            // still waits; a Locked session runs to its end.
            guard let session, let mark, mark.sessionID == session.id, mark.startedByFocus,
                  session.strictness == .normal, !session.isEndingEarly
            else {
                return .nothing
            }
            return .requestEnd
        }
        // On: never over a running session, whichever it is.
        return session == nil ? .start(presetID: presetID) : .nothing
    }
}
