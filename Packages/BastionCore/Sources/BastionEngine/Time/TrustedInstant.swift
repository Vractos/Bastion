import Foundation

/// A point on the `TrustedClock`: seconds of trusted time since the state was created.
/// Deadlines are stored as instants, so they never change once set.
public struct TrustedInstant: Sendable, Codable, Equatable, Comparable {
    public let seconds: TimeInterval

    public static func < (earlier: TrustedInstant, later: TrustedInstant) -> Bool {
        earlier.seconds < later.seconds
    }

    func adding(_ duration: TimeInterval) -> TrustedInstant {
        TrustedInstant(seconds: seconds + duration)
    }
}
