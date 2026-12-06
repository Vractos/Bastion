import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct UsagePassTests {
    private let youtubeLimit = UUID()
    private let newsLimit = UUID()
    private let newsList = UUID()
    private let dia = "dia"
    private let safari = "safari"

    /// YouTube with its subdomains, and a News list holding reddit.com.
    private func decider() throws -> LimitUsageDecider {
        LimitUsageDecider(
            limits: [
                DailyLimit(
                    id: youtubeLimit, definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30)
                ),
                DailyLimit(id: newsLimit, definition: LimitDefinition(
                    name: "News", subject: .list(listID: newsList), minutesPerDay: 20
                )),
            ],
            lists: [BlockList(id: newsList, name: "News", rules: [try Fixture.rule("reddit.com")])]
        )
    }

    /// A pass in which all is as it should be unless said otherwise: the session on screen,
    /// the screen in use, Dia in front.
    private func report(
        isSessionOnScreen: Bool = true,
        isScreenInUse: Bool = true,
        frontmostApplication: String? = "dia",
        looks: [String: BrowserLook],
        hasPicture: Bool = true
    ) throws -> UsageReport {
        let pass = UsagePass(
            isSessionOnScreen: isSessionOnScreen, isScreenInUse: isScreenInUse,
            frontmostApplication: frontmostApplication, looks: looks
        )
        return pass.report(using: hasPicture ? try decider() : nil)
    }

    private func read(_ pageURL: String?) -> BrowserLook {
        .read(frontPageURL: pageURL)
    }

    @Test func theFrontTabOfTheBrowserInFrontUsesItsLimit() throws {
        let report = try report(looks: [dia: read("https://www.youtube.com/watch?v=1"), safari: .notRunning])
        #expect(report == UsageReport.measuring([youtubeLimit]))
    }

    @Test func aSiteOfALimitedListUsesTheListsLimit() throws {
        let report = try report(looks: [dia: read("https://old.reddit.com/r/swift")])
        #expect(report == UsageReport.measuring([newsLimit]))
    }

    @Test func aReportNeverNamesAnOpensLimit() throws {
        let opensLimit = UUID()
        let decider = LimitUsageDecider(
            limits: [
                DailyLimit(id: youtubeLimit, definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30)),
                DailyLimit(id: opensLimit, definition: try Fixture.opensLimit("YouTube opens", site: "youtube.com")),
            ],
            lists: []
        )
        let pass = UsagePass(
            isSessionOnScreen: true, isScreenInUse: true, frontmostApplication: dia,
            looks: [dia: read("https://www.youtube.com/watch?v=1")]
        )
        #expect(pass.report(using: decider) == UsageReport.measuring([youtubeLimit]))
    }

    @Test func aPageUnderNoLimitUsesNothingAndStillCountsAsMeasuring() throws {
        let report = try report(looks: [dia: read("https://example.org/"), safari: read("https://example.org/")])
        #expect(report == UsageReport.measuring([]))
    }

    @Test func aBrowserBehindAnotherApplicationUsesNothing() throws {
        let looks = [dia: read("https://youtube.com/"), safari: read("https://reddit.com/")]
        #expect(try report(frontmostApplication: nil, looks: looks) == UsageReport.measuring([]))
        // Only the browser in front counts, not the one behind it.
        #expect(try report(frontmostApplication: safari, looks: looks) == UsageReport.measuring([newsLimit]))
    }

    @Test func aSleepingOrLockedScreenUsesNothingButIsStillMeasured() throws {
        let report = try report(isScreenInUse: false, looks: [dia: read("https://youtube.com/")])
        #expect(report == UsageReport.measuring([]))
    }

    @Test func noBrowserRunningCountsAsMeasuring() throws {
        #expect(try report(frontmostApplication: nil, looks: [dia: .notRunning, safari: .notRunning])
            == UsageReport.measuring([]))
        #expect(try report(frontmostApplication: nil, looks: [:]) == UsageReport.measuring([]))
    }

    @Test func aBrowserInFrontThatWasNotReadIsAnInterruption() throws {
        // A hiccup of a browser Bastion reads (a timeout, no consent yet, a failed window):
        // the daemon's allowance applies, not the block at once.
        #expect(try report(looks: [dia: .unread, safari: .notRunning]) == .interrupted)
        #expect(try report(frontmostApplication: safari, looks: [dia: read("https://youtube.com/"), safari: .unread])
            == .interrupted)
    }

    @Test func aBrowserInFrontThatStaysUnreadIsUnmeasurable() throws {
        // No Automation consent, or a second copy running: that lasts until the person acts,
        // so limited sites block at once, like in a browser Bastion cannot read. Otherwise
        // a Cmd-Tab to another app every 8 to 9 s kept them open and uncharged for good.
        #expect(try report(looks: [dia: .unreadable, safari: .notRunning]) == .unmeasurable)
        #expect(
            try report(frontmostApplication: safari, looks: [dia: read("https://youtube.com/"), safari: .unreadable])
                == .unmeasurable
        )
        // Another login session's copy still only says it is interrupted.
        #expect(try report(isSessionOnScreen: false, looks: [dia: .unreadable]) == .interrupted)
    }

    @Test func aBrowserThatStaysUnreadChangesNothingInTheBackground() throws {
        let looks = [dia: read("https://youtube.com/"), safari: .unreadable]
        #expect(try report(looks: looks) == UsageReport.measuring([youtubeLimit]))
        #expect(try report(frontmostApplication: "com.apple.finder", looks: looks) == UsageReport.measuring([]))
    }

    @Test func aBrowserThatWasNotReadInTheBackgroundChangesNothing() throws {
        // Chrome left running without Automation consent, Dia in front on a limited site:
        // only the front tab of the app in front is in use, so Dia's limit is charged.
        let chrome = "com.google.Chrome"
        let looks = [dia: read("https://youtube.com/"), safari: .unread, chrome: .unread]
        #expect(try report(looks: looks) == UsageReport.measuring([youtubeLimit]))
        #expect(try report(frontmostApplication: "com.apple.finder", looks: looks)
            == UsageReport.measuring([]))
    }

    @Test func aSessionThatIsNotOnTheScreenIsAnInterruption() throws {
        #expect(try report(isSessionOnScreen: false, looks: [dia: read("https://youtube.com/")]) == .interrupted)
        // Not unmeasurable even with Firefox in front: the copy on the screen measures, and
        // this one blocking at once would block and unblock every second.
        #expect(try report(isSessionOnScreen: false, frontmostApplication: firefox, looks: [:]) == .interrupted)
    }

    @Test func withoutAPictureFromTheDaemonNothingIsMeasured() throws {
        #expect(try report(looks: [dia: read("https://youtube.com/")], hasPicture: false) == .interrupted)
        #expect(try report(frontmostApplication: firefox, looks: [:], hasPicture: false) == .interrupted)
    }

    @Test func aBrowserInFrontWithoutATabOrOnALocalPageUsesNothing() throws {
        #expect(try report(looks: [dia: read(nil)]) == UsageReport.measuring([]))
        #expect(try report(looks: [dia: read("file:///Applications/Bastion.app/shield.html?domain=youtube.com")])
            == UsageReport.measuring([]))
        #expect(try report(looks: [dia: read("dia://settings")]) == UsageReport.measuring([]))
    }

    @Test func aHostThatIsNotAValidNameIsCountedByItsParent() throws {
        // Browsers open such names, and the limit on youtube.com blocks them (`WatchedHost`).
        let report = try report(looks: [dia: read("https://my_app.youtube.com/")])
        #expect(report == UsageReport.measuring([youtubeLimit]))
    }

    @Test func anApplicationInFrontThatIsNotAmongTheLooksUsesNothing() throws {
        #expect(try report(frontmostApplication: "com.apple.finder", looks: [dia: read("https://youtube.com/")])
            == UsageReport.measuring([]))
    }

    // MARK: - Browsers Bastion cannot read

    private let firefox = "org.mozilla.firefox"

    @Test func aBrowserThatCannotBeReadInFrontIsUnmeasurable() throws {
        // The daemon blocks limited sites at once, and nothing is charged for that time:
        // the report names no limit.
        let looks = [dia: read("https://youtube.com/"), safari: .notRunning]
        #expect(try report(frontmostApplication: firefox, looks: looks) == .unmeasurable)
        #expect(try report(frontmostApplication: firefox, looks: looks).limitIDs.isEmpty)
        for browser in UnreadableBrowser.all {
            for bundleIdentifier in browser.bundleIdentifiers {
                #expect(try report(frontmostApplication: bundleIdentifier, looks: looks) == .unmeasurable)
            }
        }
    }

    @Test func aBrowserThatCannotBeReadOutranksAnUnreadBrowser() throws {
        // Firefox in front with Safari unread behind it: still unmeasurable.
        let looks = [dia: read("https://youtube.com/"), safari: .unread]
        #expect(try report(frontmostApplication: firefox, looks: looks) == .unmeasurable)
    }

    @Test func aBrowserThatCannotBeReadIsRecognisedWhateverTheCaseOfItsIdentifier() throws {
        #expect(try report(frontmostApplication: "org.Mozilla.Firefox", looks: [dia: read(nil)]) == .unmeasurable)
    }

    @Test func aBrowserThatCannotBeReadChangesNothingOnceAnotherApplicationIsInFront() throws {
        // It may still be running in the background; a page behind another app is not use.
        let looks = [dia: read("https://youtube.com/"), safari: read("https://example.org/")]
        #expect(try report(frontmostApplication: dia, looks: looks) == UsageReport.measuring([youtubeLimit]))
        #expect(try report(frontmostApplication: "com.apple.finder", looks: looks)
            == UsageReport.measuring([]))
    }

    @Test func aBrowserThatCannotBeReadIsNamedOnlyWhileItIsInFront() {
        func pass(_ frontmostApplication: String?) -> UsagePass {
            UsagePass(
                isSessionOnScreen: true, isScreenInUse: true, frontmostApplication: frontmostApplication, looks: [:]
            )
        }
        #expect(pass(firefox).unreadableBrowserInFront?.name == "Firefox")
        #expect(pass("app.zen-browser.zen").unreadableBrowserInFront?.name == "Zen")
        #expect(pass(dia).unreadableBrowserInFront == nil)
        #expect(pass(nil).unreadableBrowserInFront == nil)
    }

    @Test func aBrowserThatCannotBeReadInFrontAlsoStopsMeasuringWhileTheScreenIsLocked() throws {
        // The screen not being in use only means nothing is in use; it never lifts doubt.
        #expect(try report(isScreenInUse: false, frontmostApplication: firefox, looks: [:]) == .unmeasurable)
    }

    @Test func aBrowserWhoseTabsWereLookedAtIsJudgedByItsLookEvenIfListedAsUnreadable() throws {
        // Should a browser ever be both read and listed, what was read decides.
        let report = try report(frontmostApplication: firefox, looks: [firefox: read("https://youtube.com/")])
        #expect(report == UsageReport.measuring([youtubeLimit]))
    }

    @Test func aWebAppInFrontIsUnmeasurable() throws {
        let looks = [dia: read("https://youtube.com/")]
        #expect(try report(frontmostApplication: "com.google.Chrome.app.Default-abcdef", looks: looks) == .unmeasurable)
        #expect(try report(frontmostApplication: "com.apple.Safari.WebApp.1234", looks: looks) == .unmeasurable)
        #expect(try report(
            frontmostApplication: "com.google.Chrome.canary.app.Default-abcdef", looks: looks
        ) == .unmeasurable)
    }

    @Test func aPassWithoutLooksIsUnmeasurableOnlyForABrowserThatCannotBeRead() throws {
        // What the watcher sends the moment an application comes to the front, before any
        // browser is read: only "unmeasurable" is taken from such a pass.
        func measurement(_ frontmostApplication: String) -> UsageMeasurement {
            UsagePass(
                isSessionOnScreen: true, isScreenInUse: true, frontmostApplication: frontmostApplication, looks: [:]
            ).measurement
        }
        #expect(measurement(firefox) == .unmeasurable)
        #expect(measurement("com.google.Chrome.app.Default-abcdef") == .unmeasurable)
        #expect(measurement("company.thebrowser.dia") != .unmeasurable)
        #expect(measurement("com.apple.finder") != .unmeasurable)
    }

    // MARK: - Pages left open on the way to the shield

    private let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())

    private func pass(
        frontmostApplication: String?, looks: [String: BrowserLook], isSessionOnScreen: Bool = true
    ) -> UsagePass {
        UsagePass(
            isSessionOnScreen: isSessionOnScreen, isScreenInUse: true, frontmostApplication: frontmostApplication,
            looks: looks
        )
    }

    @Test func aReadTabBehindABrowserThatCannotBeReadIsLeftOpen() throws {
        // Firefox in front: Dia's background tab on a limited site is not in use, and
        // replacing it would only reload it when Dia comes back.
        let pass = pass(frontmostApplication: firefox, looks: [dia: read("https://youtube.com/")])
        let report = pass.report(using: try decider())
        #expect(report == .unmeasurable)
        #expect(pass.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: report, isDaemonAnswering: true))
        // Dia itself still goes by the strict rule on the way back from a shield.
        #expect(!report.leavesOpen(pageBlockedFor: unmeasured, isDaemonAnswering: true))
    }

    @Test func aReadTabBehindABrowserThatWasNotReadIsLeftOpen() throws {
        let pass = pass(frontmostApplication: safari, looks: [dia: read("https://youtube.com/"), safari: .unread])
        let report = pass.report(using: try decider())
        #expect(pass.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: report, isDaemonAnswering: true))
    }

    @Test func aReadTabBehindABrowserThatStaysUnreadIsLeftOpen() throws {
        let pass = pass(frontmostApplication: safari, looks: [dia: read("https://youtube.com/"), safari: .unreadable])
        let report = pass.report(using: try decider())
        #expect(report == .unmeasurable)
        #expect(pass.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: report, isDaemonAnswering: true))
        #expect(!pass.leavesOpen(pageBlockedFor: unmeasured, in: safari, report: report, isDaemonAnswering: true))
    }

    @Test func aTabOfTheBrowserInFrontIsNotLeftOpenWhileItIsUnread() throws {
        // Dia in front with one window that failed: its read tabs may be the one in use.
        let pass = pass(frontmostApplication: dia, looks: [dia: .unread])
        let report = pass.report(using: try decider())
        #expect(!pass.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: report, isDaemonAnswering: true))
    }

    @Test func nothingIsLeftOpenWhileTheDaemonIsNotAnswering() throws {
        let pass = pass(frontmostApplication: firefox, looks: [dia: read("https://youtube.com/")])
        let report = pass.report(using: try decider())
        #expect(!pass.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: report, isDaemonAnswering: false))
    }

    @Test func onlyAPageBlockedForLackOfMeasuringIsLeftOpen() throws {
        let pass = pass(frontmostApplication: firefox, looks: [dia: read("https://youtube.com/")])
        let report = pass.report(using: try decider())
        #expect(!pass.leavesOpen(
            pageBlockedFor: .dailyLimit(limitID: UUID()), in: dia, report: report, isDaemonAnswering: true
        ))
        #expect(!pass.leavesOpen(pageBlockedFor: .alwaysOn, in: dia, report: report, isDaemonAnswering: true))
        #expect(!pass.leavesOpen(
            pageBlockedFor: .opensLimit(limitID: UUID()), in: dia, report: report, isDaemonAnswering: true
        ))
    }

    @Test func otherGapsInMeasuringStillSendThePageToTheShield() throws {
        // Another login session on the screen, or an ordinary app in front with nothing
        // unknown: the lenient rule is only for a browser in front whose tabs are unknown.
        let offScreen = pass(
            frontmostApplication: firefox, looks: [dia: read("https://youtube.com/")], isSessionOnScreen: false
        )
        #expect(
            !offScreen.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: .interrupted, isDaemonAnswering: true)
        )
        let finder = pass(frontmostApplication: "com.apple.finder", looks: [dia: read("https://youtube.com/")])
        #expect(!finder.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: .interrupted, isDaemonAnswering: true))
    }

    @Test func aMeasuringPassLeavesTheUnmeasuredBlockOpenAsBefore() throws {
        let pass = pass(frontmostApplication: dia, looks: [dia: read("https://youtube.com/")])
        let report = pass.report(using: try decider())
        #expect(report.measurement == .measuring)
        #expect(pass.leavesOpen(pageBlockedFor: unmeasured, in: dia, report: report, isDaemonAnswering: true))
    }
}
