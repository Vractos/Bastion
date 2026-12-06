import AppKit
import SwiftUI

/// The last row of the panel: opens the main window and brings it to the front, or
/// onboarding in its place while it is not done.
struct MenuBarOpenRow: View {
    var body: some View {
        Button(action: openMainWindow) {
            HStack(alignment: .center, spacing: 12) {
                Text("Open Bastion")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionText)
                Spacer(minLength: 0)
                LineIcon(.chevronRight)
                    .sized()
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            // The line and the 14 pt under it are part of the label, so the whole row
            // answers a click and not only the 18 pt of the text.
            .padding(.top, 15)
            .overlay(alignment: .top) { Hairline() }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Through `MainWindowOpener`, not this view's own `openWindow`, so the gate decides
    /// between onboarding and the main window, as it does for a reopen.
    private func openMainWindow() {
        MainWindowOpener.shared.open()
        NSApplication.shared.activate()
    }
}
