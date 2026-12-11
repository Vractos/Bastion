import Foundation

/// Which preset started the session that runs, and how. The snapshot does not carry it: the
/// daemon knows sessions, not presets. The app writes it down when it starts a preset, for
/// the Now header, macOS Focus and integrations.
public struct PresetSessionMark: Codable, Sendable, Equatable {
    public let sessionID: UUID
    public let presetID: UUID
    /// The preset's macOS Focus turned on and started it (`SetFocusFilterIntent`), so Bastion
    /// does not turn that Focus on again.
    public let startedByFocus: Bool

    public init(sessionID: UUID, presetID: UUID, startedByFocus: Bool) {
        self.sessionID = sessionID
        self.presetID = presetID
        self.startedByFocus = startedByFocus
    }
}
