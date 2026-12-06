import SwiftUI

/// One screen in the sidebar: an icon, the screen's name and a slot for the time left in a
/// session or for a count.
///
/// Gotcha: the chosen row is a flat neutral fill, never the system accent and never glass:
/// it already lies on the glass panel of the sidebar.
struct SidebarRow: View {
    let screen: MainWindow.Screen
    let isSelected: Bool
    /// Counted down to in the trailing slot. Comes before the count.
    var countdownEnd: Date?
    /// Shown in the trailing slot when above zero.
    var badgeCount = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                LineIcon(screen.icon)
                    .sized()
                Text(screen.rawValue)
                    .typeScale(.body, weight: isSelected ? .medium : .regular)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailingSlot
            }
            .foregroundStyle(isSelected ? Color.bastionText : Color.bastionTextSecondary)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8).fill(Color.bastionSidebarSelection)
                }
            }
            .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        // The group of rows takes the keyboard focus, not each row (see `Sidebar`).
        .focusable(false)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Always there, also when empty, so the name has the same width on every row.
    ///
    /// Gotcha: a `ZStack`, not a `Group`. A frame on a `Group` goes to each of its children,
    /// and an empty one has none, so the slot would vanish from a row with nothing to show.
    private var trailingSlot: some View {
        ZStack {
            if let countdownEnd {
                SidebarCountdown(endTime: countdownEnd)
            } else if badgeCount > 0 {
                SidebarBadge(count: badgeCount)
            }
        }
        .frame(minWidth: 20, minHeight: 18, alignment: .trailing)
    }
}
