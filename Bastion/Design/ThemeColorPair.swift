import Foundation

/// A palette colour's dark and light values, as `0xRRGGBB` with an opacity each. The palette
/// gives some colours a second, stronger pair for Increase Contrast (`Color(dark:light:)`).
///
/// `nonisolated` because the colour's dynamic provider reads it wherever AppKit resolves it.
nonisolated struct ThemeColorPair: Sendable {
    let dark: Int
    var darkAlpha: CGFloat = 1
    let light: Int
    var lightAlpha: CGFloat = 1
}
