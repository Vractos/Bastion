import BastionCore
import SwiftUI

/// The sentence at the foot of every shield: none, one of three presets, or the person's own
/// words, with a small preview of the shield beside the choices. Applies to shields opened
/// from now on; a shield that is already open keeps its sentence.
struct ShieldMessageSection: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Shield message")
            // Gotcha: the window can be narrowed to 960 pt, where the settings column is only
            // 340 pt wide. Beside the 156 pt preview the presets would then be cut off, so
            // the preview goes under the choices when they do not fit next to it.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    choices
                        .frame(
                            minWidth: ShieldMessageSection.choicesWidth, idealWidth: ShieldMessageSection.choicesWidth,
                            maxWidth: .infinity, alignment: .leading
                        )
                    preview
                        .padding(.top, 2)
                }
                VStack(alignment: .leading, spacing: 16) {
                    choices
                        .frame(maxWidth: .infinity, alignment: .leading)
                    preview
                }
            }
            // 11, not 10: the hairlines lie over the padding here, not outside it.
            .padding(.vertical, 11)
            .overlay(alignment: .top) { Hairline() }
            .overlay(alignment: .bottom) { Hairline() }
            Text("Shown at the foot of shields, two lines at most. Changes right away.")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
        }
    }

    /// Stock radio buttons, which follow the system accent, not Bastion's. The
    /// last option's label is the field for the person's own words.
    ///
    /// Gotcha: the radio group puts 6 pt between its rows by itself, and that cannot be
    /// changed. Rows of 22 pt plus that space give a 28 pt rhythm; the 28 pt field
    /// reaches 3 pt out of its row on both sides, and 3 pt at both ends keep the first and
    /// last rows on that rhythm.
    private var choices: some View {
        Picker("Shield message", selection: choice) {
            option("None")
                .tag(ShieldMessageChoice.none)
            ForEach(ShieldMessagePreset.allCases, id: \.self) { preset in
                option(preset.text)
                    .tag(ShieldMessageChoice.preset(preset))
            }
            ShieldMessageField(initialText: preferences.ownShieldMessage)
                .frame(height: ShieldMessageSection.rowHeight)
                .tag(ShieldMessageChoice.own)
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        .padding(.vertical, 3)
    }

    /// What the choices need to show the longest preset whole: about 190 pt of text at 13
    /// pt, plus the radio button and its gap, plus a little room. Fixed rather than
    /// measured, so the layout never flips while the person types their own words.
    private static let choicesWidth: CGFloat = 216

    private var preview: some View {
        ShieldMessagePreview(message: preferences.shieldMessage?.text)
    }

    /// The 28 pt rows without the radio group's own 6 pt between them.
    private static let rowHeight: CGFloat = 22

    private func option(_ title: String) -> some View {
        Text(title)
            .typeScale(.body)
            .foregroundStyle(Color.bastionText)
            .lineLimit(1)
            .frame(height: ShieldMessageSection.rowHeight)
    }

    private var choice: Binding<ShieldMessageChoice> {
        Binding(get: { preferences.shieldMessageChoice }, set: { preferences.setShieldMessageChoice($0) })
    }
}
