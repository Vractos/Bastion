import SwiftUI

/// A section label, inset like the rows under it.
struct ListsColumnLabel: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        SectionLabel(text)
            .frame(height: 16)
            .padding(.bottom, 8)
            .padding(.horizontal, 10)
    }
}
