import BastionTestSupport
import BastionWording
import Testing

/// The one singular-or-plural rule, and the site counts built on it.
@Suite struct CountTextTests {
    @Test(arguments: [(0, "0 lists"), (1, "1 list"), (2, "2 lists"), (21, "21 lists")])
    func aCountTakesTheSingularOnlyForOne(count: Int, expected: String) {
        #expect(CountText.text(count, one: "list", other: "lists") == expected)
    }

    @Test func theFormAloneCanBeAWholeSentence() {
        #expect(CountText.form(1, one: "1 site has", other: "many share") == "1 site has")
        #expect(CountText.form(0, one: "1 site has", other: "none share") == "none share")
        #expect(CountText.form(2, one: "1 site has", other: "2 sites share") == "2 sites share")
    }

    @Test(arguments: [(0, "0 sites"), (1, "1 site"), (2, "2 sites")])
    func aSiteCount(count: Int, expected: String) {
        #expect(SiteCountText.text(count) == expected)
    }

    @Test func theAdultContentPresetIsNamedAfterTheCountOnlyWhenItIsOn() {
        #expect(SiteCountText.text(12, withAdultContent: true) == "12 sites + Adult content")
        #expect(SiteCountText.text(1, withAdultContent: true) == "1 site + Adult content")
        #expect(SiteCountText.text(12, withAdultContent: false) == "12 sites")
    }

    @Test func upToThreeSitesAreNamedThenTheRestCounted() throws {
        let rules = try ["youtube.com", "x.com", "reddit.com", "example.org"].map { try Fixture.rule($0) }
        #expect(SiteCountText.names(of: []) == "No sites")
        #expect(SiteCountText.names(of: Array(rules.prefix(3))) == "youtube.com, x.com, reddit.com")
        #expect(SiteCountText.names(of: rules) == "youtube.com, x.com and 2 more")
    }
}
