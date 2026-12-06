import BastionCore
import SwiftUI

/// One accent preset in Settings: a dot of its own colour and its name. The chosen one gets
/// a ring and a medium-weight name, so the choice never rests on colour alone.
struct AccentSwatch: View {
    let preset: AccentPreset
    let name: String
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 6) {
                // A 32 pt circle: a 2 pt ring, 3 pt of space, then the colour.
                Circle()
                    .fill(preset.fill)
                    .padding(5)
                    .frame(width: 32, height: 32)
                    .overlay {
                        Circle().strokeBorder(isChosen ? Color.bastionText : Color.clear, lineWidth: 2)
                    }
                Text(name)
                    .typeScale(.caption, weight: isChosen ? .medium : .regular)
                    .foregroundStyle(isChosen ? Color.bastionText : Color.bastionTextSecondary)
            }
            .frame(width: 64)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // VoiceOver: "Amber, selected".
        .accessibilityLabel(name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
