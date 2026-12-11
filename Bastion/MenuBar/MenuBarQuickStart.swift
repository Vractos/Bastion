import BastionCore
import BastionWording
import SwiftUI

/// The saved session presets, or with none saved three lengths that start a Normal session at
/// once with the lists and sites of the most recent session. A Normal preset starts at once;
/// a Locked one opens the Now screen, so it is never started from a glance at the panel.
/// Opens of a limit never start here: only from the shield or from Limits.
struct MenuBarQuickStart: View {
    /// The lists that exist now.
    let lists: [BlockList]

    @Environment(AppModel.self) private var model
    @Environment(\.appearsActive) private var appearsActive

    /// Why the last pill did not start a session: the daemon refused, or did not answer.
    /// Kept here and not in the model's `failure`: that one belongs to the main window, which
    /// shows it as an alert.
    @State private var failure: ActionFailure?

    var body: some View {
        Group {
            if model.presets.presets.isEmpty {
                lengths
            } else {
                presets
            }
        }
        // A failure is about the click that caused it: gone once the panel has been closed.
        // (A session that starts removes this view, and the failure with it.)
        .onChange(of: appearsActive) { _, isActive in
            if !isActive {
                failure = nil
            }
        }
        .onDisappear { failure = nil }
    }

    // MARK: - Presets

    private var presets: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupLabel("Start a session")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(model.presets.presets) { preset in
                    presetButton(for: preset)
                }
            }
            caption(presetsExplanation)
        }
    }

    private func presetButton(for preset: SessionPreset) -> some View {
        let isEnabled = preset.blocksSomething(lists: lists)
        return Button {
            start(preset)
        } label: {
            VStack(spacing: 0) {
                Text(preset.name)
                    .typeScale(.body, weight: .medium)
                    .foregroundStyle(isEnabled ? Color.bastionText : Color.bastionTextSecondary)
                // A padlock, not "· Locked": the pill is too narrow for both.
                HStack(spacing: 3) {
                    if preset.strictness == .locked {
                        LineIcon(.smallPadlock)
                            .sized()
                            .accessibilityLabel("Locked")
                    }
                    Text(DurationText.label(forDuration: preset.duration))
                }
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextSecondary)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .secondaryGlassButton()
        .controlSize(.extraLarge)
        .disabled(!isEnabled)
    }

    private var presetsExplanation: String {
        model.presets.presets.contains { $0.strictness == .locked }
            ? "A Locked preset opens Bastion to confirm."
            : "Each starts its session at once."
    }

    private func start(_ preset: SessionPreset) {
        Task { failure = await model.startOrConfirm(preset) }
    }

    // MARK: - Lengths

    @ViewBuilder private var lengths: some View {
        // Worked out once for the whole panel; the pills and the caption all depend on it.
        // The daemon's rule for a session with nothing to block.
        let hasSomethingToBlock = !NamedSelection.choosesNothing(
            listIDs: Set(listsToBlock.map(\.id)), rules: rulesToBlock
        )
        VStack(alignment: .leading, spacing: 8) {
            GroupLabel("Start a session")
            HStack(spacing: 8) {
                ForEach(SessionLengths.durations, id: \.self) { duration in
                    presetButton(for: duration, isEnabled: hasSomethingToBlock)
                }
            }
            .disabled(!hasSomethingToBlock)
            caption(explanation(hasSomethingToBlock: hasSomethingToBlock))
        }
    }

    private func presetButton(for duration: Double, isEnabled: Bool) -> some View {
        Button {
            start(duration: duration)
        } label: {
            Text(DurationText.label(forDuration: duration))
                .typeScale(.body, weight: .medium)
                // Disabled pills are dimmed by the system as well, so the label itself
                // only steps down to secondary; at tertiary it could not be read.
                .foregroundStyle(isEnabled ? Color.bastionText : Color.bastionTextSecondary)
                .frame(maxWidth: .infinity)
                // Gotcha: the system's largest glass button is 36 pt high, the height of the
                // pills here, around a 16 pt line. The label's line is 18 pt, so it gives
                // 1 pt back above and below; the text then sits as on a 16 pt line.
                .padding(.vertical, -1)
        }
        .secondaryGlassButton()
        .controlSize(.extraLarge)
    }

    /// A failure takes the place of the explanation: this panel has no alert to show it in.
    private func caption(_ explanation: String) -> some View {
        Text(failure?.message ?? explanation)
            .typeScale(.caption)
            .foregroundStyle(failure == nil ? Color.bastionTextSecondary : Color.bastionText)
            .lineLimit(captionLineLimit)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Two lines at most for the usual caption: list names can be long, and the panel must
    /// not grow without end, but one line cut the strictness off as soon as a site was added
    /// ("Social and youtube.com, Norm…"). The "not yet" sentence tells the person what to
    /// do, so it takes two lines too; a failure can take a third when the daemon did not
    /// answer.
    private var captionLineLimit: Int {
        failure != nil ? 3 : 2
    }

    private func explanation(hasSomethingToBlock: Bool) -> String {
        if hasSomethingToBlock {
            return SelectionText.quickStart(lists: listsToBlock, rules: rulesToBlock)
        }
        return "Start one session in Bastion first; these reuse its lists and sites."
    }

    /// The remembered lists that still exist, in the order the lists are shown everywhere.
    private var listsToBlock: [BlockList] {
        lists.chosen(model.lastSessionChoice.listIDs)
    }

    /// The remembered sites of its own, in the order the session was given them.
    private var rulesToBlock: [DomainRule] {
        model.lastSessionChoice.rules
    }

    private func start(duration: Double) {
        let request = DaemonRequest.startSessionWithSites(
            listIDs: Set(listsToBlock.map(\.id)), rules: rulesToBlock, duration: duration, strictness: .normal
        )
        Task { failure = await model.performReturningFailure(request) }
    }
}
