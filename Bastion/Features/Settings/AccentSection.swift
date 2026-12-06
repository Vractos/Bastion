import BastionCore
import SwiftUI

/// The five accent presets. A choice applies at once, everywhere the accent is drawn: this
/// window, the menu bar panel, and shields opened from now on. The app icon keeps its amber.
struct AccentSection: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Accent colour")
            // Gotcha: five 64 pt columns and 8 pt gaps make 352 pt, more than the
            // 340 pt of the settings column in a window at its minimum width. The gaps give
            // way first (down to 5 pt there), so the swatches never pass the hairlines.
            HStack(spacing: 0) {
                ForEach(AccentPreset.allCases, id: \.self) { preset in
                    if preset != AccentPreset.allCases.first {
                        Spacer(minLength: 0)
                            .frame(maxWidth: 8)
                    }
                    AccentSwatch(
                        preset: preset, name: AccentSection.name(of: preset), isChosen: preset == preferences.accent
                    ) {
                        preferences.setAccent(preset)
                    }
                }
            }
            // 15, not 14: the hairlines lie over the padding here, not outside it.
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Hairline() }
            .overlay(alignment: .bottom) { Hairline() }
            Text("Used here, on shields and in the menu bar. Changes right away.")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
        }
    }

    private static func name(of preset: AccentPreset) -> String {
        switch preset {
        case .amber: "Amber"
        case .blue: "Blue"
        case .green: "Green"
        case .rose: "Rose"
        case .violet: "Violet"
        }
    }
}
