import BastionCore
import SwiftUI

/// Background protection: whether the background service answers. While it does not, the
/// step says how to install it. Once it starts answering while the person watches, the
/// check lands and the step moves on by itself.
///
/// It checks only that the daemon answers; approving it in Login Items (SMAppService) is
/// not part of onboarding.
struct ProtectionStep: View {
    /// What to run in Terminal when the service does not answer. Debug builds talk to the
    /// development daemon, Release builds to the installed one (`BastionApp.daemonTarget`).
    #if DEBUG
        private static let installCommand = "scripts/dev-daemon.sh start"
    #else
        private static let installCommand = UpdateSource.oneLineInstallCommand
    #endif

    let flow: OnboardingFlow

    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingStepHeader(
                label: "Background protection",
                title: "Bastion keeps watch,\neven when it’s closed",
                lede: "A small background service holds your blocks in place. Quitting the app, or restarting the Mac, doesn’t lift them."
            )
            VStack(alignment: .leading, spacing: 16) {
                ProtectionStatusRow(condition: condition, isLive: !flow.isFixed)
                if condition == .notAnswering {
                    CommandBox(ProtectionStep.installCommand)
                        .frame(width: 460)
                        .transition(.opacity)
                }
            }
            // The box comes and goes with the same crossfade as the row's icon. The row is
            // first in the stack, so it does not move.
            .animation(.easeInOut(duration: CheckMark.crossfadeDuration), value: condition == .notAnswering)
            .padding(.top, 36)
        }
        .onChange(of: condition == .on) { _, isOn in
            if isOn {
                flow.moveOnSoon(from: .protection)
            }
        }
    }

    /// What the row says, from the latest exchange with the daemon (`AppModel.connection`)
    /// and its health (`serviceProblem`).
    private var condition: ProtectionStatusRow.Condition {
        switch model.connection {
        case .connecting:
            .looking
        case .connected:
            if let problem = model.serviceProblem {
                .troubled(problem: problem)
            } else {
                .on
            }
        case .daemonUnavailable(let reason):
            .starting(reason: reason)
        case .unreachable:
            .notAnswering
        }
    }
}
