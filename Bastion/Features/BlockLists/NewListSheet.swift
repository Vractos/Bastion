import BastionCore
import BastionWording
import SwiftUI

/// The sheet New list opens: pick a starter (or Empty) on the left, untick what you do not
/// want on the right, name it, create. The name shown is the one the list will really get
/// ("Social 2" while Social exists); a taken name typed by hand is refused, as in rename.
/// Every site is added as "Includes subdomains".
struct NewListSheet: View {
    let lists: [BlockList]
    let looseningCooldown: Double
    /// Told as soon as the list exists, so the screen opens it underneath the sheet.
    let onCreated: (UUID) -> Void
    /// Gotcha: the catalog comes from the environment, which `init` cannot read, so the first
    /// starter is chosen when the sheet appears, unless a draft was given.
    private let hasGivenDraft: Bool

    @Environment(AppModel.self) private var model
    @Environment(ListPreferences.self) private var listPreferences
    @Environment(\.starterCatalog) private var catalog
    @Environment(\.dismiss) private var dismiss
    @State private var draft: NewListDraft
    @State private var creation = NewListCreation()
    @FocusState private var nameIsFocused: Bool

    /// The sites column holds six rows of checkboxes, the size of the largest starter, so
    /// the sheet keeps its height while starters are tried.
    private static let sitesHeight: CGFloat = 180

    /// `draft` is given only by the preview renderer; the sheet otherwise starts from the
    /// first starter.
    init(
        lists: [BlockList], looseningCooldown: Double, draft: NewListDraft? = nil, onCreated: @escaping (UUID) -> Void
    ) {
        self.lists = lists
        self.looseningCooldown = looseningCooldown
        self.onCreated = onCreated
        hasGivenDraft = draft != nil
        _draft = State(initialValue: draft ?? NewListDraft(starter: nil, lists: lists))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("New list")
                .typeScale(.title, weight: .medium)
                .foregroundStyle(Color.bastionText)
            HStack(alignment: .top, spacing: 24) {
                startersColumn
                detailColumn
            }
            EditorButtons(
                deletion: nil,
                canSave: canCreate,
                delete: {},
                save: create,
                saveTitle: "Create list",
                canCancel: !creation.isSending
            )
        }
        .padding(28)
        .frame(width: 640)
        .background(Color.bastionWindow)
        // Gotcha: closed while the request is on its way, the sheet could not show a
        // failure any more, and nothing else would.
        .interactiveDismissDisabled(creation.isSending)
        .onAppear {
            if !hasGivenDraft {
                draft = NewListDraft(catalog: catalog, lists: lists)
            }
            nameIsFocused = draft.starterID == nil
        }
        // A request whose answer never came may still have made the list: once it shows up,
        // the sheet takes it over instead of refusing its own name. Keyed by the IDs, which
        // change when a list appears, so the rules are not compared every second.
        .onChange(of: lists.map(\.id)) {
            let categoryID = draft.starterID
            creation.takeOverIfCreated(lists: lists, sites: tickedSites, model: model) { list in
                takeOver(list, categoryID: categoryID)
            }
        }
    }

    // MARK: - Starters

    private var startersColumn: some View {
        VStack(alignment: .leading, spacing: 2) {
            GroupLabel("Start from")
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            ForEach(catalog.starters) { starter in
                StarterRow(
                    name: starter.name, siteCount: starter.sites.count, isChosen: draft.starterID == starter.id
                ) {
                    choose(starter)
                }
            }
            if !catalog.starters.isEmpty {
                Hairline()
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
            }
            StarterRow(name: "Empty", siteCount: nil, isChosen: draft.starterID == nil) { choose(nil) }
        }
        .frame(width: 168)
    }

    private var chosenStarter: StarterList? {
        draft.starterID.flatMap { catalog.starter(id: $0) }
    }

    private func choose(_ starter: StarterList?) {
        draft.choose(starter, lists: lists)
        if starter == nil {
            nameIsFocused = true
        }
    }

    // MARK: - Name, sites, note

    private var detailColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            EditorGroup("Name") {
                TextField(
                    "Name", text: name,
                    prompt: Text(chosenStarter?.name ?? "Reading").foregroundStyle(Color.bastionTextTertiary)
                )
                .labelsHidden()
                .boxedField()
                .focused($nameIsFocused)
                // Gotcha: the plain text field is only as large as its line of text; the
                // box around it is padding, so a click there has to hand the focus over.
                .contentShape(.rect(cornerRadius: 8))
                .onTapGesture { nameIsFocused = true }
            }
            HStack(alignment: .firstTextBaseline) {
                GroupLabel("Sites")
                Spacer(minLength: 12)
                if let chosenStarter {
                    Text("\(tickedSites.count) of \(chosenStarter.sites.count) ticked")
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                }
            }
            sites
                // 8 under the label, not the column's 18.
                .padding(.top, -10)
            EditorNote(failure: creation.failure, note: note)
        }
        // 25: the 1 pt hairline is laid over the column, and the content starts 24 pt after it.
        .padding(.leading, 25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) { Hairline(axis: .vertical) }
    }

    /// Typing takes the name off the starter for good.
    private var name: Binding<String> {
        Binding(
            get: { draft.name },
            set: { typed in
                if typed != draft.name {
                    draft.name = typed
                    draft.nameIsTyped = true
                }
            }
        )
    }

    @ViewBuilder private var sites: some View {
        if let chosenStarter {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 16, alignment: .leading), GridItem(.flexible(), alignment: .leading)
                ],
                alignment: .leading,
                spacing: 0
            ) {
                ForEach(chosenStarter.sites) { site in
                    StarterSiteCheckbox(site: site, isTicked: isTicked(site))
                }
            }
            .frame(minHeight: NewListSheet.sitesHeight, alignment: .top)
        } else {
            VStack(spacing: 4) {
                Text("No sites yet")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextSecondary)
                Text("Add them once the list exists.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: NewListSheet.sitesHeight)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.bastionBorder, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            )
        }
    }

    private func isTicked(_ site: StarterSite) -> Binding<Bool> {
        Binding(
            get: { draft.ticked.contains(site.id) },
            set: { isOn in
                if isOn {
                    draft.ticked.insert(site.id)
                } else {
                    draft.ticked.remove(site.id)
                }
            }
        )
    }

    /// The ticked sites in the starter's order, which is the order the list keeps them in.
    private var tickedSites: [StarterSite] {
        chosenStarter?.sites.filter { draft.ticked.contains($0.id) } ?? []
    }

    private var nameProblem: ListNameProblem? {
        PolicyLimits.listNameProblem(of: draft.name, among: lists)
    }

    private var note: String {
        // Not while Create is on its way: a snapshot can show the new list before the
        // answer does, and the sheet would refuse the name of the list it is creating.
        if !creation.isSending, let nameProblem {
            return ListNameText.reason(for: nameProblem, lists: lists)
        }
        guard chosenStarter != nil else {
            return "It blocks nothing until you add sites."
        }
        return CooldownText.newListNote(looseningCooldown: looseningCooldown)
    }

    // MARK: - Create

    /// Gotcha: the name rule is `PolicyLimits.listNameProblem`, the one the daemon refuses
    /// a name by.
    private var canCreate: Bool {
        !creation.isSending && nameProblem == nil
    }

    private func create() {
        guard canCreate else {
            return
        }
        // The category as it is now: the request takes a moment.
        let categoryID = draft.starterID
        creation.run(name: PolicyLimits.trimmedName(draft.name), sites: tickedSites, model: model) { list in
            takeOver(list, categoryID: categoryID)
        }
    }

    /// The list is there: it is filed under the starter it came from, opened underneath the
    /// sheet, and the sheet closes.
    private func takeOver(_ list: BlockList, categoryID: String?) {
        listPreferences.setCategory(categoryID, for: list.id)
        onCreated(list.id)
        dismiss()
    }
}
