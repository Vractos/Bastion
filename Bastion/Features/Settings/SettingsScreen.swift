import BastionCore
import SwiftUI

/// The Settings screen: changes waiting out their cooldown, the cooldowns themselves, the
/// app's own choices (accent, shield message, notifications) and updates on the left, and
/// whether everything works in the quiet column on the right.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 48) {
            settingsColumn
            SystemColumn()
                .statusColumn()
        }
    }

    /// Gotcha: this column is taller than the window, and every removed site adds a row, so
    /// it scrolls. A scroll bar that takes up room (a mouse is connected, or "Show scroll
    /// bars: Always") sits in the gap on the right, not on the Cancel buttons
    /// (`ColumnScrollView`).
    private var settingsColumn: some View {
        ColumnScrollView {
            VStack(alignment: .leading, spacing: 32) {
                PendingChangesSection(
                    pendingChanges: model.pendingChanges, lists: model.lists, schedules: model.schedules,
                    limits: model.dailyLimits
                )
                CooldownsSection(cooldowns: model.cooldowns)
                EmergencyPassesSection(passes: model.emergencyPasses)
                FocusModesSection()
                IntegrationsSection()
                // Cosmetic choices, kept by the app: no cooldown, applied at once.
                AccentSection()
                ShieldMessageSection()
                NotificationsSection()
                UpdatesSection()
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollsToWindowBottom()
    }
}
