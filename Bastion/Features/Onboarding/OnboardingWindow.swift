import BastionCore
import SwiftUI

/// The onboarding window: 720 × 520, no title bar, one step at a time. The body of a step
/// starts under a 52 pt band that holds the window's buttons; every step after the Welcome
/// has the footer (`OnboardingFooter`), which stays put while the steps push past above it.
///
/// Closing the window ends onboarding for good (`OnboardingGate.finish()`), as Open Bastion
/// on the last step does.
struct OnboardingWindow: View {
    static let size = CGSize(width: 720, height: 520)
    /// The band at the top that holds the window's buttons.
    private static let topBandHeight: CGFloat = 52

    @Environment(AppModel.self) private var model
    @Environment(BrowserPresence.self) private var browserPresence
    @Environment(NotificationAuthorization.self) private var notificationAuthorization
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow
    @State private var flow: OnboardingFlow

    /// The window of the app: it starts on the Welcome, or where a stopped app left off.
    init() {
        _flow = State(initialValue: OnboardingFlow(resumes: OnboardingGate.resumesAtLaunch))
    }

    #if DEBUG
        /// A fixed flow, for the preview renderer (`OnboardingFlow(previewStep:…)`).
        init(flow: OnboardingFlow) {
            _flow = State(initialValue: flow)
        }
    #endif

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: OnboardingWindow.topBandHeight)
            ZStack(alignment: .topLeading) {
                step
                    .id(flow.step)
                    .transition(OnboardingPushTransition(flow: flow, reducesMotion: reducesMotion))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // One spring, no bounce, for the whole body; a crossfade with Reduce Motion.
            .animation(
                reducesMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35, bounce: 0),
                value: flow.step
            )
        }
        .overlay(alignment: .bottom) {
            OnboardingFooter(flow: flow, dismiss: { closeWindow() })
                // The Welcome has no footer; it comes in with the first step.
                .opacity(flow.step == .welcome ? 0 : 1)
                .allowsHitTesting(flow.step != .welcome)
                .accessibilityHidden(flow.step == .welcome)
                .animation(.easeOut(duration: 0.25), value: flow.step == .welcome)
        }
        .frame(width: OnboardingWindow.size.width, height: OnboardingWindow.size.height)
        // Gotcha: the title bar is hidden, but its height still counts as safe area, and the
        // content would start that far down and come out shorter. The band above stands for
        // it instead, 52 pt high.
        .ignoresSafeArea()
        .containerBackground(for: .window) { WindowBackdrop() }
        .background(WindowReader { flow.window = $0 })
        // The preview renderer's fixed flow touches neither the Dock nor the gate.
        .onAppear {
            guard !flow.isFixed else {
                return
            }
            DockPresence.onboardingWindowDidOpen()
            OnboardingGate.shared.windowDidOpen()
            // Gotcha: the menu bar item usually hands over the action that opens windows, but
            // it may never appear (hidden in System Settings › Menu Bar). Without this, the
            // main window could not open when onboarding ends.
            MainWindowOpener.shared.rememberIfMissing(openWindow)
            flow.begin(
                model: model, browserPresence: browserPresence, notificationAuthorization: notificationAuthorization
            )
        }
        .onDisappear {
            guard !flow.isFixed else {
                return
            }
            flow.end()
            // The close button ends onboarding for good too (`finish()` does nothing after
            // Open Bastion, which already finished it).
            //
            // Gotcha: before the Dock is told. Finishing asks for the main window and counts
            // it as open (`DockPresence.mainWindowWillOpen`), so onboarding's close does not
            // leave the Dock with no window for the moment before the main one appears.
            OnboardingGate.shared.windowDidClose()
            DockPresence.onboardingWindowDidClose()
        }
        .onChange(of: browserPresence.presentBundleIdentifiers) {
            flow.browsersChanged()
        }
        // A Mac that was set up before (lists, schedules, limits, the preset) does not need
        // onboarding: once the daemon's first snapshot shows it, the window finishes and
        // goes. Read once: `hasStatus` never turns back, so the lists created on the First
        // list step cannot end onboarding half-way.
        .onChange(of: model.hasStatus, initial: true) {
            guard !flow.isFixed, model.hasStatus, OnboardingGate.shared.finishIfAlreadySetUp() else {
                return
            }
            closeWindow()
        }
        .followsAccentPreference()
    }

    /// The body of the step on screen, laid out in the space under the top band; every step
    /// after the Welcome keeps clear of the footer.
    @ViewBuilder private var step: some View {
        switch flow.step {
        case .welcome:
            // The preview renderer's Welcome is still: at rest, or at its frozen moment.
            WelcomeStep(playsIntro: !flow.hasPlayedWelcome && !flow.isFixed, frozenAt: flow.welcomeFrozenAt) {
                flow.start()
            }
        case .protection:
            stepBody { ProtectionStep(flow: flow) }
        case .browsers:
            stepBody { BrowserAccessStep(flow: flow) }
        case .notifications:
            stepBody { NotificationsStep(isFixed: flow.isFixed) }
        case .firstList:
            stepBody { FirstListStep(flow: flow) }
        case .menuBar:
            stepBody { MenuBarStep() }
        }
    }

    private func stepBody(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(.horizontal, 56)
            .padding(.top, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.bottom, OnboardingFooter.height)
    }

    private func closeWindow() {
        dismissWindow(id: OnboardingGate.windowID)
    }
}
