import SwiftUI

extension View {
    /// The one primary action on a screen: accent-coloured prominent glass with dark text.
    func primaryGlassButton() -> some View {
        modifier(PrimaryGlassButton())
    }

    /// Every other button: a neutral glass capsule.
    func secondaryGlassButton() -> some View {
        buttonStyle(.glass)
            .buttonBorderShape(.capsule)
    }
}

/// Gotcha: the system draws a disabled prominent button dark grey and dims its label as
/// well, so the label could not be read, whatever colour it was given. While disabled, the
/// button is therefore drawn here: a flat capsule of the same size with a quiet label.
struct PrimaryGlassButton: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.bastionAccent) private var accent

    func body(content: Content) -> some View {
        if isEnabled {
            content
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .tint(accent.fill)
                // Gotcha: in a window that is not in front the system takes the accent
                // off the button and leaves dark grey glass. The dark label, made for
                // the amber, could not be read on it; there it takes the text colour.
                .foregroundStyle(appearsActive ? Color.onBastionAccentFill : Color.bastionText)
                .fontWeight(.semibold)
                .controlSize(.extraLarge)
        } else {
            content.buttonStyle(DisabledPrimaryButtonStyle())
        }
    }
}
