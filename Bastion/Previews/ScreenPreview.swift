#if DEBUG
    import SwiftUI

    /// One main-window screen on its own: on the window colour, inside the margins the main
    /// window gives it, without the sidebar and the title bar.
    struct ScreenPreview: View {
        let screen: MainWindow.Screen
        /// The scene's chosen lists, open list and rename, as `MainWindow` hands them on.
        var startState = ScreenStartState.standard

        @Environment(AppModel.self) private var model

        var body: some View {
            content
                .mainWindowContentMargins()
                .background(Color.bastionWindow)
        }

        @ViewBuilder private var content: some View {
            if model.hasStatus {
                ScreenContent(screen: screen, startState: startState)
            }
        }
    }
#endif
