import BastionCore
import Foundation

/// What a list's menu and its title can ask the Block lists screen to do. The screen holds
/// the state these change (which list is being renamed, which deletion is being confirmed),
/// because the same menu is also the context menu of every list in the Lists column.
struct ListActions {
    /// Opens the list, if it is not open, and turns its title into a field.
    let startRenaming: (UUID) -> Void
    /// The rename of this list ended: saved, cancelled or refused. Also how the detail
    /// column ends a rename (and so saves it) when one of its buttons is clicked.
    let endRenaming: (UUID) -> Void
    /// Asks, in an alert, whether to delete the list.
    let confirmDeletion: (BlockList) -> Void
    /// "Keep" and "Keep list": withdraws the waiting deletion.
    let keep: (PendingChangeStatus) -> Void
}
