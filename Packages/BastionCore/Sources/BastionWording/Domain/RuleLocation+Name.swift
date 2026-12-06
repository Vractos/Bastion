import BastionCore

extension RuleLocation {
    /// The Always-on list's name where it stands alone: its row, its title.
    public static let alwaysOnListName = "Always-on list"

    /// The list a rule lives in, named inside a sentence: `the Always-on list`, the list's
    /// name, or `a deleted list` when `listName` is `nil`. The callers look names up in
    /// different places (the lists now, or the names from before a change), so the name
    /// is handed in.
    public func nameInSentence(listName: String?) -> String {
        switch self {
        case .alwaysOnList: "the Always-on list"
        case .list: listName ?? "a deleted list"
        }
    }
}
