import Foundation

/// Where a rule lives: in the Always-on list or in one of the user's named lists.
public enum RuleLocation: Sendable, Codable, Hashable {
    case alwaysOnList
    case list(listID: UUID)

    /// The named list this is; `nil` for the Always-on list.
    public var listID: UUID? {
        switch self {
        case .alwaysOnList: nil
        case .list(let listID): listID
        }
    }
}
