import BastionCore
import Foundation
import Testing

@Suite struct ListNameTests {
    private let video = BlockList(id: UUID(), name: "Video")
    private let workHours = BlockList(id: UUID(), name: "Work hours")

    private var lists: [BlockList] { [video, workHours] }

    @Test func comparesNamesIgnoringLetterCaseAndSpaces() {
        let key = PolicyLimits.nameComparisonKey("Work hours")
        #expect(PolicyLimits.nameComparisonKey("work hours") == key)
        #expect(PolicyLimits.nameComparisonKey("  WORK\thours ") == key)
        #expect(PolicyLimits.nameComparisonKey("Workhours") == key)
        #expect(PolicyLimits.nameComparisonKey("Work hour") != key)
        #expect(PolicyLimits.nameComparisonKey("Ünïcode") == PolicyLimits.nameComparisonKey("üNÏCODE"))
    }

    @Test func refusesEmptyAndTooLongNamesLikeEveryOtherName() {
        #expect(PolicyLimits.listNameProblem(of: "   ", among: lists) == .missing)
        let tooLong = String(repeating: "a", count: PolicyLimits.maximumNameBytes + 1)
        #expect(PolicyLimits.listNameProblem(of: tooLong, among: lists) == .tooLong)
    }

    @Test func refusesANameAnotherListHas() {
        #expect(PolicyLimits.listNameProblem(of: "Video", among: lists) == .taken(listID: video.id))
        #expect(PolicyLimits.listNameProblem(of: " video ", among: lists) == .taken(listID: video.id))
        #expect(PolicyLimits.listNameProblem(of: "WORK HOURS", among: lists) == .taken(listID: workHours.id))
        #expect(PolicyLimits.listNameProblem(of: "Social", among: lists) == nil)
    }

    @Test func aListMayKeepItsOwnNameOrChangeItsLetterCase() {
        #expect(PolicyLimits.listNameProblem(of: "Video", among: lists, renaming: video.id) == nil)
        #expect(PolicyLimits.listNameProblem(of: "VIDEO", among: lists, renaming: video.id) == nil)
        #expect(
            PolicyLimits.listNameProblem(of: "Video", among: lists, renaming: workHours.id) == .taken(listID: video.id)
        )
    }

    @Test func aRenameToTheSameNameOnceTrimmedKeepsIt() {
        #expect(PolicyLimits.renameKeepsName(" Video\n", of: video))
        #expect(!PolicyLimits.renameKeepsName("VIDEO", of: video), "a new letter case is a new name")
        #expect(!PolicyLimits.renameKeepsName("Videos", of: video))
    }

    @Test func findsAListByItsName() {
        #expect(PolicyLimits.list(named: "video", in: lists) == video)
        #expect(PolicyLimits.list(named: "Workhours", in: lists) == workHours)
        #expect(PolicyLimits.list(named: "Social", in: lists) == nil)
    }

    @Test func findsTheListAnUnansweredAddListMade() {
        let before = Set(lists.map(\.id))
        let socialTwo = BlockList(id: UUID(), name: "Social 2")
        #expect(PolicyLimits.listCreated(named: "Social 2", in: lists + [socialTwo], notAmong: before) == socialTwo)
        // Not made yet, or a list that was already there before the attempt.
        #expect(PolicyLimits.listCreated(named: "Social 2", in: lists, notAmong: before) == nil)
        #expect(PolicyLimits.listCreated(named: "video", in: lists, notAmong: before) == nil)
    }

    @Test func aNewListGetsTheFirstFreeNumber() {
        let social = BlockList(id: UUID(), name: "Social")
        let socialTwo = BlockList(id: UUID(), name: "social 2")
        #expect(PolicyLimits.availableListName(for: "Social", among: []) == "Social")
        #expect(PolicyLimits.availableListName(for: " Social ", among: [video]) == "Social")
        #expect(PolicyLimits.availableListName(for: "Social", among: [social]) == "Social 2")
        #expect(PolicyLimits.availableListName(for: "Social", among: [social, socialTwo]) == "Social 3")
        #expect(PolicyLimits.availableListName(for: "Social", among: [socialTwo]) == "Social")
    }

    @Test func theNameOfferedIsAlwaysOneTheRuleAccepts() {
        var existing: [BlockList] = []
        for _ in 1...5 {
            let name = PolicyLimits.availableListName(for: "Social", among: existing)
            #expect(PolicyLimits.listNameProblem(of: name, among: existing) == nil)
            existing.append(BlockList(id: UUID(), name: name))
        }
        #expect(existing.map(\.name) == ["Social", "Social 2", "Social 3", "Social 4", "Social 5"])
    }
}
