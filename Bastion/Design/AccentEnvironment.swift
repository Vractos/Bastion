import BastionCore
import SwiftUI

/// Gotcha: `nonisolated`, so `BastionAccentStyle` can read it off the main actor.
nonisolated extension EnvironmentValues {
    /// The accent preset every view below draws with. Set from the person's choice at the
    /// root of each scene (`followsAccentPreference()`); amber until then.
    @Entry var bastionAccent: AccentPreset = .standard
}

extension View {
    /// Puts the accent chosen in Settings into the environment of this view and everything
    /// in it. Applied at the root of the main window and of the menu bar panel.
    ///
    /// Gotcha: through the environment, not a global colour, and not `.id()` on the root.
    /// A global would not make SwiftUI redraw, and a new identity would throw away the
    /// state of every editor and scroll view in the window.
    func followsAccentPreference() -> some View {
        modifier(AccentFromPreferences())
    }
}

/// Reads the accent from `AppPreferences` and hands it down the environment.
private struct AccentFromPreferences: ViewModifier {
    @Environment(AppPreferences.self) private var preferences

    func body(content: Content) -> some View {
        content.environment(\.bastionAccent, preferences.accent)
    }
}
