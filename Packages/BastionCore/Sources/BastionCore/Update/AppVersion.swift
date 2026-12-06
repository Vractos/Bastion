import Foundation

/// The version of a Bastion release, as `major.minor.patch` (semantic versioning without
/// pre-release or build parts). The app and the daemon carry the same one: it is set once for
/// the whole project (`MARKETING_VERSION`), and a release is tagged `v<version>`
/// (`UpdateSource`).
///
/// Gotcha: a missing part reads as zero, so `0.1` (how a bundle may write it) is `0.1.0` and
/// equal to it. `description` always writes all three parts, and release names are built from
/// that form only, so a release tagged `v0.1` is not a release of 0.1.0.
public struct AppVersion: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    /// More digits than any real version has; it also keeps every part far from `Int.max`.
    private static let maximumDigitsPerPart = 9

    /// Reads `1`, `0.1` or `0.1.0`. Anything else is `nil`: a sign, a space, a leading `v`,
    /// an empty part, a fourth part or a suffix such as `-beta`.
    public init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else {
            return nil
        }
        var numbers: [Int] = []
        for part in parts {
            // Gotcha: `Int("+1")` is 1, so the digits are checked first.
            guard (1...AppVersion.maximumDigitsPerPart).contains(part.count),
                  part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = Int(part)
            else {
                return nil
            }
            numbers.append(number)
        }
        while numbers.count < 3 {
            numbers.append(0)
        }
        major = numbers[0]
        minor = numbers[1]
        patch = numbers[2]
    }

    /// A version from its parts, for code that names one (the preview renderer's sample
    /// versions). A part below zero is read as zero, so every version can be written as text.
    public init(major: Int, minor: Int, patch: Int) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
    }

    /// All three parts, such as `0.1.0`.
    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }

    /// Travels as its text, such as `"0.1.0"`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let version = AppVersion(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a version")
        }
        self = version
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
