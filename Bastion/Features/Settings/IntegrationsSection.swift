import SwiftUI

/// Local integrations, off by default: the Raycast extension.
struct IntegrationsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let integration = model.integration
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Integrations")
            VStack(spacing: 0) {
                SettingSwitchRow(
                    title: "Raycast",
                    isOn: Binding(get: { integration.isEnabled }, set: { integration.setEnabled($0) }),
                    isDimmed: false
                )
                Hairline()
            }
            Text(
                "Lets the Bastion extension for Raycast show your session and start your presets. It sees preset and limit names, never the sites they block."
            )
            .typeScale(.caption)
            .foregroundStyle(Color.bastionTextTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
