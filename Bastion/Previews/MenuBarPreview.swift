#if DEBUG
    import SwiftUI

    /// The menu bar item with its panel underneath. The system draws the real ones (the item
    /// as a template image in the menu bar, the panel on its own material); here both sit on
    /// the window colour so their content can be checked, the panel filled with the flat
    /// glass colour (`bastionGlass`) so its hairlines stand out as little as they do on
    /// real glass.
    struct MenuBarPreview: View {
        var body: some View {
            VStack(alignment: .trailing, spacing: 8) {
                MenuBarLabel()
                    .foregroundStyle(Color.bastionText)
                    .frame(height: 24)
                MenuBarPanel()
                    .background(Color.bastionGlass, in: .rect(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color.bastionBorder))
            }
            .padding(16)
            .background(Color.bastionWindow)
        }
    }
#endif
