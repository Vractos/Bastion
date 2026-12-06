import SwiftUI

/// A screen's "New …" button in the title bar, after the screen's name.
struct NewItemToolbarItem: ToolbarContent {
    private let title: String
    private let help: String
    private let action: () -> Void

    init(_ title: String, help: String, action: @escaping () -> Void) {
        self.title = title
        self.help = help
        self.action = action
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            TitleBarButton(title, icon: .plus, action: action)
                .help(help)
                // Gotcha: the system puts the item 8 pt from the window's edge; it
                // should end where the content does.
                .padding(.trailing, MainWindow.titleBarTrailingPadding)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
