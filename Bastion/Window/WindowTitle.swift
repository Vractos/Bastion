import SwiftUI

/// The name of the open screen, as the title bar shows it.
struct WindowTitle: View {
    private let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .typeScale(.body, weight: .semibold)
            .foregroundStyle(Color.bastionText)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}
