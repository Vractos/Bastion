import BastionCore
import BastionWording
import SwiftUI

/// The two waiting times that give Bastion its friction, each with a menu to change it.
/// A longer wait applies at once; a shorter one is queued by the daemon and shows up under
/// "Pending changes", while the row keeps the value that is in force.
struct CooldownsSection: View {
    private static let endEarlyWaitChoices: [Double] = [5, 10, 15, 30, 60].map { $0 * 60 }
    private static let looseningChoices: [Double] = [1, 6, 12, 24, 48, 7 * 24].map { $0 * 3_600 }

    let cooldowns: Cooldowns

    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Cooldowns")
            VStack(spacing: 0) {
                CooldownRow(
                    title: "Wait before a session ends early",
                    current: cooldowns.endEarlyWait,
                    choices: CooldownsSection.endEarlyWaitChoices
                ) {
                    submit(.setEndEarlyWait(seconds: $0))
                }
                CooldownRow(
                    title: "Wait before a change that blocks less",
                    current: cooldowns.loosening,
                    choices: CooldownsSection.looseningChoices
                ) {
                    submit(.setLooseningCooldown(seconds: $0))
                }
            }
            .overlay(alignment: .bottom) { Hairline() }
            Text(footnote)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
        }
    }

    private var footnote: String {
        CooldownText.cooldownsFootnote(looseningCooldown: cooldowns.loosening)
    }

    /// Choosing the value that is already in force is sent too: if a change to that cooldown
    /// is queued, the daemon withdraws it. If none is, it answers "nothing to change", which
    /// the model does not report (`PolicyError.onlySaysAlreadyDone`).
    private func submit(_ change: Change) {
        Task { await model.perform(.submit(change: change)) }
    }
}
