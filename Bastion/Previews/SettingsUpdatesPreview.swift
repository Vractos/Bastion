#if DEBUG
    import SwiftUI

    /// The Updates section of Settings at the width of the settings column, on the window
    /// colour. It is the last section of a screen that scrolls, and a scrolled screen only
    /// renders its top, so it is drawn on its own, like `SettingsPreferencesPreview`.
    struct SettingsUpdatesPreview: View {
        var body: some View {
            UpdatesSection()
                .frame(width: SettingsPreferencesPreview.columnWidth)
                .padding(48)
                .background(Color.bastionWindow)
        }
    }
#endif
