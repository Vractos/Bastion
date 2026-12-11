import SwiftUI

/// One setting with a caption under its name and a control at the end, in a 52 pt row:
/// "Passes a week", "Use a pass", the Focus rows. `SettingSwitchRow` is the 40 pt row for a
/// switch alone.
struct SettingRow<Caption: View, Control: View>: View {
    let title: String
    var isDimmed = false
    @ViewBuilder let caption: () -> Caption
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .typeScale(.body)
                    .foregroundStyle(isDimmed ? Color.bastionTextTertiary : Color.bastionText)
                caption()
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
        .frame(height: 52)
        .overlay(alignment: .top) { Hairline() }
    }
}

extension View {
    /// The look of a `SettingRow`'s caption.
    func settingCaption() -> some View {
        typeScale(.caption)
            .foregroundStyle(Color.bastionTextTertiary)
    }
}
