import BastionCore
import SwiftUI

/// A site of its own in the Lists and sites picker: a filled pill with a globe, the domain and
/// a small button that takes it away again. Always filled, because a site that is there is
/// chosen; there is no unchosen site chip.
struct SiteChip: View {
    let rule: DomainRule
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            LineIcon(.globe)
                .sized()
                .foregroundStyle(Color.bastionTextSecondary)
                .accessibilityHidden(true)
            Text(rule.domain.name)
                .typeScale(.body, weight: .medium)
                .foregroundStyle(Color.bastionText)
            Button(action: remove) {
                LineIcon(.smallX)
                    .sized()
                    .foregroundStyle(Color.bastionTextTertiary)
                    .frame(width: 16, height: 16)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(rule.domain.name)")
        }
        // The 1 pt outline lies outside the intended padding (10 and 8), as in `ListChip`.
        .padding(.leading, 11)
        .padding(.trailing, 9)
        .frame(height: 30)
        .chip(isChosen: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(rule.domain.name), site")
    }
}
