import BastionCore
import Testing

@Suite struct TabReadingTests {
    @Test func readsOneTabPerLine() {
        let reading = TabReading(scriptOutput: "12\thttps://x.com/home\nA1-B2\thttps://reddit.com/\n")
        #expect(reading.isBrowserRunning)
        #expect(reading.tabs == [
            OpenTab(windowID: "12", pageURL: "https://x.com/home"),
            OpenTab(windowID: "A1-B2", pageURL: "https://reddit.com/"),
        ])
        #expect(reading.failureNumbers.isEmpty)
    }

    @Test func keepsASeparatorInsideAnAddress() {
        let reading = TabReading(scriptOutput: "12\thttps://x.com/?q=a\tb\n")
        #expect(reading.tabs == [OpenTab(windowID: "12", pageURL: "https://x.com/?q=a\tb")])
    }

    @Test func reportsWindowsThatCouldNotBeReadNextToTheOnesThatCould() {
        let reading = TabReading(scriptOutput: "12\thttps://x.com/\n!\t-10000\n!\tnonsense\n")
        #expect(reading.tabs.count == 1)
        #expect(reading.failureNumbers == [-10000, 0])
    }

    @Test func aWindowThatNeverHasATabIsNotAFailure() {
        let reading = TabReading(scriptOutput: "!\t-1728\n")
        #expect(reading.isBrowserRunning)
        #expect(reading.tabs.isEmpty)
        #expect(reading.failureNumbers.isEmpty)
    }

    @Test func aRunningBrowserWithNoWindowsHasNoTabs() {
        let reading = TabReading(scriptOutput: "")
        #expect(reading.isBrowserRunning)
        #expect(reading.tabs.isEmpty)
    }

    @Test func aBrowserThatHadQuitWasNotRead() {
        let reading = TabReading(scriptOutput: TabReading.notRunningMarker)
        #expect(!reading.isBrowserRunning)
        #expect(reading.tabs.isEmpty)
        #expect(reading.failureNumbers.isEmpty)
    }

    @Test func theFrontTabIsTheFirstWindowThatHasOne() {
        let reading = TabReading(scriptOutput: "!\t-1728\n12\thttps://x.com/home\n13\thttps://reddit.com/\n")
        #expect(reading.frontTab == OpenTab(windowID: "12", pageURL: "https://x.com/home"))
        #expect(TabReading(scriptOutput: "").frontTab == nil)
        #expect(TabReading(scriptOutput: TabReading.notRunningMarker).frontTab == nil)
    }

    @Test func theParserSplitsOnTheSeparatorTheScriptIsBuiltFrom() {
        // The watcher's script writes `ASCII character <fieldSeparatorCode>`; the parser
        // splits on `fieldSeparator`. Both must be the same character.
        #expect(TabReading.fieldSeparator.asciiValue == TabReading.fieldSeparatorCode)
        let separator = String(TabReading.fieldSeparator)
        let output = "12" + separator + "https://x.com/\n" + TabReading.failureMarker + separator + "-10000\n"
        let reading = TabReading(scriptOutput: output)
        #expect(reading.tabs == [OpenTab(windowID: "12", pageURL: "https://x.com/")])
        #expect(reading.failureNumbers == [-10000])
    }

    @Test func aLineWithAnotherSeparatorIsNotRead() {
        let reading = TabReading(scriptOutput: "12 https://x.com/\n! -10000\n")
        #expect(reading.tabs.isEmpty)
        #expect(reading.failureNumbers.isEmpty)
    }

    @Test func skipsLinesWithoutAnAddress() {
        let reading = TabReading(scriptOutput: "12\t\n13\n14\thttps://x.com/\n")
        #expect(reading.tabs == [OpenTab(windowID: "14", pageURL: "https://x.com/")])
    }
}
