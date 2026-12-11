import Foundation

/// What Bastion turned on in macOS Focus, kept between snapshots and across launches, so the
/// Focus is turned off once its session is over even after a restart.
public struct FocusSyncState: Codable, Sendable, Equatable {
    /// A Focus Bastion turned on, and the session it was for.
    public struct TurnedOn: Codable, Sendable, Equatable {
        public let sessionID: UUID
        public let focusName: String

        public init(sessionID: UUID, focusName: String) {
            self.sessionID = sessionID
            self.focusName = focusName
        }
    }

    public var turnedOn: TurnedOn?

    public init(turnedOn: TurnedOn? = nil) {
        self.turnedOn = turnedOn
    }
}
