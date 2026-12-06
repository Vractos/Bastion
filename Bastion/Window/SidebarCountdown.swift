import BastionWording
import SwiftUI

/// The time left in the running session. Session state, so it is in the accent.
struct SidebarCountdown: View {
    let endTime: Date

    var body: some View {
        // The snapshot carries only the end time and stays the same while the session runs;
        // the countdown redraws itself from that time once a second.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let secondsLeft = endTime.timeIntervalSince(context.date)
            Text(DurationText.text(forSeconds: secondsLeft))
                .typeScale(.caption, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(.bastionAccent)
                .lineLimit(1)
                .fixedSize()
                .accessibilityLabel("\(DurationText.spokenText(forSeconds: secondsLeft)) left in the session")
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}
