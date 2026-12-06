import Foundation

/// A validated, normalised DNS host name such as `youtube.com`.
///
/// Every `Domain` is lowercase ASCII with at least two labels, so it is always safe to write
/// into `/etc/hosts`: it cannot contain spaces, newlines or comment characters.
/// Internationalised names are stored in their ASCII (`xn--`) form.
public struct Domain: Hashable, Sendable, CustomStringConvertible {
    public let name: String

    /// Accepts what a person types or pastes: `YouTube.com`, `youtube.com/`, or a whole
    /// address like `https://www.youtube.com/watch?v=1`. Internationalised names are converted
    /// to their ASCII form.
    public init?(userInput: String) {
        let trimmed = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = Domain.hasScheme(trimmed) ? trimmed : "https://" + trimmed
        guard let host = URLComponents(string: address)?.encodedHost else {
            return nil
        }
        self.init(host: host)
    }

    /// Accepts a bare ASCII host name, in any letter case, with or without a trailing dot.
    public init?(host: String) {
        var candidate = host.lowercased()
        if candidate.hasSuffix(".") {
            candidate.removeLast()
        }
        guard Domain.isValidHostName(candidate) else {
            return nil
        }
        name = candidate
    }

    /// The host of a page address as a browser reports it. Returns `nil` for anything that is
    /// not a web page (`file:`, `about:`, `chrome:` and similar), which is never blocked.
    ///
    /// Gotcha: `URLComponents.host` returns the Unicode form of an internationalised name even
    /// when the address was given in `xn--` form. `encodedHost` returns the ASCII form, which
    /// is the one rules are stored in.
    public init?(pageURL: String) {
        guard let components = URLComponents(string: pageURL), components.isWebPage,
              let host = components.encodedHost
        else {
            return nil
        }
        self.init(host: host)
    }

    public var description: String { name }

    /// This domain and its `www.` form: what people consider "the same site".
    public var siteNames: [Domain] {
        guard let withWWW = addingWWWPrefix else {
            return [self]
        }
        return [self, withWWW]
    }

    /// This name and each parent with at least two labels, most specific first:
    /// `a.b.example.com` → `a.b.example.com`, `b.example.com`, `example.com`.
    public var selfAndParents: [String] {
        var names: [String] = []
        var remainder = Substring(name)
        while let dot = remainder.firstIndex(of: ".") {
            names.append(String(remainder))
            remainder = remainder[remainder.index(after: dot)...]
        }
        return names
    }

    /// This domain without any leading `www.` labels. Stops when nothing valid would be left
    /// (`www.com` stays `www.com`).
    ///
    /// Gotcha: it strips repeatedly, so the result has nothing left to strip. If it removed
    /// only one `www.`, a rule on `www.www.x.com` would change again when it is saved and
    /// loaded, and the state on disk would differ from the state in memory.
    public var withoutWWWPrefix: Domain {
        var stripped = self
        while stripped.name.hasPrefix(Domain.wwwPrefix),
              let shorter = Domain(host: String(stripped.name.dropFirst(Domain.wwwPrefix.count))) {
            stripped = shorter
        }
        return stripped
    }

    // MARK: - www

    private static let wwwPrefix = "www."

    /// The `www.` form of this domain, or `nil` when it already has one or would be too long.
    private var addingWWWPrefix: Domain? {
        name.hasPrefix(Domain.wwwPrefix) ? nil : Domain(host: Domain.wwwPrefix + name)
    }

    // MARK: - Validation

    /// `true` when the text starts with `scheme://`. A `://` later on, as in
    /// `example.com/?next=https://x.com`, does not count.
    private static func hasScheme(_ address: String) -> Bool {
        guard let separator = address.range(of: "://") else {
            return false
        }
        let scheme = address[..<separator.lowerBound]
        return !scheme.isEmpty && scheme.utf8.allSatisfy { isASCIILetter($0) || isASCIIDigit($0) }
    }

    private static func isValidHostName(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 253 else {
            return false
        }
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy(isValidLabel), let topLevel = labels.last else {
            return false
        }
        // An all-numeric last label means an IP address (or nonsense), not a domain. Blocking
        // an IP through the hosts file does nothing, so refuse it up front.
        return topLevel.utf8.contains(where: isASCIILetter)
    }

    private static func isValidLabel(_ label: Substring) -> Bool {
        guard (1...63).contains(label.utf8.count), label.first != "-", label.last != "-" else {
            return false
        }
        return label.utf8.allSatisfy { isASCIILetter($0) || isASCIIDigit($0) || $0 == UInt8(ascii: "-") }
    }

    private static func isASCIILetter(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
    }

    private static func isASCIIDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }
}

extension Domain: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let domain = Domain(host: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "'\(raw)' is not a valid domain name"
            )
        }
        self = domain
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}
