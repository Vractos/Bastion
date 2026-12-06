import BastionCore
import BastionWording
import SwiftUI

/// A list's title turned into a field, in place, with the hint beside it. Return saves, and
/// so does clicking away, as in Finder; only Esc cancels. A name the rule refuses (empty,
/// too long, or taken) is never sent: the hint says why, Return does nothing, and clicking
/// away keeps the old name. Renaming is instant: the daemon classes it as neutral.
struct ListNameEditor: View {
    let list: BlockList
    /// Every list, for the taken-name check.
    let lists: [BlockList]
    /// Called once, when the rename ends for any reason.
    let end: () -> Void

    @Environment(AppModel.self) private var model
    @State private var name: String
    @State private var selection: TextSelection?
    @State private var hasEnded = false
    @FocusState private var isFocused: Bool

    /// `initialName` is the list's name, except in the preview renderer, which shows the
    /// refused states.
    init(list: BlockList, lists: [BlockList], initialName: String? = nil, end: @escaping () -> Void) {
        self.list = list
        self.lists = lists
        self.end = end
        let startingName = initialName ?? list.name
        _name = State(initialValue: startingName)
        // The whole name selected, so typing replaces it.
        _selection = State(initialValue: TextSelection(range: startingName.startIndex..<startingName.endIndex))
    }

    var body: some View {
        // Gotcha: the field gives up width before the hint does. At the window's default size
        // "There’s already a list called Video." and a 220 pt field do not fit side by side.
        HStack(spacing: 12) {
            field
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(hint)
                .typeScale(.caption)
                .foregroundStyle(problem == nil ? Color.bastionTextTertiary : Color.bastionTextSecondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
        .frame(height: 24)
    }

    /// The same height as the title, so nothing below moves.
    private var field: some View {
        // An empty prompt: an emptied field shows only its cursor.
        TextField("List name", text: $name, selection: $selection, prompt: Text(""))
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.system(size: TypeScale.title.size, weight: .semibold))
            .foregroundStyle(Color.bastionText)
            .padding(.leading, 5)
            .padding(.trailing, 6)
            .frame(minWidth: 120, maxWidth: 220, minHeight: 24, maxHeight: 24)
            .background(Color.bastionSurface, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.bastionBorder))
            // Gotcha: a plain text field draws no focus ring. The system's colour, 3 pt
            // outside the box.
            .background {
                if isFocused {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color(nsColor: .keyboardFocusIndicatorColor))
                        .padding(-3)
                }
            }
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onSubmit(saveIfAllowed)
            .onExitCommand(perform: cancel)
            .onChange(of: isFocused) { _, focused in
                if !focused {
                    finish()
                }
            }
            // Another list opened or another screen chosen: that is clicking away too.
            .onDisappear(perform: finish)
    }

    /// Gotcha: the list's own name is never a problem, checked first as the daemon does
    /// (`PolicyLimits.renameKeepsName`).
    private var problem: ListNameProblem? {
        guard !PolicyLimits.renameKeepsName(name, of: list) else {
            return nil
        }
        return PolicyLimits.listNameProblem(of: name, among: lists, renaming: list.id)
    }

    private var hint: String {
        guard let problem else {
            return "Return to save, Esc to cancel"
        }
        return ListNameText.reason(for: problem, lists: lists)
    }

    /// Return: saves a name the rule allows, and does nothing otherwise.
    private func saveIfAllowed() {
        guard problem == nil else {
            return
        }
        save()
    }

    /// Clicking away: saves an allowed name, keeps the old one otherwise.
    private func finish() {
        if problem == nil {
            save()
        } else {
            cancel()
        }
    }

    private func cancel() {
        guard !hasEnded else {
            return
        }
        hasEnded = true
        end()
    }

    private func save() {
        guard !hasEnded else {
            return
        }
        hasEnded = true
        let newName = PolicyLimits.trimmedName(name)
        end()
        // The daemon answers "Nothing to change" to the name the list already has.
        guard !PolicyLimits.renameKeepsName(name, of: list) else {
            return
        }
        // Gotcha: the field also goes away when the list does (a waiting deletion came due
        // while the title was a field). Renaming a list that is gone would only bring an
        // alert about an unknown list.
        let listID = list.id
        guard model.lists.contains(where: { $0.id == listID }) else {
            return
        }
        Task { await model.perform(.submit(change: .renameList(listID: listID, name: newName))) }
    }
}
