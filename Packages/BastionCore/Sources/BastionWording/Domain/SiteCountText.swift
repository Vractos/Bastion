import BastionCore

/// How many sites a list holds, in words: `1 site`, `6 sites`.
public enum SiteCountText {
    public static func text(_ count: Int) -> String {
        CountText.text(count, one: "site", other: "sites")
    }

    /// The same with the preset named after it when it is on: `12 sites + Adult content`.
    public static func text(_ count: Int, withAdultContent isAdultPresetEnabled: Bool) -> String {
        isAdultPresetEnabled ? "\(text(count)) + Adult content" : text(count)
    }

    /// The sites themselves, for a line under a list's name: up to three in full
    /// (`youtube.com, x.com, reddit.com`); from four on, the first two and how many more
    /// (`x.com, reddit.com and 4 more`).
    public static func names(of rules: [DomainRule]) -> String {
        let names = rules.map(\.domain.name)
        if names.isEmpty {
            return "No sites"
        }
        if names.count <= 3 {
            return names.joined(separator: ", ")
        }
        return "\(names.prefix(2).joined(separator: ", ")) and \(names.count - 2) more"
    }
}
