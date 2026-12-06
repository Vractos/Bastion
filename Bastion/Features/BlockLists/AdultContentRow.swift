import BastionCore
import BastionWording
import SwiftUI

/// The Adult content preset: a built-in list that is either on or off. Switching it on is
/// instant; switching it off is queued by the daemon, and shown as waiting until it applies.
struct AdultContentRow: View {
    let isEnabled: Bool
    let pendingSwitchOff: PendingChangeStatus?

    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Adult content")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionText)
                // Two caption lines high in both states, so the row and the note under it
                // do not jump when a switch-off is requested or taken back.
                caption
                    .frame(minHeight: 2 * TypeScale.caption.lineHeight, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            AccentSwitch(title: "Adult content", isOn: isOn)
                // The preset stays on until the queued change applies, and asking again
                // would change nothing. "Keep on" is the way to take the request back.
                .disabled(pendingSwitchOff != nil)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
    }

    @ViewBuilder private var caption: some View {
        if let pendingSwitchOff {
            HStack(spacing: 8) {
                PendingWaitLabel { now in
                    PendingText.adultPresetSwitchOff(pendingSwitchOff, in: WordingContext(now: now))
                }
                CaptionTextButton("Keep on", weight: .medium, color: .bastionText) {
                    model.cancel(pendingSwitchOff)
                }
                .accessibilityLabel("Keep Adult content on")
            }
        } else {
            Text("Large built-in list, kept up to date")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var isOn: Binding<Bool> {
        Binding(
            get: { isEnabled },
            set: { isOn in Task { await model.perform(.submit(change: .setAdultPreset(enabled: isOn))) } }
        )
    }
}
