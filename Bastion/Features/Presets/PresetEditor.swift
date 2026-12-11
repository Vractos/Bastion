import BastionCore
import BastionWording
import SwiftUI

/// The sheet that creates or edits a session preset: its name, lists and sites, length and
/// strictness. Saving blocks nothing, so it is instant and never waits.
struct PresetEditor: View {
    let editing: PresetEditing
    let lists: [BlockList]
    /// Called with the preset once it is saved.
    let onSave: (SessionPreset) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SessionPreset
    @State private var siteEntry = SiteEntry()
    @FocusState private var nameIsFocused: Bool

    init(editing: PresetEditing, lists: [BlockList], onSave: @escaping (SessionPreset) -> Void = { _ in }) {
        self.editing = editing
        self.lists = lists
        self.onSave = onSave
        _draft = State(initialValue: editing.preset)
    }

    var body: some View {
        EditorSheet(
            title: editing.isNew ? "New preset" : "Edit preset",
            failure: nil,
            note: note,
            deletion: editing.isNew ? nil : ("Delete preset", "Deleting a preset is instant and unblocks nothing."),
            canSave: canSave,
            suspendsShortcuts: siteEntry.isTyping,
            delete: deletePreset,
            save: save
        ) {
            EditorGroup("Name") {
                TextField("Name", text: $draft.name, prompt: Text("Work").foregroundStyle(Color.bastionTextTertiary))
                    .labelsHidden()
                    .boxedField()
                    .focused($nameIsFocused)
            }
            EditorGroup("Block") {
                ListsAndSitesPicker(
                    lists: lists, listIDs: $draft.listIDs, rules: $draft.rules,
                    caption: SelectionText.session(lists: lists.chosen(draft.listIDs), extraRules: draft.rules),
                    entry: $siteEntry
                )
            }
            EditorGroup("Length") { SessionLengthPicker(duration: $draft.duration) }
            EditorGroup("Strictness") { StrictnessPicker(strictness: $draft.strictness) }
            EditorGroup("macOS Focus") {
                TextField(
                    "macOS Focus", text: focusName,
                    prompt: Text("None").foregroundStyle(Color.bastionTextTertiary)
                )
                    .labelsHidden()
                    .boxedField()
                Text("The Focus this session turns on, by its name in System Settings, such as Work.")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
        }
        .onAppear { nameIsFocused = editing.isNew }
    }

    /// The Focus name as typed; an empty field is no Focus. `SessionPresetBook.save` trims it.
    private var focusName: Binding<String> {
        Binding(
            get: { draft.focusName ?? "" },
            set: { draft.focusName = $0.isEmpty ? nil : $0 }
        )
    }

    /// The draft with the site being typed, as Save would keep it.
    private var draftToSave: SessionPreset {
        var draft = draft
        draft.rules = siteEntry.rules(addingTo: draft.rules, chosenLists: lists.chosen(draft.listIDs))
        return draft
    }

    private var problem: SessionPresetProblem? {
        model.presets.book.problem(saving: draftToSave)
    }

    private var note: String {
        if let problem {
            return PresetText.reason(for: problem)
        }
        if !editing.isNew, draftToSave == editing.preset {
            return "Nothing changed yet."
        }
        return "A preset only remembers a session’s choices. Saving one blocks nothing and is instant."
    }

    private var canSave: Bool {
        problem == nil && (editing.isNew || draftToSave != editing.preset)
    }

    private func deletePreset() {
        model.presets.delete(id: editing.preset.id)
        dismiss()
    }

    /// A typed site is added first; text that cannot be added keeps the sheet open.
    private func save() {
        guard siteEntry.commit(into: &draft.rules, chosenLists: lists.chosen(draft.listIDs)) else {
            return
        }
        guard model.presets.save(draft) == nil, let saved = model.presets.preset(id: draft.id) else {
            return
        }
        onSave(saved)
        dismiss()
    }
}
