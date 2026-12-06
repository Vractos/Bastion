import BastionCore
import BastionWording
import SwiftUI

/// A strip of menu bar for the last step: two plain outlines standing for other items,
/// Bastion's idle glyph on a highlighted tile ringed in the accent, and the date and time as
/// the menu bar shows them. 608 × 34.
///
/// Gotcha: dark in both appearances, with white items, as a menu bar over a dark desktop.
/// Its colours are its own for that reason and do not follow the window's palette.
struct MenuBarSketch: View {
    private static let bar = Color(dark: 0x0E0D0C, light: 0x0E0D0C)
    private static let item = Color(dark: 0xF2F2F2, light: 0xF2F2F2)

    @Environment(\.bastionAccent) private var accent

    var body: some View {
        HStack(spacing: 18) {
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)
                .frame(width: 16, height: 12)
            Circle()
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)
                .frame(width: 14, height: 14)
            glyphTile
            TimelineView(.everyMinute) { context in
                Text(menuBarTime(of: context.date))
                    .font(.system(size: 13))
                    .lineHeight(.exact(points: 16))
                    .foregroundStyle(MenuBarSketch.item.opacity(0.8))
                    .lineLimit(1)
            }
        }
        // 16 inside the 1 pt edge, which is an overlay and takes no room.
        .padding(.horizontal, 17)
        .frame(width: 608, height: 34)
        .background(MenuBarSketch.bar, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bastionBorder, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bastion’s item in the menu bar, next to the clock")
    }

    /// The idle glyph (the arch without its door), highlighted as a chosen menu bar item and
    /// ringed 2 pt outside its tile.
    private var glyphTile: some View {
        MenuBarGlyphShape(showsDoor: false)
            .fill(MenuBarSketch.item)
            .frame(width: MenuBarGlyph.size.width, height: MenuBarGlyph.size.height)
            .frame(width: 30, height: 24)
            .background(Color.white.opacity(0.12), in: .rect(cornerRadius: 6))
            .overlay(
                // Gotcha: insetting a rounded rectangle changes its corners too, so this is
                // the tile's 6 pt corner grown to 7 on the line 1 pt outside it.
                RoundedRectangle(cornerRadius: 6)
                    .inset(by: -1)
                    .stroke(accent.fill.opacity(0.7), lineWidth: 2)
            )
    }

    /// "Mon 23 Nov 14:42": the short day and month the menu bar's clock shows, and the time
    /// in the system's 12 or 24-hour setting.
    private func menuBarTime(of date: Date) -> String {
        "\(date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) \(date.clockTime())"
    }
}
