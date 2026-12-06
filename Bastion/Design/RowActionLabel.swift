import SwiftUI

/// The text of a row action ("Keep", "Edit", "Remove"), in a hit target taller than the text
/// itself. The prominent one, which takes a change back, is medium weight in the text colour;
/// the others are regular in the secondary colour.
struct RowActionLabel: View {
    private let title: String
    private let isProminent: Bool

    init(_ title: String, isProminent: Bool) {
        self.title = title
        self.isProminent = isProminent
    }

    var body: some View {
        Text(title)
            .typeScale(.caption, weight: isProminent ? .medium : .regular)
            .foregroundStyle(isProminent ? Color.bastionText : Color.bastionTextSecondary)
            .fixedSize()
            .frame(height: 28)
            .contentShape(.rect)
    }
}
