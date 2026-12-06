import Foundation

/// The app's one-time tokens for opens shields, one per opens limit, kept only in memory.
/// Every shield of a limit carries the same token until an open of it is accepted; then the
/// next shield gets a new one. A refusal leaves the token valid. A page that reads a shield's
/// address can therefore start at most one open, and only one the daemon allows anyway.
public struct OpenTokenBook: Sendable {
    private var tokens: [UUID: OpenToken] = [:]
    /// The limits whose start waits for the daemon's answer.
    private var starting: Set<UUID> = []

    public init() {}

    /// The token the limit's shields carry now, minted on first use.
    public mutating func token(
        for limitID: UUID, using generator: inout some RandomNumberGenerator
    ) -> OpenToken {
        if let token = tokens[limitID] {
            return token
        }
        let token = OpenToken.random(using: &generator)
        tokens[limitID] = token
        return token
    }

    /// What to do with a link that arrived.
    public mutating func claim(_ link: OpenLink) -> OpenLinkClaim {
        guard let token = tokens[link.limitID], token == link.token else {
            return .unknownToken
        }
        guard !starting.contains(link.limitID) else {
            return .alreadyStarting
        }
        starting.insert(link.limitID)
        return .start(limitID: link.limitID)
    }

    /// After the daemon answered the start a claim led to: accepted spends the token; refused
    /// gives the claim back with the token still valid.
    public mutating func finish(_ limitID: UUID, accepted: Bool) {
        starting.remove(limitID)
        if accepted {
            tokens[limitID] = nil
        }
    }

    /// Forgets the tokens of limits that are gone or are no longer opens limits.
    public mutating func keepOnly(_ limitIDs: Set<UUID>) {
        tokens = tokens.filter { limitIDs.contains($0.key) }
        starting.formIntersection(limitIDs)
    }
}
