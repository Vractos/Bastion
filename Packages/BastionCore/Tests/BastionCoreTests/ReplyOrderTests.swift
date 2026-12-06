import BastionCore
import Testing

@Suite struct ReplyOrderTests {
    /// Which of the replies with these request numbers, given in the order they arrive, are
    /// admitted. Gotcha: `#expect` cannot call a mutating method, hence the loop out here.
    private func admitted(_ numbers: [UInt64], by order: inout ReplyOrder) -> [Bool] {
        numbers.map { order.admits(NumberedReply(requestNumber: $0, reply: .malformedRequest)) }
    }

    @Test func admitsTheFirstReplyWhateverItsNumber() {
        var order = ReplyOrder()
        #expect(admitted([41], by: &order) == [true])
    }

    @Test func turnsAwayAReplyThatIsOlderThanOneAlreadyAdmitted() {
        // A poll sent before a change, whose answer arrives after the change's. The same
        // reply twice is not newer either.
        var order = ReplyOrder()
        #expect(admitted([0, 2, 1, 2, 3], by: &order) == [true, true, false, false, true])
    }

    @Test func aNewOrderStartsAgainForANewClient() {
        var order = ReplyOrder()
        #expect(admitted([9], by: &order) == [true])
        order = ReplyOrder()
        #expect(admitted([0], by: &order) == [true])
    }
}
