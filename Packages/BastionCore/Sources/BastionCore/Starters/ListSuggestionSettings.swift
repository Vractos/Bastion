import Foundation

/// What the app remembers about one list's suggestions (`ListSuggestionState`): the starter
/// its suggestions come from, and every site removed from it, which is never suggested for
/// it again. A preference of the app only: it never changes what is blocked, and the daemon
/// never sees it.
public struct ListSuggestionSettings: Codable, Equatable, Sendable {
    /// The starter's id (`StarterList.id`), or `nil` for None. Hide sets it to `nil`, and the
    /// list's menu can set it again.
    public var categoryID: String?
    /// The domains removed from the list, main and extra domains alike.
    public var removedDomains: Set<Domain>

    public init(categoryID: String? = nil, removedDomains: Set<Domain> = []) {
        self.categoryID = categoryID
        self.removedDomains = removedDomains
    }

    /// Gotcha: saved keys, never rename them.
    private enum CodingKeys: String, CodingKey {
        case categoryID = "category"
        case removedDomains = "removed"
    }
}
