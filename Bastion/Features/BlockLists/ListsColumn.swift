import BastionCore
import BastionWording
import SwiftUI

/// The left column of the Block lists screen: the user's lists, then what is always blocked.
struct ListsColumn: View {
    let openLocation: RuleLocation
    /// The list at `openLocation`, as the screen found it; `nil` for the Always-on list.
    let openList: BlockList?
    let open: (RuleLocation) -> Void
    /// What a list's context menu (the same items as its "…" menu) can do.
    let actions: ListActions

    private static let width: CGFloat = 240

    @Environment(AppModel.self) private var model

    /// Whether the group of list rows has the keyboard focus, where ⌘⌫ and the arrow keys
    /// work.
    @FocusState private var rowsAreFocused: Bool

    /// Gotcha: there can be 100 lists, so the column scrolls. The rows keep the column's
    /// width and the scroll view reaches into the gap on the right, so a scroll bar that
    /// takes up room (a mouse is connected) sits in the gap instead of squeezing the rows.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                listsSection
                alwaysBlockedSection
            }
            .frame(width: ListsColumn.width, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollsToWindowBottom()
        .frame(width: ListsColumn.width + MainWindow.scrollBarRoom)
        .padding(.trailing, -MainWindow.scrollBarRoom)
    }

    private var listsSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            ListsColumnLabel("Lists")
            if model.lists.isEmpty {
                ListsColumnNote("No lists yet. Create one with New list.")
            }
            ForEach(model.lists) { list in
                let location = RuleLocation.list(listID: list.id)
                let pendingDeletion = model.pendingChange(about: .list(listID: list.id))
                ListRow(
                    name: list.name,
                    siteCount: list.rules.count,
                    pendingDeletion: pendingDeletion,
                    isOpen: location == openLocation
                ) {
                    // A click puts the focus on the rows, as in the sidebar, so ⌘⌫ works
                    // after it.
                    rowsAreFocused = true
                    open(location)
                }
                .contextMenu {
                    ListMenuItems(list: list, pendingDeletion: pendingDeletion, actions: actions)
                }
            }
        }
        // Gotcha: the group of rows takes the keyboard focus (Tab, or a click on a row), as
        // the sidebar's does, and not each row. There the arrow keys move the open list
        // (which is how the focus shows) and ⌘⌫ asks to delete it. Not a keyboard shortcut
        // on a button: that would take ⌘⌫ from the text fields too.
        .focusable()
        .focusEffectDisabled()
        .focused($rowsAreFocused)
        .onMoveCommand(perform: moveOpenList)
        .onKeyPress(.delete, phases: .down) { press in
            guard press.modifiers.contains(.command), let list = openList,
                  model.pendingChange(about: .list(listID: list.id)) == nil
            else {
                return .ignored
            }
            actions.confirmDeletion(list)
            return .handled
        }
    }

    /// Up and down through the lists, then the Always-on list, as the rows are drawn.
    private func moveOpenList(_ direction: MoveCommandDirection) {
        let locations = model.lists.map { RuleLocation.list(listID: $0.id) } + [.alwaysOnList]
        guard let index = locations.firstIndex(of: openLocation) else {
            return
        }
        switch direction {
        case .up where index > 0:
            open(locations[index - 1])
        case .down where index < locations.count - 1:
            open(locations[index + 1])
        default:
            break
        }
    }

    private var alwaysBlockedSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            ListsColumnLabel("Always blocked")
            ListRow(
                name: RuleLocation.alwaysOnListName,
                siteCount: model.alwaysOnRules.count,
                isOpen: openLocation == .alwaysOnList
            ) {
                open(.alwaysOnList)
            }
            AdultContentRow(isEnabled: model.isAdultPresetEnabled, pendingSwitchOff: pendingAdultSwitchOff)
            ListsColumnNote(alwaysBlockedNote)
                .padding(.top, 6)
        }
    }

    private var pendingAdultSwitchOff: PendingChangeStatus? {
        model.pendingChange(about: .adultPreset)
    }

    private var alwaysBlockedNote: String {
        CooldownText.alwaysOnNote(looseningCooldown: model.cooldowns.loosening)
    }
}
