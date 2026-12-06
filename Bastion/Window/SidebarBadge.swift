import BastionWording
import SwiftUI

/// The count of changes waiting out their cooldown. Pending state, so it is in the accent.
struct SidebarBadge: View {
    let count: Int

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("\(count)")
            .font(.system(size: 11, weight: .semibold))
            .lineHeight(.exact(points: 14))
            .foregroundStyle(.bastionAccent)
            .padding(.horizontal, 6)
            .frame(minWidth: 20, minHeight: 18)
            .background(BastionAccentStyle.bastionAccentFill.opacity(colorScheme == .dark ? 0.16 : 0.30), in: .capsule)
            .accessibilityLabel(CountText.text(count, one: "pending change", other: "pending changes"))
    }
}
