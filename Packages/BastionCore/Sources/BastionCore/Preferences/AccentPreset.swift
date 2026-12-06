/// The accent colours the user can pick in Settings. Only the names live here: the core
/// imports no SwiftUI, so the colours themselves are in the app (`AccentPreset+Colors.swift`)
/// and in the shield page.
///
/// Cosmetic: the app keeps the choice in its own preferences and the daemon never reads it,
/// because no colour changes what is blocked.
///
/// Gotcha: the raw values travel in the shield page's address (`accent=blue`). They must
/// match the names `Bastion/Shield/shield.html` accepts; the page falls back to amber for
/// any other value.
public enum AccentPreset: String, CaseIterable, Codable, Sendable {
    case amber
    case blue
    case green
    case rose
    case violet

    /// What a fresh install uses. The app icon keeps its amber door whatever is picked.
    public static let standard = AccentPreset.amber
}
