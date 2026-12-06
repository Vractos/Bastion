import BastionCore
import BastionWording
import SwiftUI

/// The right column of the Block lists screen: the open list, a field to add a site to it,
/// its sites, and suggestions from its category.
struct ListDetail: View {
    /// The open list; `nil` for the Always-on list, which has no menu and no suggestions.
    let list: BlockList?
    /// The sites of the Always-on list, shown while `list` is `nil`.
    let alwaysOnRules: [DomainRule]
    /// The names of the schedules that block this list, for the line beside its title.
    let scheduleNames: [String]
    /// Every list, for the name rule while renaming.
    let lists: [BlockList]
    /// The change waiting about one thing (`AppModel.pendingChange(about:)`).
    let pendingChange: (ChangeTarget) -> PendingChangeStatus?
    let looseningCooldown: Double
    let isRenaming: Bool
    let actions: ListActions
    /// What the rename field starts with instead of the list's name (`ListHeader`).
    var initialRenameText: String?

    @Environment(AppModel.self) private var model
    @Environment(ListPreferences.self) private var listPreferences
    @Environment(\.starterCatalog) private var catalog
    /// The suggestion being added, so a second click sends it once.
    @State private var addingSuggestion: Domain?

    var body: some View {
        // Worked out once per redraw: the suggestions build a matcher over up to 2,000 sites,
        // and the screen redraws every second while anything counts down.
        let pendingDeletion = self.pendingDeletion
        let suggestionsGroup = self.suggestionsGroup(pendingDeletion: pendingDeletion)
        VStack(alignment: .leading, spacing: 20) {
            ListHeader(
                title: title,
                summary: summary,
                list: list,
                pendingDeletion: pendingDeletion,
                isRenaming: isRenaming,
                lists: lists,
                actions: actions,
                initialRenameText: initialRenameText
            )
            AddSiteField(location: location, looseningCooldown: looseningCooldown)
            if rules.isEmpty {
                Text("No sites on this list yet.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
            if !rules.isEmpty || suggestionsGroup != nil {
                sitesAndSuggestions(suggestionsGroup)
            }
        }
    }

    private var title: String {
        list?.name ?? RuleLocation.alwaysOnListName
    }

    private var rules: [DomainRule] {
        list?.rules ?? alwaysOnRules
    }

    private var location: RuleLocation {
        list.map { .list(listID: $0.id) } ?? .alwaysOnList
    }

    /// `6 sites`, or `6 sites · used by Work hours` when schedules block the list.
    private var summary: String {
        let count = SiteCountText.text(rules.count)
        return scheduleNames.isEmpty ? count : "\(count) · used by \(NamesText.joined(scheduleNames))"
    }

    private var pendingDeletion: PendingChangeStatus? {
        list.flatMap { pendingChange(.list(listID: $0.id)) }
    }

    /// Gotcha: a list can hold 2,000 sites, so the rows are built lazily and only this part
    /// scrolls; the title and the field stay in place. A scroll bar that takes up room sits
    /// in the screen's right margin and does not make the rows narrower than the field above
    /// them (`ColumnScrollView`). The suggestions come after the last row, inside the same
    /// scroll view.
    private func sitesAndSuggestions(_ suggestionsGroup: SuggestionsGroup?) -> some View {
        ColumnScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(rules, id: \.self) { rule in
                    SiteRow(
                        rule: rule,
                        pendingRemoval: pendingRemoval(of: rule),
                        isLast: rule == rules.last,
                        remove: { remove(rule) },
                        keep: { pending in
                            endRename()
                            model.cancel(pending)
                        }
                    )
                }
                if let suggestionsGroup {
                    suggestionsGroup
                        // 20 below the last row's hairline, as between the column's other
                        // parts; the group adds its own 8 above its label.
                        .padding(.top, rules.isEmpty ? 0 : 20)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollsToWindowBottom()
    }

    // MARK: - Suggestions

    /// Only for a list (never the Always-on list), not while its deletion waits, with a
    /// category, and with something left to suggest.
    private func suggestionsGroup(pendingDeletion: PendingChangeStatus?) -> SuggestionsGroup? {
        guard let list, pendingDeletion == nil,
              let categoryID = listPreferences.categoryID(of: list.id),
              let starter = catalog.starter(id: categoryID)
        else {
            return nil
        }
        let suggestions = starter.suggestions(
            forListWith: rules, removedDomains: listPreferences.removedDomains(of: list.id)
        )
        guard !suggestions.isEmpty else {
            return nil
        }
        return SuggestionsGroup(
            starter: starter,
            suggestions: suggestions,
            add: addSuggestion,
            hide: {
                endRename()
                listPreferences.setCategory(nil, for: list.id)
            }
        )
    }

    /// Adds every domain of the site the list does not block yet (x.com and twitter.com) in
    /// one `addRules`, so they arrive together or not at all; a failure is shown as usual.
    private func addSuggestion(_ site: StarterSite) {
        endRename()
        let toAdd = site.rulesToAdd(toListWith: rules)
        guard addingSuggestion == nil, !toAdd.isEmpty else {
            return
        }
        addingSuggestion = site.domain
        Task {
            await model.perform(.submit(change: .addRules(rules: toAdd, to: location)))
            addingSuggestion = nil
        }
    }

    // MARK: - Rename

    /// A click on one of this column's buttons is clicking away from a rename: it ends, and
    /// saves an allowed name. Gotcha: a plain button takes no keyboard focus on macOS, so
    /// the field would otherwise stay open.
    private func endRename() {
        if isRenaming, let list {
            actions.endRenaming(list.id)
        }
    }

    // MARK: - Sites

    /// Removing a site is queued by the daemon, so the site stays on the list until then.
    private func pendingRemoval(of rule: DomainRule) -> PendingChangeStatus? {
        pendingChange(.rule(rule, location))
    }

    /// A site removed from a list is never suggested for it again, from the moment the
    /// daemon has taken the removal.
    private func remove(_ rule: DomainRule) {
        endRename()
        let listID = list?.id
        Task {
            let wasTaken = await model.perform(.submit(change: .removeRule(rule: rule, from: location)))
            if wasTaken, let listID {
                listPreferences.recordRemoval(of: rule.domain, from: listID)
            }
        }
    }
}
