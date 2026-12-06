import SwiftUI

/// The frame the schedule and limit editors share: the title, the fields, the line that
/// says what saving will do or why it failed (`EditorNote`), and the buttons
/// (`EditorButtons`).
struct EditorSheet<Fields: View>: View {
    private let title: String
    private let failure: ActionFailure?
    private let note: String
    private let deletion: (title: String, help: String)?
    private let canSave: Bool
    private let delete: () -> Void
    private let save: () -> Void
    private let suspendsShortcuts: Bool
    private let fields: Fields

    /// - Parameters:
    ///   - deletion: the deletion's title and help, or `nil` for a new item.
    ///   - suspendsShortcuts: `true` while a field handles Return and Esc itself, so the
    ///     buttons give up theirs (`EditorButtons`).
    init(
        title: String, failure: ActionFailure?, note: String, deletion: (title: String, help: String)?,
        canSave: Bool, suspendsShortcuts: Bool = false, delete: @escaping () -> Void, save: @escaping () -> Void,
        @ViewBuilder fields: () -> Fields
    ) {
        self.title = title
        self.failure = failure
        self.note = note
        self.deletion = deletion
        self.canSave = canSave
        self.delete = delete
        self.save = save
        self.suspendsShortcuts = suspendsShortcuts
        self.fields = fields()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title)
                .typeScale(.title, weight: .medium)
                .foregroundStyle(Color.bastionText)
            fields
            EditorNote(failure: failure, note: note)
            EditorButtons(
                deletion: deletion, canSave: canSave, delete: delete, save: save, suspendsShortcuts: suspendsShortcuts
            )
        }
        .padding(28)
        .frame(width: 480)
        .background(Color.bastionWindow)
    }
}
