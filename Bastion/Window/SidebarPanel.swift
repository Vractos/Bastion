import SwiftUI

/// The floating panel behind the sidebar: system glass with rounded corners,
/// 8 pt inside the window on every side, reaching up under the title bar so the window
/// buttons lie on it.
///
/// Gotcha: this is drawn here because the system's own sidebar cannot look like it. On
/// macOS 27 the sidebar of a `NavigationSplitView` is a glass view that fills its column from
/// edge to edge (measured in the running window: 0, 0, 220 × 700), and nothing insets it.
struct SidebarPanel: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color.bastionSidebarShade)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.top, MainWindow.contentInset)
            // Gotcha: only works because the sidebar's own frame starts right under the
            // title bar. A view that does not touch the safe area's edge does not grow
            // into it.
            .ignoresSafeArea(.container, edges: .top)
    }
}
