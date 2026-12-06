import Foundation

/// What an editor sheet is open on: a new item, or one that exists.
enum EditorSubject<Item: Identifiable>: Identifiable where Item.ID == UUID {
    case new
    case existing(Item)

    /// The item being edited; `nil` for a new one.
    var item: Item? {
        switch self {
        case .new: nil
        case .existing(let item): item
        }
    }

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let item): item.id.uuidString
        }
    }
}
