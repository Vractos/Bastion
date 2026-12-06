import AppKit
import SwiftUI

/// Hands the `NSWindow` this view is in to a closure, for what SwiftUI cannot do to its own
/// window: the onboarding window's flight into the menu bar (`MenuBarFlight`). Put it in a
/// `.background`; it draws nothing.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    /// Gotcha: the view is not in a window yet while SwiftUI makes and first updates it; it
    /// is once this update has been laid out, so the window is read one turn later.
    func updateNSView(_ nsView: NSView, context: Context) {
        let onWindow = onWindow
        Task { @MainActor in
            if let window = nsView.window {
                onWindow(window)
            }
        }
    }
}
