import Foundation

/// The link a local integration (the Raycast extension) opens to start a saved preset:
/// `bastion://start?preset=<UUID>&token=<32 hex>`. App only.
///
/// Must match Integrations/Raycast/src/link.ts, which builds it.
///
/// Gotcha: any page can make up such a link, so it is parsed strictly, and it starts
/// something only with the token in the integration's folder, which only the person's own
/// processes can read. Even then it starts only a preset the person saved, as saved: never
/// lists, sites, a length or a strictness of its own.
public struct IntegrationLink: Sendable, Equatable {
    public static let host = "start"
    public static let presetKey = "preset"
    public static let tokenKey = StrictLink.tokenKey

    public let presetID: UUID
    public let token: OpenToken

    /// The link, or `nil` for anything that is not exactly a start link (the same strictness
    /// as `OpenLink`).
    public init?(url: URL) {
        guard let (presetID, token) = StrictLink.parse(url, host: IntegrationLink.host, idKey: IntegrationLink.presetKey)
        else {
            return nil
        }
        self.presetID = presetID
        self.token = token
    }

    /// Whether the link carries `expected`, compared in constant time.
    public func carries(_ expected: OpenToken) -> Bool {
        let given = Array(token.text.utf8)
        let wanted = Array(expected.text.utf8)
        guard given.count == wanted.count else {
            return false
        }
        return zip(given, wanted).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
