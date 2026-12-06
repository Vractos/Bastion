import SwiftUI

/// The primary button while it cannot be used: no glass and no accent, but still readable.
struct DisabledPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .typeScale(.body, weight: .semibold)
            .foregroundStyle(Color.bastionTextTertiary)
            .lineLimit(1)
            // The insets of the system's largest glass button, so the size does not change
            // when the button becomes usable.
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color.bastionSurface, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.bastionBorder, lineWidth: 1))
    }
}
