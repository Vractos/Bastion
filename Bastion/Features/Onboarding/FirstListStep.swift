import BastionCore
import BastionWording
import SwiftUI

/// First block list: whole starters to choose (none chosen at first) and the Adult content
/// switch, with a sentence saying what the footer's button will create. No typing here; the
/// lists are edited later like any other.
///
/// The cooldown in the lede comes from the daemon's own value (`Cooldowns.loosening`) through
/// the shared wording, never a copy of the rule.
struct FirstListStep: View {
    let flow: OnboardingFlow

    @Environment(AppModel.self) private var model
    @Environment(\.starterCatalog) private var starterCatalog

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingStepHeader(
                label: "First block list",
                title: "What pulls\nyou away?",
                lede: OnboardingText.firstListLede(looseningCooldown: model.cooldowns.loosening)
            )
            VStack(alignment: .leading, spacing: 20) {
                WrappingRow(spacing: 8) {
                    ForEach(starterCatalog.starters) { starter in
                        ListChip(
                            name: starter.name,
                            siteCount: starter.sites.count,
                            isChosen: flow.chosenStarterIDs.contains(starter.id),
                            toggle: { flow.toggleStarter(starter.id) }
                        )
                    }
                }
                adultContentRow
                outcome
            }
            .frame(width: 560, alignment: .leading)
            .disabled(flow.isCreatingLists)
            .padding(.top, 28)
        }
    }

    private var adultContentRow: some View {
        @Bindable var flow = flow
        return VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Adult content")
                        .typeScale(.body, weight: .medium)
                        .foregroundStyle(Color.bastionText)
                    Text("Large built-in list, kept up to date.")
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                AccentSwitch(title: "Adult content", isOn: $flow.includesAdultPreset)
            }
            .padding(.vertical, 12)
            Hairline()
        }
    }

    /// Why the lists could not all be created, or what the choice will create, or nothing
    /// while nothing is chosen.
    @ViewBuilder private var outcome: some View {
        if let failure = flow.firstListFailure {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                WarningMark()
                    .accessibilityLabel("Problem")
                Text(failure.message)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let summary = OnboardingText.firstListSummary(flow.firstListChoice(in: starterCatalog)) {
            Text(summary)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
