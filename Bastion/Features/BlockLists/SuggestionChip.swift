import BastionCore
import SwiftUI

/// One suggested site: an outlined chip in the secondary colour with a plus. No accent, no
/// logo, no count: a suggestion is never louder than the sites on the list.
struct SuggestionChip: View {
    let site: StarterSite
    let add: () -> Void

    var body: some View {
        Button(action: add) {
            HStack(spacing: 6) {
                LineIcon(.plus)
                    .sized()
                Text(site.domain.name)
                    .typeScale(.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(Color.bastionTextSecondary)
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 28)
            .chip(isChosen: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(site.domain.name)")
    }
}
