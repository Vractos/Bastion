import SwiftUI

/// The last chip of the Lists and sites picker: "+ Site", dashed, until it is clicked; then a
/// field in its place where a site is typed. What Return and Esc do is `SiteEntry`'s to say.
struct AddSiteChip: View {
    @Binding var text: String
    let isTyping: Bool
    var isFocused: FocusState<Bool>.Binding
    let open: () -> Void
    let submit: () -> Void
    let cancel: () -> Void

    var body: some View {
        if isTyping {
            field
        } else {
            addButton
        }
    }

    private var addButton: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                LineIcon(.smallPlus)
                    .sized()
                    .foregroundStyle(Color.bastionTextSecondary)
                Text("Site")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            // The 1 pt outline lies outside the intended padding (10 and 12), as in `ListChip`.
            .padding(.leading, 11)
            .padding(.trailing, 13)
            .frame(height: 30)
            .addChip()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a site")
    }

    private var field: some View {
        HStack(spacing: 6) {
            LineIcon(.globe)
                .sized()
                .foregroundStyle(Color.bastionTextTertiary)
                .accessibilityHidden(true)
            TextField(
                "Site", text: $text,
                prompt: Text("Site address").foregroundStyle(Color.bastionTextTertiary)
            )
            .labelsHidden()
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(Color.bastionText)
            .focused(isFocused)
            .onSubmit(submit)
            // Gotcha: not `onKeyPress(.escape)`. The field editor takes Esc first and sends it
            // as cancelOperation, which only `onExitCommand` hears (as in `ListNameEditor`).
            // In a sheet, Return and Esc reach the field only because the sheet's Save and
            // Cancel give up their shortcuts while it is open (`EditorButtons`).
            .onExitCommand(perform: cancel)
            .onAppear { isFocused.wrappedValue = true }
        }
        .padding(.leading, 11)
        .padding(.trailing, 13)
        // Gotcha: a fixed width. `WrappingRow` measures each chip with no width proposed, and
        // a text field asked that way would take whatever width it is offered.
        .frame(width: 168, height: 30)
        .background(Color.bastionSurface, in: .capsule)
        .overlay(Capsule().strokeBorder(Color.bastionBorder))
        // Gotcha: the plain text field is only as large as its line of text; the capsule
        // around it is padding, so a click there has to hand the focus over.
        .contentShape(.capsule)
        .onTapGesture { isFocused.wrappedValue = true }
    }
}
