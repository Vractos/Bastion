import BastionCore
import BastionWording
import SwiftUI

/// Emergency passes, kept out of the way in Settings: how many a week, and the one place a
/// pass can be used. Nothing else in the app offers one.
///
/// More passes waits the cooldown, like any loosening, and shows under "Pending changes";
/// fewer applies at once.
struct EmergencyPassesSection: View {
    private static let choices = Array(PolicyLimits.emergencyPassesPerWeek)

    let passes: EmergencyPassStatus

    @Environment(AppModel.self) private var model
    @State private var isUsingPass = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Emergency passes")
            VStack(spacing: 0) {
                perWeekRow
                useRow
            }
            .overlay(alignment: .bottom) { Hairline() }
            Text(Self.footnote)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $isUsingPass) {
            EmergencyPassSheet()
        }
    }

    private static let footnote = """
        A pass ends a session, Locked too, lifts a limit for the rest of the day, or a schedule until its \
        window ends. Always on and Adult content stay blocked. More passes wait the cooldown.
        """

    private var perWeekRow: some View {
        SettingRow(title: "Passes a week") {
            perWeekCaption
        } control: {
            Menu {
                ForEach(Self.choices, id: \.self) { count in
                    Toggle(Self.title(of: count), isOn: isChosen(count))
                }
            } label: {
                HStack(spacing: 4) {
                    Text(Self.title(of: passes.perWeek))
                        .typeScale(.body, weight: .medium)
                        .foregroundStyle(Color.bastionText)
                    LineIcon(.chevronDown)
                        .sized()
                        .foregroundStyle(Color.bastionTextTertiary)
                }
                .frame(height: 28)
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Emergency passes a week")
            .accessibilityValue(Self.title(of: passes.perWeek))
        }
    }

    /// How many are left, or when a raise takes effect while one waits.
    @ViewBuilder private var perWeekCaption: some View {
        if let pending = model.pendingChange(about: .emergencyPasses) {
            PendingWaitLabel { now in
                TakesEffectText.text(for: pending, in: WordingContext(now: now))
            }
        } else {
            Text(PassText.left(passes))
                .settingCaption()
        }
    }

    private var useRow: some View {
        SettingRow(title: "Use a pass", isDimmed: !canUse) {
            Text(passes.isOn ? "Ends a session or lifts a limit or a schedule" : "No passes yet")
                .settingCaption()
        } control: {
            Button("Use a pass…") { isUsingPass = true }
                .buttonStyle(OutlinedPillButtonStyle())
                .disabled(!canUse)
                .opacity(canUse ? 1 : 0.45)
        }
    }

    /// Only with something a pass can lift now: the same targets the sheet lists.
    private var canUse: Bool {
        !model.emergencyPassTargets.isEmpty
    }

    private static func title(of count: Int) -> String {
        count == 0 ? "Off" : "\(count)"
    }

    /// Choosing the value in force is sent too, so a queued raise is withdrawn; with none
    /// queued the daemon answers "nothing to change", which is not reported.
    private func isChosen(_ count: Int) -> Binding<Bool> {
        Binding(
            get: { count == passes.perWeek },
            set: { _ in Task { await model.perform(.submit(change: .setEmergencyPasses(perWeek: count))) } }
        )
    }
}
