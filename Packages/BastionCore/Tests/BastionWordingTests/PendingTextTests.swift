import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// The short labels of waiting changes, counted from the context's moment, a Thursday at
/// 10:00 UTC.
@Suite struct PendingTextTests {
    private func pending(_ change: Change, at iso: String) throws -> PendingChangeStatus {
        PendingChangeStatus(id: UUID(), change: change, takesEffectAt: try Fixture.date(iso))
    }

    @Test func eachKindSaysWhatHappensAndWhen() throws {
        let context = try FixedContext.british()
        let removal = try pending(
            .removeRule(rule: try Fixture.rule("x.com"), from: .alwaysOnList), at: "2026-11-20T09:00:00Z"
        )
        let deletion = try pending(.deleteList(listID: UUID()), at: "2026-11-20T09:00:00Z")
        let switchOff = try pending(.setAdultPreset(enabled: false), at: "2026-11-19T10:14:00Z")
        #expect(PendingText.siteRemoval(removal, in: context) == "Removed in 23 h")
        #expect(PendingText.listDeletion(deletion, in: context) == "List deleted in 23 h")
        #expect(PendingText.wait(of: deletion, in: context) == "23 h")
        #expect(PendingText.spokenListDeletion(deletion, in: context) == "Deleted in 23 h")
        #expect(PendingText.adultPresetSwitchOff(switchOff, in: context) == "Off in 14 min")
    }

    @Test func aWaitAlmostOverStillSaysAMinute() throws {
        let switchOff = try pending(.setAdultPreset(enabled: false), at: "2026-11-19T10:00:05Z")
        #expect(PendingText.adultPresetSwitchOff(switchOff, in: try FixedContext.british()) == "Off in 1 min")
    }
}
