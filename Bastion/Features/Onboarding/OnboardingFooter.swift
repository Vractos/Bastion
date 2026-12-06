import BastionCore
import BastionWording
import SwiftUI

/// The foot of every step after the Welcome, 88 pt high: the progress line on the left, and
/// on the right a quiet text button and the step's primary action. It stays in place while
/// the steps push past above it; only its progress fills and its buttons change.
struct OnboardingFooter: View {
    static let height: CGFloat = 88

    let flow: OnboardingFlow
    /// Closes the onboarding window, for Open Bastion when there is no window to fly.
    let dismiss: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.starterCatalog) private var starterCatalog

    var body: some View {
        HStack(spacing: 16) {
            OnboardingProgressLine(filled: flow.step.filledProgressSegments)
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, 56)
        .frame(height: OnboardingFooter.height)
    }

    @ViewBuilder private var actions: some View {
        switch flow.step {
        case .welcome:
            EmptyView()
        case .protection:
            textButton("Back", action: { flow.goBack() })
            protectionAction
        case .browsers:
            textButton("Back", action: { flow.goBack() })
            primaryButton("Continue", action: { flow.moveOn() })
        case .notifications:
            // "Not now" in place of Back: this step has no Back.
            textButton("Not now", action: { flow.moveOn() })
            primaryButton("Allow notifications", action: { flow.allowNotifications() })
                .disabled(flow.isRequestingNotifications)
        case .firstList:
            textButton("Skip", action: { flow.moveOn() })
                .disabled(flow.isCreatingLists)
            primaryButton(OnboardingText.firstListAction(firstListChoice)) {
                flow.createFirstLists(firstListChoice)
            }
            .disabled(firstListChoice.isEmpty || flow.isCreatingLists)
        case .menuBar:
            // Gotcha: not `.disabled` while the window flies. It would turn the button the
            // person just clicked into the grey capsule, in the picture that flies and in
            // the window that fades. The flow ignores both once it is finishing.
            Group {
                textButton("Back", action: { flow.goBack() })
                primaryButton("Open Bastion") {
                    flow.openBastion(dismiss: dismiss)
                }
            }
            .allowsHitTesting(!flow.isFinishing)
        }
    }

    /// Continue, which waits while the daemon has not answered yet, and becomes the outlined
    /// "Continue anyway" while it cannot be reached: Bastion still works as far as it can,
    /// but the person is told it is not protected.
    @ViewBuilder private var protectionAction: some View {
        switch model.connection {
        case .connecting:
            primaryButton("Continue", action: { flow.moveOn() })
                .disabled(true)
        case .unreachable:
            Button("Continue anyway", action: { flow.moveOn() })
                .buttonStyle(OutlinedPillButtonStyle(size: .large))
                .keyboardShortcut(.defaultAction)
        case .connected, .daemonUnavailable:
            primaryButton("Continue", action: { flow.moveOn() })
        }
    }

    private var firstListChoice: FirstListChoice {
        flow.firstListChoice(in: starterCatalog)
    }

    /// A body-sized word in the secondary colour, with no frame: Back, Not now, Skip.
    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
                // A hit target taller than the line, without moving it.
                .padding(.vertical, 11)
                .contentShape(.rect)
                .padding(.vertical, -11)
        }
        .buttonStyle(.plain)
    }

    /// The step's one primary action, which Return also triggers.
    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .primaryGlassButton()
            .keyboardShortcut(.defaultAction)
    }
}
