import AppKit
import BastionCore
import SwiftUI

/// macOS Focus, both ways: a preset's session turns its Focus on (through the helper
/// shortcut), and a Focus with Bastion's filter starts a preset.
struct FocusModesSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let focusSync = model.focusSync
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Focus modes")
            VStack(spacing: 0) {
                SettingSwitchRow(
                    title: "Turn on a preset’s Focus with its session",
                    isOn: Binding(get: { focusSync.isEnabled }, set: { focusSync.setEnabled($0) }),
                    isDimmed: false
                )
                SettingRow(title: "Shortcut “\(FocusShortcutRunner.shortcutName)”") {
                    Text(shortcutCaption).settingCaption()
                } control: {
                    openButton("Open Shortcuts", url: URL(string: "shortcuts://"))
                }
                SettingRow(title: "Start presets from a Focus") {
                    Text("Add Bastion’s filter to a Focus").settingCaption()
                } control: {
                    openButton(
                        "Open Focus settings",
                        url: URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension")
                    )
                }
            }
            .overlay(alignment: .bottom) { Hairline() }
            Text(Self.footnote)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        // `shortcuts list` takes a moment: only looked for while it is used, and again each
        // time Settings comes back.
        .task(id: focusSync.isEnabled) {
            if focusSync.isEnabled {
                await focusSync.checkShortcut()
            }
        }
    }

    /// Fixed wording; the input format is `FocusAction.shortcutInput`'s.
    private static let footnote = """
        macOS lets no app turn a Focus on by itself, so make a shortcut named “\(FocusShortcutRunner.shortcutName)” \
        that does: Bastion runs it with “Work on” or “Work off” as its input. Turning a Focus off by hand asks a \
        Normal session it started to end, after the usual wait.
        """

    private var shortcutCaption: String {
        switch model.focusSync.shortcutStatus {
        case .unknown: model.focusSync.isEnabled ? "Looking for it…" : "Looked for while this is on"
        case .found: model.focusSync.lastRunFailed ? "Found, but its last run failed" : "Found"
        case .missing: "Not found"
        }
    }

    private func openButton(_ title: String, url: URL?) -> some View {
        Button(title) {
            if let url {
                NSWorkspace.shared.open(url)
            }
        }
        .buttonStyle(OutlinedPillButtonStyle())
    }
}
