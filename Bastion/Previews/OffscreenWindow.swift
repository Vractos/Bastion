#if DEBUG
    import AppKit

    /// A window that is never put on screen but answers as if it were on a 2x display.
    ///
    /// Gotcha: a window that is on no screen takes the scale of the main display. On an
    /// external 1x monitor all text was drawn at 1x and only then enlarged, which made every
    /// picture blurry.
    final class OffscreenWindow: NSWindow {
        static let scale: CGFloat = 2

        override var backingScaleFactor: CGFloat { OffscreenWindow.scale }
    }
#endif
