import Foundation

/// The one-time token the app puts on an opens shield, and that the shield's `bastion://`
/// link hands back (`OpenLink`). The app keeps it only in memory (`OpenTokenBook`); the
/// daemon never sees it.
///
/// Must match the token pattern in Bastion/Shield/shield.html: exactly 32 characters of
/// `0-9a-f`.
public struct OpenToken: Sendable, Hashable {
    /// The token as 32 lowercase hexadecimal characters.
    public let text: String

    /// How many characters a token has: 16 bytes written as hex.
    private static let length = 32
    private static let byteCount = 16
    private static let digits = Set("0123456789abcdef")

    /// A token from its text, or `nil` unless it is exactly 32 characters of `0-9a-f`
    /// (upper case is refused, so a token has one spelling).
    public init?(text: String) {
        guard text.count == OpenToken.length, text.allSatisfy({ OpenToken.digits.contains($0) }) else {
            return nil
        }
        self.text = text
    }

    private init(validText: String) {
        text = validText
    }

    /// A new token: 16 random bytes as lowercase hex.
    public static func random(using generator: inout some RandomNumberGenerator) -> OpenToken {
        var text = ""
        for _ in 0..<byteCount {
            let byte = UInt8.random(in: UInt8.min...UInt8.max, using: &generator)
            let hex = String(byte, radix: 16)
            text += hex.count == 1 ? "0\(hex)" : hex
        }
        return OpenToken(validText: text)
    }
}
