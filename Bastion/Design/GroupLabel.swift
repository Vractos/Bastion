import SwiftUI

/// The label above a control group ("Block during this session", "Strictness").
struct GroupLabel: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .typeScale(.caption, weight: .medium)
            .foregroundStyle(Color.bastionTextSecondary)
            // A heading, so VoiceOver can move from group to group.
            .accessibilityAddTraits(.isHeader)
    }
}
