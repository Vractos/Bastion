import BastionCore
import Foundation
import OSLog

/// Where the app keeps, between launches, the baseline banners are decided from
/// (`NotificationBaseline`). This is what stops a banner from repeating after a restart: the
/// first snapshot after one is compared with what was saved, not taken as new.
///
/// Gotcha: this writes the sites of waiting changes and of daily limits into the app's
/// defaults (`~/Library/Preferences`), which anything running as the person can read; the
/// daemon keeps the same facts in its root-only folder. Accepted, because the decider needs
/// them to word a banner after a restart; `Notifier` removes the copy while every banner is
/// switched off.
///
/// Gotcha: Debug and Release builds share the bundle ID and so the defaults domain, but
/// talk to different daemons (the development one and the installed one). Each keeps its
/// own baseline, or every switch between the two would compare one daemon's snapshot with
/// the other's.
struct NotificationBaselineStore {
    #if DEBUG
        private static let key = "notificationBaseline.development"
    #else
        private static let key = "notificationBaseline"
    #endif

    let defaults: UserDefaults

    /// `nil` when none was saved yet, or when what was saved cannot be read. Either way the
    /// next snapshot only becomes the baseline, which can miss a banner but never repeats one.
    func load() -> NotificationBaseline? {
        guard let data = defaults.data(forKey: NotificationBaselineStore.key) else {
            return nil
        }
        do {
            return try BastionJSON.makeDecoder().decode(NotificationBaseline.self, from: data)
        } catch {
            let reason = BastionJSON.reason(for: error)
            AppLog.notifications.error(
                "The saved notification baseline could not be read; starting afresh: \(reason, privacy: .public)"
            )
            return nil
        }
    }

    func forget() {
        defaults.removeObject(forKey: NotificationBaselineStore.key)
    }

    func save(_ baseline: NotificationBaseline) {
        do {
            let data = try BastionJSON.makeEncoder().encode(baseline)
            defaults.set(data, forKey: NotificationBaselineStore.key)
        } catch {
            // Not saved: after a restart the last saved baseline is compared again, which can
            // repeat a banner. The fixed identifiers make a repeat replace the earlier one.
            AppLog.notifications.error(
                "The notification baseline could not be saved: \(BastionJSON.reason(for: error), privacy: .public)"
            )
        }
    }
}
