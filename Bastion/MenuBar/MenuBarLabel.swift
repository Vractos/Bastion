import BastionCore
import SwiftUI

/// What sits in the menu bar: the mark, with its door closed while a session runs, and for
/// a moment when onboarding's window has just flown into it (`MenuBarGlyphHighlight`).
///
/// Gotcha: an image, not `ClosedGateMark` itself. A menu bar item draws images and text
/// reliably, a SwiftUI shape not.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    private let highlight = MenuBarGlyphHighlight.shared

    var body: some View {
        let isSessionRunning = model.isSessionRunning
        // The highlight changes only the picture: the item says "session running" only when
        // one is.
        Image(nsImage: isSessionRunning || highlight.isLit ? MenuBarGlyph.sessionRunning : MenuBarGlyph.idle)
            .accessibilityLabel(isSessionRunning ? "Bastion, session running" : "Bastion")
            // This view lives as long as the app does, so it is the one that hands the
            // window-opening action to code outside SwiftUI (`AppDelegate`).
            .onAppear { MainWindowOpener.shared.remember(openWindow) }
    }
}
