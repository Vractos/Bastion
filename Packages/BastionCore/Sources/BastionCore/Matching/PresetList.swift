import Foundation

/// Reads a preset's list of sites: plain text, one host name per line.
///
/// A line may also be in hosts-file form (`0.0.0.0 name`), which is how public lists are
/// published. Blank lines, `#` comments and anything that is not a valid host name are
/// skipped: one bad line in tens of thousands must not cost the whole preset.
public enum PresetList {
    public static func domains(in data: Data) -> [Domain] {
        var seen: Set<Domain> = []
        var domains: [Domain] = []
        for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
            guard let domain = domain(inLine: line), seen.insert(domain).inserted else {
                continue
            }
            domains.append(domain)
        }
        return domains
    }

    private static func domain(inLine line: Substring) -> Domain? {
        let content = line.prefix { $0 != "#" }
        // The name is the last word: alone on its line, or after the address in a hosts line.
        guard let name = content.split(whereSeparator: \.isWhitespace).last else {
            return nil
        }
        return Domain(host: String(name))
    }
}
