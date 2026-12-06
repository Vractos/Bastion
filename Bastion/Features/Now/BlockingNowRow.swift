import SwiftUI

/// One source of blocks: its name and site count on a line, a line of detail below, and a
/// hairline above.
struct BlockingNowRow: View {
    let name: String
    /// What stands at the end of the first line: a site count, or the kind of source.
    let trailing: String
    let detail: String

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(name)
                        .typeScale(.body, weight: .medium)
                        .foregroundStyle(Color.bastionText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(trailing)
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextSecondary)
                        .fixedSize()
                }
                Text(detail)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 12)
        }
    }
}
