import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// How lists are named in sentences, and why a list name is refused.
@Suite struct ListTextTests {
    private let social = BlockList(id: UUID(), name: "Social")

    @Test func aListInASentence() {
        #expect(RuleLocation.alwaysOnList.nameInSentence(listName: nil) == "the Always-on list")
        #expect(RuleLocation.list(listID: social.id).nameInSentence(listName: "Social") == "Social")
        #expect(RuleLocation.list(listID: social.id).nameInSentence(listName: nil) == "a deleted list")
        #expect(RuleLocation.alwaysOnListName == "Always-on list")
    }

    @Test func whyANameIsRefused() {
        #expect(ListNameText.reason(for: .missing, lists: [social]) == "Give the list a name.")
        #expect(ListNameText.reason(for: .tooLong, lists: [social]) == "That name is too long.")
    }

    @Test func aTakenNameIsNamedAsTheOtherListWritesIt() {
        #expect(ListNameText.reason(for: .taken(listID: social.id), lists: [social])
            == "There’s already a list called Social.")
        #expect(ListNameText.reason(for: .taken(listID: UUID()), lists: [social])
            == "There’s already a list with that name.")
    }
}
