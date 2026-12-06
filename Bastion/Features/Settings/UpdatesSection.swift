import BastionCore
import BastionWording
import SwiftUI

/// The running version, whether a newer one is out, and the way to install it. The app only
/// offers: Update asks the daemon, which fetches the release itself from the pinned
/// repository, checks its signatures, replaces the app and itself and restarts both. What
/// Settings shows comes from `UpdateOffer`.
struct UpdatesSection: View {
    @Environment(AppModel.self) private var model
    @Environment(UpdateChecker.self) private var checker
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.openURL) private var openURL

    var body: some View {
        let offer = UpdateOffer(check: checker.state, update: model.update, installed: checker.installedVersion)
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Updates")
            VStack(spacing: 0) {
                SystemStatusRow(
                    title: UpdateText.versionLine(checker.installedVersion),
                    detail: UpdateText.status(of: offer.phase),
                    condition: condition(of: offer.phase)
                )
                SettingSwitchRow(title: "Check for updates automatically", isOn: checksAutomatically, isDimmed: false)
                Hairline()
            }
            actions(for: offer)
            Text(footnote)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextTertiary)
        }
        // The daemon found another latest release than the one offered: offer what is there.
        .onChange(of: model.update) { _, update in
            if UpdateOffer.callsForNewCheck(update) {
                checker.checkNow()
            }
        }
    }

    private func actions(for offer: UpdateOffer) -> some View {
        HStack(spacing: 8) {
            if let version = offer.installableVersion {
                Button("Update") { install(version) }
                    .secondaryGlassButton()
                    // Only the daemon can install, so not while it does not answer.
                    .disabled(!model.isLive)
                    .accessibilityLabel(UpdateText.updateLabel(for: version))
            }
            Button("Check Now", action: checker.checkNow)
                .secondaryGlassButton()
                .disabled(!offer.canCheck)
            Spacer(minLength: 12)
            if let version = offer.notesVersion, let page = UpdateSource.releasePageURL(for: version) {
                CaptionTextButton("What’s new", weight: .medium, color: .bastionTextSecondary) {
                    openURL(page)
                }
                .accessibilityLabel(UpdateText.notesLabel(for: version))
                .accessibilityHint("Opens the release notes on GitHub in your browser.")
                .accessibilityAddTraits(.isLink)
            }
        }
    }

    /// A warning sign only where something went wrong; no check mark for "up to date",
    /// which is the usual case and not a part of the system that works.
    private func condition(of phase: UpdatePhase) -> SystemStatusRow.Condition {
        switch phase {
        case .couldNotCheck, .failed:
            .problem
        case .notChecked, .checking, .upToDate, .available, .downloading, .verifying, .installing:
            .notChecked
        }
    }

    private var footnote: String {
        guard preferences.checksForUpdatesAutomatically else {
            return "Bastion asks GitHub only when you click Check Now."
        }
        return "Asks GitHub once a day for a new version. Nothing about you is sent."
    }

    private var checksAutomatically: Binding<Bool> {
        Binding(
            get: { preferences.checksForUpdatesAutomatically },
            set: { preferences.setChecksForUpdatesAutomatically($0) }
        )
    }

    /// The version the person saw goes along; the daemon installs that one only, and only
    /// if it is still the latest release.
    private func install(_ version: AppVersion) {
        Task { await model.perform(.installUpdate(version: version)) }
    }
}
