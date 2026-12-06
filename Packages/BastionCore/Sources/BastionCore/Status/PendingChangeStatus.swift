import Foundation

/// A loosening change that is waiting out its cooldown, as the app shows it.
///
/// Gotcha: no time left in here, for the reason given in `SessionStatus`. The app counts
/// down from `takesEffectAt` (`remaining(at:)`).
public struct PendingChangeStatus: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let change: Change
    public let takesEffectAt: Date
    /// When the change was asked for, as a wall time, for display only. `nil` for a change
    /// the daemon saved before it recorded this: the property is optional, so the
    /// synthesised `Decodable` reads a missing key as `nil`.
    public let requestedAt: Date?

    public init(id: UUID, change: Change, takesEffectAt: Date, requestedAt: Date? = nil) {
        self.id = id
        self.change = change
        self.takesEffectAt = takesEffectAt
        self.requestedAt = requestedAt
    }

    /// The time left at `now`, a moment on the wall clock; never below zero.
    public func remaining(at now: Date) -> TimeInterval {
        max(0, takesEffectAt.timeIntervalSince(now))
    }

    /// The change waiting in `changes` about this thing, if any. Only changes that block
    /// less are ever queued, so for a site this is its removal, for the preset its switch-off.
    public static func waiting(about target: ChangeTarget, in changes: [PendingChangeStatus]) -> PendingChangeStatus? {
        changes.first { $0.change.target == target }
    }

    /// `changes` with the wall times of the same change in `previous` where they only
    /// differ by the daemon working them out again (`WallTimeJitter`).
    public static func steadied(
        _ changes: [PendingChangeStatus], after previous: [PendingChangeStatus]
    ) -> [PendingChangeStatus] {
        guard !previous.isEmpty else {
            return changes
        }
        let previousByID = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return changes.map { $0.steadied(after: previousByID[$0.id]) }
    }

    private func steadied(after previous: PendingChangeStatus?) -> PendingChangeStatus {
        guard let previous else {
            return self
        }
        return PendingChangeStatus(
            id: id,
            change: change,
            takesEffectAt: WallTimeJitter.steadied(takesEffectAt, after: previous.takesEffectAt),
            requestedAt: requestedAt.map { WallTimeJitter.steadied($0, after: previous.requestedAt) }
        )
    }
}
