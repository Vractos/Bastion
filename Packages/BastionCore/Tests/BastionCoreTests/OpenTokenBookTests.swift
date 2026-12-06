import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// The app's one-time tokens for opens shields.
@Suite struct OpenTokenBookTests {
    private let limitID = UUID()
    private let otherLimitID = UUID()

    private func link(_ limitID: UUID, _ token: OpenToken) throws -> OpenLink {
        let url = try #require(
            URL(string: "bastion://open?limit=\(limitID.uuidString)&token=\(token.text)")
        )
        return try #require(OpenLink(url: url))
    }

    @Test func everyShieldOfALimitCarriesTheSameTokenUntilAnOpenIsAccepted() {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let first = book.token(for: limitID, using: &generator)
        #expect(book.token(for: limitID, using: &generator) == first)
        #expect(book.token(for: otherLimitID, using: &generator) != first, "each limit has its own")
    }

    @Test func theRightTokenStartsOnceWhileTheStartIsInFlight() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let token = book.token(for: limitID, using: &generator)
        #expect(book.claim(try link(limitID, token)) == .start(limitID: limitID))
        #expect(book.claim(try link(limitID, token)) == .alreadyStarting)
    }

    @Test func aRefusalLeavesTheTokenValid() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let token = book.token(for: limitID, using: &generator)
        #expect(book.claim(try link(limitID, token)) == .start(limitID: limitID))
        book.finish(limitID, accepted: false)
        #expect(book.token(for: limitID, using: &generator) == token)
        #expect(book.claim(try link(limitID, token)) == .start(limitID: limitID))
    }

    @Test func anAcceptedOpenSpendsTheToken() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let token = book.token(for: limitID, using: &generator)
        #expect(book.claim(try link(limitID, token)) == .start(limitID: limitID))
        book.finish(limitID, accepted: true)
        #expect(book.claim(try link(limitID, token)) == .unknownToken)
        let next = book.token(for: limitID, using: &generator)
        #expect(next != token, "the next shield gets a new one")
        #expect(book.claim(try link(limitID, next)) == .start(limitID: limitID))
    }

    @Test func aTokenOnlyStartsItsOwnLimit() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let token = book.token(for: limitID, using: &generator)
        _ = book.token(for: otherLimitID, using: &generator)
        #expect(book.claim(try link(otherLimitID, token)) == .unknownToken)
    }

    @Test func aLinkMadeUpOrFromBeforeARestartIsUnknown() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let madeUp = OpenToken.random(using: &generator)
        #expect(book.claim(try link(limitID, madeUp)) == .unknownToken, "no token given out yet")
        _ = book.token(for: limitID, using: &generator)
        #expect(book.claim(try link(limitID, madeUp)) == .unknownToken, "not the current one")
    }

    @Test func keepOnlyForgetsTheOtherLimits() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let kept = book.token(for: limitID, using: &generator)
        let forgotten = book.token(for: otherLimitID, using: &generator)
        book.keepOnly([limitID])
        #expect(book.claim(try link(otherLimitID, forgotten)) == .unknownToken)
        #expect(book.token(for: otherLimitID, using: &generator) != forgotten, "a new one is minted")
        #expect(book.claim(try link(limitID, kept)) == .start(limitID: limitID))
    }

    @Test func keepOnlyAlsoForgetsAStartInFlight() throws {
        var book = OpenTokenBook()
        var generator = SeededGenerator(seed: 3)
        let token = book.token(for: limitID, using: &generator)
        #expect(book.claim(try link(limitID, token)) == .start(limitID: limitID))
        book.keepOnly([])
        let next = book.token(for: limitID, using: &generator)
        #expect(book.claim(try link(limitID, next)) == .start(limitID: limitID))
    }
}
