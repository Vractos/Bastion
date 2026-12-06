import BastionCore
import SwiftUI

/// The bottom of the running Now screen. A Locked session has no way out, only a note. A
/// Normal one can be asked to end early, and that request can be taken back while it waits.
///
/// Gotcha: no `fixedSize(horizontal: false, vertical: true)` on the texts in here. The
/// column has no fixed width, so the window asks how tall it is at no width at all, the
/// texts answer with one letter per line, and the window's minimum height becomes 2,000 pt.
struct SessionWayOut: View {
    let session: SessionStatus
    /// How long a Normal session keeps running after an early end is requested, in seconds.
    let endEarlyWait: Double

    @Environment(AppModel.self) private var model

    var body: some View {
        switch (session.strictness, session.isEndingEarly) {
        case (.locked, _):
            LockedNote(endTime: session.endTime)
        case (.normal, false):
            EndEarlyRow(wait: endEarlyWait) {
                Task { await model.perform(.requestSessionEnd) }
            }
        case (.normal, true):
            EndRequestedRow(endTime: session.endTime, plannedEndTime: session.plannedEndTime) {
                Task { await model.perform(.cancelSessionEndRequest) }
            }
        }
    }
}
