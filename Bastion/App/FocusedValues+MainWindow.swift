import SwiftUI

extension FocusedValues {
    /// Whether the main window, while it is the focused scene, shows its screens (the daemon
    /// has answered) rather than the connection notice. `nil` when another scene, or none,
    /// is focused. Read by the menu commands (`BastionCommands`).
    @Entry var mainWindowShowsScreens: Bool?
}
