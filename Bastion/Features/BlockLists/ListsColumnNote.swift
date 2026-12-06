import SwiftUI

/// A quiet line of explanation, inset like the rows around it.
struct ListsColumnNote: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .typeScale(.caption)
            .foregroundStyle(Color.bastionTextTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
    }
}
