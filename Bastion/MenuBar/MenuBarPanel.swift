import BastionCore
import SwiftUI

/// The panel under the menu bar item: start a session with one click, or watch the running
/// one count down. Its glass, edge, corners and shadow are the system's.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if model.hasStatus {
                if let session = model.session {
                    MenuBarSessionContent(
                        session: session,
                        blocksAlwaysOnToo: model.hasPermanentBlocks
                    )
                } else {
                    MenuBarIdleContent(
                        lists: model.lists, alwaysOnRuleCount: model.alwaysOnRules.count,
                        isAdultPresetEnabled: model.isAdultPresetEnabled
                    )
                }
            } else {
                // No snapshot from the daemon yet: the header says why.
                MenuBarBrandHeader()
            }
            MenuBarOpenRow()
        }
        // Gotcha: 17, not 16. The panel's 320 pt include a 1 pt edge around 16 pt of padding;
        // here the edge is the system's, outside the view. Content is 286 pt wide either way.
        .padding(17)
        .frame(width: 320)
        .background(Color.bastionPanelBacking)
        .followsAccentPreference()
    }
}
