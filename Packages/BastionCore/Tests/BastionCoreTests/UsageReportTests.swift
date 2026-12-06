import BastionCore
import Foundation
import Testing

@Suite struct UsageReportTests {
    private let measuring = UsageReport.measuring([])
    private let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())

    @Test func aMeasuringPassLeavesAPageOpenThatIsOnlyBlockedForLackOfMeasuring() {
        // The report it sends lifts that block a second later.
        #expect(measuring.leavesOpen(pageBlockedFor: unmeasured, isDaemonAnswering: true))
    }

    @Test func aPassThatCannotMeasureLeavesNothingOpen() {
        #expect(!UsageReport.interrupted.leavesOpen(pageBlockedFor: unmeasured, isDaemonAnswering: true))
        #expect(!UsageReport.unmeasurable.leavesOpen(pageBlockedFor: unmeasured, isDaemonAnswering: true))
    }

    @Test func eachReportSaysHowItMeasures() {
        #expect(measuring.measurement == .measuring)
        #expect(UsageReport.interrupted.measurement == .interrupted)
        #expect(UsageReport.unmeasurable.measurement == .unmeasurable)
    }

    @Test func aReportThatDoesNotMeasureNamesNoLimit() {
        // Nothing was seen in use, so nothing can be charged for it.
        for measurement in [UsageMeasurement.interrupted, .unmeasurable] {
            #expect(UsageReport(limitIDs: [UUID()], measurement: measurement).limitIDs.isEmpty)
        }
        let limit = UUID()
        #expect(UsageReport(limitIDs: [limit], measurement: .measuring).limitIDs == [limit])
    }

    @Test func theRequestCarriesTheReport() {
        let limit = UUID()
        #expect(UsageReport.measuring([limit]).request == .reportUsage(limitIDs: [limit], measurement: .measuring))
        #expect(UsageReport.unmeasurable.request == .reportUsage(limitIDs: [], measurement: .unmeasurable))
        #expect(UsageReport.interrupted.request == .reportUsage(limitIDs: [], measurement: .interrupted))
    }

    @Test func withoutAnAnswerFromTheDaemonNothingIsLeftOpen() {
        // Nobody would lift the block, so it has to hold.
        #expect(!measuring.leavesOpen(pageBlockedFor: unmeasured, isDaemonAnswering: false))
    }

    @Test func everyOtherBlockGoesToTheShieldWhateverThePassSaw() {
        let reasons: [BlockReason] = [
            .alwaysOn,
            .adultPreset,
            .dailyLimit(limitID: UUID()),
            .session(sessionID: UUID(), listID: UUID()),
            .schedule(scheduleID: UUID(), listID: UUID()),
            .sessionSite(sessionID: UUID()),
            .scheduleSite(scheduleID: UUID()),
            .opensLimit(limitID: UUID()),
        ]
        for reason in reasons {
            #expect(!measuring.leavesOpen(pageBlockedFor: reason, isDaemonAnswering: true))
        }
    }
}
