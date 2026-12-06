import SwiftUI

/// A button in the title bar: a small capsule of neutral system glass with an icon and a
/// title, 28 pt high.
///
/// Gotcha: `.buttonStyle(.glass)` only comes 24 or 36 pt high, so the capsule is the system
/// glass effect on a plain button. Put it in a toolbar item whose shared background is
/// hidden, or the system draws its own, larger capsule around it.
struct TitleBarButton: View {
    private let title: String
    private let icon: LineIcon.Glyph
    private let action: () -> Void

    init(_ title: String, icon: LineIcon.Glyph, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                LineIcon(icon)
                    .sized()
                    .foregroundStyle(Color.bastionTextSecondary)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.bastionText)
            }
            .padding(.leading, 8)
            .padding(.trailing, 10)
            .frame(height: 28)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
