import Foundation

/// Decides, from each snapshot, when Bastion turns a preset's macOS Focus on or off. Pure, so
/// every rule is tested here; the app runs the actions it returns.
///
/// - A session started from a preset with a Focus turns that Focus on, once.
/// - When that session is over (on time, ended early, by a pass, or replaced), the Focus is
///   turned off, once.
/// - A session the Focus itself started (`PresetSessionMark.startedByFocus`) is left alone:
///   the Focus is on already, and the person turns it off. This is what keeps the two ways
///   from feeding each other.
public enum FocusSyncDecider {
    /// - Parameters:
    ///   - runningSessionID: the session running now, or `nil`.
    ///   - mark: which preset started the most recent preset session.
    ///   - focusName: the Focus of the preset `mark` names, if it has one, trimmed as
    ///     `SessionPresetBook` saves it.
    public static func decide(
        _ state: FocusSyncState, runningSessionID: UUID?, mark: PresetSessionMark?, focusName: String?
    ) -> (actions: [FocusAction], state: FocusSyncState) {
        var actions: [FocusAction] = []
        var state = state
        if let turnedOn = state.turnedOn, turnedOn.sessionID != runningSessionID {
            actions.append(.turnOff(focusName: turnedOn.focusName))
            state.turnedOn = nil
        }
        if state.turnedOn == nil, let runningSessionID, let mark, mark.sessionID == runningSessionID,
           !mark.startedByFocus, let focusName, !focusName.isEmpty
        {
            actions.append(.turnOn(focusName: focusName))
            state.turnedOn = .init(sessionID: runningSessionID, focusName: focusName)
        }
        return (actions, state)
    }
}
