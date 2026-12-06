import BastionCore
import Foundation

/// A change that blocks less, waiting out the loosening cooldown. Created only by
/// `BlockingState`; it can be cancelled until `appliesAt`.
public struct PendingChange: Sendable, Codable, Equatable {
    public let id: UUID
    public let change: Change
    public let appliesAt: TrustedInstant
    /// When the change was asked for. For display only ("the change you asked for at 13:42"):
    /// nothing is decided by it. `nil` for a change saved before this was recorded, which a
    /// synthesised `Decodable` reads as missing because the property is optional.
    public let requestedAt: TrustedInstant?

    init(change: Change, appliesAt: TrustedInstant, requestedAt: TrustedInstant) {
        id = UUID()
        self.change = change
        self.appliesAt = appliesAt
        self.requestedAt = requestedAt
    }
}
