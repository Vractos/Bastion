import Foundation

/// The strict reading both `bastion://` links share (`OpenLink`, `IntegrationLink`): one of
/// `OpenLink.schemes`, exactly this host, no path, user, password, port or fragment, and a
/// query of exactly one identifier (a UUID) and one `token` (an `OpenToken`).
///
/// Gotcha: any page can make up such a link, so nothing looser is ever accepted.
enum StrictLink {
    static let tokenKey = "token"

    static func parse(_ url: URL, host: String, idKey: String) -> (id: UUID, token: OpenToken)? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), OpenLink.schemes.contains(scheme),
              components.host?.lowercased() == host,
              components.path.isEmpty || components.path == "/",
              components.user == nil, components.password == nil, components.port == nil,
              components.fragment == nil,
              let items = components.queryItems, items.count == 2
        else {
            return nil
        }
        let ids = items.filter { $0.name == idKey }
        let tokens = items.filter { $0.name == tokenKey }
        guard ids.count == 1, tokens.count == 1,
              let idText = ids.first?.value, let id = UUID(uuidString: idText),
              let tokenText = tokens.first?.value, let token = OpenToken(text: tokenText)
        else {
            return nil
        }
        return (id, token)
    }
}
