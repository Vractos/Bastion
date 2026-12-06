import BastionCore
import BastionWording
import SwiftUI

/// One block list to choose, with its number of sites: a filled pill with an accent check
/// mark when chosen, an outlined pill when not. Used wherever lists are chosen, inside
/// `ListsAndSitesPicker` for a session, a schedule and a limit, where any number can be
/// chosen, and for the starters on onboarding's First list step. The caller decides what a
/// tap does.
struct ListChip: View {
    private let name: String
    private let siteCount: Int
    private let isChosen: Bool
    private let toggle: () -> Void

    init(list: BlockList, isChosen: Bool, toggle: @escaping () -> Void) {
        self.init(name: list.name, siteCount: list.rules.count, isChosen: isChosen, toggle: toggle)
    }

    /// A list that does not exist yet, such as a starter onboarding would create.
    init(name: String, siteCount: Int, isChosen: Bool, toggle: @escaping () -> Void) {
        self.name = name
        self.siteCount = siteCount
        self.isChosen = isChosen
        self.toggle = toggle
    }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 6) {
                if isChosen {
                    LineIcon(.smallCheck)
                        .sized()
                        .foregroundStyle(.bastionAccent)
                }
                Text(name)
                    .typeScale(.body, weight: isChosen ? .medium : .regular)
                    .foregroundStyle(isChosen ? Color.bastionText : Color.bastionTextSecondary)
                Text("\(siteCount)")
                    .typeScale(.caption)
                    .foregroundStyle(isChosen ? Color.bastionTextSecondary : Color.bastionTextTertiary)
            }
            // The 1 pt outline lies outside the intended padding (10 or 12, and 12).
            .padding(.leading, isChosen ? 11 : 13)
            .padding(.trailing, 13)
            .frame(height: 30)
            .chip(isChosen: isChosen)
        }
        .buttonStyle(.plain)
        // The count on its own was read as a bare number ("Social, 6").
        .accessibilityLabel("\(name), \(SiteCountText.text(siteCount))")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
