import BastionCore
import SwiftUI

/// The "…" button at the end of a list's title row: the glyph alone at rest, on a fill while
/// the pointer is over it, as a borderless menu button looks.
///
/// Gotcha: `.buttonStyle(.plain)`, not `.borderless`. A borderless menu button is drawn by
/// AppKit, which leaves out a label that is a shape, so the button was invisible.
struct ListMenuButton: View {
    let list: BlockList
    let pendingDeletion: PendingChangeStatus?
    let actions: ListActions

    @State private var isHovered = false

    var body: some View {
        Menu {
            ListMenuItems(list: list, pendingDeletion: pendingDeletion, actions: actions)
        } label: {
            LineIcon(.more)
                .sized()
                .foregroundStyle(isHovered ? Color.bastionText : Color.bastionTextSecondary)
                .frame(width: 28, height: 22)
                .background(isHovered ? Color.bastionSurfaceSelected : Color.clear, in: .rect(cornerRadius: 6))
                .contentShape(.rect(cornerRadius: 6))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHovered = $0 }
        .help(pendingDeletion == nil ? "Rename, suggestions, delete" : "Rename, keep list")
        .accessibilityLabel("Actions for \(list.name)")
    }
}
