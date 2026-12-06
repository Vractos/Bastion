#if DEBUG
    import SwiftUI

    /// The three sections Settings has under Cooldowns, at the width of the settings column,
    /// on the window colour. The Settings screen scrolls, and a scrolled screen only renders
    /// its top, so these are drawn on their own.
    struct SettingsPreferencesPreview: View {
        /// The settings column in the 1040 pt window.
        static let columnWidth: CGFloat = 420
        /// The settings column in a window at its minimum width, 960 pt: 80 pt narrower.
        static let narrowColumnWidth: CGFloat = 340

        var columnWidth: CGFloat = SettingsPreferencesPreview.columnWidth

        var body: some View {
            VStack(alignment: .leading, spacing: 32) {
                AccentSection()
                ShieldMessageSection()
                NotificationsSection()
            }
            .frame(width: columnWidth)
            // Gotcha: the real column scrolls, so every caption gets its full height. Asked
            // for the height it fits in, the stack shared it out unevenly once a switch's name
            // took two lines, and cut the shield message's caption to one.
            .fixedSize(horizontal: false, vertical: true)
            .padding(48)
            .background(Color.bastionWindow)
        }
    }
#endif
