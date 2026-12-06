import SwiftUI

/// The row at the bottom of an editor sheet: the deletion on the left for an item that
/// exists, then Cancel and Create (or Save).
struct EditorButtons: View {
    /// The deletion's title and help, or `nil` for a new item, which has nothing to delete.
    let deletion: (title: String, help: String)?
    let canSave: Bool
    let delete: () -> Void
    let save: () -> Void
    /// The save button's title when it is not the usual Create or Save ("Create list").
    var saveTitle: String?
    /// `false` while the sheet's work is on its way and it must stay open to report it.
    var canCancel = true
    /// `true` while a field of the sheet handles Return and Esc itself (a site being typed in
    /// `ListsAndSitesPicker`): the buttons then give up their shortcuts.
    ///
    /// Gotcha: a window's default and cancel buttons take Return and Esc before the focused
    /// field does, so with the shortcuts on, Return in that field saved the sheet and Esc
    /// closed it.
    var suspendsShortcuts = false

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 12) {
            if let deletion {
                Button(deletion.title, action: delete)
                    .buttonStyle(OutlinedPillButtonStyle(size: .regular))
                    .help(deletion.help)
            }
            Spacer(minLength: 0)
            Button("Cancel") { dismiss() }
                .buttonStyle(OutlinedPillButtonStyle(size: .regular))
                .keyboardShortcut(suspendsShortcuts ? nil : .cancelAction)
                .disabled(!canCancel)
            Button(action: save) {
                Text(saveTitle ?? (deletion == nil ? "Create" : "Save"))
                    .padding(.horizontal, 4.5)
            }
            .primaryGlassButton()
            .keyboardShortcut(suspendsShortcuts ? nil : .defaultAction)
            .disabled(!canSave)
        }
    }
}
