import SwiftUI

/// The line above an editor's buttons: why the last attempt failed, or else what saving
/// will do.
struct EditorNote: View {
    let failure: ActionFailure?
    let note: String

    var body: some View {
        Text(failure?.message ?? note)
            .typeScale(.caption)
            .foregroundStyle(failure == nil ? Color.bastionTextTertiary : Color.bastionText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
