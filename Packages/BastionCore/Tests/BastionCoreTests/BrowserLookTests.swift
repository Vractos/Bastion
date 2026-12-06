import BastionCore
import Testing

@Suite struct BrowserLookTests {
    @Test func aBrowserWhoseWindowsWereAllReadCountsAsReadWithItsFrontTab() {
        let reading = TabReading(scriptOutput: "12\thttps://youtube.com/\n13\thttps://example.org/\n")
        #expect(BrowserLook(reading: reading, runningCopies: 1) == .read(frontPageURL: "https://youtube.com/"))
    }

    @Test func aBrowserWithoutWindowsCountsAsReadWithNothingInFront() {
        #expect(BrowserLook(reading: TabReading(scriptOutput: ""), runningCopies: 1) == .read(frontPageURL: nil))
    }

    @Test func aWindowThatNeverHasATabDoesNotMakeTheBrowserUnread() {
        let reading = TabReading(scriptOutput: "!\t-1728\n12\thttps://youtube.com/\n")
        #expect(BrowserLook(reading: reading, runningCopies: 1) == .read(frontPageURL: "https://youtube.com/"))
    }

    @Test func oneWindowThatCouldNotBeReadMakesTheBrowserUnread() {
        let reading = TabReading(scriptOutput: "12\thttps://example.org/\n!\t-10000\n")
        #expect(BrowserLook(reading: reading, runningCopies: 1) == .unread)
    }

    @Test func aSecondCopyOfTheBrowserMakesItUnreadableUntilItQuits() {
        // Only one process answers the script; the other may show a limited site, and that
        // lasts until the person quits it.
        let reading = TabReading(scriptOutput: "12\thttps://example.org/\n")
        #expect(BrowserLook(reading: reading, runningCopies: 2) == .unreadable)
        #expect(BrowserLook(reading: TabReading(scriptOutput: ""), runningCopies: 3) == .unreadable)
    }

    @Test func aWindowRefusedForLackOfConsentMakesTheBrowserUnreadable() {
        let reading = TabReading(scriptOutput: "12\thttps://example.org/\n!\t-1743\n")
        #expect(BrowserLook(reading: reading, runningCopies: 1) == .unreadable)
    }

    @Test func aLookThatFailedOutrightIsUnreadableOnlyForLackOfConsent() {
        // Automation switched off lasts until the person switches it on; a timeout or any
        // other failure is a moment.
        #expect(BrowserLook(failureNumber: BrowserLook.notPermittedErrorNumber) == .unreadable)
        #expect(BrowserLook(failureNumber: -1743) == .unreadable)
        #expect(BrowserLook(failureNumber: -1712) == .unread)
        #expect(BrowserLook(failureNumber: 0) == .unread)
    }
}
