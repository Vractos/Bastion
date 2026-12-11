import Foundation

/// The link an opens shield's button follows to ask the app for an open:
/// `bastion://open?limit=<UUID>&token=<32 hex>`.
///
/// Must match Bastion/Shield/shield.html, which builds the link from the shield's address
/// (`limit`, `token`, `scheme`), and Support/Bastion-Info.plist, which registers the
/// schemes. Debug builds use `bastion-dev`, so they never take the installed app's links.
///
/// Gotcha: any page can make up such a link, so it is parsed strictly and only ever leads
/// to a claim in the `OpenTokenBook`, which knows whether the token is one the app gave out.
public struct OpenLink: Sendable, Equatable {
    /// Must match Bastion/Shield/shield.html.
    public static let host = "open"
    /// Must match Bastion/Shield/shield.html.
    public static let limitKey = "limit"
    /// Must match Bastion/Shield/shield.html.
    public static let tokenKey = StrictLink.tokenKey
    /// Must match Support/Bastion-Info.plist (`CFBundleURLSchemes`).
    public static let schemes: Set<String> = ["bastion", "bastion-dev"]

    public let limitID: UUID
    public let token: OpenToken

    /// The link, or `nil` for anything that is not exactly an open link: another scheme or
    /// host, a path, a user, password, port or fragment, or a query other than one `limit`
    /// (a UUID) and one `token` (an `OpenToken`).
    public init?(url: URL) {
        guard let (limitID, token) = StrictLink.parse(url, host: OpenLink.host, idKey: OpenLink.limitKey) else {
            return nil
        }
        self.limitID = limitID
        self.token = token
    }
}
