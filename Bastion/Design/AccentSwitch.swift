import SwiftUI

/// A small switch in Bastion's accent, with its label hidden: the Adult content preset and
/// the on/off settings.
struct AccentSwitch: View {
    let title: String
    @Binding var isOn: Bool

    @Environment(\.bastionAccent) private var accent

    var body: some View {
        // Gotcha: the tint goes on the switch alone. On a container it would colour every
        // glass button inside it.
        Toggle(title, isOn: $isOn)
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .tint(accent.fill)
    }
}
