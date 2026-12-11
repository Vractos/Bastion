import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct FocusSyncDeciderTests {
    private let sessionID = UUID()
    private let presetID = UUID()

    private func mark(byFocus: Bool = false) -> PresetSessionMark {
        PresetSessionMark(sessionID: sessionID, presetID: presetID, startedByFocus: byFocus)
    }

    @Test func turnsTheFocusOnOnceThenOffWhenTheSessionEnds() {
        let started = FocusSyncDecider.decide(
            FocusSyncState(), runningSessionID: sessionID, mark: mark(), focusName: "Work"
        )
        #expect(started.actions == [.turnOn(focusName: "Work")])
        let again = FocusSyncDecider.decide(started.state, runningSessionID: sessionID, mark: mark(), focusName: "Work")
        #expect(again.actions.isEmpty)
        let ended = FocusSyncDecider.decide(again.state, runningSessionID: nil, mark: mark(), focusName: "Work")
        #expect(ended.actions == [.turnOff(focusName: "Work")])
        #expect(ended.state == FocusSyncState())
    }

    @Test func aNewPresetSessionSwitchesFromTheOldFocus() {
        let state = FocusSyncState(turnedOn: .init(sessionID: UUID(), focusName: "Study"))
        let result = FocusSyncDecider.decide(state, runningSessionID: sessionID, mark: mark(), focusName: "Work")
        #expect(result.actions == [.turnOff(focusName: "Study"), .turnOn(focusName: "Work")])
    }

    @Test func leavesAloneWhatItDidNotStart() {
        let byFocus = FocusSyncDecider.decide(
            FocusSyncState(), runningSessionID: sessionID, mark: mark(byFocus: true), focusName: "Work"
        )
        #expect(byFocus.actions.isEmpty, "the Focus started it, so the Focus is on already")
        let noFocus = FocusSyncDecider.decide(FocusSyncState(), runningSessionID: sessionID, mark: mark(), focusName: nil)
        #expect(noFocus.actions.isEmpty)
        let otherSession = FocusSyncDecider.decide(
            FocusSyncState(), runningSessionID: UUID(), mark: mark(), focusName: "Work"
        )
        #expect(otherSession.actions.isEmpty, "a session started without the preset")
    }

    @Test func theShortcutInputNamesTheFocusAndTheWay() {
        #expect(FocusAction.turnOn(focusName: "Work").shortcutInput == "Work on")
        #expect(FocusAction.turnOff(focusName: "Deep work").shortcutInput == "Deep work off")
    }
}

@Suite struct FocusFilterDecisionTests {
    private let presetID = UUID()
    private let end = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func onStartsOnlyWhenNothingRuns() {
        #expect(FocusFilterDecision.decide(presetID: presetID, session: nil, mark: nil) == .start(presetID: presetID))
        let session = StatusPicture.session(endingAt: end)
        #expect(FocusFilterDecision.decide(presetID: presetID, session: session, mark: nil) == .nothing)
    }

    @Test func offAsksToEndOnlyANormalSessionTheFocusStarted() {
        let session = StatusPicture.session(endingAt: end)
        let byFocus = PresetSessionMark(sessionID: session.id, presetID: presetID, startedByFocus: true)
        let byPerson = PresetSessionMark(sessionID: session.id, presetID: presetID, startedByFocus: false)
        #expect(FocusFilterDecision.decide(presetID: nil, session: session, mark: byFocus) == .requestEnd)
        #expect(FocusFilterDecision.decide(presetID: nil, session: session, mark: byPerson) == .nothing)
        let ending = StatusPicture.session(id: session.id, endingAt: end, isEndingEarly: true)
        #expect(FocusFilterDecision.decide(presetID: nil, session: ending, mark: byFocus) == .nothing)
        #expect(FocusFilterDecision.decide(presetID: nil, session: nil, mark: byFocus) == .nothing)
    }
}
