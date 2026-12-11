import AppKit
import BastionCore
import BastionWording
import Combine
import OSLog
import SwiftUI

/// The five kinds of banner, one switch each. Banners only, never a sound.
///
/// While banners are off for Bastion in System Settings the switches would promise what
/// the system will not do, so they are dimmed (keeping their values) and a button leads to
/// the place where banners are turned back on.
struct NotificationsSection: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(NotificationAuthorization.self) private var authorization

    var body: some View {
        let isOffInSystemSettings = authorization.status == .off
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Notifications")
            VStack(spacing: 0) {
                ForEach(NotificationKind.allCases, id: \.self) { kind in
                    SettingSwitchRow(
                        title: NotificationText.settingTitle(of: kind), isOn: isOn(kind),
                        isDimmed: isOffInSystemSettings
                    )
                }
                Hairline()
            }
            if isOffInSystemSettings {
                Text("Notifications are off for Bastion in System Settings.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
                Button("Open System Settings…", action: openSystemSettings)
                    .secondaryGlassButton()
            } else {
                Text("Banners only, never a sound. Changes right away.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
        }
        // Read when Settings appears and whenever Bastion comes back to the front: the
        // person may just have changed it in System Settings.
        .task { await authorization.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await authorization.refresh() }
        }
    }

    /// Turning a switch on is one of the moments to ask macOS for permission, the first time
    /// only (`NotificationAuthorization.requestIfUndetermined`).
    private func isOn(_ kind: NotificationKind) -> Binding<Bool> {
        Binding(
            get: { preferences.isEnabled(kind) },
            set: { isOn in
                preferences.setNotification(kind, isOn: isOn)
                if isOn {
                    Task { await authorization.requestIfUndetermined() }
                }
            }
        )
    }

    /// Gotcha: the address of Bastion's own page under Notifications was not checked on
    /// macOS 27. If it is not understood, System Settings opens on its first page.
    private func openSystemSettings() {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.vinicius.Bastion"
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)"
        ) else {
            AppLog.notifications.error("The address of the notification settings could not be made")
            return
        }
        if !NSWorkspace.shared.open(url) {
            AppLog.notifications.error("System Settings did not open")
        }
    }
}
