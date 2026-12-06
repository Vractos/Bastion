import Observation
import OSLog
import UserNotifications

/// Whether macOS lets Bastion show banners, as System Settings says. Settings dims its
/// switches while banners are off, because a switch that is on would otherwise promise
/// something the system will not do.
@Observable
final class NotificationAuthorization {
    enum Status {
        /// Never asked. The question comes in context, the first time it matters
        /// (`requestIfUndetermined()`), never at launch.
        case notDetermined
        case allowed
        /// Turned off for Bastion in System Settings, or allowed with the alert style
        /// "None", which shows nothing either.
        case off
    }

    private(set) var status: Status = .notDetermined

    /// `true` for the fixed status of the preview renderer, which must never ask the system.
    @ObservationIgnored private let isFixed: Bool

    init() {
        isFixed = false
    }

    #if DEBUG
        /// A fixed status for the preview renderer (`Bastion/Previews`): it never reads the
        /// system's settings and never asks for permission.
        init(previewStatus: Status) {
            isFixed = true
            status = previewStatus
        }
    #endif

    /// Reads the status again. Settings calls it when it appears and whenever Bastion comes
    /// to the front, since the person may just have changed it in System Settings.
    func refresh() async {
        guard !isFixed else {
            return
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        status = Self.status(of: settings)
    }

    /// Asks for permission if it was never asked, and only then: once the person has
    /// answered, macOS does not ask again and the answer is changed in System Settings.
    ///
    /// The hook for "ask in context": called when a notification switch
    /// is turned on, and by the notifier when a session is started or a change is queued.
    /// Never on a launch by launchd (`--background`) and never in the preview renderer.
    /// Banners only: no sound, no badge, and not provisional, which delivers quietly to the
    /// Notification Centre without a banner.
    func requestIfUndetermined() async {
        guard !isFixed else {
            return
        }
        await refresh()
        guard status == .notDetermined else {
            return
        }
        do {
            let isGranted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
            AppLog.notifications.info(
                "Notification permission answered: \(isGranted ? "allowed" : "not allowed", privacy: .public)"
            )
        } catch {
            AppLog.notifications.error(
                "Asking for notification permission failed: \(error.localizedDescription, privacy: .public)"
            )
        }
        await refresh()
    }

    private static func status(of settings: UNNotificationSettings) -> Status {
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .denied:
            return .off
        case .authorized, .provisional, .ephemeral:
            return settings.alertStyle == .none ? .off : .allowed
        @unknown default:
            // A status this build does not know: say banners are off rather than promise
            // them, and leave a trace of why.
            AppLog.notifications.error("Unknown notification authorization status; treated as off")
            return .off
        }
    }
}
