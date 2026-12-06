import AppKit
import SwiftUI

/// The picture of the menu bar item: the arch of the Closed gate mark with an empty opening
/// while nothing runs, and with its solid door during a session.
///
/// Template images, so the system colours them for a light or dark menu bar and for the
/// highlighted item. 18 pt, the height of the system's own items, drawn on whole pixels:
/// a 2 pt arch, a 2 pt gap and a 6 pt door (`MenuBarGlyphShape`).
enum MenuBarGlyph {
    static let idle = image(showsDoor: false)
    static let sessionRunning = image(showsDoor: true)

    static let size = CGSize(width: 18, height: 18)

    private static func image(showsDoor: Bool) -> NSImage {
        // Gotcha: flipped, because `MenuBarGlyphShape` is drawn with the y axis pointing
        // down. And `@Sendable`: AppKit calls this on whatever thread draws the image, and a
        // closure left on the main actor stops the app when it is entered from another one.
        let image = NSImage(size: size, flipped: true) { @Sendable rect in
            draw(showsDoor: showsDoor, in: rect)
        }
        image.isTemplate = true
        return image
    }

    private nonisolated static func draw(showsDoor: Bool, in rect: CGRect) -> Bool {
        guard let context = NSGraphicsContext.current?.cgContext else {
            return false
        }
        context.addPath(MenuBarGlyphShape(showsDoor: showsDoor).path(in: rect).cgPath)
        context.setFillColor(.black)
        context.fillPath()
        return true
    }
}
