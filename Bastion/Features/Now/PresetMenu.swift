import BastionCore
import BastionWording
import SwiftUI

/// The preset menu on the "Focus session" line of the idle Now screen: choose a preset, go
/// back to none, save the choice into the preset or as a new one, edit the preset.
struct PresetMenu: View {
    let presets: [SessionPreset]
    let chosen: SessionPreset?
    /// The choice on screen differs from the chosen preset as saved.
    let isChanged: Bool
    /// The choice on screen blocks something, so it can become a preset.
    let canSaveChoice: Bool
    let choose: (SessionPreset?) -> Void
    let saveChanges: () -> Void
    let saveAsNew: () -> Void
    let edit: (SessionPreset) -> Void

    var body: some View {
        Menu {
            ForEach(presets) { preset in
                Toggle(isOn: isChosen(preset)) {
                    Text(preset.name)
                    Text(PresetText.menuDetail(of: preset))
                }
            }
            if chosen != nil {
                Button("No preset") { choose(nil) }
            }
            if !presets.isEmpty {
                Divider()
            }
            if let chosen, isChanged {
                Button("Save changes to \(chosen.name)", action: saveChanges)
                    .disabled(!canSaveChoice)
            }
            Button("New preset from this…", action: saveAsNew)
                .disabled(!canSaveChoice)
            if let chosen {
                Button("Edit “\(chosen.name)”…") { edit(chosen) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(chosen?.name ?? "Presets")
                    .typeScale(.caption, weight: .medium)
                    .foregroundStyle(chosen == nil ? Color.bastionTextSecondary : Color.bastionText)
                    .lineLimit(1)
                LineIcon(.chevronDown)
                    .sized()
                    .foregroundStyle(Color.bastionTextTertiary)
            }
            .padding(.horizontal, 10)
            .frame(height: 24)
            .overlay(Capsule().strokeBorder(Color.bastionBorder, lineWidth: 1))
            .contentShape(.capsule)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Preset")
        .accessibilityValue(chosen?.name ?? "None")
    }

    private func isChosen(_ preset: SessionPreset) -> Binding<Bool> {
        Binding(get: { chosen?.id == preset.id }, set: { isOn in choose(isOn ? preset : nil) })
    }
}
