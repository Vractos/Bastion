import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// What the shield page is told, case by case, and how it is put in its address.
@Suite struct ShieldQueryTests {
    // MARK: - items

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let page = "https://x.com/home"

    private static let plain = ShieldAppearance(accent: .amber, message: nil)

    private func queryItems(
        _ reason: BlockReason, end: Date?, clock: ShieldClock = .twentyFourHour, scheduleName: String? = nil,
        limitMinutes: Int? = nil, appearance: ShieldAppearance = plain
    ) throws -> [URLQueryItem] {
        ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: reason, countdownEnd: end, clock: clock,
            scheduleName: scheduleName, limitMinutes: limitMinutes, returnURL: page, appearance: appearance, now: now
        )
    }

    private func items(
        _ reason: BlockReason, end: Date?, clock: ShieldClock = .twentyFourHour, scheduleName: String? = nil,
        limitMinutes: Int? = nil, appearance: ShieldAppearance = plain
    ) throws -> [String: String] {
        let items = try queryItems(
            reason, end: end, clock: clock, scheduleName: scheduleName, limitMinutes: limitMinutes,
            appearance: appearance
        )
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    /// Every kind of shield: the eight reasons, and a session and a session's own site whose
    /// end has passed.
    private var everyShield: [(reason: BlockReason, end: Date?)] {
        [
            (.alwaysOn, nil),
            (.adultPreset, nil),
            (session, now.addingTimeInterval(600)),
            (session, now),
            (schedule, now.addingTimeInterval(600)),
            (sessionSite, now.addingTimeInterval(600)),
            (sessionSite, now),
            (scheduleSite, now.addingTimeInterval(600)),
            (.dailyLimit(limitID: UUID()), nil),
            (.usageUnmeasured(limitID: UUID()), nil),
        ]
    }

    private func message(_ text: String) throws -> ShieldMessage {
        try #require(ShieldMessage(text))
    }

    private var session: BlockReason { .session(sessionID: UUID(), listID: UUID()) }
    private var schedule: BlockReason { .schedule(scheduleID: UUID(), listID: UUID()) }
    private var sessionSite: BlockReason { .sessionSite(sessionID: UUID()) }
    private var scheduleSite: BlockReason { .scheduleSite(scheduleID: UUID()) }

    @Test func aPermanentBlockHasNoCountdownAndNoWayBack() throws {
        #expect(try items(.alwaysOn, end: nil) == ["domain": "x.com", "accent": "amber", "reason": "alwaysOn"])
        #expect(try items(.adultPreset, end: now.addingTimeInterval(60)) == [
            "domain": "x.com", "accent": "amber", "reason": "adultPreset"
        ])
    }

    @Test func aSessionCountsDownAndReturnsToThePage() throws {
        #expect(try items(session, end: now.addingTimeInterval(600)) == [
            "domain": "x.com", "accent": "amber", "reason": "session", "until": "1800000600", "clock": "24",
            "url": page,
        ])
    }

    @Test func aScheduleIsNamed() throws {
        #expect(try items(schedule, end: now.addingTimeInterval(3_600), scheduleName: "Work hours") == [
            "domain": "x.com", "accent": "amber", "reason": "schedule", "name": "Work hours", "until": "1800003600",
            "clock": "24", "url": page,
        ])
    }

    @Test func aScheduleSiteNamesItsScheduleAndClosingTime() throws {
        #expect(try items(scheduleSite, end: now.addingTimeInterval(3_600), scheduleName: "Work hours") == [
            "domain": "x.com", "accent": "amber", "reason": "scheduleSite", "name": "Work hours",
            "until": "1800003600", "clock": "24", "url": page,
        ])
    }

    @Test func aSessionSiteCountsDownToTheSessionsEnd() throws {
        #expect(try items(sessionSite, end: now.addingTimeInterval(600), scheduleName: "Work hours") == [
            "domain": "x.com", "accent": "amber", "reason": "sessionSite", "until": "1800000600", "clock": "24",
            "url": page,
        ])
    }

    @Test func aSiteOfItsOwnWhoseEndHasPassedFallsBackToThePlainWording() throws {
        let plain = ["domain": "x.com", "accent": "amber", "reason": "alwaysOn", "url": page]
        #expect(try items(sessionSite, end: now) == plain)
        #expect(try items(scheduleSite, end: nil, scheduleName: "Work hours") == plain)
    }

    @Test func aUsedUpDailyLimitNamesItsMinutesNeverCountsDownAndCanGoBack() throws {
        let dailyLimit = BlockReason.dailyLimit(limitID: UUID())
        let used = ["domain": "x.com", "accent": "amber", "reason": "dailyLimit", "minutes": "30", "url": page]
        #expect(try items(dailyLimit, end: nil, limitMinutes: 30) == used)
        #expect(try items(dailyLimit, end: now.addingTimeInterval(600), limitMinutes: 30) == used)
        #expect(try items(dailyLimit, end: nil) == [
            "domain": "x.com", "accent": "amber", "reason": "dailyLimit", "url": page
        ])
    }

    @Test func unmeasuredUsageHasItsOwnWordingWithoutCountdownButAWayBack() throws {
        let unmeasured = BlockReason.usageUnmeasured(limitID: UUID())
        let plain = ["domain": "x.com", "accent": "amber", "reason": "usageUnmeasured", "url": page]
        #expect(try items(unmeasured, end: nil) == plain)
        #expect(try items(
            unmeasured, end: now.addingTimeInterval(600), scheduleName: "Work hours", limitMinutes: 30
        ) == plain)
    }

    @Test func onlyAScheduleIsNamed() throws {
        let named = try items(session, end: now.addingTimeInterval(600), scheduleName: "Work hours", limitMinutes: 30)
        #expect(named == [
            "domain": "x.com", "accent": "amber", "reason": "session", "until": "1800000600", "clock": "24",
            "url": page,
        ])
    }

    @Test func anEndThatIsNotInTheFutureFallsBackToThePlainWordingButKeepsTheWayBack() throws {
        // The watcher returns the tab once the daemon says the site is open again.
        let plain = ["domain": "x.com", "accent": "amber", "reason": "alwaysOn", "url": page]
        #expect(try items(session, end: nil) == plain)
        #expect(try items(session, end: now) == plain)
        #expect(try items(schedule, end: now.addingTimeInterval(-1), scheduleName: "Work hours") == plain)
    }

    @Test(arguments: ShieldClock.allCases)
    func aCountdownCarriesTheAppsClockAndOnlyACountdownDoes(clock: ShieldClock) throws {
        let end = now.addingTimeInterval(600)
        #expect(try items(session, end: end, clock: clock)["clock"] == clock.rawValue)
        #expect(try items(schedule, end: end, clock: clock, scheduleName: "Work hours")["clock"] == clock.rawValue)
        // Nothing else shows a time of day, and an end that has passed shows none either.
        for reason in [BlockReason.alwaysOn, .adultPreset, .dailyLimit(limitID: UUID())] {
            #expect(try items(reason, end: end, clock: clock, limitMinutes: 30)["clock"] == nil)
        }
        #expect(try items(.usageUnmeasured(limitID: UUID()), end: end, clock: clock)["clock"] == nil)
        #expect(try items(session, end: now, clock: clock)["clock"] == nil)
    }

    @Test func theClockSitsBetweenTheEndAndTheWayBack() throws {
        let names = try queryItems(session, end: now.addingTimeInterval(600), clock: .twelveHour).map(\.name)
        #expect(names == ["domain", "reason", "until", "clock", "url", "accent"])
    }

    @Test func theClockValuesAreTheOnesThePageAccepts() {
        // Must match `hourCycles` in Bastion/Shield/shield.html.
        #expect(ShieldClock.allCases.map(\.rawValue) == ["12", "24"])
    }

    // MARK: - Appearance

    @Test(arguments: AccentPreset.allCases)
    func everyShieldNamesTheAccent(accent: AccentPreset) throws {
        for shield in everyShield {
            let named = try items(
                shield.reason, end: shield.end, appearance: ShieldAppearance(accent: accent, message: nil)
            )
            #expect(named["accent"] == accent.rawValue)
            #expect(named["message"] == nil)
        }
    }

    @Test func theMessageGoesOnEveryShieldThePermanentOnesToo() throws {
        let appearance = ShieldAppearance(accent: .green, message: try message("Back to what you were doing."))
        for shield in everyShield {
            let named = try items(shield.reason, end: shield.end, appearance: appearance)
            #expect(named["message"] == "Back to what you were doing.")
            #expect(named["accent"] == "green")
        }
    }

    @Test func theAppearanceComesAfterWhatThePageSaysAboutTheBlock() throws {
        let appearance = ShieldAppearance(accent: .rose, message: try message("It will still be here later."))
        let names = try queryItems(.dailyLimit(limitID: UUID()), end: nil, limitMinutes: 30, appearance: appearance)
            .map(\.name)
        #expect(names == ["domain", "reason", "minutes", "url", "accent", "message"])
    }

    @Test func theMessageIsSentAsTheCleanedText() throws {
        let appearance = ShieldAppearance(accent: .amber, message: try message("  Not now.\n\tLater.  "))
        #expect(try items(.alwaysOn, end: nil, appearance: appearance)["message"] == "Not now. Later.")
    }

    @Test(arguments: [
        #"Fish & chips + "tea" = 100% #1"#,
        "a+b=c&d=e#f%20g",
        "\u{201C}Quoted already\u{201D} and 'single'",
        "caf\u{E9} \u{1F600} \u{4E2D}\u{6587}",
    ])
    func aMessageComesBackUnchangedFromTheAddress(text: String) throws {
        let appearance = ShieldAppearance(accent: .blue, message: try message(text))
        let query = ShieldQuery.percentEncoded(
            try queryItems(session, end: now.addingTimeInterval(600), appearance: appearance)
        )
        #expect(!query.contains("+"))
        #expect(!query.contains("#"))
        #expect(!query.contains("\""))
        let read = readAsURLSearchParams(query)
        #expect(read["message"] == text)
        #expect(read["url"] == page)
        #expect(read["accent"] == "blue")
        #expect(read["clock"] == "24")
    }

    // MARK: - percentEncoded

    /// Reads a query the way the browser's `URLSearchParams` does: `&` between items, the
    /// first `=` between name and value, `+` as a space, then percent-decoding.
    private func readAsURLSearchParams(_ query: String) -> [String: String] {
        var values: [String: String] = [:]
        for item in query.split(separator: "&") {
            let parts = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let decoded = parts.map { $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? "" }
            values[decoded[0]] = decoded.count > 1 ? decoded[1] : ""
        }
        return values
    }

    @Test(arguments: [
        "https://example.com/search?q=a+b&lang=c++#top",
        "https://example.com/a%2Bb?x=1%202&y=a=b",
        "https://example.com/?next=https://x.com/home?tab=1&utm=a+b;c",
        "https://example.com/caf\u{E9}?q=100%25 sure",
    ])
    func anAddressComesBackUnchanged(pageURL: String) {
        let query = ShieldQuery.percentEncoded([
            URLQueryItem(name: "domain", value: "example.com"),
            URLQueryItem(name: "url", value: pageURL),
        ])
        #expect(!query.contains("+"))
        #expect(readAsURLSearchParams(query) == ["domain": "example.com", "url": pageURL])
    }

    @Test func nothingToEncodeGivesAnEmptyQuery() {
        #expect(ShieldQuery.percentEncoded([]) == "")
    }

    // MARK: - items from the status

    private func items(
        _ reason: BlockReason, session: SessionStatus? = nil, schedules: [Schedule] = [], limits: [LimitStatus] = [],
        activeBlocks: ActiveBlocks = ActiveBlocks(sources: [], includesAdultPreset: false),
        openToken: OpenToken? = nil
    ) throws -> [String: String] {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let items = ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: reason, session: session, schedules: schedules, limits: limits,
            activeBlocks: activeBlocks, openToken: openToken, linkScheme: "bastion", clock: .twentyFourHour,
            returnURL: page, appearance: ShieldQueryTests.plain, now: now, timeZone: utc
        )
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    @Test func aScheduleFromTheStatusIsNamedAndCountsDownToItsClosingTime() throws {
        // `now` is 08:00 UTC; this window runs from 06:00 to 18:00 every day.
        let everyDay = Set(Weekday.allCases)
        let workHours = Schedule(
            id: UUID(), definition: Fixture.schedule("Work hours", lists: [], on: everyDay, from: 6, to: 18)
        )
        let session = StatusPicture.session(endingAt: now.addingTimeInterval(600))
        let reason = BlockReason.schedule(scheduleID: workHours.id, listID: UUID())
        #expect(try items(reason, session: session, schedules: [workHours]) == [
            "domain": "x.com", "accent": "amber", "reason": "schedule", "name": "Work hours", "until": "1800036000",
            "clock": "24", "url": page,
        ])
    }

    @Test func aScheduleSiteFromTheStatusIsNamedAndCountsDownToItsClosingTime() throws {
        // `now` is 08:00 UTC; this window runs from 06:00 to 18:00 every day.
        let workHours = Schedule(
            id: UUID(),
            definition: Fixture.schedule(
                "Work hours", lists: [], rules: [try Fixture.rule("x.com")], on: Set(Weekday.allCases), from: 6, to: 18
            )
        )
        let session = StatusPicture.session(endingAt: now.addingTimeInterval(600))
        #expect(try items(.scheduleSite(scheduleID: workHours.id), session: session, schedules: [workHours]) == [
            "domain": "x.com", "accent": "amber", "reason": "scheduleSite", "name": "Work hours",
            "until": "1800036000", "clock": "24", "url": page,
        ])
    }

    @Test func aSessionSiteFromTheStatusCountsDownToTheSessionsEnd() throws {
        let session = StatusPicture.session(endingAt: now.addingTimeInterval(600))
        #expect(try items(sessionSite, session: session) == [
            "domain": "x.com", "accent": "amber", "reason": "sessionSite", "until": "1800000600", "clock": "24",
            "url": page,
        ])
    }

    @Test func anyOtherBlockCountsDownToTheSessionsEnd() throws {
        let session = StatusPicture.session(endingAt: now.addingTimeInterval(600))
        #expect(try items(self.session, session: session) == [
            "domain": "x.com", "accent": "amber", "reason": "session", "until": "1800000600", "clock": "24",
            "url": page,
        ])
    }

    @Test func aUsedUpLimitFromTheStatusNamesItsBudgetUnlessItIsGone() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.youtubeLimit(minutes: 30))
        let status = LimitStatus(limit: limit, usedSeconds: 1_800, isUsedUp: true)
        let reason = BlockReason.dailyLimit(limitID: limit.id)
        #expect(try items(reason, limits: [status])["minutes"] == "30")
        #expect(try items(reason, limits: [])["minutes"] == nil)
    }

    // MARK: - Opens

    private let opensLimitID = UUID()
    private func token() throws -> OpenToken {
        try #require(OpenToken(text: "0123456789abcdef0123456789abcdef"))
    }

    private func opens(
        _ availability: OpenAvailability, left: Int = 2, token: OpenToken?
    ) -> ShieldOpens {
        ShieldOpens(
            limitID: opensLimitID, availability: availability, opensLeft: left, count: 3, minutesEach: 10,
            gapMinutes: 45, token: token, linkScheme: "bastion-dev"
        )
    }

    private func opensQueryItems(
        _ opens: ShieldOpens?, clock: ShieldClock = .twentyFourHour, appearance: ShieldAppearance = plain
    ) throws -> [URLQueryItem] {
        ShieldQuery.items(
            host: try Fixture.domain("x.com"), reason: .opensLimit(limitID: opensLimitID), countdownEnd: nil,
            clock: clock, scheduleName: nil, limitMinutes: nil, opens: opens, returnURL: page, appearance: appearance,
            now: now
        )
    }

    private func opensItems(_ opens: ShieldOpens?, clock: ShieldClock = .twentyFourHour) throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: try opensQueryItems(opens, clock: clock).map { ($0.name, $0.value ?? "") })
    }

    private var linkItems: [String: String] {
        ["limit": opensLimitID.uuidString, "token": "0123456789abcdef0123456789abcdef", "scheme": "bastion-dev"]
    }

    @Test func anOpenThatCanStartCarriesTheCountsAndTheLink() throws {
        let named = try opensItems(opens(.available, token: try token()))
        let expected = [
            "domain": "x.com", "accent": "amber", "reason": "opens", "open": "ready", "left": "2", "opens": "3",
            "minutes": "10", "url": page,
        ].merging(linkItems) { first, _ in first }
        #expect(named == expected)
        #expect(named["until"] == nil)
        #expect(named["next"] == nil)
        #expect(named["clock"] == nil)
        #expect(named["gap"] == nil, "the gap's length is said only while it runs")
    }

    @Test(arguments: ShieldClock.allCases)
    func aGapCarriesWhenItEndsHowLongItIsAndTheLink(clock: ShieldClock) throws {
        // Rounded up: the page enables its button at `next`, which must not come before the
        // daemon's gap is over.
        let gapEnd = now.addingTimeInterval(1_800.4)
        let named = try opensItems(opens(.waitingForGap(until: gapEnd), token: try token()), clock: clock)
        let expected = [
            "domain": "x.com", "accent": "amber", "reason": "opens", "open": "gap", "left": "2", "opens": "3",
            "minutes": "10", "next": "1800001801", "clock": clock.rawValue, "gap": "45", "url": page,
        ].merging(linkItems) { first, _ in first }
        #expect(named == expected)
    }

    @Test func aGapThatIsOverIsReady() throws {
        let named = try opensItems(opens(.waitingForGap(until: now), token: try token()))
        #expect(named["open"] == "ready")
        #expect(named["next"] == nil)
        #expect(named["clock"] == nil)
        #expect(named["gap"] == nil)
        #expect(named["token"] == "0123456789abcdef0123456789abcdef")
    }

    @Test func noneLeftIsUsedAndHasNoLink() throws {
        let named = try opensItems(opens(.noneLeft, left: 0, token: try token()))
        #expect(named == [
            "domain": "x.com", "accent": "amber", "reason": "opens", "open": "used", "left": "0", "opens": "3",
            "minutes": "10", "url": page,
        ])
    }

    @Test(arguments: [
        OpenAvailability.blockedElsewhere,
        .running(until: Date(timeIntervalSince1970: 1_800_000_600)),
        .nothingToOpen,
        .notAnOpensLimit,
    ])
    func noOpenThatWouldHelpIsElsewhereAndHasNoLink(availability: OpenAvailability) throws {
        let named = try opensItems(opens(availability, token: try token()))
        #expect(named == [
            "domain": "x.com", "accent": "amber", "reason": "opens", "open": "elsewhere", "left": "2", "opens": "3",
            "minutes": "10", "url": page,
        ])
    }

    @Test func withoutATokenThereIsNoLink() throws {
        for availability in [OpenAvailability.available, .waitingForGap(until: now.addingTimeInterval(600))] {
            let named = try opensItems(opens(availability, token: nil))
            #expect(named["limit"] == nil)
            #expect(named["token"] == nil)
            #expect(named["scheme"] == nil)
            #expect(named["left"] == "2")
        }
    }

    @Test func withoutTheLimitTheOpensShieldIsPlain() throws {
        #expect(try opensItems(nil) == ["domain": "x.com", "accent": "amber", "reason": "opens", "url": page])
    }

    @Test func theOpensItemsComeInOrderWithTheAppearanceLast() throws {
        let appearance = ShieldAppearance(accent: .rose, message: try message("Later."))
        let gap = opens(.waitingForGap(until: now.addingTimeInterval(600)), token: try token())
        let names = try opensQueryItems(gap, appearance: appearance).map(\.name)
        #expect(names == [
            "domain", "reason", "open", "left", "opens", "minutes", "next", "clock", "gap", "limit", "token", "scheme",
            "url", "accent", "message",
        ])
    }

    @Test func everyOtherReasonIgnoresTheOpens() throws {
        let given = opens(.available, token: try token())
        for shield in everyShield {
            let named = Dictionary(
                uniqueKeysWithValues: ShieldQuery.items(
                    host: try Fixture.domain("x.com"), reason: shield.reason, countdownEnd: shield.end,
                    clock: .twentyFourHour, scheduleName: nil, limitMinutes: nil, opens: given, returnURL: page,
                    appearance: ShieldQueryTests.plain, now: now
                ).map { ($0.name, $0.value ?? "") }
            )
            let plain = try items(shield.reason, end: shield.end)
            #expect(named == plain)
        }
    }

    @Test func theOpensItemsReadBackUnchanged() throws {
        let gap = opens(.waitingForGap(until: now.addingTimeInterval(600)), token: try token())
        let items = try opensQueryItems(gap)
        let query = ShieldQuery.percentEncoded(items)
        #expect(!query.contains("+"))
        let expected = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(readAsURLSearchParams(query) == expected)
    }

    // MARK: - Opens from the status

    private func opensStatus(
        id: UUID, used: Int = 1, gapUntil: Date? = nil, count: Int = 3, site: String = "x.com"
    ) throws -> LimitStatus {
        LimitStatus(
            limit: DailyLimit(
                id: id, definition: try Fixture.opensLimit("X", site: site, count: count, minutesEach: 15)
            ),
            usedSeconds: 0, isUsedUp: false,
            opens: OpensStatus(used: used, openEndTime: nil, nextOpenTime: gapUntil)
        )
    }

    @Test func theStatusFindsTheOpensLimit() throws {
        let other = try opensStatus(id: UUID(), used: 0, site: "reddit.com")
        let status = try opensStatus(id: opensLimitID)
        let named = try items(
            .opensLimit(limitID: opensLimitID), limits: [other, status], openToken: try token()
        )
        #expect(named == [
            "domain": "x.com", "accent": "amber", "reason": "opens", "open": "ready", "left": "2", "opens": "3",
            "minutes": "15", "limit": opensLimitID.uuidString, "token": "0123456789abcdef0123456789abcdef",
            "scheme": "bastion", "url": page,
        ])
    }

    @Test func theStatusGivesTheGapAndNoneLeft() throws {
        let gap = try opensStatus(id: opensLimitID, gapUntil: now.addingTimeInterval(600))
        let waiting = try items(.opensLimit(limitID: opensLimitID), limits: [gap], openToken: try token())
        #expect(waiting["open"] == "gap")
        #expect(waiting["next"] == "1800000600")
        #expect(waiting["gap"] == "30", "the limit's own gap")
        let used = try opensStatus(id: opensLimitID, used: 3)
        let none = try items(.opensLimit(limitID: opensLimitID), limits: [used], openToken: try token())
        #expect(none["open"] == "used")
        #expect(none["left"] == "0")
        #expect(none["token"] == nil)
    }

    @Test func anotherOpensLimitOnTheHostIsElsewhere() throws {
        let otherID = UUID()
        let status = try opensStatus(id: opensLimitID)
        let other = try opensStatus(id: otherID)
        let blocks = ActiveBlocks(
            sources: [
                .init(reason: .opensLimit(limitID: opensLimitID), rules: [try Fixture.rule("x.com")]),
                .init(reason: .opensLimit(limitID: otherID), rules: [try Fixture.rule("x.com")]),
            ],
            includesAdultPreset: false
        )
        let named = try items(
            .opensLimit(limitID: opensLimitID), limits: [status, other], activeBlocks: blocks,
            openToken: try token()
        )
        #expect(named["open"] == "elsewhere")
        #expect(named["token"] == nil)
        #expect(named["limit"] == nil)
    }

    @Test func theLimitsOwnBlockDoesNotHideTheButton() throws {
        let status = try opensStatus(id: opensLimitID)
        let blocks = ActiveBlocks(
            sources: [.init(reason: .opensLimit(limitID: opensLimitID), rules: [try Fixture.rule("x.com")])],
            includesAdultPreset: false
        )
        let named = try items(
            .opensLimit(limitID: opensLimitID), limits: [status], activeBlocks: blocks, openToken: try token()
        )
        #expect(named["open"] == "ready")
    }

    @Test func aGoneOrChangedOpensLimitGivesThePlainOpensShield() throws {
        let plain = ["domain": "x.com", "accent": "amber", "reason": "opens", "url": page]
        #expect(try items(.opensLimit(limitID: opensLimitID), limits: [], openToken: try token()) == plain)
        let time = LimitStatus(
            limit: DailyLimit(id: opensLimitID, definition: try Fixture.limit("X", site: "x.com", minutes: 30)),
            usedSeconds: 0, isUsedUp: false
        )
        #expect(try items(.opensLimit(limitID: opensLimitID), limits: [time], openToken: try token()) == plain)
    }

    @Test func aUsedUpDailyLimitStillNamesItsMinutesAmongOpensLimits() throws {
        let daily = LimitStatus(
            limit: DailyLimit(id: UUID(), definition: try Fixture.youtubeLimit(minutes: 45)),
            usedSeconds: 2_700, isUsedUp: true
        )
        let opens = try opensStatus(id: opensLimitID)
        let named = try items(.dailyLimit(limitID: daily.id), limits: [opens, daily], openToken: try token())
        #expect(named == ["domain": "x.com", "accent": "amber", "reason": "dailyLimit", "minutes": "45", "url": page])
    }
}
