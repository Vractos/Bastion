import BastionEngine
import Foundation
import Testing

@Suite struct SystemClockSourceTests {
    @Test func readsTheRealClocks() throws {
        let source = try SystemClockSource()
        let first = try source.reading()
        let second = try source.reading()

        #expect(!first.bootSession.isEmpty)
        #expect(first.bootSession == second.bootSession)
        #expect(first.secondsSinceBoot > 0)
        #expect(second.secondsSinceBoot >= first.secondsSinceBoot)
        #expect(abs(first.wallTime.timeIntervalSinceNow) < 5)
    }

    @Test func twoSourcesAgreeOnTheBootSession() throws {
        #expect(try SystemClockSource().reading().bootSession == SystemClockSource().reading().bootSession)
    }
}
