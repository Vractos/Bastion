import BastionCore
import SwiftUI

/// The items of a list's menu: the "…" button on its title row and its context menu in the
/// Lists column. Rename…, Suggestions ▸ and Delete list…; while the deletion waits, Rename…
/// and Keep list. The Always-on list has no menu: it cannot be renamed or deleted.
struct ListMenuItems: View {
    let list: BlockList
    let pendingDeletion: PendingChangeStatus?
    let actions: ListActions

    @Environment(ListPreferences.self) private var listPreferences
    @Environment(\.starterCatalog) private var catalog

    var body: some View {
        Button("Rename…") { actions.startRenaming(list.id) }
        if let pendingDeletion {
            Divider()
            Button("Keep list") { actions.keep(pendingDeletion) }
        } else {
            // Gotcha: stock menus show no value beside a submenu's title, so the chosen
            // category is only the check mark inside it.
            Menu("Suggestions") {
                Picker("Suggestions", selection: category) {
                    Text("None").tag(String?.none)
                    Divider()
                    ForEach(catalog.starters) { starter in
                        Text(starter.name).tag(String?.some(starter.id))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Divider()
            Button("Delete list…") { actions.confirmDeletion(list) }
        }
    }

    private var category: Binding<String?> {
        Binding(
            get: { listPreferences.categoryID(of: list.id) },
            set: { listPreferences.setCategory($0, for: list.id) }
        )
    }
}
