import BastionCore
import SwiftUI

/// One site of the chosen starter, ticked or not. A stock checkbox, which follows the system
/// accent like radios and focus rings; a site with extra domains (x.com and twitter.com) is
/// one checkbox under its main domain.
struct StarterSiteCheckbox: View {
    let site: StarterSite
    @Binding var isTicked: Bool

    var body: some View {
        HStack(spacing: 8) {
            Toggle(site.domain.name, isOn: $isTicked)
                .toggleStyle(.checkbox)
                .labelsHidden()
            Text(site.domain.name)
                .typeScale(.body)
                .foregroundStyle(isTicked ? Color.bastionText : Color.bastionTextTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                // The name ticks the box too, as a checkbox's own label does.
                .contentShape(.rect)
                .onTapGesture { isTicked.toggle() }
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30, alignment: .leading)
    }
}
