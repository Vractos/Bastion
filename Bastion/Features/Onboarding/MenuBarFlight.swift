import AppKit
import OSLog
import QuartzCore

/// The end of onboarding: the window shrinks into Bastion's menu bar item and fades out
/// there, so the person sees where Bastion lives from now on. The item's door then fills
/// for a moment (`MenuBarGlyphHighlight`).
enum MenuBarFlight {
    private static let flightDuration = 0.45
    private static let fadeDuration = 0.2
    /// The window's size when it reaches the item, as a share of its own.
    private static let landingScale: CGFloat = 0.2
    /// The corner radius the system gives the onboarding window (titled, no toolbar).
    ///
    /// Gotcha: AppKit has no public way to read it; 16 pt is what macOS 27 draws for this
    /// kind of window. The window server rounds the corners and draws the shadow, so neither
    /// is in the picture `cacheDisplay` takes, and the picture puts both back.
    private static let windowCornerRadius: CGFloat = 16

    /// Shrinks `window` to 20 % toward the menu bar item and fades it out (0.45 s, ease-in-out),
    /// then calls `completion` (which closes it). Without a position for the item, or with
    /// Reduce Motion (NSWorkspace.shared.accessibilityDisplayShouldReduceMotion), a plain
    /// 0.2 s fade.
    ///
    /// The window is ordered out (hidden, not closed) before `completion` runs, so closing
    /// it there never shows it again for a frame.
    static func fly(_ window: NSWindow, completion: @escaping @MainActor () -> Void) {
        Task {
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                let itemFrame = menuBarItemFrame(near: window),
                let ghost = makeGhost(of: window)
            {
                await fly(ghost, into: itemFrame, hiding: window)
            } else {
                await fade(window)
            }
            completion()
            MenuBarGlyphHighlight.shared.flash()
        }
    }

    private static func fade(_ window: NSWindow) async {
        await NSAnimationContext.runAnimationGroup { context in
            context.duration = fadeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 0
        }
        window.orderOut(nil)
        // Back to opaque while hidden, in case the same window is shown again.
        window.alphaValue = 1
    }

    /// Where Bastion's menu bar item is on screen, in AppKit's screen coordinates.
    ///
    /// Gotcha: undocumented. AppKit puts each status item in a small window of its own, of a
    /// private class whose name contains "StatusBarWindow", and that window's frame is the
    /// item's. A future macOS may name it differently, and an item hidden by the system
    /// (System Settings > Menu Bar, or no room left of the notch) has no frame on any screen.
    /// Either way this finds nothing, and the window only fades.
    private static func menuBarItemFrame(near window: NSWindow) -> CGRect? {
        let items = NSApplication.shared.windows.filter { candidate in
            candidate !== window && candidate.isVisible
                && NSStringFromClass(type(of: candidate)).contains("StatusBarWindow")
                && !candidate.frame.isEmpty
                && NSScreen.screens.contains { $0.frame.intersects(candidate.frame) }
        }
        if items.isEmpty {
            AppLog.window.notice("The menu bar item was not found; the onboarding window fades out instead.")
        }
        // With a menu bar on each screen, the item on the window's own screen.
        let onSameScreen = items.first { item in
            window.screen.map { $0.frame.intersects(item.frame) } ?? false
        }
        return (onSameScreen ?? items.first)?.frame
    }

    // MARK: - The picture that flies

    /// Gotcha: a picture of the window flies, not the window, because the real window cannot
    /// be scaled. Resizing it would lay out its content again at every frame (and the
    /// onboarding window has a fixed size), and AppKit has no public transform for a window.
    /// The picture is taken with `cacheDisplay`, which may draw glass flatter than the window
    /// server does; for under half a second of shrinking and fading, that does not show.
    ///
    /// Returns a borderless window that ignores the mouse, holding the layer that flies (it
    /// casts the shadow) with the picture clipped to the window's corners inside it, or `nil`
    /// when the window cannot be drawn.
    private static func makeGhost(of source: NSWindow) -> (window: NSWindow, layer: CALayer)? {
        // The frame view, not the content view, so the title bar area is in the picture.
        guard let frameView = source.contentView?.superview,
            let bitmap = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)
        else {
            return nil
        }
        frameView.cacheDisplay(in: frameView.bounds, to: bitmap)
        guard let picture = bitmap.cgImage else {
            return nil
        }

        let window = NSWindow(contentRect: source.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        // Gotcha: the default for a window made in code is to release itself on close,
        // which over-releases under ARC.
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        // Above the menu bar, so the picture flies into the item and not under it.
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let content = NSView()
        content.wantsLayer = true
        window.contentView = content

        let bounds = CGRect(origin: .zero, size: source.frame.size)
        // Two layers: a layer that clips cannot cast a shadow outside itself.
        let layer = CALayer()
        layer.bounds = bounds
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.4
        layer.shadowRadius = 20
        layer.shadowOffset = CGSize(width: 0, height: -10)
        // A path, so Core Animation does not work the shadow out from the picture's alpha
        // at every frame of the flight.
        layer.shadowPath = CGPath(
            roundedRect: bounds, cornerWidth: windowCornerRadius, cornerHeight: windowCornerRadius, transform: nil
        )

        let pictureLayer = CALayer()
        pictureLayer.frame = bounds
        pictureLayer.contents = picture
        pictureLayer.contentsScale = source.backingScaleFactor
        pictureLayer.contentsGravity = .resize
        pictureLayer.cornerRadius = windowCornerRadius
        pictureLayer.masksToBounds = true
        layer.addSublayer(pictureLayer)

        content.layer?.addSublayer(layer)
        return (window, layer)
    }

    /// Stretches the ghost over the window and the item, swaps the window for the picture,
    /// and moves the picture into the item while it shrinks and fades. Returns once it has
    /// landed and the picture is gone.
    private static func fly(
        _ ghost: (window: NSWindow, layer: CALayer), into itemFrame: CGRect, hiding source: NSWindow
    ) async {
        let sourceFrame = source.frame
        let stage = sourceFrame.union(itemFrame)
        ghost.window.setFrame(stage, display: false)
        // In the stage's own coordinates, y going up like AppKit's screen coordinates.
        let start = CGPoint(x: sourceFrame.midX - stage.minX, y: sourceFrame.midY - stage.minY)
        let end = CGPoint(x: itemFrame.midX - stage.minX, y: itemFrame.midY - stage.minY)

        let layer = ghost.layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = start
        CATransaction.commit()

        ghost.window.orderFrontRegardless()
        source.orderOut(nil)

        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: start)
        move.toValue = NSValue(point: end)
        let shrink = CABasicAnimation(keyPath: "transform.scale")
        shrink.fromValue = 1
        shrink.toValue = landingScale
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        let flight = CAAnimationGroup()
        flight.animations = [move, shrink, fade]
        flight.duration = flightDuration
        flight.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        // The layer's own values are the landing ones, so nothing snaps back at the end.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.position = end
        layer.transform = CATransform3DMakeScale(landingScale, landingScale, 1)
        layer.opacity = 0
        layer.add(flight, forKey: "flight")
        CATransaction.commit()

        // Gotcha: waits on the clock instead of the animation's completion block, which Core
        // Animation calls from its own thread. Cancellation is the only way the wait ends
        // early, and the picture still has to go then.
        do {
            try await Task.sleep(for: .seconds(flightDuration))
        } catch {
            AppLog.window.notice("The flight to the menu bar was cut short.")
        }
        ghost.window.orderOut(nil)
    }
}
