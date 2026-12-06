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
    public static let tokenKey = "token"
    /// Must match Support/Bastion-Info.plist (`CFBundleURLSchemes`).
    public static let schemes: Set<String> = ["bastion", "bastion-dev"]

    public let limitID: UUID
    public let token: OpenToken

    /// The link, or `nil` for anything that is not exactly an open link: another scheme or
    /// host, a path, a user, password, port or fragment, or a query other than one `limit`
    /// (a UUID) and one `token` (an `OpenToken`).
    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), OpenLink.schemes.contains(scheme),
              components.host?.lowercased() == OpenLink.host,
              components.path.isEmpty || components.path == "/",
              components.user == nil, components.password == nil, components.port == nil,
              components.fragment == nil,
              let items = components.queryItems, items.count == 2
        else {
            return nil
        }
        let limits = items.filter { $0.name == OpenLink.limitKey }
        let tokens = items.filter { $0.name == OpenLink.tokenKey }
        guard limits.count == 1, tokens.count == 1,
              let limitText = limits.first?.value, let limitID = UUID(uuidString: limitText),
              let tokenText = tokens.first?.value, let token = OpenToken(text: tokenText)
        else {
            return nil
        }
        self.limitID = limitID
        self.token = token
    }
}
