import BastionCore
import SwiftUI

/// Started by `BastionLauncher`, which is the entry point.
struct BastionApp: App {
    /// Debug builds talk to the development daemon (`scripts/dev-daemon.sh`), which runs as
    /// the user on scratch files. Release builds talk to the installed root daemon.
    #if DEBUG
        private static let daemonTarget = DaemonClient.Target.development
    #else
        private static let daemonTarget = DaemonClient.Target.installed
    #endif

    /// Gotcha: a plain property, not `@State`. The model has to exist and start polling
    /// before any window does, and view state read inside `init` is a throwaway copy: the
    /// instance that started polling was released at once and nothing ever connected.
    private let model: AppModel
    /// The tab watcher, which the model drives, and which browsers are on this Mac. Both are
    /// for the screens that show how watching goes (Settings' System column, Limits), which
    /// read them from the environment.
    private let tabWatcher: TabWatcher
    private let browserPresence: BrowserPresence
    /// The cosmetic choices from Settings. A plain property for the same reason: the tab
    /// watcher reads the shield's look from it before any window exists.
    private let preferences: AppPreferences
    /// Whether macOS shows Bastion's banners, for the Notifications section of Settings and
    /// for the notifier, which reads it before posting.
    private let notificationAuthorization: NotificationAuthorization
    /// Each list's suggestion settings (app-side, never the daemon's), and the starter
    /// catalog they and New list come from, read once.
    private let listPreferences: ListPreferences
    private let starterCatalog: StarterCatalog
    /// Whether a newer version is out, for the Updates section of Settings. Started here, so
    /// it checks with no window open.
    private let updateChecker: UpdateChecker

    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
        let preferences = AppPreferences(store: PreferencesStore(defaults: .standard))
        self.preferences = preferences
        let notificationAuthorization = NotificationAuthorization()
        self.notificationAuthorization = notificationAuthorization
        listPreferences = ListPreferences(store: ListPreferencesStore(defaults: .standard))
        starterCatalog = StarterCatalogFile.load()
        let notifier = Notifier(
            preferences: preferences,
            authorization: notificationAuthorization,
            baselineStore: NotificationBaselineStore(defaults: .standard)
        )
        let tabWatcher = TabWatcher(preferences: preferences)
        self.tabWatcher = tabWatcher
        browserPresence = BrowserPresence()
        // A closure, not one client: the connection makes a new client whenever one fails.
        let connection = DaemonConnection(makeTransport: { DaemonClient(target: BastionApp.daemonTarget) })
        model = AppModel(
            connection: connection,
            tabWatcher: tabWatcher,
            notifier: notifier,
            lastSessionListStore: LastSessionListStore(defaults: .standard),
            presets: SessionPresetLibrary(store: SessionPresetStore(defaults: .standard)),
            focusSync: FocusSync(defaults: .standard),
            integration: LocalIntegration(defaults: .standard)
        )
        // Before polling starts: a link that launched the app waits in the inbox until now.
        OpenLinkInbox.shared.connect(model)
        // Before polling too: a Focus filter can run as soon as the app is up.
        FocusFilterBridge.shared.connect(model)
        // Before any window: reopening Bastion asks the gate which window to show.
        OnboardingGate.shared.connect(model)
        // Started here, not in a view's task, so blocking keeps working with no window open.
        model.startPolling()
        updateChecker = UpdateChecker(preferences: preferences)
        updateChecker.start()
    }

    var body: some Scene {
        Window("Bastion", id: BastionApp.mainWindowID) {
            withAppEnvironment(MainWindow())
                // Gotcha: without a least size the window can be made so narrow that the
                // usage bars and day lines have no width left and show as dots.
                .frame(minWidth: 960, minHeight: 640)
        }
        .defaultSize(width: 1040, height: 700)
        .windowResizability(.contentMinSize)
        // Gotcha: launchd keeps the app running and starts it again when it is quit. Such
        // a start must not put the window back on screen, neither as the scene's default
        // nor because the system remembers it was open. Nor does a launch that shows
        // onboarding, which opens the main window itself when it ends.
        .defaultLaunchBehavior(
            BastionLauncher.isBackgroundLaunch || OnboardingGate.isPresentedAtLaunch ? .suppressed : .automatic
        )
        .restorationBehavior(.disabled)
        // Gotcha: without this SwiftUI opens the main window for every bastion:// link, even
        // one a web page made up, before `AppDelegate` is handed it.
        .handlesExternalEvents(matching: [])
        .commands { BastionCommands() }

        Window("Welcome to Bastion", id: OnboardingGate.windowID) {
            withAppEnvironment(OnboardingWindow())
                // A View modifier, not a Scene one: onboarding is one sitting, never left in
                // the Dock.
                .windowMinimizeBehavior(.disabled)
        }
        .windowStyle(.hiddenTitleBar)
        // The window takes its fixed size from `OnboardingWindow`.
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        // Shown at launch only on the first launch that is not a background one (or when
        // forced); after that, only `MainWindowOpener.open()` brings it up, until it is done.
        // Never put back by the system either: a half-finished onboarding starts again from
        // the gate's answer, not from a remembered window.
        .defaultLaunchBehavior(OnboardingGate.isPresentedAtLaunch ? .presented : .suppressed)
        .restorationBehavior(.disabled)
        // Gotcha: a `Window` scene puts itself in the Window menu by default, and from there
        // onboarding could be opened again after it was finished, past the gate.
        .commandsRemoved()
        // As on the main window: once that one takes no link, SwiftUI could open this one.
        .handlesExternalEvents(matching: [])

        MenuBarExtra {
            MenuBarPanel()
                .environment(model)
                .environment(preferences)
        } label: {
            MenuBarLabel()
                .environment(model)
        }
        .menuBarExtraStyle(.window)
    }

    /// A window's content with every shared object of the app in its environment.
    ///
    /// Gotcha: one list for both windows, so neither misses an object the other's views
    /// read. A view that reads an observable object missing from its environment stops the
    /// app.
    private func withAppEnvironment(_ content: some View) -> some View {
        content
            .environment(model)
            .environment(tabWatcher)
            .environment(browserPresence)
            .environment(preferences)
            .environment(notificationAuthorization)
            .environment(listPreferences)
            .environment(updateChecker)
            .environment(\.starterCatalog, starterCatalog)
    }
}
