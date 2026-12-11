import BastionCore
import SwiftUI

/// The running Now screen: what kind of session it is at the top, the large countdown in the
/// middle and, at the bottom, the way out of a Normal session.
struct RunningSessionView: View {
    let session: SessionStatus
    let cooldowns: Cooldowns

    @Environment(AppModel.self) private var model

    var body: some View {
        // The two spacers are equal, so the countdown sits midway between top and bottom.
        VStack(alignment: .leading, spacing: 0) {
            SessionKindLabel(strictness: session.strictness, size: .window, presetName: model.runningPreset?.name)
                .frame(height: 20)
            Spacer(minLength: 24)
            // The snapshot carries only the end time and stays the same while the session runs;
            // the countdown redraws itself from that time once a second.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                SessionCountdown(session: session, now: context.date)
            }
            Spacer(minLength: 24)
            SessionWayOut(session: session, endEarlyWait: cooldowns.endEarlyWait)
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }
}
