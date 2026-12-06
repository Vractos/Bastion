import AppKit
import OSLog
import SwiftUI

/// The app's own menu items: Settings… (Cmd-,) and New List (Cmd-N). Both go through
/// `MainWindowOpener`, as a click on a banner does.
///
/// Settings is a screen of the main window, not a `Settings` scene: it holds the queue of
/// waiting changes and the cooldowns, which belong with the rest of the window. The menu bar
/// only shows these while the window is open, because Bastion leaves the Dock and becomes
/// an accessory app when it closes (`DockPresence`).
///
/// Gotcha: Cmd-Delete on a list row stays where it is (`ListsColumn`). As a menu item it
/// would take Cmd-Delete away from every text field.
struct BastionCommands: Commands {
    @FocusedValue(\.mainWindowShowsScreens) private var mainWindowShowsScreens

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                guard isNothingInTheWay(of: "Settings") else {
                    return
                }
                MainWindowOpener.shared.open(on: .settings)
            }
            .keyboardShortcut(",")
        }
        CommandGroup(replacing: .newItem) {
            Button("New List") {
                guard isNothingInTheWay(of: "New List") else {
                    return
                }
                MainWindowOpener.shared.openNewList()
            }
            .keyboardShortcut("n")
            // The Block lists screen, which presents the sheet, is only there once the daemon
            // has answered, and only the main window's focus says so.
            .disabled(mainWindowShowsScreens != true)
        }
    }

    /// Whether the command can switch the main window's screen now.
    ///
    /// Gotcha: not while a sheet or an alert is up in the window. Switching the screen
    /// removes the screen that presented it, which closes it and drops what was typed in
    /// it. Checked when the command runs, since SwiftUI does not say whether its focused
    /// values reach the menu while a sheet is up.
    private func isNothingInTheWay(of command: String) -> Bool {
        guard NSApplication.shared.windows.allSatisfy({ $0.attachedSheet == nil }) else {
            AppLog.window.notice("\(command, privacy: .public) ignored: a sheet or an alert is open.")
            NSSound.beep()
            return false
        }
        return true
    }
}
