#if DEBUG
    import AppKit
    import SwiftUI

    /// The menu bar glyph as the system gets it: both images at their 18 pt, then each drawn
    /// into a bitmap of 1x and of 2x pixels and enlarged without smoothing, so every pixel
    /// shows as a square and an edge between two pixels would show as a grey column.
    struct MenuBarGlyphPreview: View {
        /// The enlarged pictures, in points.
        private static let enlargedSize: CGFloat = 144

        var body: some View {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    realSize(MenuBarGlyph.idle, caption: "Idle")
                    realSize(MenuBarGlyph.sessionRunning, caption: "Session running")
                }
                HStack(alignment: .top, spacing: 16) {
                    enlarged(MenuBarGlyph.idle, scale: 1, caption: "Idle · 1x")
                    enlarged(MenuBarGlyph.sessionRunning, scale: 1, caption: "Session running · 1x")
                    enlarged(MenuBarGlyph.idle, scale: 2, caption: "Idle · 2x")
                    enlarged(MenuBarGlyph.sessionRunning, scale: 2, caption: "Session running · 2x")
                }
            }
            .padding(24)
            .background(Color.bastionWindow)
        }

        private func realSize(_ image: NSImage, caption: String) -> some View {
            HStack(spacing: 8) {
                Image(nsImage: image)
                    .renderingMode(.template)
                    .foregroundStyle(Color.bastionText)
                    .frame(width: MenuBarGlyph.size.width, height: MenuBarGlyph.size.height)
                Text(caption)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
        }

        private func enlarged(_ image: NSImage, scale: Int, caption: String) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if let pixels = MenuBarGlyphPreview.pixels(of: image, scale: scale) {
                        Image(nsImage: pixels)
                            .renderingMode(.template)
                            .interpolation(.none)
                            .resizable()
                            .foregroundStyle(Color.bastionText)
                    } else {
                        Text("Could not be drawn")
                            .typeScale(.caption)
                            .foregroundStyle(Color.bastionTextSecondary)
                    }
                }
                .frame(width: MenuBarGlyphPreview.enlargedSize, height: MenuBarGlyphPreview.enlargedSize)
                .background(Color.bastionSurface)
                Text(caption)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
        }

        /// The image drawn into a bitmap of exactly `scale` pixels per point, as the menu bar
        /// of a screen of that scale would draw it.
        private static func pixels(of image: NSImage, scale: Int) -> NSImage? {
            let side = Int(MenuBarGlyph.size.width) * scale
            guard let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
                return nil
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
            NSGraphicsContext.restoreGraphicsState()
            let pixels = NSImage(size: NSSize(width: side, height: side))
            pixels.addRepresentation(bitmap)
            return pixels
        }
    }
#endif
