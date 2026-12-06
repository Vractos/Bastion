import BastionCore
import BastionTestSupport
import Testing

@Suite struct DomainMatcherTests {
    @Test func domainOnlyCoversTheDomainAndItsWWWForm() throws {
        let matcher = DomainMatcher(rules: [try Fixture.rule("youtube.com", .domainOnly)])
        #expect(matcher.blocks(try Fixture.domain("youtube.com")))
        #expect(matcher.blocks(try Fixture.domain("www.youtube.com")))
        #expect(!matcher.blocks(try Fixture.domain("music.youtube.com")))
    }

    @Test func includingSubdomainsCoversEverythingUnderTheDomain() throws {
        let matcher = DomainMatcher(rules: [try Fixture.rule("reddit.com", .includingSubdomains)])
        #expect(matcher.blocks(try Fixture.domain("reddit.com")))
        #expect(matcher.blocks(try Fixture.domain("old.reddit.com")))
        #expect(matcher.blocks(try Fixture.domain("a.b.c.reddit.com")))
    }

    @Test func doesNotMatchLookalikesOrParents() throws {
        let matcher = DomainMatcher(rules: [try Fixture.rule("news.example.com", .includingSubdomains)])
        #expect(!matcher.blocks(try Fixture.domain("example.com")))
        #expect(!matcher.blocks(try Fixture.domain("notnews.example.com")))
        #expect(!matcher.blocks(try Fixture.domain("news.example.com.evil.org")))
    }

    @Test func aRuleMadeFromAWWWAddressCoversTheWholeSite() throws {
        let matcher = DomainMatcher(rules: [try Fixture.rule("www.youtube.com", .includingSubdomains)])
        #expect(matcher.blocks(try Fixture.domain("youtube.com")))
        #expect(matcher.blocks(try Fixture.domain("m.youtube.com")))
    }

    @Test func withoutRulesNothingIsBlocked() throws {
        #expect(!DomainMatcher(rules: []).blocks(try Fixture.domain("youtube.com")))
    }
}
