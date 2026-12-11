import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// The banner when an emergency pass comes back.
@Suite struct PassBackNotificationTests {
    private let back = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func picture(left: Int, back: Date?) -> StatusPicture {
        StatusPicture(emergencyPasses: EmergencyPassStatus(
            perWeek: 1, left: left, nextBackTime: back, liftedLimitIDs: [], liftedScheduleIDs: []
        ))
    }

    @Test func aPassThatComesBackOnTimeIsAnnounced() {
        let events = NotificationDecider.events(
            after: picture(left: 0, back: back).baseline, in: picture(left: 1, back: nil).snapshot, now: back
        )
        #expect(events == [.passBack(left: 1, perWeek: 1)])
        #expect(events.first?.kind == .passBack)
        #expect(NotificationKind.passBack.isOnByDefault == false)
    }

    @Test func morePassesForAnotherReasonAreNotAnnounced() {
        let events = NotificationDecider.events(
            after: picture(left: 0, back: back).baseline, in: picture(left: 1, back: nil).snapshot,
            now: back.addingTimeInterval(-3_600)
        )
        #expect(events.isEmpty, "an hour early: the number a week was raised, not a pass come back")
    }

    @Test func aBaselineFromBeforePassesDecodesAndAnnouncesNothing() throws {
        let json = #"{"pendingChanges":[],"limits":[],"names":[]}"#
        let baseline = try JSONDecoder().decode(NotificationBaseline.self, from: Data(json.utf8))
        #expect(baseline.passesLeft == nil)
        #expect(NotificationDecider.events(after: baseline, in: picture(left: 1, back: nil).snapshot, now: back).isEmpty)
    }
}
