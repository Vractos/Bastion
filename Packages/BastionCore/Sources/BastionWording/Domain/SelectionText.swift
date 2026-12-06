import BastionCore
import Foundation

/// What the Lists and sites picker has chosen, in words: for a session, for a schedule or a
/// limit, while a site is typed, and in the menu bar. The lists are the chosen ones in the
/// user's order; the sites are the picker's own, in the order they were added.
public enum SelectionText {
    public static let nothingChosen = "Choose lists, add sites, or both."

    /// Under the picker when the picker can take no more sites of its own.
    public static let atSiteCap = "That is as many sites of its own as this can have."

    private static let onTopOfAlwaysOn = " — on top of what is always blocked."

    /// What a session would block: `2 lists, 9 sites — on top of what is always blocked.`,
    /// `2 sites — …`, or `2 lists and 2 more sites, 11 sites — …`. A site in two lists, or in a
    /// list and among the sites, is counted once.
    public static func session(lists: [BlockList], extraRules: [DomainRule]) -> String {
        guard !lists.isEmpty || !extraRules.isEmpty else {
            return nothingChosen
        }
        let sites = SiteCountText.text(siteCount(lists: lists, extraRules: extraRules))
        let listsText = CountText.text(lists.count, one: "list", other: "lists")
        if extraRules.isEmpty {
            return "\(listsText), \(sites)\(onTopOfAlwaysOn)"
        }
        if lists.isEmpty {
            return "\(sites)\(onTopOfAlwaysOn)"
        }
        let more = CountText.text(extraRules.count, one: "more site", other: "more sites")
        return "\(listsText) and \(more), \(sites)\(onTopOfAlwaysOn)"
    }

    /// What a schedule or a limit covers: `10 sites: Social, Video and reddit.com.`; from five
    /// names on, the first three and how many more (`…, News and 3 more.`).
    public static func subject(
        lists: [BlockList], extraRules: [DomainRule], in context: WordingContext = .current
    ) -> String {
        guard !lists.isEmpty || !extraRules.isEmpty else {
            return nothingChosen
        }
        let names = nameList(lists: lists, rules: extraRules)
        let shown = names.count <= 4 ? names : Array(names.prefix(3)) + ["\(names.count - 3) more"]
        let sites = SiteCountText.text(siteCount(lists: lists, extraRules: extraRules))
        return "\(sites): \(NamesText.joined(shown, in: context))."
    }

    /// The same for a limit, with what sharing a limit means.
    public static func limitSubject(
        lists: [BlockList], extraRules: [DomainRule], in context: WordingContext = .current
    ) -> String {
        guard !lists.isEmpty || !extraRules.isEmpty else {
            return nothingChosen
        }
        let subject = subject(lists: lists, extraRules: extraRules, in: context)
        return "\(subject) Lists and sites chosen here share one allowance."
    }

    /// Under the field while a site is typed.
    public static func typing(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "Type a site and press Return. Esc cancels."
        }
        return "Return adds \(trimmed). Esc cancels."
    }

    /// Why a typed site would add nothing: `x.com is already in Social.`, or `nil` for a new
    /// site. The rule is `ExtraSiteCoverage.of`.
    public static func coverage(_ coverage: ExtraSiteCoverage, domain: String) -> String? {
        switch coverage {
        case .new:
            nil
        case .alreadyAdded:
            "\(domain) is already added."
        case .alreadyIn(let listName):
            "\(domain) is already in \(listName)."
        }
    }

    /// The lists, then the sites, joined by commas: the menu bar's line for a running
    /// session (`Social, Video, reddit.com`).
    public static func names(lists: [BlockList], rules: [DomainRule]) -> String {
        nameList(lists: lists, rules: rules).joined(separator: ", ")
    }

    /// The menu bar's quick start: `Starts right away: Social and reddit.com, Normal.`
    public static func quickStart(
        lists: [BlockList], rules: [DomainRule], in context: WordingContext = .current
    ) -> String {
        "Starts right away: \(NamesText.joined(nameList(lists: lists, rules: rules), in: context)), Normal."
    }

    /// The lists' names, then the sites'.
    static func nameList(lists: [BlockList], rules: [DomainRule]) -> [String] {
        lists.map(\.name) + rules.map(\.domain.name)
    }

    /// Each site once, as a session, a schedule or a limit keeps them (`DomainRule.distinct`).
    private static func siteCount(lists: [BlockList], extraRules: [DomainRule]) -> Int {
        DomainRule.distinct(lists.flatMap(\.rules) + extraRules).count
    }
}
