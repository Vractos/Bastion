import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Reading the way back out of a shield page from a tab's address.
@Suite struct ShieldReturnTests {
    private let shield = URL(fileURLWithPath: "/Applications/Bastion.app/Contents/Resources/shield.html")

    private func tab(_ query: String) -> String {
        "file:///Applications/Bastion.app/Contents/Resources/shield.html?\(query)"
    }

    @Test func aShieldWithAWayBackGivesItsAddress() {
        let address = ShieldReturn.address(
            in: tab("domain=x.com&reason=dailyLimit&url=https%3A%2F%2Fx.com%2Fhome%3Fq%3Da%2Bb"), shieldPage: shield
        )
        #expect(address == "https://x.com/home?q=a+b")
    }

    @Test(
        arguments: [nil, "Not now. You chose this earlier.", #"Back at 5 & url=https://example.org/?a=1+2#top "100%""#]
    )
    func theAddressRoundTripsThroughTheQueryTheWatcherBuilds(message: String?) throws {
        let page = "https://x.com/search?q=a+b&f=live"
        let items = ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: .usageUnmeasured(limitID: UUID()), countdownEnd: nil,
            clock: .twelveHour, scheduleName: nil, limitMinutes: nil, returnURL: page,
            appearance: ShieldAppearance(accent: .violet, message: message.flatMap(ShieldMessage.init)), now: .now
        )
        // A message that looks like a query of its own must not be taken for the way back.
        #expect(ShieldReturn.address(in: tab(ShieldQuery.percentEncoded(items)), shieldPage: shield) == page)
    }

    @Test func theAddressRoundTripsPastTheClockOfACountdown() throws {
        let page = "https://x.com/search?q=a+b&clock=12"
        let items = ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: .session(sessionID: UUID(), listID: UUID()),
            countdownEnd: Date.now.addingTimeInterval(600), clock: .twelveHour, scheduleName: nil, limitMinutes: nil,
            returnURL: page, appearance: ShieldAppearance(accent: .amber, message: nil), now: .now
        )
        #expect(ShieldReturn.address(in: tab(ShieldQuery.percentEncoded(items)), shieldPage: shield) == page)
    }

    @Test func aPermanentShieldHasNoWayBack() {
        #expect(ShieldReturn.address(in: tab("domain=x.com&reason=alwaysOn"), shieldPage: shield) == nil)
    }

    @Test func onlyAWebAddressIsEverHandedBack() {
        #expect(ShieldReturn.address(in: tab("url=javascript%3Aalert(1)"), shieldPage: shield) == nil)
        #expect(ShieldReturn.address(in: tab("url=file%3A%2F%2F%2Fetc%2Fhosts"), shieldPage: shield) == nil)
        #expect(ShieldReturn.address(in: tab("url=x.com"), shieldPage: shield) == nil)
    }

    @Test func anyOtherPageIsNotAShield() {
        #expect(ShieldReturn.address(in: "https://x.com/?url=https%3A%2F%2Fx.com", shieldPage: shield) == nil)
        #expect(ShieldReturn.address(in: "file:///tmp/shield.html?url=https%3A%2F%2Fx.com", shieldPage: shield) == nil)
    }
}
