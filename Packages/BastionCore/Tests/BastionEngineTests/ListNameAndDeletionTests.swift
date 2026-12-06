import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The daemon's side of the list name rule and of deleting a list: the same functions in
/// `BastionCore` the app words its hints and its delete alert from.
@Suite struct ListNameAndDeletionTests {
    private var scenario = Scenario()

    private var listNames: [String] { scenario.state.configuration.lists.map(\.name) }

    // MARK: - Names

    @Test(arguments: ["Social", "social", "  SOCIAL ", "So cial"])
    mutating func refusesANewListWithATakenName(name: String) throws {
        _ = try scenario.addList("Social")
        #expect(throws: PolicyError.nameTaken) { try scenario.submit(.addList(name: name)) }
        #expect(listNames == ["Social"])
    }

    @Test mutating func refusesRenamingToAnotherListsName() throws {
        _ = try scenario.addList("Social")
        let video = try scenario.addList("Video")
        #expect(throws: PolicyError.nameTaken) { try scenario.submit(.renameList(listID: video, name: "social")) }
        #expect(listNames == ["Social", "Video"])
    }

    @Test mutating func aListMayChangeTheLetterCaseOfItsOwnName() throws {
        let video = try scenario.addList("Video")
        try scenario.submit(.renameList(listID: video, name: "VIDEO"))
        #expect(listNames == ["VIDEO"])
        #expect(throws: PolicyError.nothingToChange) {
            try scenario.submit(.renameList(listID: video, name: " VIDEO "))
        }
    }

    @Test mutating func aNameIsFreeAgainOnceItsListIsGone() throws {
        let social = try scenario.addList("Social")
        try scenario.submit(.deleteList(listID: social))
        try scenario.submit(.addList(name: "Social"))
        #expect(listNames == ["Social"])
    }

    @Test mutating func aListWaitingToBeDeletedStillHoldsItsName() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(.deleteList(listID: social))
        #expect(throws: PolicyError.nameTaken) { try scenario.submit(.addList(name: "Social")) }
        try scenario.submit(
            .addList(name: PolicyLimits.availableListName(for: "Social", among: scenario.state.configuration.lists))
        )
        #expect(listNames == ["Social", "Social 2"])
    }

    /// A state saved before names had to be unique may hold two lists with one name. It
    /// still loads, a list keeps its own name as it is ("Nothing to change", not "taken"),
    /// and either can be given a free name.
    @Test mutating func aSavedStateWithTwoListsOfOneNameLoadsAndCanBeTidied() throws {
        _ = try scenario.addList("Social", sites: "x.com")
        let second = try scenario.addList("Video")
        var file = try #require(
            try JSONSerialization.jsonObject(with: try StateFile.encode(scenario.state)) as? [String: Any]
        )
        var state = try #require(file["state"] as? [String: Any])
        var configuration = try #require(state["configuration"] as? [String: Any])
        var lists = try #require(configuration["lists"] as? [[String: Any]])
        lists[1]["name"] = "social"
        configuration["lists"] = lists
        state["configuration"] = configuration
        file["state"] = state
        scenario.state = try StateFile.decode(try JSONSerialization.data(withJSONObject: file))
        #expect(listNames == ["Social", "social"])

        #expect(throws: PolicyError.nothingToChange) {
            try scenario.submit(.renameList(listID: second, name: " social "))
        }
        #expect(throws: PolicyError.nameTaken) { try scenario.submit(.renameList(listID: second, name: "SOCIAL")) }
        try scenario.submit(.renameList(listID: second, name: "Social 2"))
        #expect(listNames == ["Social", "Social 2"])
    }

    @Test mutating func emptyAndTooLongNamesAreStillInvalidNotTaken() throws {
        _ = try scenario.addList("Social")
        #expect(throws: PolicyError.invalidName) { try scenario.submit(.addList(name: " ")) }
        let tooLong = String(repeating: "a", count: PolicyLimits.maximumNameBytes + 1)
        #expect(throws: PolicyError.invalidName) { try scenario.submit(.addList(name: tooLong)) }
    }

    // MARK: - Deleting

    @Test mutating func theAlertsConsequencesAreWhatTheDeletionDoes() throws {
        let social = try scenario.addList("Social", sites: "x.com")
        let video = try scenario.addList("Video", sites: "youtube.com")
        let workHours = try scenario.addSchedule("Work hours", lists: [social], on: Weekday.workdays, from: 9, to: 18)
        let evenings = try scenario.addSchedule(
            "Evenings", lists: [social, video], on: Weekday.workdays, from: 19, to: 22
        )
        let listLimit = try scenario.addLimit("Social", list: social, minutes: 30)
        let siteLimit = try scenario.addLimit("X", site: "x.com", minutes: 10)

        let snapshot = scenario.snapshot
        let list = try #require(snapshot.lists.first { $0.id == social })
        let consequences = ListDeletionConsequences(
            deleting: list, schedules: snapshot.schedules, limits: snapshot.limits.map(\.limit)
        )
        #expect(consequences.waitsForCooldown)
        #expect(consequences.schedulesLosingList.map(\.id) == [workHours, evenings])
        #expect(consequences.schedulesLeftWithoutLists.map(\.id) == [workHours])
        #expect(consequences.deletedLimits.map(\.id) == [listLimit])

        try scenario.submit(.deleteList(listID: social))
        #expect(scenario.state.pendingChanges.count == 1)
        scenario.pass(PolicyLimits.defaultLooseningCooldown)

        let after = scenario.state.configuration
        #expect(after.lists.map(\.id) == [video])
        #expect(after.schedules.filter { $0.definition.listIDs.isEmpty }.map(\.id) == [workHours])
        #expect(after.schedules.first { $0.id == evenings }?.definition.listIDs == [video])
        #expect(after.limits.map(\.id) == [siteLimit])
    }

    @Test mutating func anEmptyListGoesAtOnceAsTheAlertSays() throws {
        let reading = try scenario.addList("Reading")
        let list = try #require(scenario.snapshot.lists.first { $0.id == reading })
        #expect(!ListDeletionConsequences(deleting: list, schedules: [], limits: []).waitsForCooldown)
        try scenario.submit(.deleteList(listID: reading))
        #expect(scenario.state.configuration.lists.isEmpty)
        #expect(scenario.state.pendingChanges.isEmpty)
    }
}
