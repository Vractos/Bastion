import SwiftUI

/// The content of the sidebar: the screens, and at the bottom whether Bastion is doing its
/// job. The glass panel behind it is `SidebarPanel`; the window buttons above it are the
/// system's.
///
/// Gotcha: a plain stack, not a `List`. The sidebar list style decides its own row inset,
/// row gap, icon colour (the system accent) and badge, none of which can be set to the
/// values used here.
///
/// Gotcha: the keyboard focus is on the group of rows, as on a system sidebar, and not on
/// one row. When each row could take it, the window opened with a focus ring around the
/// first row, which read as a second selection. The chosen row is what shows where you
/// are; the up and down arrow keys move it.
struct Sidebar: View {
    @Binding var selection: MainWindow.Screen
    /// When the running session ends, counted down on the Now row. `nil` while none runs.
    let sessionEndTime: Date?
    /// Changes waiting out their cooldown, shown on the Settings row.
    let pendingChangeCount: Int

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                ForEach(MainWindow.Screen.allCases) { screen in
                    SidebarRow(
                        screen: screen,
                        isSelected: screen == selection,
                        countdownEnd: screen == .now ? sessionEndTime : nil,
                        badgeCount: screen == .settings ? pendingChangeCount : 0
                    ) {
                        selection = screen
                    }
                }
            }
            .focusable()
            .focusEffectDisabled()
            .onMoveCommand(perform: moveSelection)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Spacer(minLength: 0)

            ProtectionStatus()
        }
    }

    private func moveSelection(_ direction: MoveCommandDirection) {
        let screens = MainWindow.Screen.allCases
        guard let index = screens.firstIndex(of: selection) else {
            return
        }
        switch direction {
        case .up where index > 0:
            selection = screens[index - 1]
        case .down where index < screens.count - 1:
            selection = screens[index + 1]
        default:
            break
        }
    }
}
