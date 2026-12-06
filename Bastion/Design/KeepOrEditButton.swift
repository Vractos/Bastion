import BastionCore
import SwiftUI

/// The action at the end of a limit's or a schedule's row: Keep while a change to it waits
/// out the cooldown, Edit otherwise.
struct KeepOrEditButton: View {
    /// The name of the limit or schedule, for VoiceOver.
    let name: String
    let pendingChange: PendingChangeStatus?
    let edit: () -> Void
    let keep: (PendingChangeStatus) -> Void

    var body: some View {
        if let pendingChange {
            Button { keep(pendingChange) } label: {
                RowActionLabel("Keep", isProminent: true)
            }
            .accessibilityLabel("Keep \(name) as it is")
        } else {
            Button(action: edit) {
                RowActionLabel("Edit", isProminent: false)
            }
            .accessibilityLabel("Edit \(name)")
        }
    }
}
