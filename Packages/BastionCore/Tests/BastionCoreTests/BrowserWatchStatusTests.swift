import BastionCore
import Testing

/// The per-browser health the tab watcher keeps and Settings shows.
@Suite struct BrowserWatchStatusTests {
    private let start = ContinuousClock.now
    private let slow = BrowserPauses.slowLookBudget + .milliseconds(1)

    @Test func aNewStatusKnowsNothing() {
        let status = BrowserWatchStatus()
        #expect(status.problems.isEmpty)
        #expect(status.readableBrowsers.isEmpty)
        #expect(!status.isPaused("Dia", at: start))
    }

    @Test func previewsCanShowBrowsersAsRead() {
        let status = BrowserWatchStatus(readableBrowsers: ["Dia", "Safari"])
        #expect(status.readableBrowsers == ["Dia", "Safari"])
        #expect(status.problems.isEmpty)
    }

    @Test func aLookThatReadTheTabsShowsTheBrowserAsRead() {
        var status = BrowserWatchStatus()
        let hasProblemChanged = status.record(problem: nil, tabsRead: true, for: "Dia")
        #expect(!hasProblemChanged)
        #expect(status.readableBrowsers == ["Dia"])
        #expect(status.problems.isEmpty)
    }

    @Test func aProblemIsReportedAsChangedOnlyWhenItsWordingChanges() {
        var status = BrowserWatchStatus()
        let started = status.record(problem: "Slow.", tabsRead: false, for: "Dia")
        let repeated = status.record(problem: "Slow.", tabsRead: false, for: "Dia")
        let changed = status.record(problem: "Denied.", tabsRead: false, for: "Dia")
        #expect(started && !repeated && changed)
        #expect(status.problems == ["Dia": "Denied."])
        let ended = status.record(problem: nil, tabsRead: true, for: "Dia")
        #expect(ended)
        #expect(status.problems.isEmpty)
    }

    @Test func aProblemThatLeavesTheTabsReadKeepsTheBrowserReadable() {
        // A page that could not be replaced is still a page that was read.
        var status = BrowserWatchStatus()
        status.record(problem: "A blocked page could not be replaced.", tabsRead: true, for: "Safari")
        #expect(status.readableBrowsers == ["Safari"])
        #expect(status.problems["Safari"] != nil)
        status.record(problem: "Not allowed.", tabsRead: false, for: "Safari")
        #expect(status.readableBrowsers.isEmpty)
    }

    @Test func browsersAreKeptApart() {
        var status = BrowserWatchStatus()
        status.record(problem: nil, tabsRead: true, for: "Dia")
        status.record(problem: "Not allowed.", tabsRead: false, for: "Safari")
        #expect(status.readableBrowsers == ["Dia"])
        #expect(status.problems == ["Safari": "Not allowed."])
    }

    @Test func aSlowLookPausesTheBrowser() {
        var status = BrowserWatchStatus()
        let firstLook = status.lookEnded(at: "Dia", took: .milliseconds(10), timedOut: false, now: start)
        let slowLook = status.lookEnded(at: "Dia", took: slow, timedOut: false, now: start)
        #expect(firstLook == nil)
        #expect(slowLook == .slowLook(slow))
        #expect(status.isPaused("Dia", at: start + .seconds(1)))
        #expect(!status.isPaused("Safari", at: start + .seconds(1)))
        #expect(!status.isPaused("Dia", at: start + BrowserPauses.length))
    }

    @Test func forgettingABrowserClearsItsProblemItsReadingAndItsPause() {
        var status = BrowserWatchStatus()
        _ = status.lookEnded(at: "Dia", took: .seconds(2), timedOut: true, now: start)
        status.record(problem: "Did not answer.", tabsRead: false, for: "Dia")
        status.record(problem: nil, tabsRead: true, for: "Safari")
        let clearedAProblem = status.forget("Dia")
        #expect(clearedAProblem)
        #expect(status.problems.isEmpty)
        #expect(!status.isPaused("Dia", at: start))
        #expect(status.readableBrowsers == ["Safari"])
        // The first look after a new launch is not held to the budget again.
        let lookAfterRelaunch = status.lookEnded(at: "Dia", took: .seconds(5), timedOut: false, now: start)
        #expect(lookAfterRelaunch == nil)
    }

    @Test func forgettingABrowserWithoutAProblemReportsNoChange() {
        var status = BrowserWatchStatus()
        status.record(problem: nil, tabsRead: true, for: "Dia")
        let clearedAProblem = status.forget("Dia")
        #expect(!clearedAProblem)
        #expect(status.readableBrowsers.isEmpty)
    }

    @Test func forgettingWhatWasReadKeepsTheProblems() {
        var status = BrowserWatchStatus()
        status.record(problem: nil, tabsRead: true, for: "Dia")
        status.record(problem: "Not allowed.", tabsRead: false, for: "Safari")
        status.forgetWhatWasRead()
        #expect(status.readableBrowsers.isEmpty)
        #expect(status.problems == ["Safari": "Not allowed."])
    }

    @Test func callsThatChangeNothingLeaveAnEqualValue() {
        // The watcher hands its working copy to the views only when the two differ.
        var status = BrowserWatchStatus()
        _ = status.lookEnded(at: "Dia", took: .milliseconds(10), timedOut: false, now: start)
        status.record(problem: nil, tabsRead: true, for: "Dia")
        let published = status
        _ = status.lookEnded(at: "Dia", took: .milliseconds(10), timedOut: false, now: start)
        status.record(problem: nil, tabsRead: true, for: "Dia")
        status.forget("Safari")
        #expect(status == published)
    }

    @Test func aPauseAloneMakesTheValueDiffer() {
        var status = BrowserWatchStatus()
        _ = status.lookEnded(at: "Dia", took: .milliseconds(10), timedOut: false, now: start)
        let published = status
        _ = status.lookEnded(at: "Dia", took: .seconds(2), timedOut: true, now: start)
        #expect(status != published)
    }
}
