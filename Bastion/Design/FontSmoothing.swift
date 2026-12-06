import Foundation

/// How heavy the system draws the app's text.
enum FontSmoothing {
    /// Draws text at its own weight, without the system's thickening. Call once, before
    /// anything is drawn.
    ///
    /// Gotcha: by default macOS thickens every glyph a little ("font smoothing"), which a
    /// browser with `-webkit-font-smoothing: antialiased` does not. Measured in the previews,
    /// text carried about a quarter more ink with it than without, so medium read as
    /// semibold, most of all on dark. The system reads the key when it first draws text. It
    /// is registered as a default and never saved, so `defaults write com.vinicius.Bastion
    /// AppleFontSmoothing -int 2` still brings the system's look back.
    static func turnOff() {
        UserDefaults.standard.register(defaults: ["AppleFontSmoothing": 0])
    }
}
