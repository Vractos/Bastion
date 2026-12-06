import BastionCore
import Observation
import SwiftUI

/// Sends an editor sheet's change to the daemon once, and remembers why it failed.
///
/// Gotcha: the sheet stays up until the daemon has answered, and a second Return in that
/// moment would create the item twice. The daemon keeps both, and deleting the extra one
/// waits out the cooldown. So a change is not sent while another is on its way.
@Observable
final class ChangeSubmission {
    /// Why the last attempt did not happen, if it did not.
    var failure: ActionFailure?
    /// `true` while the daemon has not yet answered.
    private var isSending = false

    /// Closes the sheet once the daemon has accepted the change; a failure stays on screen.
    func send(_ change: Change, with model: AppModel, then dismiss: DismissAction) {
        guard !isSending else {
            return
        }
        isSending = true
        Task {
            failure = await model.performReturningFailure(.submit(change: change))
            isSending = false
            if failure == nil {
                dismiss()
            }
        }
    }
}
