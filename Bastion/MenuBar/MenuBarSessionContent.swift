import BastionCore
import BastionWording
import SwiftUI

/// The panel while a session runs: what kind it is and when it ends, the time left, the line
/// that fills as it passes, what it blocks, and whether Bastion is doing its job. Ending
/// early stays in the main window.
struct MenuBarSessionContent: View {
    let session: SessionStatus
    /// Whether anything is blocked besides the session's lists and sites.
    let blocksAlwaysOnToo: Bool

    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                SessionKindLabel(strictness: session.strictness, size: .panel, presetName: model.runningPreset?.name)
                Spacer(minLength: 0)
                Text("Ends at \(session.endTime.clockTime())")
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
                    .fixedSize()
            }
            // The snapshot carries only the end time and stays the same while the session runs;
            // the countdown redraws itself from that time once a second.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                countdown(at: context.date)
            }
            MenuBarSummaryRow(title: "Blocking", value: blockingSummary)
            // Gotcha: the countdown above runs from the last snapshot's end time, also while
            // the daemon is not answering. This line is what says so in this panel.
            ProtectionSummaryText(quietColor: .bastionTextSecondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func countdown(at now: Date) -> some View {
        let secondsLeft = session.remaining(at: now)
        return VStack(alignment: .leading, spacing: 10) {
            Text(DurationText.text(forSeconds: secondsLeft))
                .font(.countdown(size: 56))
                .tracking(-0.03 * 56)
                .foregroundStyle(Color.bastionText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .numeralLine(height: 60, fontSize: 56)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("\(DurationText.spokenText(forSeconds: secondsLeft)) left")
                .accessibilityAddTraits(.updatesFrequently)
            SessionProgressLine(fraction: session.elapsedFraction(at: now))
        }
    }

    private var blockingSummary: String {
        let names = SelectionText.names(lists: session.lists, rules: session.rules)
        return blocksAlwaysOnToo ? "\(names) + always blocked" : names
    }
}
