import AppKit
import BastionCore
import Foundation
import Observation
import OSLog

/// Looks at the visible tab of every browser window and sends blocked pages to the shield.
/// This is the layer that catches what the hosts file cannot: subdomains, and browsers that
/// do not use the system resolver (Safari with Private Relay).
///
/// This class runs the loop and the order of each pass; where a tab goes is decided in the
/// package (`TabDestination`), the redirects are `TabShielder`'s, and what Settings shows
/// about each browser is `status`.
///
/// Gotcha: it runs on its own, once a second, against what the daemon last said is blocked.
/// It must not wait for the daemon's next answer: while the daemon is holding its blocks or
/// cannot be reached, this is the only thing still blocking those pages.
@Observable
final class TabWatcher {
    /// How old the latest look at the browsers may be and still stand for "now" in a usage
    /// report. The loop looks once a second; anything older means it has stopped.
    private static let usageReportLifetime = Duration.seconds(3)

    /// How the latest look at each browser went, by browser name. The only state views read.
    private(set) var status = BrowserWatchStatus()

    /// The bundle identifiers of the browsers onboarding holds back until its Browser step
    /// has asked about them (`hold`): macOS is not asked about these yet.
    private(set) var heldBrowsers: Set<String> = []

    /// What macOS says about Bastion controlling each browser. No Apple Event goes to a
    /// browser until its consent is answered (`ConsentAction`); onboarding asks through this
    /// too.
    let consents = BrowserConsents()

    private let browsers: [ScriptableBrowser]
    /// The accent and message from Settings, for the shield page (`TabShielder`).
    private let preferences: AppPreferences
    /// Rebuilt only when what is blocked changes, not on every check. `nil` until the daemon
    /// has said once what is blocked.
    ///
    /// Gotcha: this and the other private state below that no view reads are not observed,
    /// as writing them (some every second) would go through the observation registrar for
    /// nothing.
    @ObservationIgnored private var decider: BlockDecider?
    @ObservationIgnored private var deciderBlocks: ActiveBlocks?
    /// The session as the daemon last described it, for the shield page's countdown.
    @ObservationIgnored private var session: SessionStatus?
    /// The schedules as the daemon last described them, for the shield page's wording.
    @ObservationIgnored private var schedules: [Schedule] = []
    /// The daily limits as the daemon last described them, to know when `usageDecider` has
    /// to be rebuilt.
    @ObservationIgnored private var limits: [DailyLimit] = []
    /// The daily limits with today's usage, for the shield page only. Gotcha: kept apart
    /// from `limits`, as comparing statuses (whose usage grows every second) would rebuild
    /// the usage decider every second.
    @ObservationIgnored private var limitStatuses: [LimitStatus] = []
    /// The lists that have a daily limit, as `usageDecider` was built from them.
    @ObservationIgnored private var limitedLists: [BlockList] = []
    /// Says which limits a page uses. `nil` until the daemon has sent a snapshot.
    @ObservationIgnored private var usageDecider: LimitUsageDecider?
    /// When the daemon's latest snapshot arrived; `nil` until the first one.
    @ObservationIgnored private var snapshotTime: ContinuousClock.Instant?
    /// What the latest look at the browsers means for daily limits, and when it was taken.
    @ObservationIgnored private var latestUsage: (report: UsageReport, time: ContinuousClock.Instant)?
    /// The name of the browser Bastion cannot read that was in front in the latest pass,
    /// only to log when that changes.
    @ObservationIgnored private var unreadableBrowserInFront: String?
    /// The sites of the Adult content preset; `nil` until it is read, or if it is missing.
    @ObservationIgnored private var adultPreset: DomainMatcher?
    /// The status as this pass changes it, handed over to `status` at the end of the pass.
    ///
    /// Gotcha: a mutating call on an observed property tells every view that reads it to
    /// redraw, even when the call changed nothing, and every look makes several. So a pass
    /// changes this copy, and `publishStatus` writes `status` once at the end of the pass, and
    /// only when the two differ. A renewed pause is a change too, so a browser that stays
    /// slow redraws the views once every `BrowserPauses.length`, with the same words. Views
    /// that read only `problems` (the protection summary, Limits) redraw with any change too,
    /// since they read it through `status`.
    @ObservationIgnored private var workingStatus = BrowserWatchStatus()
    /// How long each browser's consent has stayed unanswered (`recordWait`).
    @ObservationIgnored private var consentPatience = ConsentPatience()
    @ObservationIgnored private var watchingTask: Task<Void, Never>?
    /// Watches for another application coming to the front, see `frontApplicationChanged`.
    @ObservationIgnored private var activationObserver: (any NSObjectProtocol)?
    /// Called when the usage report should reach the daemon now, not with the next tick:
    /// a browser Bastion cannot read has just come to the front. Set by `AppModel`.
    @ObservationIgnored var reportUsageNow: (() -> Void)?

    init(preferences: AppPreferences, browsers: [ScriptableBrowser] = ScriptableBrowser.all) {
        self.preferences = preferences
        self.browsers = browsers
    }

    #if DEBUG
        /// A watcher that looks at no browser and shows these as readable, for the preview
        /// renderer (`Bastion/Previews`). It is never started.
        init(previewReadableBrowsers: Set<String>) {
            browsers = []
            preferences = AppPreferences(previewAccent: .standard)
            status = BrowserWatchStatus(readableBrowsers: previewReadableBrowsers)
            workingStatus = status
        }
    #endif

    /// Starts looking at the browsers once a second, for as long as the app runs.
    func start() {
        guard watchingTask == nil else {
            return
        }
        loadAdultPreset()
        watchFrontApplication()
        watchingTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                self.checkBrowsers()
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
            }
        }
    }

    // MARK: - Holding browsers during onboarding

    /// Does not ask macOS about these browsers until they are released, while nothing is
    /// blocked (`ConsentAction`). Until a browser is asked its looks count as unreadable, so
    /// doubt still means blocked.
    ///
    /// Gotcha: left alone, the watcher asks about a running browser as soon as it sees it,
    /// which puts macOS's Automation prompt up out of context, behind the Welcome. During
    /// onboarding the Browser step asks in context instead, so the flow holds the browsers
    /// whose consent is not answered yet. The hold is tied to the onboarding window, not to
    /// whether onboarding was completed: a browser held while no window asks about it would
    /// be watched by the hosts file alone. A browser whose consent is answered is read
    /// whether it is held or not.
    func hold(_ bundleIdentifiers: Set<String>) {
        let newlyHeld = bundleIdentifiers.subtracting(heldBrowsers)
        guard !newlyHeld.isEmpty else {
            return
        }
        heldBrowsers.formUnion(newlyHeld)
        AppLog.watcher.notice(
            "Holding \(self.names(of: newlyHeld), privacy: .public) until setup has asked to control it."
        )
    }

    /// Lets the watcher ask about this browser from the next pass, if the person was not
    /// asked yet.
    func release(_ bundleIdentifier: String) {
        guard heldBrowsers.remove(bundleIdentifier) != nil else {
            return
        }
        AppLog.watcher.notice(
            "Released \(self.names(of: [bundleIdentifier]), privacy: .public); its tabs are read again."
        )
    }

    /// Lets the watcher ask about every held browser from the next pass (onboarding has
    /// ended).
    func releaseAll() {
        guard !heldBrowsers.isEmpty else {
            return
        }
        AppLog.watcher.notice(
            "Released \(self.names(of: self.heldBrowsers), privacy: .public); their tabs are read again."
        )
        heldBrowsers = []
    }

    /// The names of these browsers, for the log, in the order Settings lists them. Only the
    /// browsers this watcher reads have a name; holding any other changes nothing.
    private func names(of bundleIdentifiers: Set<String>) -> String {
        let names = browsers.filter { bundleIdentifiers.contains($0.bundleIdentifier) }.map(\.name)
        return names.isEmpty ? "no browser this watcher reads" : names.joined(separator: ", ")
    }

    /// Takes in what the daemon says is blocked now. Called with each of its snapshots; the
    /// checks go on against the latest one when no more arrive.
    func update(with snapshot: StatusSnapshot) {
        session = snapshot.session
        schedules = snapshot.schedules
        limitStatuses = snapshot.limits
        snapshotTime = .now
        OpenLinkInbox.shared.keepTokens(forLimitsIn: snapshot.limits)
        rebuildUsageDeciderIfNeeded(limits: snapshot.limits.map(\.limit), lists: snapshot.lists)
        let blocks = snapshot.activeBlocks
        guard blocks != deciderBlocks else {
            return
        }
        decider = BlockDecider(activeBlocks: blocks, adultPreset: adultPreset)
        deciderBlocks = blocks
    }

    /// What to tell the daemon about daily limits right now: the limits the page in front
    /// uses, and whether usage can be seen at all.
    ///
    /// Gotcha: a look that is no longer fresh is not passed on. If the loop has stopped,
    /// the daemon must hear "interrupted" and block the limited sites, not go on counting
    /// whatever was in front when it stopped.
    func usageReport(at now: ContinuousClock.Instant = .now) -> UsageReport {
        guard let latestUsage, now - latestUsage.time <= TabWatcher.usageReportLifetime else {
            return .interrupted
        }
        return latestUsage.report
    }

    /// Hears at once when another application comes to the front, so a switch to a browser
    /// Bastion cannot read is reported without waiting for the next pass and tick.
    private func watchFrontApplication() {
        guard activationObserver == nil else {
            return
        }
        activationObserver = NSWorkspace.shared.observeActivations { [weak self] application in
            self?.frontApplicationChanged(to: application?.bundleIdentifier)
        }
    }

    /// Reports "unmeasurable" straight away when the application that just came to the
    /// front makes it so, and otherwise leaves the report to the next pass.
    ///
    /// Gotcha: this cannot wait for the next pass. Sampling the front app only after every
    /// readable browser has been read, and reporting on the model's own once-a-second tick,
    /// takes one to three seconds: a page reloaded in Firefox right after the switch could
    /// load before the hosts file blocked it. Only the blocking direction is hurried: whether a
    /// browser Bastion cannot read is in front does not depend on reading any browser, so
    /// the pass is built without looks, and any other answer (which would need them) is
    /// thrown away.
    ///
    /// Without looks, the pass is unmeasurable only for a browser Bastion cannot read, so any
    /// other application is let go before the login session is asked, and the display is
    /// never asked: the measurement does not depend on it.
    private func frontApplicationChanged(to bundleIdentifier: String?) {
        guard let bundleIdentifier, usageDecider?.isEmpty == false,
              UnreadableBrowser.named(bundleIdentifier: bundleIdentifier) != nil
        else {
            return
        }
        let screen = ScreenUse.current(askingTheDisplay: false)
        let pass = UsagePass(
            isSessionOnScreen: screen.isSessionOnScreen, isScreenInUse: screen.isScreenInUse,
            frontmostApplication: bundleIdentifier, looks: [:]
        )
        guard pass.measurement == .unmeasurable else {
            return
        }
        noteUnreadableBrowserInFront(pass.unreadableBrowserInFront)
        latestUsage = (.unmeasurable, .now)
        reportUsageNow?()
    }

    /// Rebuilds the usage decider when a limit, or a list that has one, changed.
    ///
    /// Gotcha: only the lists with a limit of time a day are compared. The snapshot arrives
    /// every second with every list in it, and most of them have nothing to do with limits.
    private func rebuildUsageDeciderIfNeeded(limits: [DailyLimit], lists: [BlockList]) {
        // Opens limits are left out: the usage decider counts time limits only.
        let timeLimits = limits.filter { !$0.definition.allowance.isOpens }
        let limitedLists = lists.chosen(Set(timeLimits.flatMap { $0.definition.subject.listIDs }))
        guard usageDecider == nil || limits != self.limits || limitedLists != self.limitedLists else {
            return
        }
        self.limits = limits
        self.limitedLists = limitedLists
        usageDecider = LimitUsageDecider(limits: limits, lists: limitedLists)
    }

    /// Reads the preset's tens of thousands of names off the main thread, once.
    ///
    /// Gotcha: until this has finished, the preset is not checked by the watcher (the
    /// hosts file already blocks it). The decider is rebuilt the moment the list arrives.
    private func loadAdultPreset() {
        Task(priority: .utility) { [weak self] in
            let matcher = await TabWatcher.readAdultPreset()
            self?.use(matcher)
        }
    }

    /// `@concurrent`: runs off the main actor whoever calls it, as reading and parsing the
    /// list takes a moment.
    @concurrent
    private nonisolated static func readAdultPreset() async -> DomainMatcher? {
        AdultPresetList.matcher()
    }

    private func use(_ matcher: DomainMatcher?) {
        guard let matcher else {
            AppLog.watcher.error("The Adult content list is missing from the app; only the hosts file blocks it.")
            return
        }
        adultPreset = matcher
        if let deciderBlocks {
            decider = BlockDecider(activeBlocks: deciderBlocks, adultPreset: matcher)
        }
    }

    /// One pass over the browsers, in three steps: read them all, work out what that means
    /// for daily limits, then send the blocked tabs to the shield.
    ///
    /// Gotcha: the order matters. Whether a page that is only blocked for lack of measuring
    /// goes to the shield depends on whether this very pass can measure, and that is known
    /// only once every browser has been read (`UsageReport.leavesOpen`).
    private func checkBrowsers() {
        defer {
            publishStatus()
        }
        guard let decider else {
            // Nothing to check against yet, so no browser is read and none may be shown as read.
            workingStatus.forgetWhatWasRead()
            latestUsage = (.interrupted, .now)
            return
        }
        let (firstLooks, readBrowsers) = readAllBrowsers()
        var looks = firstLooks
        let (pass, usage) = usagePass(seenIn: looks)
        var hasBrowserBeenPaused = false
        let shielder = TabShielder(
            decider: decider, leniency: leniency(of: pass, report: usage), session: session,
            schedules: schedules, limits: limitStatuses,
            activeBlocks: deciderBlocks ?? ActiveBlocks(sources: [], includesAdultPreset: false),
            preferences: preferences, openLinks: .shared
        )
        for readBrowser in readBrowsers {
            let problem = shielder.shieldBlockedTabs(of: readBrowser)
            let unseen = WatchProblem.unseen(in: readBrowser.reading, runningCopies: readBrowser.runningCopies)
            let recorded = finishLook(
                at: readBrowser.browser, took: readBrowser.readingTook, problem: problem ?? unseen
            )
            if recorded?.pausesBrowser == true {
                // A browser that stopped answering half-way is not known any more, and one
                // that answered too slowly is treated the same way: it is left alone from
                // now on, so its looks are unread for a while. A page that could not be
                // replaced is still a page that was read.
                looks[readBrowser.browser.bundleIdentifier] = .unread
                hasBrowserBeenPaused = true
            }
        }
        latestUsage = (hasBrowserBeenPaused ? usagePass(seenIn: looks).report : usage, .now)
    }

    /// Which blocked pages this pass leaves alone: on the way in as the pass says, which knows
    /// which browser is in front, and on the way back as the report alone says
    /// (`ShieldLeniency`).
    private func leniency(of pass: UsagePass, report usage: UsageReport) -> ShieldLeniency {
        ShieldLeniency(pass: pass, report: usage, isDaemonAnswering: isSnapshotFresh)
    }

    /// How the look at each browser went, by bundle identifier, and the ones whose tabs
    /// were read.
    private func readAllBrowsers() -> (looks: [String: BrowserLook], readBrowsers: [ReadBrowser]) {
        var looks: [String: BrowserLook] = [:]
        var readBrowsers: [ReadBrowser] = []
        for browser in browsers {
            let (look, readBrowser) = read(browser)
            looks[browser.bundleIdentifier] = look
            if let readBrowser {
                readBrowsers.append(readBrowser)
            }
        }
        return (looks, readBrowsers)
    }

    /// `true` while the daemon's latest snapshot is recent enough to count on its next
    /// answer: the usage report of this pass will reach it and be answered. The same
    /// patience as the app's "connected" (`ConnectionTiming.answerLifetime`), so the two
    /// never disagree.
    private var isSnapshotFresh: Bool {
        guard let snapshotTime else {
            return false
        }
        return ContinuousClock.now - snapshotTime <= ConnectionTiming.answerLifetime
    }

    /// Works out what the looks of one pass mean for daily limits. The decision is
    /// `UsagePass`, in the package; here it only gets what AppKit and CoreGraphics know.
    ///
    /// Gotcha: without any limit, nothing on the screen can be in use, so the display and
    /// the application in front are not asked. The report is the same either way.
    private func usagePass(seenIn looks: [String: BrowserLook]) -> (pass: UsagePass, report: UsageReport) {
        let hasLimits = usageDecider?.isEmpty == false
        let screen = ScreenUse.current(askingTheDisplay: hasLimits)
        let pass = UsagePass(
            isSessionOnScreen: screen.isSessionOnScreen,
            isScreenInUse: screen.isScreenInUse,
            frontmostApplication: hasLimits ? ScreenUse.frontmostBundleIdentifier : nil,
            looks: looks
        )
        noteUnreadableBrowserInFront(pass.unreadableBrowserInFront)
        return (pass, pass.report(using: usageDecider))
    }

    /// Logs when a browser whose tabs Bastion does not read comes to the front, and when it
    /// leaves it. Only its name: nothing about what it shows is known, or logged.
    private func noteUnreadableBrowserInFront(_ browser: UnreadableBrowser?) {
        guard browser?.name != unreadableBrowserInFront else {
            return
        }
        unreadableBrowserInFront = browser?.name
        if let browser {
            AppLog.watcher.notice(
                "\(browser.name, privacy: .public) is in front and its tabs are not read; usage is not measured while it is."
            )
        } else {
            AppLog.watcher.notice("No unreadable browser is in front any more.")
        }
    }

    /// Reads the visible tab of every window of one browser, and says how that went for the
    /// usage report. `readBrowser` is `nil` when there are no tabs to go through: the browser
    /// is not running, is left alone for a while (`BrowserPauses`), its consent is not
    /// answered yet (`ConsentAction`), or it could not be read.
    private func read(_ browser: ScriptableBrowser) -> (look: BrowserLook, readBrowser: ReadBrowser?) {
        let runningCopies = browser.runningCopies
        guard runningCopies > 0 else {
            forget(browser)
            return (.notRunning, nil)
        }
        guard !workingStatus.isPaused(browser.name, at: .now) else {
            return (.unread, nil)
        }
        guard mayRead(browser) else {
            // Nothing is known about its tabs, and that counts as blocked, like a browser
            // Bastion is not allowed to control.
            return (.unreadable, nil)
        }
        // Gotcha: timed on the suspending clock. The continuous one keeps counting while the
        // Mac sleeps, so a look that spans a sleep would read as hours long and pause the
        // browser right after waking. The pauses themselves stay on the continuous clock.
        let started = SuspendingClock.now
        let reading: TabReading
        do {
            reading = try readTabs(of: browser)
        } catch {
            finishLook(at: browser, took: SuspendingClock.now - started, problem: .unreadable(error))
            // No Automation consent lasts until the person acts, so it is `.unreadable`;
            // a timeout is `.unread`.
            return (BrowserLook(failureNumber: error.number), nil)
        }
        let readingTook = SuspendingClock.now - started
        guard reading.isBrowserRunning else {
            forget(browser)
            return (.notRunning, nil)
        }
        let look = BrowserLook(reading: reading, runningCopies: runningCopies)
        if reading.tabs.isEmpty, let errorNumber = reading.failureNumbers.first {
            let failure = AppleScriptRunner.Failure(number: errorNumber, message: "No window could be read.")
            finishLook(at: browser, took: readingTook, problem: .unreadable(failure))
            return (look, nil)
        }
        let readBrowser = ReadBrowser(
            browser: browser, reading: reading, runningCopies: runningCopies, readingTook: readingTook
        )
        return (look, readBrowser)
    }

    /// Whether the browser's tabs may be read now: its consent is answered, either way.
    /// Otherwise this starts finding out, or asking, off the main actor (`ConsentAction`),
    /// records why the look waits, and answers `false`.
    private func mayRead(_ browser: ScriptableBrowser) -> Bool {
        let bundleIdentifier = browser.bundleIdentifier
        let answer = consents.answers[bundleIdentifier]
        let isHeld = heldBrowsers.contains(bundleIdentifier)
        let action = ConsentAction(
            consent: answer,
            isInFlight: consents.isInFlight(bundleIdentifier),
            isHeld: isHeld,
            isAnythingBlocked: !(deciderBlocks?.isEmpty ?? true)
        )
        switch action {
        case .read:
            consentPatience.reset(for: browser.name)
            return true
        case .check:
            consents.check(bundleIdentifier)
        case .ask:
            if isHeld {
                AppLog.watcher.notice(
                    "Something is blocked, so \(browser.name, privacy: .public) is asked about now instead of during setup."
                )
            }
            Task { [consents] in
                await consents.ask(browser, opensBrowser: false)
            }
        case .wait:
            break
        }
        // The question just asked is not on its way yet: its task has not started.
        let isAsking = action == .ask || consents.asking.contains(bundleIdentifier)
        recordWait(ConsentWait(consent: answer, isAsking: isAsking, isHeld: isHeld), for: browser)
        return false
    }

    /// Records why a browser is not read until its consent is answered. A wait with no reason
    /// to name is recorded only once `ConsentPatience` runs out.
    ///
    /// Gotcha: this records the problem without ending a look (`finishLook`). Ending one
    /// would use up the browser's first look (`BrowserPauses.lookEnded`), the one look never
    /// held to the slow-look budget, and the first real look, which compiles the script,
    /// would then pause the browser as slow.
    private func recordWait(_ wait: ConsentWait, for browser: ScriptableBrowser) {
        switch wait {
        case .asking:
            consentPatience.reset(for: browser.name)
            record(.consentPending, for: browser)
        case .held:
            consentPatience.reset(for: browser.name)
            record(.consentNotAskedYet, for: browser)
        case .unanswered(let status):
            if consentPatience.hasRunOut(for: browser.name, now: .now) {
                record(.consentUnanswered(status: status), for: browser)
            }
        }
    }

    /// Runs one browser's reading script inside a signpost interval.
    private func readTabs(of browser: ScriptableBrowser) throws(AppleScriptRunner.Failure) -> TabReading {
        let signposter = AppLog.watcherSignposter
        let interval = signposter.beginInterval(
            "Read tabs", id: signposter.makeSignpostID(), "\(browser.name, privacy: .public)"
        )
        defer {
            signposter.endInterval("Read tabs", interval)
        }
        return try browser.readTabs()
    }

    // MARK: - What the checks found

    /// Ends a look at a running browser: leaves the browser alone for a while when it timed
    /// out or took longer than `BrowserPauses.slowLookBudget`, records how the look went,
    /// and returns the problem it recorded.
    ///
    /// Gotcha: a slow look's problem takes the place of whatever else this look found, as
    /// it is what decides when the browser is looked at next. The other problem, if it is
    /// still there, comes back with the first look after the pause.
    ///
    /// Gotcha: only the reading is held to `BrowserPauses.slowLookBudget`, not the redirects.
    /// How many tabs a pass sends away depends on what is open, not on how well the browser
    /// answers: a session that starts with blocked pages in many windows makes a healthy
    /// browser's look long once, and pausing it then would leave newly opened blocked tabs
    /// unshielded and count it as unread. A redirect that does not answer still times out.
    @discardableResult
    private func finishLook(
        at browser: ScriptableBrowser, took duration: Duration, problem: WatchProblem?
    ) -> WatchProblem? {
        let reason = workingStatus.lookEnded(
            at: browser.name, took: duration, timedOut: problem?.isTimeout == true, now: .now
        )
        var recorded = problem
        if case .slowLook(let lookTook) = reason {
            recorded = .slowLook(lookTook)
        }
        record(recorded, for: browser)
        return recorded
    }

    /// Keeps the browser's problem, or that it has none, and logs it when it changed.
    private func record(_ problem: WatchProblem?, for browser: ScriptableBrowser) {
        let hasProblemChanged = workingStatus.record(
            problem: problem?.text(for: browser.name), tabsRead: problem?.leavesTabsRead ?? true, for: browser.name
        )
        if hasProblemChanged {
            logProblem(problem, for: browser)
        }
    }

    /// A browser that is not running has no problem and is not readable: nothing is known
    /// about it, and a problem from before it quit says nothing about the next launch.
    private func forget(_ browser: ScriptableBrowser) {
        consentPatience.reset(for: browser.name)
        if workingStatus.forget(browser.name) {
            logProblem(nil, for: browser)
        }
    }

    /// Hands the pass's status to the views, only when it changed (`workingStatus`).
    private func publishStatus() {
        guard workingStatus != status else {
            return
        }
        status = workingStatus
    }

    /// Logs a problem that started or changed, or that the browser's tabs can be read again.
    private func logProblem(_ problem: WatchProblem?, for browser: ScriptableBrowser) {
        guard let problem else {
            AppLog.watcher.notice("\(browser.name, privacy: .public): tabs can be read.")
            return
        }
        AppLog.watcher.error("\(browser.name, privacy: .public): \(problem.text(for: browser.name), privacy: .public)")
        if let cause = problem.cause {
            // Gotcha: the number is public and the message private. AppleScript's message
            // can quote the script it ran, which may contain the address of a page.
            AppLog.watcher.error(
                "\(browser.name, privacy: .public): AppleScript error \(cause.number, privacy: .public): \(cause.message, privacy: .private)"
            )
        }
        if case .slowLook(let duration) = problem {
            // Logged once, with the problem: a browser that stays slow keeps the same text,
            // so its later pauses are not logged again.
            let milliseconds = Int(duration / .milliseconds(1))
            let budget = Int(BrowserPauses.slowLookBudget / .milliseconds(1))
            AppLog.watcher.error(
                "\(browser.name, privacy: .public): reading its tabs took \(milliseconds, privacy: .public) ms (budget \(budget, privacy: .public) ms)."
            )
        }
    }
}
