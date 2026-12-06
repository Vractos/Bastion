import BastionCore

/// Bastion's managed section of `/etc/hosts`, for one set of blocked names.
///
/// Pure text in, text out: the daemon reads the file, calls `applied(to:)`, and writes the
/// result. Everything outside the two marker lines is kept, except that blank lines at the
/// very end of the file are collapsed into a single final newline.
///
/// Gotcha: with the Adult content preset this is about 154,000 lines, so the text is rendered
/// once, here, and the daemon should build a new `HostsSection` only when what is blocked
/// changes, never on every tick.
public struct HostsSection: Sendable {
    static let beginMarker = "# >>> Bastion (managed block list, changes are overwritten)"
    static let endMarker = "# <<< Bastion"
    private static let entryPrefixes = ["0.0.0.0 ", ":: "]

    /// The blocked names, sorted and without duplicates.
    public let names: [String]
    /// The section exactly as it goes into the file, every line ending in a newline. Empty
    /// when nothing is blocked.
    let text: String

    public init(blocking domains: some Sequence<Domain>) {
        self.init(names: domains.map(\.name))
    }

    /// The section a hosts file already contains: whatever Bastion wrote there earlier.
    ///
    /// Used when the daemon cannot read its own state. It then keeps enforcing exactly what
    /// was blocked before, instead of deciding on its own that nothing should be.
    public init(existingIn hostsFile: String) {
        let entries = HostsSection.parse(hostsFile).managedEntries
        self.init(names: entries.compactMap(HostsSection.name(ofEntry:)))
    }

    private init(names: some Sequence<String>) {
        self.names = Set(names).sorted()
        text = HostsSection.render(self.names)
    }

    public var isEmpty: Bool { names.isEmpty }

    /// `hostsFile` with any existing managed section replaced by this one.
    public func applied(to hostsFile: String) -> String {
        HostsSection.ownText(of: hostsFile) + text
    }

    /// `true` when `hostsFile` already contains exactly this section: the daemon's check for
    /// "nothing to write" and for tampering.
    ///
    /// Cheap by design: it compares the end of the file with the stored text and then only
    /// looks at the user's own lines above it, instead of rendering the whole file again.
    public func isApplied(in hostsFile: String) -> Bool {
        guard hostsFile.hasSuffix(text), let ownLines = String(hostsFile.utf8.dropLast(text.utf8.count)) else {
            return false
        }
        return HostsSection.ownText(of: ownLines) == ownLines
    }

    // MARK: - Rendering

    /// Each name gets an IPv4 and an IPv6 line. Gotcha: without the `::` line a browser can
    /// still reach the site over IPv6, because the hosts file answers per address family.
    private static func render(_ names: [String]) -> String {
        guard !names.isEmpty else {
            return ""
        }
        var text = beginMarker + "\n"
        for name in names {
            for prefix in entryPrefixes {
                text += prefix + name + "\n"
            }
        }
        return text + endMarker + "\n"
    }

    // MARK: - Parsing

    /// The user's own part of the file: managed sections removed, ending in one newline.
    private static func ownText(of hostsFile: String) -> String {
        var own = parse(hostsFile).ownLines
        while own.last?.isEmpty == true {
            own.removeLast()
        }
        return own.isEmpty ? "" : own.joined(separator: "\n") + "\n"
    }

    private static func name(ofEntry line: Substring) -> String? {
        guard let prefix = entryPrefixes.first(where: line.hasPrefix) else {
            return nil
        }
        return String(line.dropFirst(prefix.count))
    }

    /// Splits a hosts file into the user's own lines and the entry lines of managed sections.
    ///
    /// Gotcha: if someone deletes the end marker, treating "begin marker to end of file" as
    /// ours would eat the user's own lines below it. So a section ends at the end marker *or*
    /// at the first line that does not look like one of our entries, whichever comes first.
    /// Known limit: a line of the user's own that starts with `0.0.0.0 ` or `:: ` directly
    /// under a broken section is taken for ours.
    private static func parse(_ hostsFile: String) -> (ownLines: [Substring], managedEntries: [Substring]) {
        var ownLines: [Substring] = []
        var managedEntries: [Substring] = []
        var insideSection = false
        for line in hostsFile.split(separator: "\n", omittingEmptySubsequences: false) {
            if line == beginMarker {
                insideSection = true
                continue
            }
            if insideSection {
                if line == endMarker {
                    insideSection = false
                    continue
                }
                if entryPrefixes.contains(where: line.hasPrefix) {
                    managedEntries.append(line)
                    continue
                }
                insideSection = false
            }
            ownLines.append(line)
        }
        return (ownLines, managedEntries)
    }
}
