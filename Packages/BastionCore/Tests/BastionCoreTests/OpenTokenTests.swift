import BastionCore
import BastionTestSupport
import Testing

/// The one-time token an opens shield carries.
@Suite struct OpenTokenTests {
    @Test func aRandomTokenIs32LowercaseHexCharacters() throws {
        var generator = SeededGenerator(seed: 7)
        for _ in 0..<50 {
            let token = OpenToken.random(using: &generator)
            #expect(token.text.count == 32)
            #expect(token.text.allSatisfy { "0123456789abcdef".contains($0) })
            #expect(OpenToken(text: token.text) == token, "a drawn token reads back")
        }
    }

    @Test func tokensDifferAcrossDraws() {
        var generator = SeededGenerator(seed: 42)
        let tokens = (0..<100).map { _ in OpenToken.random(using: &generator) }
        #expect(Set(tokens).count == tokens.count)
    }

    @Test func theSameSeedDrawsTheSameTokens() {
        var first = SeededGenerator(seed: 1)
        var second = SeededGenerator(seed: 1)
        #expect(OpenToken.random(using: &first) == OpenToken.random(using: &second))
    }

    @Test func aValidTextIsAccepted() throws {
        let text = "0123456789abcdef0123456789abcdef"
        #expect(try #require(OpenToken(text: text)).text == text)
    }

    @Test(arguments: [
        "0123456789ABCDEF0123456789ABCDEF",
        "0123456789abcdef0123456789abcdeF",
        "0123456789abcdef0123456789abcde",
        "0123456789abcdef0123456789abcdef0",
        "0123456789abcdef0123456789abcdeg",
        "0123456789abcdef 123456789abcdef",
        "0123456789abcdef-123456789abcdef",
        "",
        "\u{FF10}123456789abcdef0123456789abcdef",
    ])
    func anythingElseIsRefused(text: String) {
        #expect(OpenToken(text: text) == nil)
    }
}
