import AppKit
import Observation
import OSLog
import SwiftUI

/// Lets code outside SwiftUI open the main window, or onboarding in its place. SwiftUI only
/// hands out the action that opens a window to views; the menu bar item, which exists for as
/// long as the app runs, leaves it here.
///
/// Only `open()` (opening Bastion again, the menu bar's Open) asks `OnboardingGate` first.
/// `open(on:)` and `openNewList()` answer a banner, a menu command or a refused Open link,
/// which ask for one screen of the main window, and always open it.
@Observable
final class MainWindowOpener {
    static let shared = MainWindowOpener()

    /// A screen the window should switch to, asked for from outside it (a click on a
    /// banner). The window takes it and clears it (`takeRequestedScreen`).
    private(set) var requestedScreen: MainWindow.Screen?
    /// Whether the New list sheet should open, asked for from the menu (New List). The Block
    /// lists screen takes it and clears it (`takeNewListRequest`).
    private(set) var isNewListRequested = false

    @ObservationIgnored private var openWindow: OpenWindowAction?
    /// A request to open that came before any view left the action here: a click on a
    /// banner can launch the app, and the click may be delivered first.
    @ObservationIgnored private var opensWhenReady = false

    private init() {}

    /// Keeps the action of a window that may appear before the menu bar item does
    /// (onboarding), so opening the main window never depends on that item alone. The menu
    /// bar item's own action replaces it when it comes (`remember`).
    func rememberIfMissing(_ action: OpenWindowAction) {
        guard openWindow == nil else {
            return
        }
        remember(action)
    }

    func remember(_ action: OpenWindowAction) {
        openWindow = action
        if opensWhenReady {
            opensWhenReady = false
            // Only `openMainWindowWhenReady` waits here, and it always means the main window.
            openIfReady(BastionApp.mainWindowID)
            NSApplication.shared.activate()
        }
    }

    /// Opens the main window, or brings it forward if it is open; onboarding instead while it
    /// is not done (`OnboardingGate.shouldShowOnboarding()`). Returns `false` when no view has
    /// left the action here yet.
    @discardableResult
    func open() -> Bool {
        if OnboardingGate.shared.shouldShowOnboarding() {
            return openOnboarding()
        }
        guard openIfReady(BastionApp.mainWindowID) else {
            // Gotcha: the action comes from the menu bar item when it first appears. If it
            // never does (possibly when the item is hidden in System Settings > Menu Bar),
            // nothing can open the window, and without this line that went unnoticed.
            AppLog.window.error("Cannot open the main window yet: no view has handed over the action.")
            return false
        }
        return true
    }

    /// Opens the main window on `screen` and brings Bastion to the front, for a click on a
    /// banner. Opened as soon as it can be if no view has left the action yet.
    func open(on screen: MainWindow.Screen) {
        requestedScreen = screen
        if openMainWindowWhenReady() {
            NSApplication.shared.activate()
        }
    }

    /// Opens the main window now if a view has left the action here, and otherwise as soon
    /// as one does (`remember`); never onboarding. `true` when it opened now.
    ///
    /// For requests that must not be lost: a banner click that launched the app, and the
    /// end of onboarding, which has already saved onboarding as done.
    @discardableResult
    func openMainWindowWhenReady() -> Bool {
        if openIfReady(BastionApp.mainWindowID) {
            return true
        }
        // Expected when a banner click launched the app: the click can arrive before the
        // menu bar item has appeared. So a notice, not the error `open()` logs.
        AppLog.window.notice("The main window opens once the menu bar item appears.")
        opensWhenReady = true
        return false
    }

    /// Opens the onboarding window, or brings it forward if it is open. Returns `false` when
    /// no view has left the action here yet.
    @discardableResult
    func openOnboarding() -> Bool {
        guard openIfReady(OnboardingGate.windowID) else {
            // Same cause as in `open()`: the menu bar item has not appeared.
            AppLog.window.error("Cannot open onboarding yet: no view has handed over the action.")
            return false
        }
        return true
    }

    /// Opens the window with this scene ID if a view has left the action here, without
    /// logging.
    @discardableResult
    private func openIfReady(_ windowID: String) -> Bool {
        guard let openWindow else {
            return false
        }
        openWindow(id: windowID)
        return true
    }

    /// Opens the main window on the Block lists screen with the New list sheet up, for the
    /// menu's New List.
    func openNewList() {
        isNewListRequested = true
        open(on: .blockLists)
    }

    /// Whether New list was asked for, once: cleared like `takeRequestedScreen`.
    func takeNewListRequest() -> Bool {
        defer { isNewListRequested = false }
        return isNewListRequested
    }

    /// The screen asked for, once: it is cleared so the same request is not taken again
    /// (and a second click on a banner for the same screen counts as a new request).
    func takeRequestedScreen() -> MainWindow.Screen? {
        defer { requestedScreen = nil }
        return requestedScreen
    }
}
