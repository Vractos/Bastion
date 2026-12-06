#if DEBUG
    import SwiftUI

    /// The guide panel beside System Settings (`SettingsGuideView`), held still, waiting for
    /// Dia's Automation switch or done. It sits on the window colour with the room its
    /// window gives it for the shadow (`SettingsGuidePanelRoot.shadowRoom`); the real panel
    /// floats over the desktop and System Settings. The row's icon is the plain square the
    /// panel draws without one: the renderer asks the system for nothing.
    struct SettingsGuidePreview: View {
        let isDone: Bool

        /// Dia's guide, as the Browser access step shows it. The address is never opened.
        private static var guide: SettingsGuide {
            SettingsGuide.automation(
                browserName: ScriptableBrowser.dia.name, icon: nil,
                settingsURL: URL(filePath: "/System/Applications/System Settings.app")
            )
        }

        var body: some View {
            SettingsGuideView(guide: SettingsGuidePreview.guide, isDone: isDone, isAnimated: false, onClose: {})
                .padding(SettingsGuidePanelRoot.shadowRoom)
                .background(Color.bastionWindow)
        }
    }
#endif
