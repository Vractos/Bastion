import Foundation

/// What one once-a-second pass of the app's tab watcher saw of the Mac and its browsers, and
/// the usage report that follows from it.
///
/// The rule in one place: usage is being measured only while the application in front is
/// not a browser whose tabs are unknown (one Bastion reads that was not read, or one it
/// cannot read), and a limit is in use only while a page under it is what the person is
/// looking at. A browser in front whose tabs stay unknown (one Bastion cannot read, or one
/// it reads that refuses to be controlled or runs twice) makes usage unmeasurable, which
/// blocks limited sites at once; any other gap is an interruption, which blocks them after
/// the daemon's allowance.
public struct UsagePass: Sendable, Equatable {
    /// `false` when this login session is not the one on the screen: another person has
    /// switched in, and this copy of the app sees none of what they do.
    public let isSessionOnScreen: Bool
    /// `false` while the display is asleep or the screen is locked.
    ///
    /// Gotcha: there is no test for an idle keyboard or mouse on purpose. Watching a video
    /// is use, and nobody touches anything while doing it.
    public let isScreenInUse: Bool
    /// The bundle identifier of the application in front; `nil` when it has none, or when
    /// the caller did not ask because no limit exists.
    ///
    /// A key of `looks` is a browser Bastion reads; an `UnreadableBrowser` makes usage
    /// unmeasured; any other application uses no limit.
    public let frontmostApplication: String?
    /// How the look at each browser Bastion reads went, by its bundle identifier.
    public let looks: [String: BrowserLook]

    /// The browser in front whose tabs Bastion cannot read, if that is what is in front.
    ///
    /// Gotcha: a browser among `looks` is never this, whatever `UnreadableBrowser` says: its
    /// tabs were looked at, and the look decides.
    ///
    /// Worked out once here rather than on each read: one pass asks it several times (the
    /// measurement, the watcher's log, `leavesOpen` for each blocked tab), and each answer
    /// lower-cases the identifier and scans every web-app prefix.
    public let unreadableBrowserInFront: UnreadableBrowser?

    public init(
        isSessionOnScreen: Bool, isScreenInUse: Bool, frontmostApplication: String?, looks: [String: BrowserLook]
    ) {
        self.isSessionOnScreen = isSessionOnScreen
        self.isScreenInUse = isScreenInUse
        self.frontmostApplication = frontmostApplication
        self.looks = looks
        if let frontmostApplication, looks[frontmostApplication] == nil {
            unreadableBrowserInFront = UnreadableBrowser.named(bundleIdentifier: frontmostApplication)
        } else {
            unreadableBrowserInFront = nil
        }
    }

    /// What to tell the daemon after this pass.
    ///
    /// - Parameter decider: built from the daemon's latest snapshot; `nil` while there has
    ///   been none, which counts as an interruption.
    public func report(using decider: LimitUsageDecider?) -> UsageReport {
        guard let decider else {
            return .interrupted
        }
        let measurement = measurement
        // Only to save the work: a report that does not measure names no limit anyway.
        let limitIDs = measurement == .measuring ? limitsInUse(by: decider) : []
        return UsageReport(limitIDs: limitIDs, measurement: measurement)
    }

    /// The look at the application in front, when it is a browser Bastion reads.
    private var frontLook: BrowserLook? {
        frontmostApplication.flatMap { looks[$0] }
    }

    /// Gotcha: a browser whose tabs are unknown counts only while it is in front, whether
    /// Bastion reads it and this look failed (`.unread`) or cannot read it at all
    /// (`UnreadableBrowser`). Usage is the front tab of the application in front, so behind
    /// another app nothing in it is in use. (If an unread browser in the background stopped
    /// measuring too, a Chrome left running without Automation consent would block every
    /// limited site in Dia all day.) In front it may well be in use,
    /// and nothing is charged for that time (the report names no limit).
    ///
    /// Gotcha: the two differ in when the block comes. A browser Bastion cannot read stays
    /// unreadable for as long as it is in front, so the daemon blocks every limited site at
    /// once (`.unmeasurable`); waiting the allowance let a switch to another app every 8 to
    /// 9 s keep the block away for good. The same goes for a browser Bastion reads whose
    /// look is `.unreadable` (no Automation consent, a second copy): that lasts until the
    /// person acts. A browser Bastion reads that did not answer this once (`.unread`) is a
    /// hiccup, and keeps the allowance (`.interrupted`), as does a login session that is not
    /// on the screen, checked first: its copy of the app sees nothing of what is in front.
    public var measurement: UsageMeasurement {
        guard isSessionOnScreen else {
            return .interrupted
        }
        switch frontLook {
        case .unreadable:
            return .unmeasurable
        case .unread:
            return .interrupted
        case .read, .notRunning:
            return .measuring
        case nil:
            return unreadableBrowserInFront != nil ? .unmeasurable : .measuring
        }
    }

    /// Whether the tab watcher leaves a page open in the browser `bundleIdentifier`,
    /// although the daemon's snapshot blocks it for `reason`, instead of sending it to the
    /// shield. Asked on the way in only; the way back from a shield goes by
    /// `UsageReport.leavesOpen` alone, so a page left open here and a shield already up
    /// both stay as they are, and nothing flips between the two.
    ///
    /// Gotcha: this is for a page blocked only because usage is not measured, while the one
    /// gap in this pass is another browser in front whose tabs are unknown. The page was
    /// read and is not in front, so by the rule above it is not in use: sending it to the
    /// shield would only reload it (a draft lost, a paused video back at the start) when it
    /// came back. The hosts file still stops new loads of the site. While the daemon is not
    /// answering, its snapshot is the only block there is, and the page goes to the shield.
    public func leavesOpen(
        pageBlockedFor reason: BlockReason, in bundleIdentifier: String, report: UsageReport, isDaemonAnswering: Bool
    ) -> Bool {
        if report.leavesOpen(pageBlockedFor: reason, isDaemonAnswering: isDaemonAnswering) {
            return true
        }
        guard case .usageUnmeasured = reason, isDaemonAnswering, isSessionOnScreen,
              let frontmostApplication, frontmostApplication != bundleIdentifier
        else {
            return false
        }
        // Past the guard above, anything but `.measuring` means the front application is a
        // browser whose tabs are unknown: one Bastion cannot read, or one this pass did not read.
        return measurement != .measuring
    }

    /// The limits used by the visible tab of the front window of the browser in front.
    private func limitsInUse(by decider: LimitUsageDecider) -> Set<UUID> {
        guard isScreenInUse, let frontmostApplication,
              case .read(let frontPageURL?) = looks[frontmostApplication],
              let host = WatchedHost(pageURL: frontPageURL)
        else {
            return []
        }
        return decider.limits(usedBy: host.checked)
    }
}
