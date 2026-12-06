import AppKit
import BastionCore
import Observation
import OSLog

/// Where onboarding is and what it has found out on the way: the step on screen and the
/// steps shown before it, the browsers' Automation consent, and the choices of the
/// First list step. The onboarding window owns one (`OnboardingWindow`); each step reads it
/// and calls it.
///
/// Which step comes next is `OnboardingPlan`'s to say (in the package), from what the daemon,
/// the browsers and macOS answer now: a step whose job is already done is skipped.
///
/// While the window is open, the flow holds back the browsers whose consent is not answered
/// yet (`TabWatcher.hold`), so macOS's Automation prompt comes up on the Browser step, in
/// context, and not behind the Welcome. Each one is released once it was asked;
/// `OnboardingGate` releases the rest when onboarding finishes and when the window closes.
/// The consents themselves are the tab watcher's (`BrowserConsents`), which also does the
/// asking.
@Observable
final class OnboardingFlow {
    /// Which way the latest move went: forward pushes the steps to the left, back to the
    /// right (`OnboardingPushTransition`).
    enum Direction {
        case forward
        case back
    }

    /// How long a check that has just landed stays on screen before the step moves on by
    /// itself (the service starts answering, the last browser is allowed).
    private static let moveOnDelay = Duration.milliseconds(600)
    /// How long after a change of step the person's clicks and Return are ignored: about the
    /// length of the push between steps (`OnboardingWindow`).
    private static let settleTime = Duration.milliseconds(400)
    /// The Automation pane of System Settings, where a browser that was not allowed is
    /// switched on.
    private static let automationSettingsAddress =
        "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"

    private(set) var step: OnboardingStep
    private(set) var direction = Direction.forward
    /// Whether the Welcome's intro has played. Back to the Welcome then shows it at rest,
    /// without playing it again.
    private(set) var hasPlayedWelcome = false
    /// What macOS says about each browser: the tab watcher's, handed over when the window
    /// appears (`begin`), or the preview renderer's fixed answers. `nil` before that.
    private(set) var browserConsents: BrowserConsents?
    /// The starters chosen on the First list step, by id. None at first.
    private(set) var chosenStarterIDs: Set<String> = []
    /// Whether the First list step turns on the Adult content preset as well. Its switch
    /// is bound here, and waits while the lists are being created.
    var includesAdultPreset = false {
        didSet { firstListFailure = nil }
    }
    /// Whether the First list step is sending its changes; its button and chips wait.
    private(set) var isCreatingLists = false
    /// Why the first lists could not all be created, shown in place of the summary until
    /// the next attempt or the next change of the choice.
    private(set) var firstListFailure: ActionFailure?
    /// Whether macOS's notification prompt is up (Allow notifications was clicked).
    private(set) var isRequestingNotifications = false
    /// Set by Open Bastion, so a second click does not fly the window twice.
    private(set) var isFinishing = false

    /// `true` for the preview renderer's fixed flow, which never asks the system anything,
    /// never moves on by itself and never finishes onboarding.
    let isFixed: Bool
    /// For the preview renderer: the moment of the Welcome's intro to draw, in seconds.
    let welcomeFrozenAt: Double?

    /// The onboarding window, for the flight into the menu bar (`WindowReader`).
    @ObservationIgnored weak var window: NSWindow?
    /// The steps shown before this one, the latest last. Back goes to the last of them, or
    /// to the Welcome.
    @ObservationIgnored private var history: [OnboardingStep] = []
    /// The starters whose list was created by an earlier attempt that then stopped at a
    /// failure, so trying again does not create them twice ("Social 2").
    @ObservationIgnored private var createdStarterIDs: Set<String> = []
    @ObservationIgnored private var browserIcons: [String: NSImage] = [:]
    @ObservationIgnored private var pendingMove: Task<Void, Never>?
    /// When the step last changed, for `isSettling`.
    @ObservationIgnored private var lastStepChange: ContinuousClock.Instant?
    /// Whether this flow is one of `BrowserPresence`'s watchers, so `end()` stops only the
    /// watching it started.
    @ObservationIgnored private var isWatchingPresence = false
    @ObservationIgnored private var workspaceObservers: [any NSObjectProtocol] = []
    @ObservationIgnored private var applicationObservers: [any NSObjectProtocol] = []
    /// Handed over when the window appears (`begin`). Weak, like `OnboardingGate`'s: the app
    /// owns them.
    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private weak var browserPresence: BrowserPresence?
    @ObservationIgnored private weak var notificationAuthorization: NotificationAuthorization?

    /// The flow of a real onboarding window: it starts on the Welcome, or on Background
    /// protection when it resumes after the app was stopped (`OnboardingGate.resumesAtLaunch`),
    /// and asks nothing until the window appears (`begin`).
    init(resumes: Bool) {
        step = resumes ? .protection : .welcome
        hasPlayedWelcome = resumes
        isFixed = false
        welcomeFrozenAt = nil
    }

    #if DEBUG
        /// A fixed flow for the preview renderer (`Bastion/Previews`): one step, with the
        /// given consents, choices and First list failure, that never asks the system and never moves on by
        /// itself. Which browsers are listed is the `BrowserPresence(previewPresent:)` in the
        /// environment.
        init(
            previewStep: OnboardingStep, consents: [String: AutomationConsent] = [:],
            askingBrowsers: Set<String> = [], chosenStarterIDs: Set<String> = [],
            includesAdultPreset: Bool = false, firstListFailure: ActionFailure? = nil,
            welcomeFrozenAt: Double? = nil
        ) {
            step = previewStep
            isFixed = true
            self.welcomeFrozenAt = welcomeFrozenAt
            browserConsents = BrowserConsents(previewAnswers: consents, previewAsking: askingBrowsers)
            self.chosenStarterIDs = chosenStarterIDs
            self.includesAdultPreset = includesAdultPreset
            // Gotcha: after the preset, whose `didSet` would clear the failure if it ran here.
            self.firstListFailure = firstListFailure
            hasPlayedWelcome = previewStep != .welcome
        }
    #endif

    // MARK: - The window

    /// The window appeared: starts looking at the browsers, holds back those not asked yet,
    /// and reads what macOS says about each of them and about banners.
    func begin(
        model: AppModel, browserPresence: BrowserPresence, notificationAuthorization: NotificationAuthorization
    ) {
        guard !isFixed, self.model == nil else {
            return
        }
        self.model = model
        self.browserPresence = browserPresence
        self.notificationAuthorization = notificationAuthorization
        browserConsents = model.tabWatcher.consents
        browserPresence.startWatching()
        isWatchingPresence = true
        holdUnaskedBrowsers()
        watchForLaunchesAndActivation()
        refreshConsents()
        Task {
            await notificationAuthorization.refresh()
        }
    }

    /// The window went away: stops looking, and closes a guide panel that is still up.
    /// The browsers still held are released by `OnboardingGate.windowDidClose()`.
    func end() {
        guard !isFixed else {
            return
        }
        pendingMove?.cancel()
        pendingMove = nil
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        for observer in applicationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        workspaceObservers = []
        applicationObservers = []
        if isWatchingPresence {
            isWatchingPresence = false
            browserPresence?.stopWatching()
        }
        SettingsGuidePanel.shared.close()
    }

    /// The browsers on this Mac changed (one was installed, or one not installed was
    /// started): holds the new ones back if needed and reads their consent.
    func browsersChanged() {
        holdUnaskedBrowsers()
        refreshConsents()
    }

    // MARK: - Moving between steps

    /// Get started: the Welcome has been seen, on to the first step with something to do.
    func start() {
        guard !isSettling else {
            return
        }
        hasPlayedWelcome = true
        advance()
    }

    /// Continue, Not now, Skip: on to the next step that is not done yet.
    func moveOn() {
        guard !isSettling else {
            return
        }
        advance()
    }

    /// Back to the step shown before this one; from the first one, the Welcome at rest.
    func goBack() {
        guard !isSettling, !isFinishing else {
            return
        }
        show(history.popLast() ?? .welcome, direction: .back)
    }

    /// Whether the step changed so recently that a click or Return now was meant for the
    /// step before it.
    ///
    /// Gotcha: the footer stays in place while its buttons change, and two steps have their
    /// primary button in the same spot. A double-click on Continue, or a click that comes
    /// just after a step moved on by itself (`moveOnSoon`), would otherwise land on the next
    /// step's button and skip that step unseen. Checking which step the click was meant for
    /// is not enough: the footer is drawn for the new step before the click arrives.
    private var isSettling: Bool {
        guard let lastStepChange else {
            return false
        }
        return ContinuousClock.now - lastStepChange < OnboardingFlow.settleTime
    }

    /// On to the next step that is not done yet (`OnboardingPlan.step(after:facts:)`),
    /// whenever the step was last changed: for the flow's own moves.
    private func advance() {
        guard let next = OnboardingPlan.step(after: step, facts: facts) else {
            return
        }
        history.append(step)
        show(next, direction: .forward)
    }

    /// Moves on after a short pause, for a check that has just landed, if the person is
    /// still on `expected` by then.
    func moveOnSoon(from expected: OnboardingStep) {
        guard !isFixed else {
            return
        }
        pendingMove?.cancel()
        pendingMove = Task { [weak self] in
            do {
                try await Task.sleep(for: OnboardingFlow.moveOnDelay)
            } catch {
                // Cancelled: the person moved first.
                return
            }
            guard let self, self.step == expected else {
                return
            }
            self.advance()
        }
    }

    /// Gotcha: the direction is written before the step, in the same update. The step
    /// that leaves keeps the transition it was given when it was last drawn, so its
    /// direction cannot come from a value captured then; `OnboardingPushTransition` reads
    /// `direction` from here while it runs instead.
    private func show(_ next: OnboardingStep, direction: Direction) {
        pendingMove?.cancel()
        pendingMove = nil
        if step == .browsers, next != .browsers, !isFixed {
            // A guide panel opened from the Browser step belongs to it: left up, it would
            // float over the later steps and keep checking a switch they are not about.
            SettingsGuidePanel.shared.close()
        }
        lastStepChange = .now
        self.direction = direction
        step = next
    }

    /// What `OnboardingPlan` decides by, read now.
    private var facts: OnboardingFacts {
        OnboardingFacts(
            isProtectionRunning: model.map { $0.serviceProblem == nil } ?? false,
            browserConsents: presentBrowsers.map { browserConsents?.answers[$0.bundleIdentifier] ?? .notAsked },
            isNotificationPermissionAnswered: (notificationAuthorization?.status ?? .notDetermined) != .notDetermined,
            hasBlocks: model.map { !$0.lists.isEmpty || $0.hasPermanentBlocks } ?? false
        )
    }

    // MARK: - Browser access

    /// What the row of this browser shows.
    func accessState(of bundleIdentifier: String) -> BrowserAccessState {
        BrowserAccessState(
            consent: browserConsents?.answers[bundleIdentifier],
            isAsking: browserConsents?.asking.contains(bundleIdentifier) ?? false
        )
    }

    /// Allow: opens the browser hidden if it is not running, and asks macOS, which shows
    /// its prompt. The browser is released to the watcher whatever the answer.
    func allow(_ browser: ScriptableBrowser) {
        let bundleIdentifier = browser.bundleIdentifier
        guard !isFixed, let browserConsents, !browserConsents.asking.contains(bundleIdentifier) else {
            return
        }
        Task { [weak self] in
            await browserConsents.ask(browser, opensBrowser: true)
            // Asked in context now. If macOS could not ask (the browser did not start in
            // time), the watcher asks once it sees the browser running, as it does outside
            // onboarding.
            self?.model?.tabWatcher.release(bundleIdentifier)
        }
    }

    /// Open System Settings, for a browser that was not allowed: the guide panel opens the
    /// Automation pane and waits beside it until the switch is on.
    func openAutomationSettings(for browser: ScriptableBrowser) {
        guard !isFixed else {
            return
        }
        guard let url = URL(string: OnboardingFlow.automationSettingsAddress) else {
            AppLog.window.error("The address of the Automation settings is not a URL.")
            return
        }
        let guide = SettingsGuide.automation(browserName: browser.name, icon: icon(for: browser), settingsURL: url)
        let bundleIdentifier = browser.bundleIdentifier
        SettingsGuidePanel.shared.show(
            guide,
            isDone: {
                await AutomationConsentChecker.consent(of: bundleIdentifier, askingIfNeeded: false) == .allowed
            },
            onDone: { [weak self] in
                self?.browserConsents?.record(.allowed, for: bundleIdentifier)
            }
        )
    }

    /// The browser's own icon, as the Finder shows it; `nil` in the preview renderer or when
    /// it cannot be found. Looked up once per browser.
    func icon(for browser: ScriptableBrowser) -> NSImage? {
        guard !isFixed else {
            return nil
        }
        let bundleIdentifier = browser.bundleIdentifier
        if let icon = browserIcons[bundleIdentifier] {
            return icon
        }
        let icon: NSImage?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            icon = NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
        } else {
            // A copy that runs without being installed where Launch Services looks (started
            // from a disk image), which `BrowserPresence` counts too.
            icon = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first?.icon
        }
        browserIcons[bundleIdentifier] = icon
        return icon
    }

    /// The browsers Bastion reads that are installed or running, in the order Settings lists
    /// them.
    private var presentBrowsers: [ScriptableBrowser] {
        browserPresence?.presentScriptableBrowsers ?? []
    }

    /// Holds back every present browser whose consent is not known to be answered, until the
    /// Browser step has asked about it. Only before and on that step: after it, a browser
    /// that turns up is watched as it would be without onboarding.
    ///
    /// Gotcha: held before its consent is read, not after. Reading takes a moment, and the
    /// watcher would ask in between, with macOS's prompt behind the Welcome. A browser that
    /// turns out to be answered is read whether it is held or not (`ConsentAction`).
    ///
    /// Gotcha: never once onboarding has finished in this run. `OnboardingGate.finish()`
    /// releases everything only once, and a browser held after it (the window still on
    /// screen for a moment, or a presence change that lands after the finish) would stay
    /// unread until the app restarts.
    private func holdUnaskedBrowsers(including launched: String? = nil) {
        guard let model, let browserConsents, step <= .browsers, !OnboardingGate.shared.hasFinished else {
            return
        }
        var candidates = Set(presentBrowsers.map(\.bundleIdentifier))
        if let launched {
            candidates.insert(launched)
        }
        let unanswered = candidates.filter { bundleIdentifier in
            !(browserConsents.answers[bundleIdentifier]?.isAnswered ?? false)
                && !browserConsents.asking.contains(bundleIdentifier)
        }
        model.tabWatcher.hold(unanswered)
    }

    /// Reads, without asking, what macOS says about each present browser.
    private func refreshConsents() {
        guard !isFixed, let browserConsents else {
            return
        }
        for browser in presentBrowsers {
            browserConsents.check(browser.bundleIdentifier)
        }
    }

    /// Reads the consents again whenever a browser Bastion reads starts (macOS can only say
    /// about a running one) and whenever Bastion comes to the front (the person may have
    /// changed it in System Settings).
    private func watchForLaunchesAndActivation() {
        let readBrowsers = Set(ScriptableBrowser.all.map(\.bundleIdentifier))
        let launch = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleIdentifier = application?.bundleIdentifier
            // Gotcha: `queue: .main` runs this on the main thread, but the compiler cannot
            // know that from the closure's type.
            MainActor.assumeIsolated {
                guard let bundleIdentifier, readBrowsers.contains(bundleIdentifier) else {
                    return
                }
                self?.holdUnaskedBrowsers(including: bundleIdentifier)
                self?.refreshConsents()
            }
        }
        workspaceObservers = [launch]
        let activation = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshConsents()
            }
        }
        applicationObservers = [activation]
    }

    // MARK: - Notifications

    /// Allow notifications: macOS's prompt (only if it never asked), then on, whatever the
    /// answer.
    func allowNotifications() {
        guard !isFixed, !isSettling, !isRequestingNotifications, let notificationAuthorization else {
            return
        }
        isRequestingNotifications = true
        Task { [weak self] in
            await notificationAuthorization.requestIfUndetermined()
            guard let self else {
                return
            }
            self.isRequestingNotifications = false
            if self.step == .notifications {
                self.advance()
            }
        }
    }

    // MARK: - First list

    /// What the First list step will create: the chosen starters, in the catalog's order, and
    /// the preset if its switch is on.
    func firstListChoice(in catalog: StarterCatalog) -> FirstListChoice {
        FirstListChoice(chosenIDs: chosenStarterIDs, in: catalog, includesAdultPreset: includesAdultPreset)
    }

    /// Chooses a starter, or unchooses it.
    func toggleStarter(_ id: String) {
        guard !isCreatingLists else {
            return
        }
        chosenStarterIDs.toggle(id)
        firstListFailure = nil
    }

    /// Creates the chosen starters' lists and turns the preset on, one change at a time,
    /// then moves on. Stops at the first failure and shows it; the lists made before it stay.
    ///
    /// Everything here blocks more, so the daemon applies it at once. The preset can be
    /// refused (`adultPresetUnavailable`) by a daemon that has no preset list loaded.
    func createFirstLists(_ choice: FirstListChoice) {
        guard !isFixed, !isSettling, !isCreatingLists, !choice.isEmpty, let model else {
            return
        }
        isCreatingLists = true
        firstListFailure = nil
        Task { [weak self] in
            guard let self else {
                return
            }
            let failure = await self.send(choice, model: model)
            self.isCreatingLists = false
            if let failure {
                self.firstListFailure = failure
            } else if self.step == .firstList {
                self.advance()
            }
        }
    }

    /// Sends the choice's changes in order, leaving out the starters an earlier attempt
    /// already created, and returns the first failure.
    ///
    /// Gotcha: a change that timed out may still have been carried out; trying again then
    /// creates that starter's list a second time under the next free name. `NewListCreation`
    /// takes such a list over from the next snapshot; here it is rare enough to leave.
    private func send(_ choice: FirstListChoice, model: AppModel) async -> ActionFailure? {
        let remaining = FirstListChoice(
            starters: choice.starters.filter { !createdStarterIDs.contains($0.id) },
            includesAdultPreset: choice.includesAdultPreset
        )
        // The changes come one per starter, in order, then the preset.
        for (index, change) in remaining.changes(among: model.lists).enumerated() {
            if let failure = await model.performReturningFailure(.submit(change: change)) {
                // Only the kind of failure: the message can name a list, and lists are private.
                let kind = if case .refused = failure { "refused" } else { "not answered" }
                AppLog.window.error(
                    "Onboarding stopped creating the first lists: a change was \(kind, privacy: .public)."
                )
                return failure
            }
            if index < remaining.starters.count {
                createdStarterIDs.insert(remaining.starters[index].id)
            }
        }
        return nil
    }

    // MARK: - The end

    /// Open Bastion: the window flies into the menu bar item, closes, and the main window
    /// opens (`OnboardingGate.finish()`). `dismiss` closes the window when there is none to
    /// fly.
    func openBastion(dismiss: @escaping () -> Void) {
        guard !isFixed, !isSettling, !isFinishing else {
            return
        }
        isFinishing = true
        guard let window else {
            AppLog.window.error("Onboarding ended without its window at hand; it closes without the flight.")
            dismiss()
            OnboardingGate.shared.finish()
            return
        }
        MenuBarFlight.fly(window) {
            window.close()
            OnboardingGate.shared.finish()
        }
    }
}
