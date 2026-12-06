import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Where the tab watcher sends one tab: nowhere, to the shield, or back from it.
@Suite struct TabDestinationTests {
    private let shieldPage = URL(fileURLWithPath: "/Applications/Bastion.app/Contents/Resources/shield.html")
    private let sessionReason = BlockReason.session(sessionID: UUID(), listID: UUID())
    private let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())

    /// x.com is always on, reddit.com is in a session, youtube.com is not measured.
    private func decider() throws -> BlockDecider {
        BlockDecider(
            activeBlocks: ActiveBlocks(
                sources: [
                    .init(reason: .alwaysOn, rules: [try Fixture.rule("x.com")]),
                    .init(reason: sessionReason, rules: [try Fixture.rule("reddit.com")]),
                    .init(reason: unmeasured, rules: [try Fixture.rule("youtube.com")]),
                ],
                includesAdultPreset: false
            )
        )
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A tab showing the shield of `page`, which says `reason` (a value of the page's `reason`
    /// item).
    private func shieldTab(of page: String, reason: String = "alwaysOn") -> String {
        let encoded = page.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? page
        return "\(shieldPage.absoluteString)?domain=example&reason=\(reason)&url=\(encoded)"
    }

    /// A tab showing exactly the shield `items` describe.
    private func shieldTab(_ items: [URLQueryItem]) -> String {
        "\(shieldPage.absoluteString)?\(ShieldQuery.percentEncoded(items))"
    }

    /// How the app builds a shield's query now, with `opens` for an opens shield.
    private func shieldItems(opens: ShieldOpens? = nil) -> (WatchedHost, BlockReason, String) -> [URLQueryItem] {
        { [now] host, reason, returnURL in
            ShieldQuery.items(
                host: host.shown, reason: reason, countdownEnd: now.addingTimeInterval(600), clock: .twentyFourHour,
                scheduleName: nil, limitMinutes: nil, opens: opens, returnURL: returnURL,
                appearance: ShieldAppearance(accent: .amber, message: nil), now: now
            )
        }
    }

    private func destination(
        of pageURL: String, withoutTheShieldPage: Bool = false,
        leavingOpenOnTheWayIn wayIn: (BlockReason) -> Bool = { _ in false },
        leavingOpenOnTheWayBack wayBack: (BlockReason) -> Bool = { _ in false }
    ) throws -> TabDestination {
        TabDestination(
            of: pageURL, shieldPage: withoutTheShieldPage ? nil : self.shieldPage, decider: try decider(),
            leavesOpenOnTheWayIn: wayIn, leavesOpenOnTheWayBack: wayBack, shieldItems: shieldItems()
        )
    }

    private func destination(
        of pageURL: String, decider: BlockDecider, opens: ShieldOpens? = nil,
        leavingOpenOnTheWayIn wayIn: (BlockReason) -> Bool = { _ in false },
        leavingOpenOnTheWayBack wayBack: (BlockReason) -> Bool = { _ in false }
    ) -> TabDestination {
        TabDestination(
            of: pageURL, shieldPage: shieldPage, decider: decider, leavesOpenOnTheWayIn: wayIn,
            leavesOpenOnTheWayBack: wayBack, shieldItems: shieldItems(opens: opens)
        )
    }

    private func opens(
        _ limitID: UUID, _ availability: OpenAvailability, left: Int = 2, token: OpenToken? = nil
    ) -> ShieldOpens {
        ShieldOpens(
            limitID: limitID, availability: availability, opensLeft: left, count: 3, minutesEach: 10, gapMinutes: 45,
            token: token, linkScheme: "bastion-dev"
        )
    }

    private func token(_ digit: Character) throws -> OpenToken {
        try #require(OpenToken(text: String(repeating: digit, count: 32)))
    }

    private func blocks(_ sources: [(BlockReason, String)]) throws -> BlockDecider {
        BlockDecider(
            activeBlocks: ActiveBlocks(
                sources: try sources.map { .init(reason: $0.0, rules: [try Fixture.rule($0.1)]) },
                includesAdultPreset: false
            )
        )
    }

    @Test func anOpenPageStays() throws {
        #expect(try destination(of: "https://example.org/") == .stays)
    }

    @Test func somethingThatIsNotAWebPageStays() throws {
        #expect(try destination(of: "about:blank") == .stays)
        #expect(try destination(of: "file:///Users/someone/x.com.html") == .stays)
    }

    @Test func aBlockedPageGoesToTheShieldWithItsHostAndReason() throws {
        let host = try #require(WatchedHost(pageURL: "https://old.reddit.com/r/swift"))
        #expect(try destination(of: "https://old.reddit.com/r/swift") == .shield(host: host, reason: sessionReason))
    }

    @Test func anInvalidHostUnderABlockedSiteGoesToTheShieldNamingTheSite() throws {
        let result = try destination(of: "https://my_app.x.com/")
        guard case .shield(let host, let reason) = result else {
            Issue.record("Expected the shield, got \(result)")
            return
        }
        #expect(host.shown == (try Fixture.domain("x.com")))
        #expect(reason == .alwaysOn)
    }

    @Test func theWayInsLeniencyIsAskedWithTheReasonAndCanLeaveAPageOpen() throws {
        var asked: [BlockReason] = []
        let result = try destination(of: "https://m.youtube.com/") { reason in
            asked.append(reason)
            return reason == unmeasured
        }
        #expect(result == .stays)
        #expect(asked == [unmeasured])
    }

    @Test func theWayInsLeniencyIsNotAskedAboutAnOpenPage() throws {
        var wasAsked = false
        _ = try destination(of: "https://example.org/") { _ in
            wasAsked = true
            return false
        }
        #expect(!wasAsked)
    }

    @Test func aShieldOfAPageThatIsOpenNowGoesBack() throws {
        let page = "https://example.org/a?b=1+2"
        #expect(try destination(of: shieldTab(of: page)) == .back(to: try #require(URL(string: page))))
    }

    @Test func aShieldOfAPageThatIsStillBlockedStays() throws {
        #expect(try destination(of: shieldTab(of: "https://x.com/home")) == .stays)
        #expect(try destination(of: shieldTab(of: "https://reddit.com/", reason: "session")) == .stays)
    }

    @Test func theWayBackHasItsOwnLeniency() throws {
        let page = "https://youtube.com/watch"
        var wasTheWayInAsked = false
        let result = try destination(
            of: shieldTab(of: page),
            leavingOpenOnTheWayIn: { _ in
                wasTheWayInAsked = true
                return true
            },
            leavingOpenOnTheWayBack: { $0 == unmeasured }
        )
        #expect(result == .back(to: try #require(URL(string: page))))
        #expect(!wasTheWayInAsked)
    }

    @Test func theWayInsLeniencyNeverSendsAShieldBack() throws {
        // A page the way in leaves open in this pass, but whose shield is already up, keeps
        // its shield: the way back is the stricter of the two.
        let tab = shieldTab(of: "https://youtube.com/watch", reason: "usageUnmeasured")
        let result = try destination(of: tab, leavingOpenOnTheWayIn: { _ in true })
        #expect(result == .stays)
    }

    @Test func aShieldWithNoWebAddressToGoBackToStays() throws {
        #expect(try destination(of: shieldTab(of: "javascript:alert(1)")) == .stays)
        #expect(try destination(of: "\(shieldPage.absoluteString)?domain=x.com&reason=alwaysOn") == .stays)
    }

    @Test func anOpensShieldStaysWhileTheOpensLimitBlocksItsHostAndGoesBackOnceAnOpenStarted() throws {
        let page = "https://x.com/home"
        let limitID = UUID()
        let opensLimit = BlockReason.opensLimit(limitID: limitID)
        let ready = opens(limitID, .available, token: try token("a"))
        let blocked = try blocks([(opensLimit, "x.com")])
        let host = try #require(WatchedHost(pageURL: page))
        let tab = shieldTab(shieldItems(opens: ready)(host, opensLimit, page))
        #expect(destination(of: tab, decider: blocked, opens: ready) == .stays)
        // An open started: the daemon no longer sends the opens limit's block.
        let opened = BlockDecider(activeBlocks: ActiveBlocks(sources: [], includesAdultPreset: false))
        #expect(destination(of: tab, decider: opened, opens: ready) == .back(to: try #require(URL(string: page))))
    }

    // MARK: - A lenient reason never hides one that stays

    @Test func usageNotMeasuredRightNowNeverHidesAnOpensLimitOnTheWayIn() throws {
        let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())
        let opensLimit = BlockReason.opensLimit(limitID: UUID())
        let decider = try blocks([(unmeasured, "x.com"), (opensLimit, "x.com")])
        let page = "https://x.com/home"
        let host = try #require(WatchedHost(pageURL: page))
        let result = destination(of: page, decider: decider, leavingOpenOnTheWayIn: { $0 == unmeasured })
        #expect(result == .shield(host: host, reason: opensLimit))
        // Without the opens limit the same leniency leaves the page open.
        let alone = try blocks([(unmeasured, "x.com")])
        #expect(destination(of: page, decider: alone, leavingOpenOnTheWayIn: { $0 == unmeasured }) == .stays)
    }

    @Test func usageNotMeasuredRightNowNeverSendsAnOpensShieldBack() throws {
        let limitID = UUID()
        let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())
        let opensLimit = BlockReason.opensLimit(limitID: limitID)
        let decider = try blocks([(unmeasured, "x.com"), (opensLimit, "x.com")])
        let page = "https://x.com/home"
        let host = try #require(WatchedHost(pageURL: page))
        let elsewhere = opens(limitID, .blockedElsewhere)
        let tab = shieldTab(shieldItems(opens: elsewhere)(host, opensLimit, page))
        let result = destination(
            of: tab, decider: decider, opens: elsewhere, leavingOpenOnTheWayIn: { $0 == unmeasured },
            leavingOpenOnTheWayBack: { $0 == unmeasured }
        )
        #expect(result == .stays)
    }

    // MARK: - A shield that says something else now

    @Test func aSessionShieldWhoseSessionEndedGoesToTheOpensShieldOfTheLimitThatStillBlocks() throws {
        let page = "https://x.com/home"
        let host = try #require(WatchedHost(pageURL: page))
        let limitID = UUID()
        let opensLimit = BlockReason.opensLimit(limitID: limitID)
        let ready = opens(limitID, .available, token: try token("a"))
        let tab = shieldTab(of: page, reason: "session")
        // While the session runs too, its shield stays.
        let both = try blocks([(sessionReason, "x.com"), (opensLimit, "x.com")])
        #expect(destination(of: tab, decider: both, opens: ready) == .stays)
        let opensOnly = try blocks([(opensLimit, "x.com")])
        #expect(
            destination(of: tab, decider: opensOnly, opens: ready)
                == .reshield(host: host, reason: opensLimit, returnURL: page)
        )
    }

    @Test func aSessionShieldThatReadsAlwaysBlockedForTheLastMomentStays() throws {
        // The session's end has passed but the daemon has not lifted it yet: a shield built
        // then says "always blocked", and is not reloaded for that.
        let tab = shieldTab(of: "https://reddit.com/", reason: "alwaysOn")
        #expect(try destination(of: tab) == .stays)
    }

    @Test func aUsedUpOpensShieldIsRebuiltOnceTheOpensCameBack() throws {
        let page = "https://x.com/home"
        let host = try #require(WatchedHost(pageURL: page))
        let limitID = UUID()
        let opensLimit = BlockReason.opensLimit(limitID: limitID)
        let decider = try blocks([(opensLimit, "x.com")])
        let used = opens(limitID, .noneLeft, left: 0, token: try token("a"))
        let tab = shieldTab(shieldItems(opens: used)(host, opensLimit, page))
        #expect(destination(of: tab, decider: decider, opens: used) == .stays)
        let afterMidnight = opens(limitID, .available, left: 3, token: try token("a"))
        #expect(
            destination(of: tab, decider: decider, opens: afterMidnight)
                == .reshield(host: host, reason: opensLimit, returnURL: page)
        )
    }

    @Test func anOpensShieldWithATokenThatIsGoneIsRebuilt() throws {
        let page = "https://x.com/home"
        let host = try #require(WatchedHost(pageURL: page))
        let limitID = UUID()
        let opensLimit = BlockReason.opensLimit(limitID: limitID)
        let decider = try blocks([(opensLimit, "x.com")])
        let before = opens(limitID, .available, token: try token("a"))
        let tab = shieldTab(shieldItems(opens: before)(host, opensLimit, page))
        let afterARestart = opens(limitID, .available, token: try token("b"))
        #expect(
            destination(of: tab, decider: decider, opens: afterARestart)
                == .reshield(host: host, reason: opensLimit, returnURL: page)
        )
    }

    @Test func aRebuiltShieldStaysOnTheNextPass() throws {
        let page = "https://x.com/home"
        let host = try #require(WatchedHost(pageURL: page))
        let limitID = UUID()
        let opensLimit = BlockReason.opensLimit(limitID: limitID)
        let decider = try blocks([(opensLimit, "x.com")])
        let ready = opens(limitID, .available, token: try token("a"))
        // What the watcher puts in the tab, accent and message included, read back.
        let message: ShieldMessage = try #require(ShieldMessage("Later."))
        let built = ShieldQuery.items(
            host: host.shown, reason: opensLimit, countdownEnd: nil, clock: .twelveHour, scheduleName: nil,
            limitMinutes: nil, opens: ready, returnURL: page,
            appearance: ShieldAppearance(accent: .rose, message: message), now: now
        )
        #expect(destination(of: shieldTab(built), decider: decider, opens: ready) == .stays)
    }

    @Test func aShieldIsRebuiltForTheReasonThatKeepsItUpWhenTheWayInLeavesEveryReasonOpen() throws {
        let page = "https://youtube.com/watch"
        let host = try #require(WatchedHost(pageURL: page))
        let result = try destination(of: shieldTab(of: page, reason: "session"), leavingOpenOnTheWayIn: { _ in true })
        #expect(result == .reshield(host: host, reason: unmeasured, returnURL: page))
    }

    @Test func withoutTheShieldPageNoTabIsSentBackAndBlockedPagesStillGoToTheShield() throws {
        #expect(try destination(of: shieldTab(of: "https://example.org/"), withoutTheShieldPage: true) == .stays)
        let result = try destination(of: "https://x.com/", withoutTheShieldPage: true)
        guard case .shield = result else {
            Issue.record("Expected the shield, got \(result)")
            return
        }
    }
}
