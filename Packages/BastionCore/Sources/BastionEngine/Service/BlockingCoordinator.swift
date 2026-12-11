import BastionCore
import Foundation

/// The daemon's working loop around `BlockingState`: answers requests, ticks the clock, saves
/// the state when it changes and keeps the hosts file in line.
///
/// An actor, because requests arrive from XPC on arbitrary threads while the timer ticks.
/// Policy stays in `BlockingState`; this type adds the side effects, and one safety rule of
/// its own: **when it cannot trust its state, it holds what is already blocked.** It never
/// answers "I don't know" with "nothing is blocked".
public actor BlockingCoordinator {
    private enum Mode {
        case notStarted
        case running
        /// The saved state is unreadable or missing while the hosts file holds blocks. The
        /// section found in the hosts file keeps being enforced, requests are refused, and
        /// loading is retried.
        case holding(reason: String)
    }

    /// The independent things that can be going wrong at once. Each has at most one open
    /// problem, which is how a persistent problem gets reported once instead of every tick.
    private enum ProblemArea {
        case clock, state, saving, hostsFile, adultPreset
    }

    static let ticksBetweenLoadRetries = 30
    /// Gotcha: saving only on events would leave an old clock checkpoint on disk. After a
    /// restart, the time since that checkpoint is measured by the wall clock, which the user
    /// can change; a regular save keeps that window short. It is also the only thing that
    /// saves the usage of daily limits, which accrues every second without causing an event.
    static let ticksBetweenSaves = 60

    private let clock: any ClockSource
    private let store: StateStore
    private let hostsFile: HostsFileEnforcer
    private let adultPresetNames: [Domain]
    private let report: @Sendable (CoordinatorProblem) -> Void
    private let hostsFileDidChange: @Sendable () -> Void
    private let restartApp: @Sendable () -> Void
    /// The version of this daemon, or `nil` when it cannot be read (no update is then
    /// started). Updates go only to a newer one.
    private let installedVersion: AppVersion?
    private let startUpdate: @Sendable (AppVersion) -> Void

    private var mode = Mode.notStarted
    private var state: BlockingState
    private var hasUnsavedChanges = false
    private var ticksSinceSave = 0
    private var ticksSinceLoadAttempt = 0

    /// What `section` was built from. Rebuilding the section is the expensive step (about
    /// 154,000 lines with the preset), so it happens only when this changes.
    private var sectionBlocks: ActiveBlocks?
    private var section = HostsSection(blocking: [])
    /// The hosts file as it looked the last time it was read and found correct.
    private var verifiedFingerprint: HostsFileEnforcer.Fingerprint?
    private var isHostsFileEnforced = false
    private var openProblems: [ProblemArea: CoordinatorProblem] = [:]
    /// Gotcha: fed from the continuous clock of this boot, not from the state's trusted
    /// clock: it has to work while the state cannot be loaded, and it never outlives the
    /// daemon process.
    private var appSupervisor: AppSupervisor
    /// The latest usage measurement each connected client reported, by its connection
    /// number (`handle(_:fromClient:)`). Only to know what a client's leaving means.
    private var clientMeasurements: [UInt64: UsageMeasurement] = [:]
    /// How the latest update went, shown in every status. Kept in memory only: the daemon
    /// that an update installs starts at `.idle`.
    private var update = UpdateStatus.idle

    /// - Parameters:
    ///   - adultPresetNames: the preset's names, written to the hosts file while it is on.
    ///   - report: called for every problem; must not block.
    ///   - hostsFileDidChange: called after the hosts file was rewritten (flush the DNS cache).
    ///   - restartApp: called when the app has been silent for too long; must not block.
    ///   - installedVersion: this daemon's own version (`UpdateAdmission.decide`).
    ///   - startUpdate: called with the version to install once a request to install an update
    ///     was admitted; must not block. The update runs elsewhere (`UpdateInstaller`) and
    ///     reports through `updateProgressed(_:)`.
    public init(
        clock: any ClockSource,
        store: StateStore,
        hostsFile: HostsFileEnforcer,
        adultPresetNames: [Domain] = [],
        report: @escaping @Sendable (CoordinatorProblem) -> Void,
        hostsFileDidChange: @escaping @Sendable () -> Void,
        restartApp: @escaping @Sendable () -> Void = {},
        installedVersion: AppVersion? = nil,
        startUpdate: @escaping @Sendable (AppVersion) -> Void = { _ in }
    ) throws(ClockSourceError) {
        self.clock = clock
        self.store = store
        self.hostsFile = hostsFile
        self.adultPresetNames = adultPresetNames
        self.report = report
        self.hostsFileDidChange = hostsFileDidChange
        self.restartApp = restartApp
        self.installedVersion = installedVersion
        self.startUpdate = startUpdate
        let reading = try clock.reading()
        state = BlockingState(startingAt: reading)
        appSupervisor = AppSupervisor(startingAt: reading.secondsSinceBoot)
    }

    /// Loads the saved state and brings everything up to date. Call once, before serving.
    public func start() {
        loadState()
    }

    /// Carries out one request from the app and answers it: with the fresh snapshot when it
    /// was carried out, with the reason when it was refused or cannot be served. Every
    /// request, also a refused one, counts as a sign that the app is alive.
    public func handle(_ request: DaemonRequest) -> DaemonReply {
        let reading = currentReading()
        if let reading {
            appSupervisor.appWasHeard(at: reading.secondsSinceBoot)
        }
        switch mode {
        case .notStarted:
            return .unavailable(reason: "The background service is still starting.")
        case .holding(let reason):
            return .unavailable(reason: reason)
        case .running:
            break
        }
        guard let reading else {
            return .unavailable(reason: "The system clock could not be read.")
        }
        if case .submit(.setAdultPreset(enabled: true)) = request, adultPresetNames.isEmpty {
            // Accepting it would show the preset as on while it blocks nothing.
            return .refused(error: .adultPresetUnavailable)
        }
        do {
            let events = try perform(request, at: reading)
            settle(at: reading, somethingChanged: !events.isEmpty)
            return .status(snapshot: state.snapshot(at: reading).withUpdate(update), health: health)
        } catch {
            return .refused(error: error)
        }
    }

    /// `handle(_:)` for a request that came through a client connection, numbered so that
    /// its leaving can be told apart from the others' (`clientLeft(_:)`).
    public func handle(_ request: DaemonRequest, fromClient client: UInt64) -> DaemonReply {
        if case .reportUsage(_, let measurement) = request {
            clientMeasurements[client] = measurement
        }
        return handle(request)
    }

    /// Called when a client's connection closed: the app quit (Cmd-Q, Force Quit), crashed,
    /// or dropped the connection to make a new one. If that client's latest usage report
    /// said it was measuring, nothing measures from here on, so usage is unmeasurable at
    /// once, as if the app had said so (`UsageMeasurement.unmeasurable`), until a report
    /// measures again.
    ///
    /// Gotcha: only a client that was measuring. One that was not (another login session's
    /// copy, which reports "interrupted") changes nothing by leaving, and one that said
    /// "unmeasurable" has already blocked.
    ///
    /// Gotcha: without this the daemon would only notice the silence, which keeps measured
    /// status for the allowance after the last measured report. Quitting the app and
    /// switching to Firefox would then give about 9 s of unblocked, uncharged Firefox per
    /// quit, with no terminal needed (launchd starts the app again each time).
    ///
    /// Gotcha: not a sign of life, unlike a request. The app supervisor keeps counting the
    /// silence and restarts an app that does not come back.
    public func clientLeft(_ client: UInt64) {
        guard clientMeasurements.removeValue(forKey: client) == .measuring,
              case .running = mode,
              let reading = currentReading()
        else {
            return
        }
        let events = state.reportUsage(limitIDs: [], measurement: .unmeasurable, at: reading)
        settle(at: reading, somethingChanged: !events.isEmpty)
    }

    /// How many connected clients have reported usage and not left yet. For tests, as the
    /// sign that a client's leaving has been handled.
    package var reportingClientCount: Int {
        clientMeasurements.count
    }

    /// Called by the running update with each new status (`UpdateInstaller`), so the next
    /// status shows it.
    public func updateProgressed(_ status: UpdateStatus) {
        update = status
    }

    /// Called about once a second: lets timers run out and repairs a tampered hosts file.
    public func tick() {
        let reading = currentReading()
        if let reading, appSupervisor.restartIsDue(at: reading.secondsSinceBoot) {
            restartApp()
        }
        switch mode {
        case .notStarted:
            return
        case .holding:
            enforceHostsFile(sectionChanged: false)
            ticksSinceLoadAttempt += 1
            if ticksSinceLoadAttempt >= BlockingCoordinator.ticksBetweenLoadRetries {
                loadState()
            }
        case .running:
            guard let reading else {
                return
            }
            let events = state.advance(to: reading)
            ticksSinceSave += 1
            if ticksSinceSave >= BlockingCoordinator.ticksBetweenSaves {
                hasUnsavedChanges = true
            }
            settle(at: reading, somethingChanged: !events.isEmpty)
        }
    }

    /// Saves the current state now, whether or not it changed since the last save: for a
    /// planned stop, so the usage counted since the regular save and the clock checkpoint
    /// are not lost. It only writes what is there; it changes nothing in the state.
    ///
    /// Gotcha: does nothing unless the state was loaded. While holding, the state in memory
    /// is a placeholder, and saving it would replace the unreadable files with an empty
    /// state that unblocks everything on the next start.
    public func saveNow() {
        guard case .running = mode else {
            return
        }
        hasUnsavedChanges = true
        saveIfNeeded()
    }

    // MARK: - Loading

    private func loadState() {
        ticksSinceLoadAttempt = 0
        guard let reading = currentReading(), let loaded = savedState(orFreshAt: reading) else {
            return
        }
        state = loaded
        mode = .running
        state.advance(to: reading)
        hasUnsavedChanges = true
        settle(at: reading, somethingChanged: true)
    }

    /// The state to run with, or `nil` after switching to holding.
    private func savedState(orFreshAt reading: ClockReading) -> BlockingState? {
        do {
            switch try store.load() {
            case .loaded(let saved):
                close(.state)
                return saved
            case .recoveredFromBackup(let saved, let primaryProblem):
                open(.stateRecoveredFromBackup(primaryProblem), in: .state)
                return saved
            case .noSavedState:
                // Gotcha: "no state" is only a first run if the hosts file is clean too. A
                // Bastion section without state means the state was lost or deleted, and
                // starting empty would unblock everything that section blocks.
                guard blocksFoundInHostsFile().isEmpty else {
                    hold(because: .stateMissingWhileHostsFileHasBlocks, reason: "The saved state is missing.")
                    return nil
                }
                close(.state)
                return BlockingState(startingAt: reading)
            }
        } catch {
            hold(because: .stateUnreadable(ProblemText.describing(error)), reason: "The saved state could not be read.")
            return nil
        }
    }

    /// Switches to holding and, the first time, remembers what the hosts file blocks so that
    /// exactly that keeps being enforced.
    private func hold(because problem: CoordinatorProblem, reason: String) {
        open(problem, in: .state)
        if case .holding = mode {
            return
        }
        section = blocksFoundInHostsFile()
        sectionBlocks = nil
        verifiedFingerprint = nil
        mode = .holding(reason: reason)
        enforceHostsFile(sectionChanged: true)
    }

    private func blocksFoundInHostsFile() -> HostsSection {
        do {
            return try hostsFile.existingSection()
        } catch {
            open(.hostsFileNotEnforced(ProblemText.describing(error)), in: .hostsFile)
            return HostsSection(blocking: [])
        }
    }

    // MARK: - Requests

    private func perform(_ request: DaemonRequest, at reading: ClockReading) throws(PolicyError) -> [StateEvent] {
        switch request {
        case .status:
            state.advance(to: reading)
        case .submit(let change):
            try state.submit(change, at: reading)
        case .cancelPendingChange(let id):
            try state.cancelPendingChange(id, at: reading)
        case .startSession(let listIDs, let duration, let strictness):
            try state.startSession(listIDs: listIDs, rules: [], duration: duration, strictness: strictness, at: reading)
        case .startSessionWithSites(let listIDs, let rules, let duration, let strictness):
            try state.startSession(
                listIDs: listIDs, rules: rules, duration: duration, strictness: strictness, at: reading
            )
        case .requestSessionEnd:
            try state.requestSessionEnd(at: reading)
        case .cancelSessionEndRequest:
            try state.cancelSessionEndRequest(at: reading)
        case .reportUsage(let limitIDs, let measurement):
            state.reportUsage(limitIDs: limitIDs, measurement: measurement, at: reading)
        case .installUpdate(let version):
            admitUpdate(to: version, at: reading)
        case .startOpen(let limitID):
            try state.startOpen(limitID: limitID, at: reading)
        case .useEmergencyPass(let target):
            try state.useEmergencyPass(on: target, at: reading)
        }
    }

    /// Starts an update if `UpdateAdmission` allows it, and otherwise says why in the status.
    /// The state only advances, as for `.status`: an update changes nothing in it.
    private func admitUpdate(to version: AppVersion, at reading: ClockReading) -> [StateEvent] {
        switch UpdateAdmission.decide(requested: version, installed: installedVersion, current: update) {
        case .start:
            update = .downloading(version: version)
            startUpdate(version)
        case .alreadyRunning:
            break
        case .refuse(let reason):
            update = .failed(version: version, reason: reason)
        }
        return state.advance(to: reading)
    }

    private var health: DaemonHealth {
        DaemonHealth(isStateSaved: !hasUnsavedChanges, isHostsFileEnforced: isHostsFileEnforced)
    }

    // MARK: - Side effects

    private func currentReading() -> ClockReading? {
        do {
            let reading = try clock.reading()
            close(.clock)
            return reading
        } catch {
            open(.clockUnavailable(ProblemText.describing(error)), in: .clock)
            return nil
        }
    }

    private func settle(at reading: ClockReading, somethingChanged: Bool) {
        var sectionChanged = false
        if somethingChanged {
            hasUnsavedChanges = true
            sectionChanged = rebuildSectionIfNeeded(at: reading)
        }
        saveIfNeeded()
        enforceHostsFile(sectionChanged: sectionChanged)
    }

    private func saveIfNeeded() {
        guard hasUnsavedChanges else {
            return
        }
        do {
            try store.save(state)
            hasUnsavedChanges = false
            ticksSinceSave = 0
            close(.saving)
        } catch {
            open(.stateNotSaved(ProblemText.describing(error)), in: .saving)
        }
    }

    /// Returns `true` when the section is new and has to be written.
    private func rebuildSectionIfNeeded(at reading: ClockReading) -> Bool {
        let blocks = state.activeBlocks(at: reading)
        guard blocks != sectionBlocks else {
            return false
        }
        let presetNames = blocks.includesAdultPreset ? adultPresetNames : []
        // Switched on in an earlier run whose list has since gone missing (the request to
        // switch it on is refused without a list).
        if blocks.includesAdultPreset, adultPresetNames.isEmpty {
            open(.adultPresetListMissing, in: .adultPreset)
        } else {
            close(.adultPreset)
        }
        section = HostsSection(blocking: blocks.hostsFileNames.union(presetNames))
        sectionBlocks = blocks
        return true
    }

    /// Reads the hosts file only when its fingerprint changed or our section did, so the
    /// every-second check costs one `lstat`.
    ///
    /// Gotcha: the fingerprint is taken *before* the file is read, and kept only when the
    /// file was found correct. Taken afterwards, an edit made between the read and the
    /// fingerprint would be recorded as verified and never repaired.
    private func enforceHostsFile(sectionChanged: Bool) {
        let before = hostsFile.fingerprint()
        guard sectionChanged || before == nil || before != verifiedFingerprint else {
            return
        }
        do {
            switch try hostsFile.enforce(section) {
            case .alreadyApplied:
                verifiedFingerprint = before
            case .rewritten:
                // Left unverified on purpose: the next tick reads the file back.
                verifiedFingerprint = nil
                hostsFileDidChange()
            }
            isHostsFileEnforced = true
            close(.hostsFile)
        } catch {
            verifiedFingerprint = nil
            isHostsFileEnforced = false
            open(.hostsFileNotEnforced(ProblemText.describing(error)), in: .hostsFile)
        }
    }

    // MARK: - Problems

    private func open(_ problem: CoordinatorProblem, in area: ProblemArea) {
        guard openProblems[area] != problem else {
            return
        }
        openProblems[area] = problem
        report(problem)
    }

    private func close(_ area: ProblemArea) {
        openProblems[area] = nil
    }
}
