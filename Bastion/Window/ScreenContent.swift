import BastionCore
import SwiftUI

/// The screen the sidebar has chosen, started in `startState`. The main window shows it
/// once the daemon has answered, and so does the preview of a single screen.
struct ScreenContent: View {
    let screen: MainWindow.Screen
    let startState: ScreenStartState

    @Environment(AppModel.self) private var model

    var body: some View {
        switch screen {
        case .now:
            NowScreen(
                initiallyChosenListIDs: startState.chosenListIDs, initiallyAddedRules: startState.chosenRules,
                initialSiteText: startState.siteText
            )
        case .blockLists:
            BlockListsScreen(
                initialSelection: startState.openList, initialRenameText: startState.renameText,
                listsAtStart: model.lists
            )
        case .schedules: SchedulesScreen()
        case .limits: LimitsScreen()
        case .settings: SettingsScreen()
        }
    }
}
