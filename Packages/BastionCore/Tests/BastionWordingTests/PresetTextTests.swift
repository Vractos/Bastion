import BastionCore
import BastionWording
import Foundation
import Testing

@Suite struct PresetTextTests {
    @Test func detailsSayLengthStrictnessAndFocus() {
        var preset = SessionPreset(name: "Work", listIDs: [UUID()], rules: [], duration: 90 * 60, strictness: .locked)
        #expect(PresetText.detail(of: preset) == "1 h 30 · Locked")
        preset.strictness = .normal
        preset.duration = 50 * 60
        #expect(PresetText.menuDetail(of: preset) == "50 min")
        preset.focusName = "Work"
        #expect(PresetText.menuDetail(of: preset) == "50 min · Work Focus")
    }

    @Test func theSessionKindNamesThePreset() {
        #expect(PresetText.sessionKind(presetName: "Work", strictness: .normal) == "Work")
        #expect(PresetText.sessionKind(presetName: "Deep work", strictness: .locked) == "Deep work · Locked")
        #expect(PresetText.sessionKind(presetName: nil, strictness: .normal) == "Focus session")
        #expect(PresetText.sessionKind(presetName: nil, strictness: .locked) == "Locked session")
        #expect(PresetText.reason(for: .invalidDuration) == "A session lasts from 1 minute to 24 hours.")
    }

    @Test func everyProblemHasAReason() {
        let problems: [SessionPresetProblem] = [
            .nameMissing, .nameTooLong, .nameTaken, .nothingToBlock, .tooManySites, .invalidDuration, .tooManyPresets,
            .focusNameTooLong,
        ]
        #expect(Set(problems.map(PresetText.reason(for:))).count == problems.count)
    }
}
