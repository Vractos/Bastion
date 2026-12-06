import BastionWording
import SwiftUI

/// One cooldown: what it is, and its value as a menu that sits flat on the window.
struct CooldownRow: View {
    let title: String
    let current: Double
    let choices: [Double]
    let choose: (Double) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .typeScale(.body)
                .foregroundStyle(Color.bastionText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                ForEach(options, id: \.self) { seconds in
                    Toggle(DurationText.settingValue(forDuration: seconds), isOn: isChosen(seconds))
                }
            } label: {
                valueLabel
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(title)
            .accessibilityValue(DurationText.settingValue(forDuration: current))
        }
        .frame(height: 40)
        .overlay(alignment: .top) { Hairline() }
    }

    private var valueLabel: some View {
        HStack(spacing: 4) {
            Text(DurationText.settingValue(forDuration: current))
                .typeScale(.body, weight: .medium)
                .foregroundStyle(Color.bastionText)
            LineIcon(.chevronDown)
                .sized()
                .foregroundStyle(Color.bastionTextTertiary)
        }
        .frame(height: 28)
        .contentShape(.rect)
    }

    /// The choices on offer, with the value in force added when it is not one of them, so it
    /// can always be shown and marked.
    private var options: [Double] {
        Set(choices).union([current]).sorted()
    }

    /// A menu item with a check mark on the value in force. Choosing any item, the marked
    /// one included, reports that value.
    private func isChosen(_ seconds: Double) -> Binding<Bool> {
        Binding(get: { seconds == current }, set: { _ in choose(seconds) })
    }
}
