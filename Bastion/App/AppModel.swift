import BastionCore
import Foundation
import Observation

/// What the app knows, all of it received from the daemon. The app holds no blocking state of
/// its own: it asks, shows the answer, and lets the tab watcher act on it.
@Observable
final class AppModel {
    // MARK: The daemon's latest snapshot, one property per part
    //
    // Gotcha: one property per part, so a view is redrawn only when a part it reads changes.
    // `@Observable` leaves a write of an equal value unannounced, and the snapshot arrives
    // once a second. That comparison is of the whole value: a write of `lists` compares every
    // rule of every list each second, which is done here once rather than in every view
    // (see the gotcha in `BlockListsScreen`). The session's and the waiting changes' wall
    // times are steadied first (`WallTimeJitter`), or they would never compare equal. Only
    // `limits` changes every second, while a limit is in use.
    //
    // Gotcha: the parts stay as they were when the daemon stops answering, so they can be
    // old. Check `isLive` before presenting them as the present.

    /// `false` until the daemon's first snapshot; the parts below are empty until then.
    private(set) var hasStatus = false
    private(set) var lists: [BlockList] = []
    private(set) var alwaysOnRules: [DomainRule] = []
    private(set) var isAdultPresetEnabled = false
    private(set) var cooldowns = Cooldowns()
    private(set) var session: SessionStatus?
    private(set) var pendingChanges: [PendingChangeStatus] = []
    private(set) var schedules: [Schedule] = []
    private(set) var activeScheduleIDs: Set<UUID> = []
    /// The daily limits with today's usage, which grows every second while one is in use. A
    /// view that only needs what the limits are reads `dailyLimits`.
    private(set) var limits: [LimitStatus] = []
    /// The daily limits without their usage, in the user's order.
    private(set) var dailyLimits: [DailyLimit] = []
    private(set) var isUsageMeasured = false
    private(set) var activeBlocks = ActiveBlocks(sources: [], includesAdultPreset: false)
    /// Whether a session runs, for the menu bar item. Gotcha: its own property, because
    /// `session` also changes with an early end or a site added to one of its lists, and the
    /// glyph needs only this one fact.
    private(set) var isSessionRunning = false
    /// How far the daemon is with installing an update, for the Updates section of Settings.
    /// Whether there is a newer version at all is `UpdateChecker`'s to say.
    private(set) var update = UpdateStatus.idle

    private(set) var health = DaemonHealth.healthy
    /// Why the most recent request from the main window did not happen, shown until the next
    /// one succeeds: the daemon refused it, or it got no answer.
    private(set) var failure: ActionFailure?
    /// The lists and sites of the most recent session, for the menu bar's quick start.
    ///
    /// Gotcha: it can name lists that no longer exist (deleted since, or a development daemon
    /// that was reset). Keep only the ones in `lists` before sending them.
    private(set) var lastSessionChoice: LastSessionChoice

    /// Acts on each snapshot; the model drives it and sends its usage reports. Views read its
    /// status from the environment, not through the model, except the protection summary
    /// (`isProtectionAllWell`).
    let tabWatcher: TabWatcher
    /// Sends the requests and says whether the daemon answers (`connection`).
    private let daemonConnection: DaemonConnection
    private let lastSessionListStore: any LastSessionListStoring
    /// Posts banners from the live snapshots.
    private let notifier: any BannerNotifier
    /// The session whose lists and sites were last written down, so that happens once per session and
    /// not once per poll.
    ///
    /// Gotcha: this and the other private state below are not observed. No view reads them,
    /// and some are written every second.
    @ObservationIgnored private var rememberedSessionID: UUID?
    @ObservationIgnored private var pollingTask: Task<Void, Never>?
    @ObservationIgnored private var isAwaitingStatus = false
    /// A report was asked for while the one before was still on its way; it goes out the
    /// moment that one is answered.
    @ObservationIgnored private var isReportWaiting = false
    /// Held for as long as the app runs, see `stayAwake`.
    @ObservationIgnored private var backgroundActivity: (any NSObjectProtocol)?

    init(
        connection: DaemonConnection, tabWatcher: TabWatcher, notifier: any BannerNotifier,
        lastSessionListStore: any LastSessionListStoring
    ) {
        daemonConnection = connection
        self.tabWatcher = tabWatcher
        self.notifier = notifier
        self.lastSessionListStore = lastSessionListStore
        lastSessionChoice = lastSessionListStore.load()
    }

    #if DEBUG
        /// A model that shows one fixed snapshot, for the preview renderer (`Bastion/Previews`).
        /// The renderer hands it a connection whose transport never leaves the process, a
        /// watcher with no browsers, a notifier that posts nothing and a store that saves
        /// nothing.
        convenience init(
            fixedSnapshot: StatusSnapshot, health: DaemonHealth, connection: DaemonConnection,
            tabWatcher: TabWatcher, notifier: any BannerNotifier, lastSessionListStore: any LastSessionListStoring
        ) {
            self.init(
                connection: connection, tabWatcher: tabWatcher, notifier: notifier,
                lastSessionListStore: lastSessionListStore
            )
            take(fixedSnapshot)
            self.health = health
        }
    #endif

    /// Whether the daemon answers, from the latest real exchange with it.
    var connection: DaemonConnection.State {
        daemonConnection.state
    }

    /// `true` while the parts above are the daemon's current snapshot: it answered within the
    /// last few seconds and is serving requests. While `false`, what the app shows may be old
    /// and nothing can be changed.
    var isLive: Bool {
        connection == .connected
    }

    /// Asks the daemon for the current snapshot once a second, telling it in the same breath
    /// which daily limits are in use, and starts the tab watcher, which acts on the snapshot.
    func startPolling() {
        guard pollingTask == nil else {
            return
        }
        stayAwake()
        tabWatcher.reportUsageNow = { [weak self] in
            self?.reportUsageNow()
        }
        tabWatcher.start()
        pollingTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                self.tick()
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
            }
        }
    }

    /// Sends something the user asked for in the main window, and returns whether it was
    /// carried out. When it was not, the reason stays in `failure`, which that window shows
    /// as an alert.
    @discardableResult
    func perform(_ request: DaemonRequest) async -> Bool {
        failure = await outcome(of: request)
        return failure == nil
    }

    /// Sends something the user asked for in a place that shows the failure itself (the menu
    /// bar panel, the New list sheet, an editor sheet), and returns the failure. `failure` is
    /// left alone, so the main window does not show it a second time.
    func performReturningFailure(_ request: DaemonRequest) async -> ActionFailure? {
        await outcome(of: request)
    }

    /// "Keep", "Keep on" and "Cancel": withdraws a change that is waiting out its cooldown.
    func cancel(_ pending: PendingChangeStatus) {
        Task { await perform(.cancelPendingChange(id: pending.id)) }
    }

    func dismissFailure() {
        failure = nil
    }

    /// The change waiting in the queue about this thing, if any.
    func pendingChange(about target: ChangeTarget) -> PendingChangeStatus? {
        PendingChangeStatus.waiting(about: target, in: pendingChanges)
    }

    /// The schedules whose window is open right now, in the user's order.
    var activeSchedules: [Schedule] {
        StatusSnapshot.activeSchedules(of: schedules, activeIDs: activeScheduleIDs)
    }

    /// Whether anything is blocked regardless of sessions and schedules.
    var hasPermanentBlocks: Bool {
        StatusSnapshot.hasPermanentBlocks(alwaysOnRules: alwaysOnRules, isAdultPresetEnabled: isAdultPresetEnabled)
    }

    // MARK: - Polling

    /// Gotcha: the request is not awaited here. A daemon that does not answer would hold the
    /// loop for the length of the timeout, and the check for an old answer with it.
    ///
    /// Gotcha: the usage report is the poll. The daemon answers it with the snapshot, and
    /// takes each one as the sign that usage is still being measured: when they stop, or say
    /// "interrupted", it blocks every site under a daily limit after its allowance, and at
    /// once when they say "unmeasurable" (a browser Bastion cannot read is in front).
    private func tick() {
        daemonConnection.expireOldAnswer()
        guard !isAwaitingStatus else {
            return
        }
        isAwaitingStatus = true
        let usage = tabWatcher.usageReport()
        Task {
            _ = await exchange(usage.request)
            isAwaitingStatus = false
            if isReportWaiting {
                isReportWaiting = false
                tick()
            }
        }
    }

    /// Sends the usage report now rather than with the next tick, or right after the one
    /// still on its way: a browser Bastion cannot read has come to the front, and the
    /// sooner the daemon hears it, the sooner limited sites are blocked.
    private func reportUsageNow() {
        guard !isAwaitingStatus else {
            isReportWaiting = true
            return
        }
        tick()
    }

    /// Gotcha: without this macOS puts the app to sleep (App Nap) once it has no window in
    /// view, and both once-a-second loops slow down to once in many seconds: blocked pages
    /// then stay open that long. The Mac itself may still go to sleep.
    private func stayAwake() {
        guard backgroundActivity == nil else {
            return
        }
        backgroundActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Watching browser tabs for blocked sites"
        )
    }

    // MARK: - Requests

    /// Sends a request from the user and says why it did not happen, or `nil` when it did.
    private func outcome(of request: DaemonRequest) async -> ActionFailure? {
        switch await exchange(request) {
        case .success(.status(let snapshot, _)):
            // Starting a session or queuing a change is when to ask for permission to show
            // banners, the first time only.
            notifier.requestSucceeded(request, answer: snapshot)
            return nil
        case .success(.refused(let error)):
            return error.onlySaysAlreadyDone(request) ? nil : .refused(error)
        case .success(.unavailable(let reason)):
            return .unanswered(explanation: "\(reason) Nothing can be changed until this is resolved.")
        case .success(.malformedRequest):
            return .unanswered(explanation: DaemonConnection.malformedRequestExplanation)
        case .failure(.timedOut):
            // The one case where the daemon may still carry the request out.
            return .unanswered(
                explanation: "\(DaemonConnection.explanation(of: .timedOut)) The change may not have been made."
            )
        case .failure(let error):
            return .unanswered(explanation: "\(DaemonConnection.explanation(of: error)) Nothing was changed.")
        }
    }

    /// Sends a request and takes in the answer: a status that is the newest goes to the
    /// screens, the tab watcher and the notifier (`DaemonConnection.exchange`).
    private func exchange(_ request: DaemonRequest) async -> Result<DaemonReply, DaemonClientError> {
        await daemonConnection.exchange(request) { snapshot, health in
            apply(snapshot, health: health, answering: request)
        }
    }

    /// The request goes along to the notifier, so a change the person just cancelled is
    /// never announced as taken effect.
    ///
    /// The watcher and the notifier get the snapshot as it came; only the views' parts are
    /// steadied.
    private func apply(_ snapshot: StatusSnapshot, health: DaemonHealth, answering request: DaemonRequest) {
        take(snapshot)
        self.health = health
        rememberChoice(of: snapshot.session)
        tabWatcher.update(with: snapshot)
        notifier.observe(snapshot, answering: request, now: .now)
    }

    /// Splits the snapshot into the parts the views read. Each write of a part equal to the
    /// one there is skipped, so its views are not redrawn.
    private func take(_ snapshot: StatusSnapshot) {
        hasStatus = true
        lists = snapshot.lists
        alwaysOnRules = snapshot.alwaysOnRules
        isAdultPresetEnabled = snapshot.isAdultPresetEnabled
        cooldowns = snapshot.cooldowns
        session = snapshot.session?.steadied(after: session)
        pendingChanges = PendingChangeStatus.steadied(snapshot.pendingChanges, after: pendingChanges)
        schedules = snapshot.schedules
        activeScheduleIDs = snapshot.activeScheduleIDs
        // Steadied: the open and gap times move by a little with each snapshot, and would
        // otherwise redraw the rows every second.
        limits = LimitStatus.steadied(snapshot.limits, after: limits)
        dailyLimits = snapshot.limits.map(\.limit)
        isUsageMeasured = snapshot.isUsageMeasured
        activeBlocks = snapshot.activeBlocks
        isSessionRunning = snapshot.session != nil
        update = snapshot.update
    }

    /// Writes down the lists and sites of a session the first time the daemon shows it. Taken
    /// from the daemon's snapshot, not from a Start button, so it covers every way a session
    /// starts.
    private func rememberChoice(of session: SessionStatus?) {
        guard let session, session.id != rememberedSessionID else {
            return
        }
        rememberedSessionID = session.id
        let choice = LastSessionChoice(listIDs: Set(session.lists.map(\.id)), rules: session.rules)
        guard choice != lastSessionChoice else {
            return
        }
        lastSessionChoice = choice
        lastSessionListStore.save(choice)
    }
}
