import SwiftUI

/// A caption-sized word that is a plain button beside a line of text: Keep, Keep on, Hide.
struct CaptionTextButton: View {
    private let title: String
    private let weight: Font.Weight
    private let color: Color
    private let action: () -> Void

    init(_ title: String, weight: Font.Weight = .regular, color: Color, action: @escaping () -> Void) {
        self.title = title
        self.weight = weight
        self.color = color
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .typeScale(.caption, weight: weight)
                .foregroundStyle(color)
                // A hit target taller than the 16 pt line, without moving the line.
                .padding(.vertical, 6)
                .contentShape(.rect)
                .padding(.vertical, -6)
        }
        .buttonStyle(.plain)
    }
}
