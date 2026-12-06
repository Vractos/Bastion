import Foundation

/// What the app does with a `bastion://open` link that arrived (`OpenTokenBook.claim(_:)`).
public enum OpenLinkClaim: Sendable, Equatable {
    /// Ask the daemon to start an open of this limit. The daemon still decides whether one
    /// can start (`OpenAvailability`); the token only says the link came from a shield the
    /// app made.
    case start(limitID: UUID)
    /// The token is not the limit's current one: a stale shield from before an app restart
    /// (or from before an open of the limit was accepted), or a page that made the link up.
    case unknownToken
    /// A start for this limit is already waiting for the daemon's answer, so a second click
    /// (or a second shield of the same limit) starts nothing more.
    case alreadyStarting
}
