import SwiftUI

/// One on/off setting: its name and a switch in the accent, in a 40 pt row like a cooldown.
struct SettingSwitchRow: View {
    let title: String
    @Binding var isOn: Bool
    /// The switch keeps its value but cannot be used, and the name steps back: something
    /// outside Bastion makes the setting do nothing for now.
    let isDimmed: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .typeScale(.body)
                .foregroundStyle(isDimmed ? Color.bastionTextTertiary : Color.bastionText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            AccentSwitch(title: title, isOn: $isOn)
                .disabled(isDimmed)
        }
        .frame(height: 40)
        .overlay(alignment: .top) { Hairline() }
    }
}
