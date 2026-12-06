import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// The words of each banner.
@Suite struct NotificationTextTests {
    private let social = BlockList(id: UUID(), name: "Social")

    private func banner(_ event: NotificationEvent, lists: [BlockList] = []) throws -> NotificationText {
        NotificationText(event, before: StatusPicture().baseline, lists: lists, in: try FixedContext.british())
    }

    private func sessionEnded(minutes: Double) throws -> NotificationText {
        try banner(.sessionEnded(sessionID: UUID(), plannedDuration: minutes * 60, endedEarly: false))
    }

    @Test(arguments: [
        (50.0, "The 50-minute session is over. Sites on other lists stay blocked."),
        (60.0, "The 1-hour session is over. Sites on other lists stay blocked."),
        (90.0, "The 90-minute session is over. Sites on other lists stay blocked."),
        (120.0, "The 2-hour session is over. Sites on other lists stay blocked."),
        (0.5, "The session is over. Sites on other lists stay blocked."),
    ])
    func aSessionThatEnded(minutes: Double, body: String) throws {
        let text = try sessionEnded(minutes: minutes)
        #expect(text.title == "Focus session ended")
        #expect(text.body == body)
    }

    @Test func anEarlyEndIsWordedTheSame() throws {
        let early = try banner(.sessionEnded(sessionID: UUID(), plannedDuration: 3_000, endedEarly: true))
        #expect(early == (try sessionEnded(minutes: 50)))
    }

    @Test func aSiteLimitAlmostUsed() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 30))
        let text = try banner(.limitAlmostUsed(limit))
        #expect(text.title == "5 minutes left on youtube.com")
        #expect(text.body == "Today’s limit is 30 minutes. After that, it is blocked until tomorrow.")
    }

    @Test func aListLimitIsNamedByTheListOrByItsOwnNameOnceTheListIsGone() throws {
        let limit = DailyLimit(id: UUID(), definition: Fixture.limit("Feeds", list: social.id, minutes: 1))
        let named = try banner(.limitAlmostUsed(limit), lists: [social])
        #expect(named.title == "5 minutes left on Social")
        #expect(named.body == "Today’s limit is 1 minute. After that, its sites are blocked until tomorrow.")
        #expect(try banner(.limitAlmostUsed(limit)).title == "5 minutes left on Feeds")
    }

    @Test func aMixedLimitOnOneSiteIsNamedByTheSite() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.limit("X", lists: [], sites: ["x.com"], minutes: 30))
        let text = try banner(.limitAlmostUsed(limit), lists: [social])
        #expect(text.title == "5 minutes left on x.com")
        #expect(text.body == "Today’s limit is 30 minutes. After that, it is blocked until tomorrow.")
        #expect(try banner(.limitUsedUp(limit)).title == "x.com is blocked until tomorrow")
    }

    @Test func aMixedLimitOnOneListIsNamedByTheListOrByItsOwnName() throws {
        let limit = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Feeds", lists: [social.id], sites: [], minutes: 30)
        )
        let named = try banner(.limitAlmostUsed(limit), lists: [social])
        #expect(named.title == "5 minutes left on Social")
        #expect(named.body == "Today’s limit is 30 minutes. After that, its sites are blocked until tomorrow.")
        #expect(try banner(.limitAlmostUsed(limit)).title == "5 minutes left on Feeds")
    }

    @Test func aMixedLimitOnMoreIsNamedByItsOwnName() throws {
        let limit = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com"], minutes: 30)
        )
        let text = try banner(.limitAlmostUsed(limit), lists: [social])
        #expect(text.title == "5 minutes left on Mixed")
        #expect(text.body == "Today’s limit is 30 minutes. After that, its sites are blocked until tomorrow.")
        let twoSites = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Pair", lists: [], sites: ["x.com", "reddit.com"], minutes: 30)
        )
        #expect(try banner(.limitUsedUp(twoSites)).title == "Pair is blocked until tomorrow")
        #expect(try banner(.limitAlmostUsed(twoSites)).body
            == "Today’s limit is 30 minutes. After that, its sites are blocked until tomorrow.")
    }

    @Test(arguments: [
        (1, "Today’s 1 minute is used up. Limits reset at midnight."),
        (2, "Today’s 2 minutes are used up. Limits reset at midnight."),
        (30, "Today’s 30 minutes are used up. Limits reset at midnight."),
    ])
    func aLimitUsedUp(minutes: Int, body: String) throws {
        let definition = try Fixture.limit("YouTube", site: "youtube.com", minutes: minutes)
        let text = try banner(.limitUsedUp(DailyLimit(id: UUID(), definition: definition)))
        #expect(text.title == "youtube.com is blocked until tomorrow")
        #expect(text.body == body)
    }

    @Test func anOpenAboutToEnd() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com", count: 3))
        let text = try banner(.openEnding(limit, opensLeft: 2))
        #expect(text.title == "x.com closes in 2 minutes")
        #expect(text.body == "2 of 3 opens left today.")
        #expect(try banner(.openEnding(limit, opensLeft: 0)).body == "That was the last open today.")
        let one = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com", count: 1))
        #expect(try banner(.openEnding(one, opensLeft: 0)).body == "That was the last open today.")
    }

    @Test func anOpenOfAListIsNamedByTheList() throws {
        let limit = DailyLimit(
            id: UUID(),
            definition: LimitDefinition(
                name: "Feeds", subject: .list(listID: social.id), minutesPerDay: 30,
                allowance: .opens(count: 5, minutesEach: 20, gapMinutes: 30)
            )
        )
        #expect(try banner(.openEnding(limit, opensLeft: 1), lists: [social]).title == "Social closes in 2 minutes")
        #expect(try banner(.openEnding(limit, opensLeft: 1)).body == "1 of 5 opens left today.")
    }

    @Test func aChangeAskedForTodayYesterdayOrEarlier() throws {
        let change = Change.setAdultPreset(enabled: false)
        func body(requestedAt iso: String?) throws -> String {
            let requestedAt = try iso.map { try Fixture.date($0) }
            return try banner(.changeTookEffect(pendingID: UUID(), change: change, requestedAt: requestedAt)).body
        }
        #expect(try body(requestedAt: "2026-11-19T08:42:00Z") == "The change you asked for at 8:42 has taken effect.")
        #expect(try body(requestedAt: "2026-11-18T13:42:00Z")
            == "The change you asked for yesterday at 13:42 has taken effect.")
        #expect(try body(requestedAt: "2026-11-12T13:42:00Z")
            == "The change you asked for on 12 Nov at 13:42 has taken effect.")
        #expect(try body(requestedAt: nil) == "The change you asked for has taken effect.")
        let title = try banner(.changeTookEffect(pendingID: UUID(), change: change, requestedAt: nil)).title
        #expect(title == "Adult content was switched off")
    }

    @Test func yesterdayIsTheContextsDay() throws {
        // 20:00 UTC on the 18th is already the 19th in Tokyo, the same day as now there.
        let event = NotificationEvent.changeTookEffect(
            pendingID: UUID(), change: .setAdultPreset(enabled: false),
            requestedAt: try Fixture.date("2026-11-18T20:00:00Z")
        )
        let tokyo = try FixedContext.american(timeZone: "Asia/Tokyo")
        let text = NotificationText(event, before: StatusPicture().baseline, lists: [], in: tokyo)
        #expect(text.body == "The change you asked for at \(FixedContext.twelveHour("5:00", "AM")) has taken effect.")
    }

    @Test func theWarningComesFiveMinutesBeforeTheEnd() {
        #expect(NotificationText.lowRemainingWords == "5 minutes")
        #expect(NotificationText.openEndingWords == "2 minutes")
    }

    @Test func eachSwitchInSettingsSaysWhenItsBannerComes() {
        #expect(NotificationText.settingTitle(of: .sessionEnded) == "A focus session ends")
        #expect(NotificationText.settingTitle(of: .limitAlmostUsed)
            == "5 minutes left on a limit, or an open ends soon")
        #expect(NotificationText.settingTitle(of: .limitUsedUp) == "A daily limit is used up")
        #expect(NotificationText.settingTitle(of: .changeTookEffect) == "A waiting change takes effect")
    }
}
