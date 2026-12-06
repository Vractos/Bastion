import BastionCore
import SwiftUI

/// The colours of each accent preset, each a dark/light pair that follows
/// the system appearance. Must match the `--accent` values in `Bastion/Shield/shield.html`.
///
/// Views do not read these directly: they use `.bastionAccent` and `.bastionAccentFill`,
/// which pick the preset from the environment (`BastionAccentStyle`). Settings' swatches are
/// the exception, since each one shows its own preset.
///
/// Gotcha: `nonisolated`, because the app target puts everything on the main actor by default
/// and `BastionAccentStyle` reads these wherever SwiftUI resolves it.
nonisolated extension AccentPreset {
    /// The accent as a **foreground**: labels, icons and text. In dark mode it is the fill
    /// colour; in light mode a deeper shade, because the fill would be too pale to read on
    /// the light window.
    var foreground: Color {
        palette.foreground
    }

    /// The accent as a **fill**: the primary button, switches and the swatch in Settings,
    /// always with `onBastionAccentFill` on top. Only amber has a lighter shade for light
    /// mode; the others use the same fill in both.
    var fill: Color {
        palette.fill
    }

    private var palette: Palette {
        switch self {
        case .amber: .amber
        case .blue: .blue
        case .green: .green
        case .rose: .rose
        case .violet: .violet
        }
    }

    /// Built once per preset: a `Color` made from a dynamic `NSColor` each time it is asked
    /// for would never compare equal, and every view showing the accent would redraw.
    private struct Palette {
        static let amber = Palette(
            fill: Color(dark: 0xE8B15C, light: 0xE6AC50), foreground: Color(dark: 0xE8B15C, light: 0x835508)
        )
        static let blue = Palette(
            fill: Color(dark: 0x7FB2E6, light: 0x7FB2E6), foreground: Color(dark: 0x7FB2E6, light: 0x1F5C99)
        )
        static let green = Palette(
            fill: Color(dark: 0x86C59B, light: 0x86C59B), foreground: Color(dark: 0x86C59B, light: 0x2B6E45)
        )
        static let rose = Palette(
            fill: Color(dark: 0xE88C9A, light: 0xE88C9A), foreground: Color(dark: 0xE88C9A, light: 0xA63A4E)
        )
        static let violet = Palette(
            fill: Color(dark: 0xA99AE8, light: 0xA99AE8), foreground: Color(dark: 0xA99AE8, light: 0x5B45B0)
        )

        let fill: Color
        let foreground: Color
    }
}
