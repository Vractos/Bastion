import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct DomainRuleTests {
    @Test func aRuleNeverKeepsALeadingWWW() throws {
        let pasted = try #require(Domain(userInput: "https://www.youtube.com/watch?v=1"))
        let rule = DomainRule(domain: pasted, scope: .includingSubdomains)
        #expect(rule.domain.name == "youtube.com")
        #expect(rule == (try Fixture.rule("youtube.com")))
    }

    @Test func aRuleLoadedFromJSONIsNormalisedToo() throws {
        let saved = Data(#"{"domain":"www.youtube.com","scope":"domainOnly"}"#.utf8)
        let rule = try BastionJSON.makeDecoder().decode(DomainRule.self, from: saved)
        #expect(rule == (try Fixture.rule("youtube.com", .domainOnly)))
    }

    @Test func normalisingARuleTwiceChangesNothing() throws {
        // If one pass left something to strip, a rule would change when saved and loaded.
        let rule = try Fixture.rule("www.www.x.com")
        #expect(rule.domain.name == "x.com")
        #expect(try Fixture.roundTripped(rule) == rule)
        #expect(try Fixture.rule("www.www.com").domain.name == "www.com")
    }

    @Test func putsTheSiteAndItsWWWFormIntoTheHostsFile() throws {
        #expect(try Fixture.rule("x.com").hostsFileNames.map(\.name) == ["x.com", "www.x.com"])
    }

    @Test func roundTripsThroughJSON() throws {
        let rule = try Fixture.rule("reddit.com", .domainOnly)
        #expect(try Fixture.json(rule) == #"{"domain":"reddit.com","scope":"domainOnly"}"#)
        #expect(try Fixture.roundTripped(rule) == rule)
    }

    @Test func distinctKeepsTheFirstOfEachInOrder() throws {
        let x = try Fixture.rule("x.com")
        let reddit = try Fixture.rule("reddit.com")
        let example = try Fixture.rule("example.org")
        #expect(DomainRule.distinct([x, reddit, x, example, reddit]) == [x, reddit, example])
        #expect(DomainRule.distinct([try Fixture.rule("www.x.com"), x]) == [x], "normalised before compared")
        #expect(DomainRule.distinct([]).isEmpty)
    }

    @Test func distinctTellsScopesApart() throws {
        let wide = try Fixture.rule("x.com", .includingSubdomains)
        let narrow = try Fixture.rule("x.com", .domainOnly)
        #expect(DomainRule.distinct([wide, narrow, wide]) == [wide, narrow])
    }
}
