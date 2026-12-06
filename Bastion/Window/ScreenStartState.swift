import BastionCore
import Foundation

/// What the main window's screens show when they first appear, apart from what the daemon
/// says: the lists and sites already chosen on the idle Now screen and a site being typed
/// there, the list Block lists opens, and a rename of that list already under way. The app
/// always starts from `.standard`; the preview renderer starts from the state its scene is
/// about.
struct ScreenStartState {
    /// Nothing chosen, the first list open, no rename.
    static let standard = ScreenStartState()

    var chosenListIDs: Set<UUID> = []
    /// The idle Now screen's sites of its own, in the order they were added.
    var chosenRules: [DomainRule] = []
    /// What the Now screen's site field starts with. `nil`: the field is closed.
    var siteText: String?
    /// `nil` opens the first list.
    var openList: RuleLocation?
    /// What the open list's title field starts with. `nil`: no list is being renamed.
    var renameText: String?
}
