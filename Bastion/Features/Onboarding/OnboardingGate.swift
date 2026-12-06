import AppKit
import BastionCore
import Observation
import OSLog

/// Decides whether opening Bastion shows onboarding or the main window, and ends onboarding.
///
/// Onboarding is shown on the first launch that is not a background one, and on every
/// reopen until it is finished (`MainWindowOpener.open()`). Other ways into the main window
/// (a banner, a menu command, the shield's Open link) always go straight to it.
@Observable
final class OnboardingGate {
    static let shared = OnboardingGate()
    /// The onboarding window's scene, in `BastionApp`.
    static let windowID = "onboarding"

    /// Whether the onboarding window is on screen when the app starts: until onboarding was
    /// finished once (or always, when forced), but for a launch by launchd only to resume it
    /// (`resumesAtLaunch`).
    ///
    /// Gotcha: this only reads what was saved. A Mac that was set up before onboarding existed
    /// but never saved the flag still gets the window at launch; the window itself finishes
    /// onboarding at once when the daemon's first snapshot shows the Mac is set up.
    static let isPresentedAtLaunch: Bool = {
        if BastionLauncher.isBackgroundLaunch {
            return resumesAtLaunch
        }
        return BastionLauncher.isOnboardingForced || !OnboardingStore(defaults: .standard).loadIsCompleted()
    }()

    /// Whether this launch by launchd brings back an onboarding that was on screen when the
    /// app was stopped. It comes back on the Background protection step, not the Welcome.
    ///
    /// Gotcha: the installer the Background protection step tells the person to run stops
    /// the app and starts it again with `--background`, and such a launch never shows a
    /// window. Without this, onboarding would vanish half-way while the person is in
    /// Terminal. The daemon's restart of a silent app does the same. Stopping the app does
    /// not close its windows (`windowDidClose` does not run), so the saved flag survives it;
    /// only a close or a finish clears it.
    static let resumesAtLaunch: Bool = {
        let store = OnboardingStore(defaults: .standard)
        return BastionLauncher.isBackgroundLaunch && store.loadWasWindowOpen() && !store.loadIsCompleted()
    }()

    /// Debug `--onboarding`: shows it whatever was saved or set up.
    let isForced: Bool
    /// Whether onboarding is done, for this run and the ones after it.
    ///
    /// Gotcha: when forced, it starts `false` whatever was saved, so the forced run shows
    /// onboarding until it is finished again.
    private(set) var isCompleted: Bool

    private let store: OnboardingStore
    /// The model, for whether the Mac is already set up, and its tab watcher, which holds
    /// browsers back while onboarding is open. Weak like `OpenLinkInbox`'s: the app owns it.
    @ObservationIgnored private weak var model: AppModel?
    /// Whether `finish()` already ran in this run, so a second call (the window's close after
    /// "Open Bastion") does nothing. The flow holds no browser back once it is set.
    @ObservationIgnored private(set) var hasFinished = false
    /// Whether the onboarding window is on screen (`windowDidOpen`, `windowDidClose`).
    @ObservationIgnored private var isWindowOpen = false

    private init() {
        store = OnboardingStore(defaults: .standard)
        isForced = BastionLauncher.isOnboardingForced
        isCompleted = isForced ? false : store.loadIsCompleted()
        if isForced {
            AppLog.window.notice("Onboarding is forced by --onboarding.")
        }
        if OnboardingGate.resumesAtLaunch {
            AppLog.window.notice("Onboarding resumes: its window was open when the app last stopped.")
        }
    }

    /// Hands the gate the model it reads the daemon's state from. Called in `BastionApp.init`,
    /// before any window exists.
    func connect(_ model: AppModel) {
        self.model = model
    }

    /// Whether opening Bastion now shows onboarding instead of the main window.
    ///
    /// When the daemon's snapshot shows a Mac that is already set up (any list, schedule,
    /// limit, Always-on site or the preset, `OnboardingPlan.isAlreadySetUp`), onboarding is
    /// marked done on the way, so the question settles itself. Before the first snapshot it
    /// cannot tell, and shows onboarding: its first step is the one that says whether the
    /// background service answers.
    ///
    /// Gotcha: while the onboarding window is open the answer is always onboarding. The First
    /// list step creates lists, and without this a reopen after it would take them for an
    /// earlier setup, mark onboarding done and open the main window beside the half-finished
    /// one. The window asks `finishIfAlreadySetUp()` itself instead.
    func shouldShowOnboarding() -> Bool {
        guard !isCompleted else {
            return false
        }
        if isForced || isWindowOpen {
            return true
        }
        guard isAlreadySetUp else {
            return true
        }
        AppLog.window.notice("Onboarding skipped: this Mac was already set up.")
        markCompleted()
        return false
    }

    /// For the onboarding window, once the daemon's first snapshot is in: ends onboarding
    /// (`finish()`) when that snapshot shows a Mac that was set up before, and says whether it
    /// did. Never when forced.
    func finishIfAlreadySetUp() -> Bool {
        guard !hasFinished, !isForced, isAlreadySetUp else {
            return false
        }
        AppLog.window.notice("Onboarding skipped: this Mac was already set up.")
        finish()
        return true
    }

    /// The onboarding window appeared.
    func windowDidOpen() {
        isWindowOpen = true
        store.saveIsWindowOpen(true)
    }

    /// The onboarding window went away. It ends onboarding for good, like Open Bastion, and
    /// lets the tab watcher look at every browser still held back.
    ///
    /// Gotcha: the release is tied to the window, not only to the first `finish()`. A browser
    /// held after onboarding had already finished in this run would otherwise stay unread
    /// until the app restarts.
    func windowDidClose() {
        isWindowOpen = false
        finish()
        releaseHeldBrowsers()
    }

    /// Whether the daemon's latest snapshot shows a Mac that is set up already (any list,
    /// schedule, limit, Always-on site or the preset). `false` before the first snapshot.
    private var isAlreadySetUp: Bool {
        guard let model, model.hasStatus else {
            return false
        }
        return OnboardingPlan.isAlreadySetUp(
            hasLists: !model.lists.isEmpty, hasSchedules: !model.schedules.isEmpty,
            hasLimits: !model.limits.isEmpty, hasPermanentBlocks: model.hasPermanentBlocks
        )
    }

    /// Ends onboarding for good: saves it as done, lets the tab watcher look at every browser
    /// it held back, and opens the main window. Called by "Open Bastion" on the last step, by
    /// the window when it closes, and when the Mac turns out to be set up already. Does
    /// nothing the second time.
    func finish() {
        guard !hasFinished else {
            return
        }
        hasFinished = true
        markCompleted()
        store.saveIsWindowOpen(false)
        AppLog.window.notice("Onboarding finished.")
        releaseHeldBrowsers()
        // Gotcha: never dropped. Onboarding is saved as done above, so a main window that
        // failed to open here would leave Bastion with no window at all; it waits for the
        // action instead (`openMainWindowWhenReady`).
        if MainWindowOpener.shared.openMainWindowWhenReady() {
            // Counted before it appears: onboarding's close may be counted first, and the
            // Dock icon must not go and come back in between.
            DockPresence.mainWindowWillOpen()
        }
        NSApplication.shared.activate()
    }

    private func releaseHeldBrowsers() {
        guard let model else {
            AppLog.window.error("Onboarding ended before the gate was connected; no browser was released.")
            return
        }
        model.tabWatcher.releaseAll()
    }

    private func markCompleted() {
        isCompleted = true
        store.saveCompleted()
    }
}
