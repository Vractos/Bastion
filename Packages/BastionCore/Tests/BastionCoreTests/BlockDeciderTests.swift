import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct BlockDeciderTests {
    private let sessionID = UUID()
    private let listID = UUID()

    private var sessionReason: BlockReason { .session(sessionID: sessionID, listID: listID) }

    /// x.com is always on; x.com and reddit.com are in the session's list.
    private func activeBlocks(includesAdultPreset: Bool = false) throws -> ActiveBlocks {
        ActiveBlocks(
            sources: [
                .init(reason: sessionReason, rules: [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]),
                .init(reason: .alwaysOn, rules: [try Fixture.rule("x.com")]),
            ],
            includesAdultPreset: includesAdultPreset
        )
    }

    @Test func reportsWhyAHostIsBlocked() throws {
        let decider = BlockDecider(activeBlocks: try activeBlocks())
        #expect(decider.reason(for: try Fixture.domain("old.reddit.com")) == sessionReason)
        #expect(decider.reason(for: try Fixture.domain("example.com")) == nil)
    }

    @Test func aPermanentReasonWinsOverASession() throws {
        let preset = DomainMatcher(rules: [try Fixture.rule("reddit.com")])
        let decider = BlockDecider(activeBlocks: try activeBlocks(includesAdultPreset: true), adultPreset: preset)
        #expect(decider.reason(for: try Fixture.domain("x.com")) == .alwaysOn)
        #expect(decider.reason(for: try Fixture.domain("reddit.com")) == .adultPreset)
    }

    @Test func reportsADailyLimitThatIsUsedUpOrUnmeasured() throws {
        let usedUp = UUID()
        let unmeasured = UUID()
        let blocks = ActiveBlocks(
            sources: [
                .init(reason: .usageUnmeasured(limitID: unmeasured), rules: [try Fixture.rule("youtube.com")]),
                .init(reason: .dailyLimit(limitID: usedUp), rules: [try Fixture.rule("reddit.com", .domainOnly)]),
            ],
            includesAdultPreset: false
        )
        let decider = BlockDecider(activeBlocks: blocks)
        #expect(decider.reason(for: try Fixture.domain("reddit.com")) == .dailyLimit(limitID: usedUp))
        #expect(decider.reason(for: try Fixture.domain("old.reddit.com")) == nil)
        #expect(decider.reason(for: try Fixture.domain("m.youtube.com")) == .usageUnmeasured(limitID: unmeasured))
        #expect(blocks.hostsFileNames.map(\.name).sorted() == [
            "reddit.com", "www.reddit.com", "www.youtube.com", "youtube.com"
        ])
    }

    @Test func aPermanentReasonWinsOverADailyLimitAndASessionIsNamedBeforeIt() throws {
        let limit = BlockReason.dailyLimit(limitID: UUID())
        #expect(!limit.isPermanent)
        #expect(!BlockReason.usageUnmeasured(limitID: UUID()).isPermanent)

        let blocks = ActiveBlocks(
            sources: try activeBlocks().sources + [
                .init(
                    reason: limit,
                    rules: [try Fixture.rule("x.com"), try Fixture.rule("reddit.com"), try Fixture.rule("youtube.com")]
                ),
            ],
            includesAdultPreset: false
        )
        let decider = BlockDecider(activeBlocks: blocks)
        #expect(decider.reason(for: try Fixture.domain("x.com")) == .alwaysOn)
        #expect(decider.reason(for: try Fixture.domain("reddit.com")) == sessionReason)
        #expect(decider.reason(for: try Fixture.domain("youtube.com")) == limit)
    }

    @Test func aSiteOfASessionOrAScheduleIsTemporaryAndAPermanentReasonWinsOverIt() throws {
        let sessionSite = BlockReason.sessionSite(sessionID: sessionID)
        let scheduleSite = BlockReason.scheduleSite(scheduleID: UUID())
        #expect(!sessionSite.isPermanent)
        #expect(!scheduleSite.isPermanent)

        let blocks = ActiveBlocks(
            sources: [
                .init(reason: sessionSite, rules: [try Fixture.rule("x.com"), try Fixture.rule("youtube.com")]),
                .init(reason: scheduleSite, rules: [try Fixture.rule("x.com"), try Fixture.rule("example.org")]),
                .init(reason: .alwaysOn, rules: [try Fixture.rule("x.com")]),
            ],
            includesAdultPreset: false
        )
        let decider = BlockDecider(activeBlocks: blocks)
        #expect(decider.reason(for: try Fixture.domain("x.com")) == .alwaysOn)
        #expect(decider.reason(for: try Fixture.domain("m.youtube.com")) == sessionSite)
        #expect(decider.reason(for: try Fixture.domain("example.org")) == scheduleSite)
    }

    /// The opens limit is listed first on purpose: the decider names it last, whatever the order.
    @Test func anOpensLimitIsNamedOnlyWhenNothingElseBlocks() throws {
        let opens = BlockReason.opensLimit(limitID: UUID())
        let others: [(host: String, reason: BlockReason)] = [
            ("a.example.org", .dailyLimit(limitID: UUID())),
            ("b.example.org", .usageUnmeasured(limitID: UUID())),
            ("c.example.org", .session(sessionID: UUID(), listID: UUID())),
            ("d.example.org", .sessionSite(sessionID: UUID())),
            ("e.example.org", .schedule(scheduleID: UUID(), listID: UUID())),
            ("f.example.org", .scheduleSite(scheduleID: UUID())),
        ]
        let opensSource = ActiveBlocks.Source(
            reason: opens, rules: [try Fixture.rule("youtube.com"), try Fixture.rule("example.org")]
        )
        let otherSources = try others.map {
            ActiveBlocks.Source(reason: $0.reason, rules: [try Fixture.rule($0.host, .domainOnly)])
        }
        let blocks = ActiveBlocks(sources: [opensSource] + otherSources, includesAdultPreset: true)
        #expect(!opens.isPermanent)

        let decider = BlockDecider(activeBlocks: blocks)
        for other in others {
            #expect(decider.reason(for: try Fixture.domain(other.host)) == other.reason, "\(other.host)")
        }
        #expect(decider.reason(for: try Fixture.domain("youtube.com")) == opens)
        #expect(decider.reason(for: try Fixture.domain("example.org")) == opens)

        let preset = DomainMatcher(rules: [try Fixture.rule("youtube.com")])
        let withPreset = BlockDecider(activeBlocks: blocks, adultPreset: preset)
        #expect(withPreset.reason(for: try Fixture.domain("youtube.com")) == .adultPreset)
        #expect(withPreset.reason(for: try Fixture.domain("example.org")) == opens)
    }

    @Test func listsEveryReasonThatBlocksAHostInTheOrderOfReasonFor() throws {
        let opens = BlockReason.opensLimit(limitID: UUID())
        let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())
        let blocks = ActiveBlocks(
            sources: [
                .init(reason: opens, rules: [try Fixture.rule("x.com")]),
                .init(reason: unmeasured, rules: [try Fixture.rule("x.com")]),
                .init(reason: .alwaysOn, rules: [try Fixture.rule("x.com")]),
            ],
            includesAdultPreset: true
        )
        let preset = DomainMatcher(rules: [try Fixture.rule("x.com")])
        let decider = BlockDecider(activeBlocks: blocks, adultPreset: preset)
        let x = try Fixture.domain("x.com")
        #expect(decider.reasons(for: x) == [.alwaysOn, .adultPreset, unmeasured, opens])
        #expect(decider.reasons(for: x).first == decider.reason(for: x))
        #expect(decider.reasons(for: try Fixture.domain("example.org")).isEmpty)
    }

    @Test func ignoresThePresetWhileItIsSwitchedOff() throws {
        let preset = DomainMatcher(rules: [try Fixture.rule("example.net")])
        let off = BlockDecider(activeBlocks: try activeBlocks(includesAdultPreset: false), adultPreset: preset)
        let on = BlockDecider(activeBlocks: try activeBlocks(includesAdultPreset: true), adultPreset: preset)
        #expect(off.reason(for: try Fixture.domain("example.net")) == nil)
        #expect(on.reason(for: try Fixture.domain("example.net")) == .adultPreset)
    }

    @Test func neverBlocksPagesThatAreNotOnTheWeb() throws {
        // The way the tab watcher asks: through the host it watches.
        let decider = BlockDecider(activeBlocks: try activeBlocks())
        func reason(forPageURL pageURL: String) -> BlockReason? {
            WatchedHost(pageURL: pageURL).flatMap { decider.reason(for: $0.checked) }
        }
        #expect(reason(forPageURL: "https://x.com/home") == .alwaysOn)
        #expect(reason(forPageURL: "https://example.com/?next=x.com") == nil)
        #expect(reason(forPageURL: "file:///tmp/shield.html?domain=x.com") == nil)
        #expect(reason(forPageURL: "about:blank") == nil)
    }

    @Test func listsTheNamesForTheHostsFile() throws {
        let names = try activeBlocks().hostsFileNames.map(\.name).sorted()
        #expect(names == ["reddit.com", "www.reddit.com", "www.x.com", "x.com"])
    }
}
