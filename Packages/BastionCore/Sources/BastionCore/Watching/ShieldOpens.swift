import Foundation

/// What an opens shield says about its limit: whether an open can start, how many are left
/// of how many, how long each lasts and how long the gap between them is, and the link its
/// button follows (`OpenLink`).
public struct ShieldOpens: Sendable, Equatable {
    public let limitID: UUID
    /// The same rule the daemon refuses a start by (`OpenAvailability`).
    public let availability: OpenAvailability
    public let opensLeft: Int
    /// Opens a day.
    public let count: Int
    public let minutesEach: Int
    /// The minutes between the end of one open and the start of the next.
    public let gapMinutes: Int
    /// The limit's current one-time token (`OpenTokenBook`); without it the shield has no
    /// button.
    public let token: OpenToken?
    /// The scheme the button's link uses (one of `OpenLink.schemes`).
    public let linkScheme: String

    public init(
        limitID: UUID, availability: OpenAvailability, opensLeft: Int, count: Int, minutesEach: Int,
        gapMinutes: Int, token: OpenToken?, linkScheme: String
    ) {
        self.limitID = limitID
        self.availability = availability
        self.opensLeft = opensLeft
        self.count = count
        self.minutesEach = minutesEach
        self.gapMinutes = gapMinutes
        self.token = token
        self.linkScheme = linkScheme
    }
}
