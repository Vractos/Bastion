import BastionCore
import SwiftUI

/// The root of the guide panel's window: `SettingsGuideView` in the chosen accent, with
/// transparent room around it for its shadow.
///
/// Plain values, so `SettingsGuidePanel` changes what it shows by handing its hosting view a
/// new root. The view keeps its state through that (the check draws on, the ring keeps its
/// place), because it stays at the same place in the tree.
struct SettingsGuidePanelRoot: View {
    /// The transparent margin around the panel, inside its window. The shadow falls 16 pt
    /// down and blurs about 40, so most of the room is below.
    ///
    /// Gotcha: the window is larger than the panel by exactly this much.
    /// `SettingsGuidePanel` places the panel itself, not the window, 16 pt from System
    /// Settings, so it adds these back. The room on the side of System Settings reaches over
    /// the edge of its window: clicks go through where the room is fully transparent, but
    /// not through the shadow itself, so the room is kept no larger than the shadow needs.
    static let shadowRoom = EdgeInsets(top: 24, leading: 40, bottom: 64, trailing: 40)

    let guide: SettingsGuide
    let isDone: Bool
    let accent: AccentPreset
    let onClose: () -> Void

    var body: some View {
        SettingsGuideView(guide: guide, isDone: isDone, onClose: onClose)
            .padding(SettingsGuidePanelRoot.shadowRoom)
            // The window keeps the height it opened with; a shorter done state stays up
            // against the top instead of moving the panel.
            .frame(maxHeight: .infinity, alignment: .top)
            .environment(\.bastionAccent, accent)
    }
}
