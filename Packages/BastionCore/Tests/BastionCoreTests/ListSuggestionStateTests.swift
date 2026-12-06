import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct ListSuggestionStateTests {
    private let catalog: StarterCatalog
    private let social = BlockList(id: UUID(), name: "social 2")
    private let video = BlockList(id: UUID(), name: "Video")
    private let reading = BlockList(id: UUID(), name: "Reading")

    private var lists: [BlockList] { [social, video, reading] }

    init() throws {
        catalog = StarterCatalog(starters: [
            StarterList(id: "social", name: "Social", sites: [StarterSite(domain: try Fixture.domain("x.com"))]),
            StarterList(id: "video", name: "Video", sites: [StarterSite(domain: try Fixture.domain("youtube.com"))]),
        ])
    }

    /// Gotcha: `#expect` cannot call a mutating method, so each call is made first.
    private func adopt(
        _ state: inout ListSuggestionState, _ lists: [BlockList], pending: [Change] = [], catalog: StarterCatalog? = nil
    ) -> Bool {
        state.adopt(lists: lists, pendingChanges: pending, catalog: catalog ?? self.catalog)
    }

    // MARK: - The one-time migration

    @Test func theMigrationGivesListsNamedLikeAStarterThatCategory() {
        var state = ListSuggestionState()
        let changed = adopt(&state, lists)
        #expect(changed)
        #expect(state.isMigrated)
        #expect(state.categoryID(of: social.id) == "social")
        #expect(state.categoryID(of: video.id) == "video")
        #expect(state.categoryID(of: reading.id) == nil)
    }

    @Test func theMigrationRunsOnceSoItNeverUndoesAHide() {
        var state = ListSuggestionState()
        _ = adopt(&state, lists)
        let hidden = state.setCategory(nil, for: video.id)
        #expect(hidden)
        let adoptedAgain = adopt(&state, lists)
        #expect(!adoptedAgain)
        #expect(state.categoryID(of: video.id) == nil)
        // A list made later keeps None too, whatever its name.
        let later = BlockList(id: UUID(), name: "Social 3")
        _ = adopt(&state, lists + [later])
        #expect(state.categoryID(of: later.id) == nil)
    }

    @Test func theMigrationKeepsACategoryAlreadyChosen() {
        var state = ListSuggestionState()
        _ = state.setCategory("social", for: video.id)
        _ = adopt(&state, lists)
        #expect(state.categoryID(of: video.id) == "social")
    }

    @Test func theMigrationWaitsForACatalog() {
        var state = ListSuggestionState()
        _ = adopt(&state, lists, catalog: StarterCatalog(starters: []))
        #expect(!state.isMigrated)
        _ = adopt(&state, lists)
        #expect(state.isMigrated)
        #expect(state.categoryID(of: video.id) == "video")
    }

    // MARK: - Removed sites

    @Test func aRemovalTheDaemonQueuedIsRecorded() throws {
        var state = ListSuggestionState(isMigrated: true)
        let removal = Change.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social.id))
        let fromAlwaysOn = Change.removeRule(rule: try Fixture.rule("reddit.com"), from: .alwaysOnList)
        let recorded = adopt(&state, lists, pending: [removal, fromAlwaysOn])
        #expect(recorded)
        #expect(state.removedDomains(of: social.id) == [try Fixture.domain("x.com")])
        let recordedAgain = adopt(&state, lists, pending: [removal])
        #expect(!recordedAgain)
        // Recorded for good: kept after the removal left the queue.
        _ = adopt(&state, lists)
        #expect(state.removedDomains(of: social.id) == [try Fixture.domain("x.com")])
    }

    @Test func aQueuedRemovalFromBeforeTheMigrationDoesNotCostTheListItsCategory() throws {
        var state = ListSuggestionState()
        let removal = Change.removeRule(rule: try Fixture.rule("x.com"), from: .list(listID: social.id))
        _ = adopt(&state, lists, pending: [removal])
        #expect(state.categoryID(of: social.id) == "social")
        #expect(state.removedDomains(of: social.id) == [try Fixture.domain("x.com")])
    }

    @Test func recordingARemovalTwiceChangesNothing() throws {
        var state = ListSuggestionState(isMigrated: true)
        let first = state.recordRemoval(of: try Fixture.domain("x.com"), from: social.id)
        let second = state.recordRemoval(of: try Fixture.domain("x.com"), from: social.id)
        #expect(first)
        #expect(!second)
    }

    // MARK: - Categories and lists that are gone

    @Test func choosingTheSameCategoryAgainChangesNothing() {
        var state = ListSuggestionState(isMigrated: true)
        // A list with no settings yet is recorded even as None.
        let noneFirst = state.setCategory(nil, for: reading.id)
        let noneAgain = state.setCategory(nil, for: reading.id)
        let videoFirst = state.setCategory("video", for: reading.id)
        let videoAgain = state.setCategory("video", for: reading.id)
        #expect(noneFirst)
        #expect(!noneAgain)
        #expect(videoFirst)
        #expect(!videoAgain)
    }

    @Test func theSettingsOfDeletedListsAreForgotten() {
        var state = ListSuggestionState()
        _ = adopt(&state, lists)
        let pruned = adopt(&state, [video])
        #expect(pruned)
        #expect(Set(state.settings.keys) == [video.id])
    }

    @Test func aPictureWithNoListsForgetsNothing() {
        var state = ListSuggestionState()
        _ = adopt(&state, lists)
        let pruned = adopt(&state, [])
        #expect(!pruned)
        #expect(state.categoryID(of: video.id) == "video")
    }
}
