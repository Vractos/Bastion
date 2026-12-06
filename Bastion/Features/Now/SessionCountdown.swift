import BastionCore
import BastionWording
import SwiftUI

/// The middle of the running Now screen: the time left in large numerals, the line that
/// fills as the session passes, and when it ends and started.
struct SessionCountdown: View {
    let session: SessionStatus
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            CountdownNumeral(
                seconds: session.remaining(at: now), size: 144, lineHeight: 148, isTimeLeft: true
            )
            VStack(spacing: 12) {
                SessionProgressLine(fraction: session.elapsedFraction(at: now))
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text("Ends at \(session.endTime.clockTime())")
                        .typeScale(.headline, weight: .medium)
                        .foregroundStyle(Color.bastionText)
                        .fixedSize()
                    Text(startedText)
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    private var startedText: String {
        let length = DurationText.label(forDuration: session.plannedDuration)
        return session.isEndingEarly
            ? "Started \(session.startTime.clockTime()) · was \(length)"
            : "Started \(session.startTime.clockTime()) · \(length)"
    }
}
