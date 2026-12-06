import BastionCore
import BastionWording
import SwiftUI

/// The Block lists screen: every list on the left with the Always-on list and the Adult
/// content switch, and the sites of the one open list on the right.
struct BlockListsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(ListPreferences.self) private var listPreferences
    @Environment(\.starterCatalog) private var catalog
    /// The list the user opened. `nil` until they open one; see `openLocation`.
    @State private var selection: RuleLocation?
    /// The list whose title is a field right now.
    @State private var renamingListID: UUID?
    /// What the title field of the rename under way at the start begins with, instead of
    /// the list's name. Gone once that rename ends.
    @State private var initialRenameText: String?
    @State private var deletionToConfirm: ListDeletionRequest?
    @State private var isCreatingList = false

    /// - Parameters:
    ///   - initialSelection: the list open when the screen first appears; `nil` opens the
    ///     first list.
    ///   - initialRenameText: when not `nil`, that list's title is a field from the start,
    ///     holding this text.
    ///   - listsAtStart: the lists when the screen is made, to find the list of that rename.
    ///
    /// The window passes its `ScreenStartState`, which holds neither of the first two except
    /// in the preview renderer, which draws other lists and renames with them.
    init(initialSelection: RuleLocation? = nil, initialRenameText: String? = nil, listsAtStart: [BlockList]) {
        _selection = State(initialValue: initialSelection)
        _initialRenameText = State(initialValue: initialRenameText)
        let renamedLocation = BlockListsScreen.openLocation(for: initialSelection, in: listsAtStart)
        if initialRenameText != nil, let listID = renamedLocation.listID {
            _renamingListID = State(initialValue: listID)
        }
    }

    var body: some View {
        // Looked up once per redraw: each one goes through the lists.
        let openLocation = self.openLocation
        let openList = list(at: openLocation)
        HStack(alignment: .top, spacing: 32) {
            ListsColumn(openLocation: openLocation, openList: openList, open: { selection = $0 }, actions: actions)

            ListDetail(
                list: openList,
                alwaysOnRules: model.alwaysOnRules,
                scheduleNames: scheduleNames(blocking: openList),
                lists: model.lists,
                pendingChange: model.pendingChange(about:),
                looseningCooldown: model.cooldowns.loosening,
                isRenaming: openList.map { $0.id == renamingListID } ?? false,
                actions: actions,
                initialRenameText: initialRenameText
            )
            // A list's half-typed site does not follow the user to another list.
            .id(openLocation)
            // 33: the 1 pt hairline is laid over the column, and the content starts 32 pt after it.
            .padding(.leading, 33)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .leading) { Hairline(axis: .vertical) }
        }
        // Clicking empty space ends a rename and saves it, as in Finder. Gotcha: on macOS a
        // click on something that takes no keyboard focus (empty space, a plain button)
        // leaves the focus in the field, so "the field lost focus" alone missed it. The
        // detail column's own buttons end the rename themselves (`ListDetail`).
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { renamingListID = nil }
        }
        // Gotcha: list rows have a 10 pt inset of their own, so the column starts 10 pt
        // left of the window's content margin and the text in the rows sits on the margin.
        .padding(.leading, -10)
        .toolbar {
            NewItemToolbarItem("New list", help: "Create a list") { isCreatingList = true }
        }
        // New List from the menu (`BastionCommands`). Also read when the screen appears,
        // since the same request is what switched the window to this screen.
        .onChange(of: MainWindowOpener.shared.isNewListRequested, initial: true) {
            if MainWindowOpener.shared.takeNewListRequest() {
                isCreatingList = true
            }
        }
        .sheet(isPresented: $isCreatingList) {
            NewListSheet(lists: model.lists, looseningCooldown: model.cooldowns.loosening) { created in
                selection = .list(listID: created)
            }
            .environment(model)
            .environment(listPreferences)
            .environment(\.starterCatalog, catalog)
        }
        // The stock alert: Cancel is the default, in the system accent, and the delete
        // button is drawn in system red. Bastion's accent stays on its own controls.
        .alert(deletionToConfirm?.text.title ?? "", item: $deletionToConfirm) { request in
            // Pinned as the default (Return), not left to the roles: Return must never
            // delete, and an empty list goes at once.
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
            Button(request.text.deleteButtonTitle, role: .destructive) { delete(request.listID) }
        } message: { request in
            Text(request.text.message)
        }
        // Lists made before suggestions existed get their category once, removals the
        // daemon has queued are recorded, and the settings of deleted lists are forgotten.
        // Gotcha: keyed by names and waiting changes, not by `model.lists`, which would
        // compare every rule of every list again whenever the screen is redrawn.
        .onChange(of: listNames, initial: true) { adoptListPreferences() }
        .onChange(of: pendingChanges) { adoptListPreferences() }
    }

    private var actions: ListActions {
        ListActions(
            startRenaming: { listID in
                selection = .list(listID: listID)
                renamingListID = listID
                initialRenameText = nil
            },
            // Only the rename that ended: the editor of a list left for another one ends
            // after the new rename has started, and must not end that one too.
            endRenaming: { listID in
                if renamingListID == listID {
                    renamingListID = nil
                    initialRenameText = nil
                }
            },
            confirmDeletion: confirmDeletion,
            keep: { model.cancel($0) }
        )
    }

    // MARK: - List preferences

    private var listNames: [UUID: String] {
        Dictionary(model.lists.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private var pendingChanges: [Change] {
        model.pendingChanges.map(\.change)
    }

    private func adoptListPreferences() {
        listPreferences.adopt(model.lists, pendingChanges: pendingChanges, catalog: catalog)
    }

    // MARK: - The open list

    /// The user's choice while it still exists, otherwise the first list, otherwise the
    /// Always-on list, which always exists.
    private var openLocation: RuleLocation {
        BlockListsScreen.openLocation(for: selection, in: model.lists)
    }

    private static func openLocation(for selection: RuleLocation?, in lists: [BlockList]) -> RuleLocation {
        if let selection, exists(selection, in: lists) {
            return selection
        }
        return lists.first.map { .list(listID: $0.id) } ?? .alwaysOnList
    }

    /// The list at `location`; `nil` for the Always-on list.
    private func list(at location: RuleLocation) -> BlockList? {
        guard let listID = location.listID else {
            return nil
        }
        return model.lists.first { $0.id == listID }
    }

    /// The names of the schedules that block `list`. The Always-on list (`nil`) is in no
    /// schedule.
    private func scheduleNames(blocking list: BlockList?) -> [String] {
        guard let list else {
            return []
        }
        return model.schedules.filter { $0.definition.listIDs.contains(list.id) }.map(\.definition.name)
    }

    private static func exists(_ location: RuleLocation, in lists: [BlockList]) -> Bool {
        switch location {
        case .alwaysOnList: true
        case .list(let listID): lists.contains { $0.id == listID }
        }
    }

    // MARK: - Delete list

    /// Gotcha: what the alert says comes from `ListDeletionConsequences`, which runs the
    /// functions the daemon's deletion runs; whether it waits is `ListDeletion.blocksLess`.
    private func confirmDeletion(_ list: BlockList) {
        let text = ListDeletionText(
            deleting: list, schedules: model.schedules, limits: model.dailyLimits,
            looseningCooldown: model.cooldowns.loosening
        )
        deletionToConfirm = ListDeletionRequest(listID: list.id, text: text)
    }

    private func delete(_ listID: UUID) {
        Task { await model.perform(.submit(change: .deleteList(listID: listID))) }
    }
}
