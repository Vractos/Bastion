import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Reading a `bastion://open` link. Any page can make one up, so everything but the exact
/// form is refused.
@Suite struct OpenLinkTests {
    private static let limit = "6F9619FF-8B86-D011-B42D-00C04FC964FF"
    private static let token = "0123456789abcdef0123456789abcdef"
    private static let query = "limit=\(limit)&token=\(token)"

    private func link(_ text: String) -> OpenLink? {
        URL(string: text).flatMap(OpenLink.init(url:))
    }

    @Test(arguments: [
        "bastion://open?\(query)",
        "BASTION://OPEN?\(query)",
        "bastion-dev://open/?\(query)",
        "Bastion-Dev://Open?token=\(token)&limit=\(limit)",
        "bastion://open?limit=\(limit.lowercased())&token=\(token)",
    ])
    func theExactFormIsAccepted(text: String) throws {
        let link = try #require(link(text))
        #expect(link.limitID == UUID(uuidString: OpenLinkTests.limit))
        #expect(link.token == OpenToken(text: OpenLinkTests.token))
    }

    @Test(arguments: [
        // Another scheme.
        "javascript:alert(1)//open?\(query)",
        "http://open?\(query)",
        "https://open/?\(query)",
        "file:///open?\(query)",
        "bastionx://open?\(query)",
        "bastion:open?\(query)",
        // Another host or a path.
        "bastion://close?\(query)",
        "bastion://open.example.org?\(query)",
        "bastion://?\(query)",
        "bastion://open/start?\(query)",
        "bastion://open//?\(query)",
        // A port, a user, a password or a fragment.
        "bastion://open:80?\(query)",
        "bastion://me@open?\(query)",
        "bastion://me:secret@open?\(query)",
        "bastion://open?\(query)#top",
        "bastion://open?\(query)#",
        // The query items.
        "bastion://open",
        "bastion://open?",
        "bastion://open?limit=\(limit)",
        "bastion://open?token=\(token)",
        "bastion://open?\(query)&limit=\(limit)",
        "bastion://open?\(query)&token=\(token)",
        "bastion://open?limit=\(limit)&limit=\(limit)",
        "bastion://open?\(query)&extra=1",
        "bastion://open?\(query)&",
        "bastion://open?Limit=\(limit)&Token=\(token)",
        // A bad limit or token.
        "bastion://open?limit=not-a-uuid&token=\(token)",
        "bastion://open?limit=&token=\(token)",
        "bastion://open?limit&token=\(token)",
        "bastion://open?limit=\(limit)&token=\(token.uppercased())",
        "bastion://open?limit=\(limit)&token=\(token.dropLast())",
        "bastion://open?limit=\(limit)&token=\(token)0",
        "bastion://open?limit=\(limit)&token=",
        "bastion://open?limit=\(limit)&token=\(token.dropLast())%20",
    ])
    func anythingElseIsRefused(text: String) {
        #expect(link(text) == nil, "\(text)")
    }

    @Test func theSchemesAreTheRegisteredOnes() {
        // Must match Support/Bastion-Info.plist.
        #expect(OpenLink.schemes == ["bastion", "bastion-dev"])
    }

    @Test func theShieldsLinkItemsReadBack() throws {
        // What ShieldQuery puts on an opens shield is what this reads.
        let limitID = UUID()
        var generator = SeededGenerator(seed: 9)
        let token = OpenToken.random(using: &generator)
        let opens = ShieldOpens(
            limitID: limitID, availability: .available, opensLeft: 2, count: 3, minutesEach: 10, gapMinutes: 30,
            token: token, linkScheme: "bastion-dev"
        )
        let items = ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: .opensLimit(limitID: limitID), countdownEnd: nil,
            clock: .twentyFourHour, scheduleName: nil, limitMinutes: nil, opens: opens, returnURL: "https://x.com/",
            appearance: ShieldAppearance(accent: .amber, message: nil), now: .now
        )
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        let scheme = try #require(values["scheme"])
        let limit = try #require(values[OpenLink.limitKey])
        let tokenText = try #require(values[OpenLink.tokenKey])
        let url = try #require(URL(string: "\(scheme)://\(OpenLink.host)?limit=\(limit)&token=\(tokenText)"))
        let link = try #require(OpenLink(url: url))
        #expect(link.limitID == limitID)
        #expect(link.token == token)
    }
}
