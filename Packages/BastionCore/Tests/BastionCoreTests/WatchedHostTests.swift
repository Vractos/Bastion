import BastionCore
import BastionTestSupport
import Testing

@Suite struct WatchedHostTests {
    private func decider(_ scope: DomainRule.Scope) throws -> BlockDecider {
        BlockDecider(
            activeBlocks: ActiveBlocks(
                sources: [.init(reason: .alwaysOn, rules: [try Fixture.rule("example.com", scope)])],
                includesAdultPreset: false
            )
        )
    }

    @Test func aValidHostIsCheckedAndShownAsItIs() throws {
        let host = try #require(WatchedHost(pageURL: "https://old.reddit.com/r/swift"))
        #expect(host.checked == (try Fixture.domain("old.reddit.com")))
        #expect(host.shown == host.checked)
    }

    @Test(arguments: [
        "https://my_app.example.com/",
        "https://-a.example.com/page",
        "https://a-.example.com",
        "http://deep.my_app.example.com:8080/?q=1",
        "https://MY_APP.Example.COM/",
    ])
    func anInvalidHostIsCoveredByARuleOnItsParentThatIncludesSubdomains(pageURL: String) throws {
        let host = try #require(WatchedHost(pageURL: pageURL))
        #expect(host.shown == (try Fixture.domain("example.com")))
        #expect(try decider(.includingSubdomains).reason(for: host.checked) == .alwaysOn)
    }

    @Test func anInvalidHostIsNotCoveredByARuleOnItsParentAlone() throws {
        let host = try #require(WatchedHost(pageURL: "https://my_app.example.com/"))
        #expect(try decider(.domainOnly).reason(for: host.checked) == nil)
    }

    @Test func dropsOnlyAsManyLabelsAsNeeded() throws {
        let host = try #require(WatchedHost(pageURL: "https://a_b.news.example.com/"))
        #expect(host.shown == (try Fixture.domain("news.example.com")))
    }

    @Test(arguments: [
        "file:///tmp/my_app.example.com",
        "about:blank",
        "https://192.168.0.1/",
        "https://localhost:3000/",
        "https://exa_mple.com/",
        "https://[::1]/",
        "missing value",
        "",
    ])
    func nothingToCheckWithoutAValidParent(pageURL: String) {
        #expect(WatchedHost(pageURL: pageURL) == nil)
    }
}
