#if DEBUG
    import AppKit
    import SwiftUI

    /// Draws a view into a PNG through a window that is never put on screen.
    struct OffscreenSnapshot {
        /// How long the view gets to settle (`onAppear`, layout, bridged title and toolbar)
        /// before it is drawn. Under a second, so a one-second countdown does not tick.
        private static let settlingTime = 0.3

        /// The size in points, or `nil` to use the size the view asks for.
        let size: CGSize?
        let theme: PreviewTheme
        /// Draw the window's own frame (title bar, toolbar) around the view.
        let showsWindowFrame: Bool

        func png(of view: some View) throws(LayerTreePicture.Failure) -> Data {
            let host = NSHostingView(rootView: OffscreenSnapshot.asInActiveWindow(view))
            if showsWindowFrame {
                host.sceneBridgingOptions = .all
            }
            let window = OffscreenWindow(
                contentRect: NSRect(origin: .zero, size: size ?? host.fittingSize),
                styleMask: showsWindowFrame
                    ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
                    : [.borderless],
                backing: .buffered,
                defer: false
            )
            // Gotcha: the default is to release on close, which over-releases under ARC.
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: theme.appearanceName)
            // Stands in for `containerBackground(_:for: .window)`, which only a SwiftUI
            // window scene honours.
            window.backgroundColor = NSColor(Color.bastionWindow)
            window.contentView = host
            defer { window.close() }

            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: OffscreenSnapshot.settlingTime))
            host.layoutSubtreeIfNeeded()

            let drawn = (showsWindowFrame ? host.superview : nil) ?? host
            let picture = LayerTreePicture(
                size: drawn.bounds.size,
                scale: OffscreenWindow.scale,
                isFlipped: drawn.layer?.isGeometryFlipped ?? drawn.isFlipped,
                background: OffscreenSnapshot.windowColor(in: window)
            )
            return try picture.png(taking: drawn.layer?.sublayers ?? [])
        }

        /// Gotcha: a window that is not on screen is never the active one, and controls in a
        /// background window are drawn washed out (glass buttons with grey labels). These two
        /// values make SwiftUI draw them as in the front window. What AppKit draws itself, the
        /// window title and the three window buttons, stays in its background look.
        private static func asInActiveWindow(_ view: some View) -> some View {
            view
                .environment(\.appearsActive, true)
                .environment(\.controlActiveState, .key)
        }

        /// Gotcha: the palette colours pick dark or light from the *current drawing*
        /// appearance, which is the system's, not the window's, unless it is set here.
        private static func windowColor(in window: NSWindow) -> CGColor {
            var color = NSColor.windowBackgroundColor.cgColor
            window.effectiveAppearance.performAsCurrentDrawingAppearance {
                color = NSColor(Color.bastionWindow).cgColor
            }
            return color
        }
    }
#endif
