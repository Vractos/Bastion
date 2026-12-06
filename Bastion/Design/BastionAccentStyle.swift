import BastionCore
import SwiftUI

/// The accent the person picked in Settings, as a shape style: `.foregroundStyle(.bastionAccent)`,
/// `.fill(.bastionAccentFill)`. It reads the preset from the environment where it is drawn
/// (`EnvironmentValues.bastionAccent`), so every use follows a new choice at once.
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and SwiftUI resolves shape styles wherever it draws.
nonisolated struct BastionAccentStyle: ShapeStyle {
    enum Role {
        /// Labels, icons and text (`AccentPreset.foreground`).
        case foreground
        /// Buttons, switches and badges (`AccentPreset.fill`).
        case fill
    }

    let role: Role

    func resolve(in environment: EnvironmentValues) -> Color {
        let accent = environment.bastionAccent
        switch role {
        case .foreground: return accent.foreground
        case .fill: return accent.fill
        }
    }
}

extension ShapeStyle where Self == BastionAccentStyle {
    /// The accent as a foreground: labels, icons and text.
    static var bastionAccent: BastionAccentStyle {
        BastionAccentStyle(role: .foreground)
    }

    /// The accent as a fill: the primary button and switches.
    static var bastionAccentFill: BastionAccentStyle {
        BastionAccentStyle(role: .fill)
    }
}
