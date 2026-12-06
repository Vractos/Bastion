import BastionCore
import Foundation
import Testing

/// The sentence at the foot of the shield: cleaned to one line of plain text, and capped.
@Suite struct ShieldMessageTests {
    @Test(arguments: ["", " ", "   \t ", "\n\n", "\u{2028}\u{2029}", "\u{00A0}\u{3000}", "\u{202E}\u{2066}"])
    func nothingToShowIsNoMessage(raw: String) {
        #expect(ShieldMessage(raw) == nil)
    }

    @Test func aPresetIsKeptAsItIs() throws {
        let message = try #require(ShieldMessage("Not now. You chose this earlier."))
        #expect(message.text == "Not now. You chose this earlier.")
    }

    @Test func breaksAndControlsBecomeOneSpaceAndTheEndsAreTrimmed() throws {
        let message = try #require(ShieldMessage("  Not now.\r\nLater\u{2028}then\u{2029}\u{0007}maybe.\t "))
        #expect(message.text == "Not now. Later then maybe.")
    }

    @Test func directionControlsAreRemovedButMarksStay() throws {
        let message = try #require(ShieldMessage("ab\u{202E}cd\u{2067}ef\u{2069}\u{200F}gh"))
        #expect(message.text == "abcdef\u{200F}gh")
    }

    @Test func theCapCountsCharactersAsAPersonSeesThem() throws {
        // Each of these is one character made of several scalars or UTF-16 units.
        for character in ["\u{1F600}", "\u{4E2D}", "e\u{301}", "\u{1F1E7}\u{1F1F7}", "\u{1F469}\u{200D}\u{1F4BB}"] {
            let text = String(repeating: character, count: ShieldMessage.maximumLength)
            #expect(ShieldMessage(text)?.text == text, "\(character) × 120 fits")
            #expect(ShieldMessage(text + character)?.text == text, "the 121st is cut")
        }
    }

    @Test func aLongMessageIsCutAtTheCap() throws {
        let long = String(repeating: "abcd", count: 40)
        let message = try #require(ShieldMessage(long))
        #expect(message.text.count == ShieldMessage.maximumLength)
        #expect(long.hasPrefix(message.text))
    }

    @Test func aCutJustAfterASpaceLeavesNoSpaceAtTheEnd() throws {
        let text = String(repeating: "a", count: ShieldMessage.maximumLength - 1) + " and more"
        let message = try #require(ShieldMessage(text))
        #expect(message.text == String(repeating: "a", count: ShieldMessage.maximumLength - 1))
    }

    @Test func combiningMarksCannotMakeTheTextHuge() throws {
        // One character carrying 1,000 marks would pass a character count of 1.
        let heavy = "a" + String(repeating: "\u{301}", count: 1_000)
        #expect(ShieldMessage(heavy) == nil, "a character larger than the whole cap is left out")

        let text = "Fine " + heavy
        #expect(ShieldMessage(text)?.text == "Fine")

        let marked = String(repeating: "e\u{301}\u{302}\u{303}\u{304}\u{305}", count: 100)
        let message = try #require(ShieldMessage(marked))
        #expect(message.text.unicodeScalars.count <= ShieldMessage.maximumScalars)
        #expect(message.text.count == ShieldMessage.maximumScalars / 6)
    }

    @Test func typingIsCutAtTheCapAndOtherwiseLeftAlone() {
        #expect(ShieldMessage.limited("Not now ") == "Not now ", "a space typed before the next word stays")
        #expect(ShieldMessage.limited("two\nlines") == "two\nlines")
        let long = String(repeating: "\u{1F600}", count: 130)
        #expect(ShieldMessage.limited(long) == String(repeating: "\u{1F600}", count: ShieldMessage.maximumLength))
        let heavy = String(repeating: "e\u{301}\u{302}\u{303}\u{304}\u{305}", count: 100)
        #expect(ShieldMessage.limited(heavy).unicodeScalars.count <= ShieldMessage.maximumScalars)
    }
}
