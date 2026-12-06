import BastionCore
import Foundation
import UserNotifications

/// Answers macOS about Bastion's banners: show them also while Bastion is in front, and open
/// the main window on the matching screen when one is clicked.
///
/// Gotcha: `nonisolated`. The protocol is not tied to the main actor and the system calls it
/// on a queue of its own; with this target's default isolation the methods would otherwise
/// assume the main actor and stop the app when called elsewhere. Only the banner's kind (a
/// string) crosses over to the main actor.
///
/// Gotcha: it has to be the center's delegate before launching ends
/// (`AppDelegate.applicationWillFinishLaunching`), or a click that launched the app is
/// never delivered. The center holds it weakly, so `AppDelegate` keeps it.
nonisolated final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    /// Without this a banner that arrives while Bastion is the front app is not shown at all.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Banners have no buttons, so the only answer that opens anything is the click.
        let kindName = response.notification.request.content.userInfo[NotificationRoute.kindKey] as? String
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in
                NotificationDelegate.open(kindName: kindName)
            }
        }
        completionHandler()
    }

    /// A banner of a kind this build does not know (there are none yet) still opens the
    /// window, on Now.
    @MainActor private static func open(kindName: String?) {
        let screen = kindName.flatMap(NotificationKind.init(rawValue:)).map(NotificationRoute.screen(for:)) ?? .now
        MainWindowOpener.shared.open(on: screen)
    }
}
