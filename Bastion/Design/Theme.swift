import AppKit
import SwiftUI

/// Bastion's palette, each colour as a dark/light pair that follows the system appearance.
extension Color {
    static let bastionWindow = Color(dark: 0x141312, light: 0xFBFAF8)
    /// The soft glow in the window's top-left corner, fading into `bastionWindow`.
    static let bastionWindowGlow = Color(dark: 0x24221F, light: 0xE9E5DE)
    /// The selected row of the sidebar. Gotcha: on dark it is white at 8 %, because the row
    /// lies on the glass panel, where `bastionSurfaceSelected` is nearly the panel's colour.
    static let bastionSidebarSelection = Color(dark: 0xFFFFFF, darkAlpha: 0.08, light: 0xE4E1DA)
    /// Control tracks.
    static let bastionSurface = Color(dark: 0x1D1C1A, light: 0xEFEDE8)
    /// Chosen chips and rows.
    static let bastionSurfaceSelected = Color(dark: 0x292724, light: 0xE4E1DA)
    /// Hairlines, outlines and the tracks of progress lines.
    static let bastionBorder = Color(dark: 0x2B2926, light: 0xE0DDD6, increasedContrast: strongBorder)
    /// The border at its Increase Contrast strength in any appearance, for `Hairline`, which
    /// reads the setting from SwiftUI itself.
    static let bastionBorderStrong = Color(dark: strongBorder.dark, light: strongBorder.light)
    private static let strongBorder = ThemeColorPair(dark: 0x6B665F, light: 0x8F8A82)
    #if DEBUG
        /// The fill of a glass panel, as a flat colour. In the app the system
        /// draws the panels; the preview renderer fills its stand-in menu bar panel with
        /// this, so the hairlines on it have the contrast they are meant to have.
        static let bastionGlass = Color(dark: 0x2B2926, darkAlpha: 0.6, light: 0xF2F0EC, lightAlpha: 0.7)
    #endif
    /// Laid under the content of the menu bar panel, on top of the system's glass.
    /// Gotcha: the system panel is translucent, so whatever window is behind it shows
    /// through, and the palette's greys (chosen for the opaque window colour) lost their
    /// contrast. This keeps most of the window colour under the text while still letting
    /// a little of the glass through.
    /// With Increase Contrast, almost none of the glass shows through.
    static let bastionPanelBacking = Color(
        dark: 0x141312, darkAlpha: 0.72, light: 0xFBFAF8, lightAlpha: 0.72,
        increasedContrast: .init(dark: 0x141312, darkAlpha: 0.94, light: 0xFBFAF8, lightAlpha: 0.94)
    )
    /// Laid on the glass of the sidebar panel.
    /// Gotcha: on dark, system glass over the window comes out a mid grey, much lighter
    /// than the panel should be: only a shade above the window. Most of the window
    /// colour laid on it brings that back. Light is left as the system draws it.
    static let bastionSidebarShade = Color(dark: 0x141312, darkAlpha: 0.68, light: 0xFFFFFF, lightAlpha: 0)
    /// Laid on the glass thumb of a segmented control: white at 85 % on light.
    /// Gotcha: system glass on the light track comes out a little darker than the track, so
    /// the chosen option looked outlined instead of lifted. On dark the glass alone already
    /// gives the intended colour (white at 8 % over the track), so nothing is added there.
    static let bastionThumb = Color(dark: 0xFFFFFF, darkAlpha: 0, light: 0xFFFFFF, lightAlpha: 0.85)
    /// The 1 pt edge of a card drawn like glass over the desktop (onboarding's sample banner,
    /// the guide panel beside System Settings): white at 12 % on dark, catching the light like
    /// the edge of glass, and nearly white on light.
    static let bastionGlassEdge = Color(dark: 0xFFFFFF, darkAlpha: 0.12, light: 0xFFFFFF, lightAlpha: 0.9)

    static let bastionText = Color(dark: 0xF2EFEA, light: 0x1B1A18)
    static let bastionTextSecondary = Color(
        dark: 0xABA69E, light: 0x5C5852, increasedContrast: .init(dark: 0xD6D2CB, light: 0x3A3733)
    )
    static let bastionTextTertiary = Color(
        dark: 0x8A857D, light: 0x6E6962, increasedContrast: .init(dark: 0xC2BDB5, light: 0x47433E)
    )

    /// Text and icons placed on the accent fill, the same for every accent preset.
    ///
    /// The accent itself is not here: the person picks it in Settings, so it comes from the
    /// environment (`.bastionAccent`, `.bastionAccentFill`, `AccentPreset+Colors.swift`).
    /// Gotcha: never a global colour. SwiftUI would not redraw when the choice changes.
    static let onBastionAccentFill = Color(dark: 0x1A1408, light: 0x1A1408)

    /// The background of the small shield in Settings' message preview: a darker
    /// shade on dark, so the card stands off the window, and the shield's own
    /// window colour on light.
    static let bastionShieldThumbnail = Color(dark: 0x0E0D0C, light: 0xFBFAF8)

    /// A colour that follows the system appearance, from two `0xRRGGBB` values, and
    /// optionally a stronger pair for when Increase Contrast is on (System Settings >
    /// Accessibility > Display). `nonisolated` so the accent presets can be built off the
    /// main actor too.
    ///
    /// Gotcha: the high-contrast appearances can only be matched, never set or named
    /// (`NSAppearance.h`), and they are asked for first: matching only dark and light, a
    /// high-contrast appearance resolves to its normal pair, which is what a colour with no
    /// stronger pair keeps doing. Without Increase Contrast the match is dark or light, so
    /// the normal look is unchanged.
    nonisolated init(
        dark: Int, darkAlpha: CGFloat = 1, light: Int, lightAlpha: CGFloat = 1,
        increasedContrast: ThemeColorPair? = nil
    ) {
        let normal = ThemeColorPair(dark: dark, darkAlpha: darkAlpha, light: light, lightAlpha: lightAlpha)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [
                .accessibilityHighContrastDarkAqua, .accessibilityHighContrastAqua, .darkAqua, .aqua,
            ])
            let isHighContrast = match == .accessibilityHighContrastDarkAqua || match == .accessibilityHighContrastAqua
            let pair = isHighContrast ? (increasedContrast ?? normal) : normal
            let isDark = match == .darkAqua || match == .accessibilityHighContrastDarkAqua
            return isDark
                ? NSColor(hex: pair.dark, alpha: pair.darkAlpha)
                : NSColor(hex: pair.light, alpha: pair.lightAlpha)
        })
    }
}

extension Font {
    /// The large countdown numerals: light weight and fixed-width digits, so the time does
    /// not jitter as it counts.
    ///
    /// Gotcha: between two digits the system font swaps in a colon that is raised to the
    /// middle of the digits (a contextual alternate). The countdown keeps the colon on the
    /// baseline, so that swap is switched off here, which SwiftUI's own `Font` cannot do.
    static func countdown(size: CGFloat) -> Font {
        let fixedWidthDigits: [NSFontDescriptor.FeatureKey: Int] = [
            .typeIdentifier: kNumberSpacingType,
            .selectorIdentifier: kMonospacedNumbersSelector,
        ]
        let plainColon: [NSFontDescriptor.FeatureKey: Int] = [
            .typeIdentifier: kContextualAlternatesType,
            .selectorIdentifier: kContextualAlternatesOffSelector,
        ]
        let descriptor = NSFont.systemFont(ofSize: size, weight: .light).fontDescriptor
            .addingAttributes([.featureSettings: [fixedWidthDigits, plainColon]])
        guard let font = NSFont(descriptor: descriptor, size: size) else {
            return .system(size: size, weight: .light).monospacedDigit()
        }
        return Font(font)
    }
}

extension NSColor {
    fileprivate nonisolated convenience init(hex: Int, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
