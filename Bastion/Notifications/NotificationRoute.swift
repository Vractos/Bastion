import BastionCore

/// Where a click on a banner leads: the main window, on the screen that shows what the
/// banner is about. The banner carries its kind in its `userInfo` under `kindKey`.
enum NotificationRoute {
    nonisolated static let kindKey = "kind"

    static func screen(for kind: NotificationKind) -> MainWindow.Screen {
        switch kind {
        case .sessionEnded: .now
        case .limitAlmostUsed, .limitUsedUp: .limits
        case .changeTookEffect, .passBack: .settings
        }
    }
}
