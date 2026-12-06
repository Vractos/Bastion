import BastionCore
import SwiftUI

/// Sites from the list's category that are not on it, under its sites: a caps label with
/// Hide on the same line, the chips, and one sentence saying where they come from. + adds the
/// site at once (adding is instant); Hide sets the list's suggestions to None.
struct SuggestionsGroup: View {
    let starter: StarterList
    /// Never empty: with nothing left to suggest, the group is not shown.
    let suggestions: [StarterSite]
    let add: (StarterSite) -> Void
    let hide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                SectionLabel("Suggestions")
                    .frame(maxWidth: .infinity, alignment: .leading)
                CaptionTextButton("Hide", color: .bastionTextSecondary, action: hide)
                    .accessibilityLabel("Hide suggestions")
            }
            WrappingRow(spacing: 8) {
                ForEach(suggestions) { site in
                    SuggestionChip(site: site) { add(site) }
                }
            }
            Text("Popular \(starter.name) sites that aren’t on this list. Adding one is instant.")
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
        }
        .padding(.top, 8)
    }
}
