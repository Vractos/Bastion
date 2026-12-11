import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct SessionPresetBookTests {
    private let social = UUID()

    private func preset(
        _ name: String, id: UUID = UUID(), listIDs: Set<UUID>? = nil, rules: [DomainRule] = [],
        duration: TimeInterval = 50 * 60
    ) -> SessionPreset {
        SessionPreset(
            id: id, name: name, listIDs: listIDs ?? [social], rules: rules, duration: duration, strictness: .normal
        )
    }

    @Test func savesTrimmedAndReplacesByID() {
        var book = SessionPresetBook()
        let id = UUID()
        let first = book.save(preset("  Work ", id: id))
        #expect(first == nil)
        #expect(book.presets.map(\.name) == ["Work"])
        let second = book.save(preset("Deep work", id: id))
        #expect(second == nil)
        #expect(book.presets.map(\.name) == ["Deep work"])
    }

    @Test func trimsTheFocusNameAndDropsABlankOne() {
        var book = SessionPresetBook()
        var work = preset("Work")
        work.focusName = "  Work "
        book.save(work)
        #expect(book.presets.first?.focusName == "Work")
        work.focusName = "   "
        book.save(work)
        #expect(book.presets.first?.focusName == nil)
        work.focusName = String(repeating: "a", count: 121)
        #expect(book.problem(saving: work) == .focusNameTooLong)
    }

    @Test func refusesWhatCannotBeSaved() throws {
        var book = SessionPresetBook()
        book.save(preset("Work"))
        #expect(book.problem(saving: preset(" ")) == .nameMissing)
        #expect(book.problem(saving: preset(String(repeating: "a", count: 121))) == .nameTooLong)
        #expect(book.problem(saving: preset("work")) == .nameTaken)
        #expect(book.problem(saving: preset("W ork")) == .nameTaken, "spacing aside, like list names")
        #expect(book.problem(saving: preset("Study", listIDs: [])) == .nothingToBlock)
        #expect(book.problem(saving: preset("Study", duration: 30)) == .invalidDuration)
        let rules = try (0...PolicyLimits.maximumRulesPerChange).map { try Fixture.rule("site\($0).example.org") }
        #expect(book.problem(saving: preset("Study", rules: rules)) == .tooManySites)
    }

    @Test func keepsAtMostTheMaximum() {
        var book = SessionPresetBook()
        for index in 0..<SessionPresetBook.maximumPresets {
            let problem = book.save(preset("Preset \(index)"))
            #expect(problem == nil)
        }
        let problem = book.save(preset("One more"))
        #expect(problem == .tooManyPresets)
        let existing = book.presets[0]
        #expect(book.problem(saving: existing) == nil, "editing one that exists is still fine")
    }

    @Test func forgetsDeletedListsButKeepsThePreset() {
        var book = SessionPresetBook()
        book.save(preset("Work"))
        let changed = book.forgetLists(notIn: [])
        #expect(changed)
        #expect(book.presets.first?.listIDs == [])
        let changedAgain = book.forgetLists(notIn: [])
        #expect(changedAgain == false)
    }

    @Test func startsOnlyWithListsThatExist() throws {
        let list = try BlockList(id: UUID(), name: "Social", rules: [Fixture.rule("x.com")])
        let preset = preset("Work", listIDs: [list.id, UUID()])
        #expect(preset.startRequest(lists: [list]) == .startSessionWithSites(
            listIDs: [list.id], rules: [], duration: 50 * 60, strictness: .normal
        ))
        #expect(preset.blocksSomething(lists: [list]))
        #expect(preset.blocksSomething(lists: []) == false)
    }

    @Test func matchesTheSameChoiceInAnyOrder() throws {
        let rules = try [Fixture.rule("x.com"), Fixture.rule("reddit.com")]
        let preset = preset("Work", rules: rules)
        #expect(preset.matches(listIDs: [social], rules: rules.reversed(), duration: 50 * 60, strictness: .normal))
        #expect(!preset.matches(listIDs: [social], rules: rules, duration: 25 * 60, strictness: .normal))
        #expect(!preset.matches(listIDs: [social], rules: rules, duration: 50 * 60, strictness: .locked))
    }

    @Test func roundTripsThroughJSON() throws {
        var book = SessionPresetBook()
        book.save(SessionPreset(
            name: "Work", listIDs: [social], rules: [], duration: 90 * 60, strictness: .locked, focusName: "Work"
        ))
        let data = try BastionJSON.makeEncoder().encode(book)
        #expect(try BastionJSON.makeDecoder().decode(SessionPresetBook.self, from: data) == book)
    }
}
