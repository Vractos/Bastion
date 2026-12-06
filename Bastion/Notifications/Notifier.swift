import BastionCore
import BastionWording
import Foundation
import OSLog
import UserNotifications

/// Posts Bastion's banners. It sees every live snapshot from the daemon, compares it with the
/// baseline of the one before (`NotificationDecider`, in the core, where the rules are
/// tested), and posts what that finds and the person switched on. Banners only: no sound,
/// no badge, no buttons.
///
/// Only the model that talks to a daemon has one. The preview renderer's model has a
/// notifier that does nothing, so the renderer can never post or ask for permission.
final class Notifier: BannerNotifier {
    private let preferences: AppPreferences
    private let authorization: NotificationAuthorization
    private let baselineStore: NotificationBaselineStore
    /// The baseline of the latest snapshot. Saved while any banner is switched on.
    private var baseline: NotificationBaseline?
    /// Whether a saved copy may exist. It starts `true`, so a copy left by an earlier run is
    /// removed once when every banner is off.
    private var isBaselineSaved = true

    init(
        preferences: AppPreferences, authorization: NotificationAuthorization, baselineStore: NotificationBaselineStore
    ) {
        self.preferences = preferences
        self.authorization = authorization
        self.baselineStore = baselineStore
        baseline = baselineStore.load()
    }

    /// Takes in a live snapshot from the daemon. Called for every one (once a second), so it
    /// does little: the baseline holds nothing that counts down, and it is saved only when
    /// something in it changed (and only while a banner is on, see `keepSaved`).
    ///
    /// No duplicates after a restart: the new baseline is saved before anything is posted.
    /// If the app dies in between, a banner is lost rather than shown twice.
    ///
    /// `request` is what the snapshot answers: a change it cancelled or withdrew left the
    /// queue for that reason and is not announced.
    func observe(_ snapshot: StatusSnapshot, answering request: DaemonRequest, now: Date = .now) {
        let previous = baseline
        let events = NotificationDecider.events(after: previous, in: snapshot, now: now, answering: request)
        let next = NotificationBaseline(snapshot, now: now)
        baseline = next
        keepSaved(next, changed: next != previous)
        // There are no events without a baseline, so `previous` is there whenever one is.
        guard let previous else {
            return
        }
        let wanted = events.filter { preferences.isEnabled($0.kind) }
        guard !wanted.isEmpty else {
            return
        }
        let banners = wanted.map { event in
            (event, NotificationText(event, before: previous, lists: snapshot.lists, in: WordingContext(now: now)))
        }
        Task { await post(banners) }
    }

    /// Saves the baseline when it changed, but only while some banner is switched on.
    ///
    /// Gotcha: the baseline holds the sites of waiting changes and of daily limits, and the
    /// app's defaults can be read by anything that runs as the person (and by backups),
    /// while the daemon keeps the same facts in its root-only folder. With every banner off
    /// nothing needs it across a restart, so it lives only in memory and the saved copy is
    /// removed. Turning a banner on saves it again at the next snapshot.
    private func keepSaved(_ next: NotificationBaseline, changed: Bool) {
        guard !preferences.enabledNotifications.isEmpty else {
            if isBaselineSaved {
                baselineStore.forget()
                isBaselineSaved = false
            }
            return
        }
        if changed || !isBaselineSaved {
            baselineStore.save(next)
            isBaselineSaved = true
        }
    }

    /// Asks macOS for permission after a request the person made, when that request is one
    /// of the moments to ask (`NotificationPermissionMoment`) and the banner it sets up is
    /// switched on. Asking is pointless for a banner they turned off.
    ///
    /// Never at launch, and so never on a start by launchd (`--background`): this only
    /// follows a click. macOS asks once; `requestIfUndetermined` does nothing after that.
    func requestSucceeded(_ request: DaemonRequest, answer snapshot: StatusSnapshot) {
        guard let kind = NotificationPermissionMoment.kind(after: request, answeredWith: snapshot),
              preferences.isEnabled(kind)
        else {
            return
        }
        Task { await authorization.requestIfUndetermined() }
    }

    /// Gotcha: the permission is read again before posting, not taken from the last time
    /// Settings looked. The person can turn banners off in System Settings at any time,
    /// and posting then would only fail. Banners are rare, so the extra read costs nothing.
    private func post(_ banners: [(NotificationEvent, NotificationText)]) async {
        await authorization.refresh()
        guard authorization.status == .allowed else {
            AppLog.notifications.info(
                "\(banners.count, privacy: .public) banner(s) not posted: notifications are not allowed"
            )
            return
        }
        let center = UNUserNotificationCenter.current()
        for (event, text) in banners {
            do {
                try await center.add(Notifier.request(for: event, text: text))
                AppLog.notifications.info("Posted a banner: \(event.kind.rawValue, privacy: .public)")
            } catch {
                AppLog.notifications.error("Posting a banner (\(event.kind.rawValue, privacy: .public)) failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// The event's fixed identifier means a banner posted again replaces the earlier one
    /// instead of stacking. Grouped by kind in the Notification Centre.
    private static func request(for event: NotificationEvent, text: NotificationText) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = nil
        content.interruptionLevel = .active
        content.threadIdentifier = event.kind.rawValue
        content.userInfo = [NotificationRoute.kindKey: event.kind.rawValue]
        // No trigger: shown now.
        return UNNotificationRequest(identifier: event.identifier, content: content, trigger: nil)
    }
}
