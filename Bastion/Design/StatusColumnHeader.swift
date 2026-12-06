import SwiftUI

/// The top of the quiet column on the right of a screen: a section label and one line that
/// sums the column up ("ALWAYS BLOCKED", "12 sites + Adult content").
struct StatusColumnHeader: View {
    let label: String
    let headline: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(label)
            Text(headline)
                .typeScale(.headline, weight: .medium)
                .foregroundStyle(Color.bastionText)
        }
    }
}
