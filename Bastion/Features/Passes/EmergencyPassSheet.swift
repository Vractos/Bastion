import BastionCore
import BastionWording
import SwiftUI

/// Using an emergency pass, opened only from Settings: what a pass can lift now, one of them
/// chosen, what stays blocked, and a Use button that unlocks after a short wait.
///
/// Gotcha: the wait is friction in the app only. The daemon decides whether the pass can be
/// used (`EmergencyPassAvailability`), and answers a refusal the sheet then shows.
struct EmergencyPassSheet: View {
    /// How long the Use button stays locked after the sheet opens, in seconds.
    private static let wait: TimeInterval = 10

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var chosen: EmergencyPassTarget?
    @State private var openedAt = Date.now
    @State private var failure: ActionFailure?
    @State private var isUsing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Use an emergency pass")
                    .typeScale(.title, weight: .medium)
                    .foregroundStyle(Color.bastionText)
                Text(PassText.sheetLede(model.emergencyPasses))
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextSecondary)
            }
            if targets.isEmpty {
                Text("Nothing is running that a pass could lift.")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextSecondary)
            } else {
                EditorGroup("What it lifts") {
                    targetList
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                EditorNote(
                    failure: failure,
                    note: "Always on and Adult content stay blocked, and so do the sites another block covers. "
                        + "Changes waiting in Settings keep their wait."
                )
                Text("A pass can’t be taken back once it’s used.")
                    .typeScale(.caption)
                    .foregroundStyle(.bastionAccent)
            }
            buttons
        }
        .padding(28)
        .frame(width: 520)
        .background(Color.bastionWindow)
        .onAppear {
            openedAt = .now
            chosen = targets.first
        }
    }

    // MARK: - Targets

    private var targets: [EmergencyPassTarget] {
        model.emergencyPassTargets
    }

    private var targetList: some View {
        VStack(spacing: 0) {
            ForEach(Array(targets.enumerated()), id: \.element) { index, target in
                targetRow(target)
                    .overlay(alignment: .top) {
                        if index > 0 {
                            Hairline()
                        }
                    }
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.bastionBorder, lineWidth: 1))
        .clipShape(.rect(cornerRadius: 10))
    }

    private func targetRow(_ target: EmergencyPassTarget) -> some View {
        let words = words(for: target)
        let isChosen = chosen == target
        return Button {
            chosen = target
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                // Radios follow the system accent, as everywhere on macOS.
                Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isChosen ? Color.accentColor : Color.bastionTextTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 12) {
                        Text(words.title)
                            .typeScale(.body, weight: .medium)
                            .foregroundStyle(Color.bastionText)
                        Spacer(minLength: 0)
                        Text(words.detail)
                            .typeScale(.caption)
                            .foregroundStyle(Color.bastionTextSecondary)
                    }
                    Text(words.effect)
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                }
                .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(isChosen ? Color.bastionSurfaceSelected : Color.clear)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The row's name, what it is doing now, and what a pass would do to it.
    private func words(for target: EmergencyPassTarget) -> (title: String, detail: String, effect: String) {
        switch target {
        case .session:
            guard let session = model.session else {
                return ("Session", "", "")
            }
            return (
                PassText.sessionTitle(session.strictness),
                PassText.sessionDetail(endingAt: session.endTime),
                PassText.sessionEffect(endingAt: session.endTime)
            )
        case .schedule(let scheduleID):
            guard let schedule = model.schedules.first(where: { $0.id == scheduleID }) else {
                return ("Schedule", "", "")
            }
            return (
                schedule.definition.name,
                ScheduleText.activeUntil(of: schedule.definition),
                PassText.scheduleEffect(of: schedule.definition)
            )
        case .limit(let limitID):
            guard let status = model.limits.first(where: { $0.id == limitID }) else {
                return ("Limit", "", "")
            }
            return (
                status.limit.definition.name,
                LimitText.brief(of: status, isUsageMeasured: model.isUsageMeasured),
                PassText.limitEffect
            )
        }
    }

    // MARK: - Buttons

    private var buttons: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 0)
            Button("Cancel") { dismiss() }
                .buttonStyle(OutlinedPillButtonStyle(size: .regular))
                .keyboardShortcut(.cancelAction)
                .disabled(isUsing)
            TimelineView(.periodic(from: openedAt, by: 1)) { context in
                let secondsLeft = Int((Self.wait - context.date.timeIntervalSince(openedAt)).rounded(.up))
                Button(action: use) {
                    Text(secondsLeft > 0 ? "Use pass in \(secondsLeft) s" : "Use pass")
                        .monospacedDigit()
                        .padding(.horizontal, 4.5)
                }
                .primaryGlassButton()
                .disabled(secondsLeft > 0 || chosen == nil || isUsing)
            }
        }
    }

    private func use() {
        guard let chosen else {
            return
        }
        isUsing = true
        Task {
            failure = await model.performReturningFailure(.useEmergencyPass(target: chosen))
            isUsing = false
            if failure == nil {
                dismiss()
            }
        }
    }
}
