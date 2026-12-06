import AppKit
import UserNotifications

/// What SwiftUI does not do for an app that usually has no window: answer the person opening
/// Bastion again (from Finder, Spotlight or the Dock) while it already runs, answer a click
/// on one of its banners, and take the links of the shield's Open button.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Kept here because the notification center holds its delegate weakly.
    private let notificationDelegate = NotificationDelegate()
    private let linkFocus = LinkFocus()

    /// Gotcha: the banner delegate is set here, before launching ends, as the system asks.
    /// A click on a banner that launches the app is delivered right after launch, and is
    /// lost if no delegate is set by then. Setting it asks nothing and posts nothing.
    func applicationWillFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        linkFocus.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        linkFocus.didBecomeActive()
    }

    /// Gotcha: Bastion is started by launchd without a window and keeps running. Opening the
    /// app again does not start a second copy; it sends this "reopen", and without an answer
    /// nothing would appear at all.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if MainWindowOpener.shared.open() {
            return false
        }
        // No view has registered the action yet: let the system do what it does by default.
        return true
    }

    /// A bastion:// link, which the Open button of an opens shield follows (`OpenLinkInbox`).
    ///
    /// Gotcha: here, not `.onOpenURL` on the main window, and the windows take no external
    /// events (`BastionApp`). SwiftUI would otherwise open the main window for every link,
    /// even a made-up one, and the person stays in the browser: the tab goes back to the site
    /// by itself once the open has started.
    func application(_ application: NSApplication, open urls: [URL]) {
        let previousApplication = linkFocus.applicationBeforeLink()
        for url in urls {
            OpenLinkInbox.shared.receive(url, from: previousApplication)
        }
    }
}
