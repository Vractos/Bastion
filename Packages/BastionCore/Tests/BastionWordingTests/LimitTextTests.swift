import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// What a daily limit covers, how much is used, and what it is doing, in words.
@Suite struct LimitTextTests {
    private let social = BlockList(id: UUID(), name: "Social")

    private func youTube(minutes: Int = 30) throws -> DailyLimit {
        DailyLimit(id: UUID(), definition: try Fixture.youtubeLimit(minutes: minutes))
    }

    private func status(_ limit: DailyLimit, usedMinutes: Double, isUsedUp: Bool = false) -> LimitStatus {
        LimitStatus(limit: limit, usedSeconds: usedMinutes * 60, isUsedUp: isUsedUp)
    }

    /// The wait is counted from the context's moment, a Thursday at 10:00 UTC.
    private func pending(_ change: Change, at iso: String) throws -> PendingChangeStatus {
        PendingChangeStatus(id: UUID(), change: change, takesEffectAt: try Fixture.date(iso))
    }

    @Test func theBoundsOfABudgetAreTheDaemons() {
        #expect(LimitText.budgetBounds.lowest == "1 minute")
        #expect(LimitText.budgetBounds.highest == "24 hours")
    }

    @Test func sharingASiteWithAnotherOpensLimitIsSaid() throws {
        let context = try FixedContext.british()
        func text(_ shared: [(String, [String])], canEverOpen: Bool) throws -> String {
            let overlap = OpensOverlap(
                shared: try shared.map { OpensOverlap.Shared(otherName: $0.0, sites: try $0.1.map(Fixture.domain)) },
                canEverOpen: canEverOpen
            )
            return LimitText.overlap(overlap, in: context)
        }
        #expect(try text([("X again", ["x.com"])], canEverOpen: false)
            == "x.com is also in X again, another opens limit. Each keeps the other blocked, so neither can open.")
        #expect(try text([("Wide", ["x.com"])], canEverOpen: true)
            == "x.com is also in Wide, another opens limit. It opens only while both limits are open.")
        #expect(try text([("Two", ["x.com", "reddit.com"])], canEverOpen: true)
            == "x.com and reddit.com are also in Two, another opens limit. They open only while both limits are open.")
        #expect(try text([("Three", ["x.com", "reddit.com", "youtube.com"])], canEverOpen: false)
            == "3 sites are also in Three, another opens limit. Each keeps the other blocked, so neither can open.")
        let two = [("X", ["x.com"]), ("Reddit", ["reddit.com"])]
        let shared = "x.com is also in X, another opens limit. reddit.com is also in Reddit, another opens limit."
        #expect(try text(two, canEverOpen: false)
            == "\(shared) They keep each other blocked, so this limit cannot open.")
        #expect(try text(two, canEverOpen: true)
            == "\(shared) A shared site opens only while every limit on it is open.")
    }

    @Test func usage() throws {
        #expect(LimitText.usage(of: status(try youTube(), usedMinutes: 12)) == "12 of 30 min")
    }

    @Test func aSiteLimitIsNamedByItsSite() throws {
        #expect(LimitText.subject(of: try youTube().definition, in: []) == "youtube.com")
    }

    @Test func aListLimitSaysHowManySitesShareIt() throws {
        let definition = Fixture.limit("Social", list: social.id, minutes: 30)
        var list = social
        #expect(LimitText.subject(of: definition, in: [list]) == "List · no sites yet")
        list.rules = [try Fixture.rule("x.com")]
        #expect(LimitText.subject(of: definition, in: [list]) == "List · 1 site has this limit")
        list.rules.append(try Fixture.rule("reddit.com"))
        #expect(LimitText.subject(of: definition, in: [list]) == "List · 2 sites share this limit")
    }

    @Test func aMixedLimitIsWordedByWhatItNames() throws {
        var list = social
        list.rules = [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]
        let oneSite = try Fixture.limit("X", lists: [], sites: ["x.com"], minutes: 30)
        #expect(LimitText.subject(of: oneSite, in: [list]) == "x.com")
        let oneList = try Fixture.limit("Social", lists: [social.id], sites: [], minutes: 30)
        #expect(LimitText.subject(of: oneList, in: [list]) == "List · 2 sites share this limit")
        let mixed = try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com", "youtube.com"], minutes: 30)
        #expect(LimitText.subject(of: mixed, in: [list]) == "3 sites share this limit", "each site once")
        let gone = try Fixture.limit("Mixed", lists: [social.id, UUID()], sites: [], minutes: 30)
        #expect(LimitText.subject(of: gone, in: []) == "no sites yet")
    }

    /// The definition with opens a day: 5 opens of 20 minutes, 30 minutes apart.
    private func opens(_ definition: LimitDefinition) -> LimitDefinition {
        var opens = definition
        opens.allowance = .opens(count: 5, minutesEach: 20, gapMinutes: 30)
        return opens
    }

    @Test func theOpensExplainerNamesOneSiteOrEverySite() throws {
        func says(_ subject: String, of definition: LimitDefinition) -> Bool {
            LimitText.explainer(of: opens(definition)).hasPrefix("\(subject) stays blocked until you open it")
        }
        #expect(says("youtube.com", of: try youTube().definition))
        #expect(says("x.com", of: try Fixture.limit("X", lists: [], sites: ["x.com"], minutes: 30)))
        #expect(says("Every site here", of: try Fixture.limit("Social", lists: [social.id], sites: [], minutes: 30)))
        #expect(says("Every site here", of: Fixture.limit("Social", list: social.id, minutes: 30)))
        #expect(says("Every site here", of: try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com"], minutes: 30)))
        #expect(says("Every site here", of: try Fixture.limit("Two", lists: [], sites: ["x.com", "reddit.com"], minutes: 30)))
    }

    @Test func theOpensExplainer() throws {
        let start = "x.com stays blocked until you open it from its shield or from Limits."
        #expect(LimitText.explainer(of: try Fixture.opensLimit("X", site: "x.com", minutesEach: 20, gapMinutes: 30))
            == "\(start) Each open lasts 20 minutes on the clock; the next can start 30 minutes after it ends.")
        #expect(LimitText.explainer(of: try Fixture.opensLimit("X", site: "x.com", minutesEach: 1, gapMinutes: 60))
            == "\(start) Each open lasts 1 minute on the clock; the next can start 1 hour after it ends.")
        #expect(LimitText.explainer(of: try Fixture.opensLimit("X", site: "x.com", minutesEach: 20, gapMinutes: 0))
            == "\(start) Each open lasts 20 minutes on the clock; the next can start as soon as it ends.")
    }

    @Test func theTimeExplainer() throws {
        #expect(LimitText.explainer(of: try youTube(minutes: 30).definition)
            == "Every site here counts against the same 30 minutes a day.")
        #expect(LimitText.explainer(of: try youTube(minutes: 1).definition)
            == "Every site here counts against the same 1 minute a day.")
    }

    @Test func aRowCaptionAddsWhatEachOpenGives() throws {
        #expect(LimitText.rowCaption(of: try youTube().definition, in: []) == "youtube.com")
        #expect(LimitText.rowCaption(of: try Fixture.opensLimit("X", site: "x.com"), in: []) == "x.com · 5 opens of 20 min")
    }

    @Test func whatALimitIsDoing() throws {
        let open = status(try youTube(), usedMinutes: 12)
        #expect(LimitText.state(of: open, isUsageMeasured: true) == "18 min left today")
        #expect(LimitText.brief(of: open, isUsageMeasured: true) == "12 of 30 min")
        #expect(LimitText.briefest(of: open, isUsageMeasured: true) == "12 of 30 min")
    }

    @Test func aLimitBlockedWhileUsageIsNotMeasured() throws {
        let open = status(try youTube(), usedMinutes: 12)
        #expect(LimitText.state(of: open, isUsageMeasured: false) == "Blocked for now")
        #expect(LimitText.brief(of: open, isUsageMeasured: false) == "Blocked for now")
        #expect(LimitText.briefest(of: open, isUsageMeasured: false) == "Blocked")
    }

    @Test func aUsedUpLimitStaysBlockedUntilTomorrowWhetherOrNotUsageIsMeasured() throws {
        let usedUp = status(try youTube(), usedMinutes: 30, isUsedUp: true)
        for isUsageMeasured in [true, false] {
            #expect(LimitText.state(of: usedUp, isUsageMeasured: isUsageMeasured) == "Blocked until tomorrow")
            #expect(LimitText.brief(of: usedUp, isUsageMeasured: isUsageMeasured) == "Blocked until tomorrow")
            #expect(LimitText.briefest(of: usedUp, isUsageMeasured: isUsageMeasured) == "Used up")
        }
    }

    @Test func aRaiseTodayIsGivenItsTime() throws {
        let limit = try youTube()
        let raise = Change.updateLimit(limitID: limit.id, definition: try youTube(minutes: 45).definition)
        let today = try pending(raise, at: "2026-11-19T20:55:00Z")
        #expect(LimitText.pending(today, on: limit, in: try FixedContext.british()) == "Rises to 45 min at 20:55")
        #expect(LimitText.pending(today, on: limit, in: try FixedContext.american())
            == "Rises to 45 min at \(FixedContext.twelveHour("8:55", "PM"))")
    }

    @Test func aRaiseOnAnotherDayIsGivenItsWait() throws {
        let limit = try youTube()
        let raise = Change.updateLimit(limitID: limit.id, definition: try youTube(minutes: 45).definition)
        let tomorrow = try pending(raise, at: "2026-11-20T09:00:00Z")
        #expect(LimitText.pending(tomorrow, on: limit, in: try FixedContext.british()) == "Rises to 45 min in 23 h")
    }

    @Test func aRaiseOfOpensIsGivenItsTimeOrItsWait() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com"))
        let raise = Change.updateLimit(limitID: limit.id, definition: try Fixture.opensLimit("X", site: "x.com", count: 8))
        let today = try pending(raise, at: "2026-11-19T20:55:00Z")
        #expect(LimitText.pending(today, on: limit, in: try FixedContext.british()) == "More opens at 20:55")
        let tomorrow = try pending(raise, at: "2026-11-20T09:00:00Z")
        #expect(LimitText.pending(tomorrow, on: limit, in: try FixedContext.british()) == "More opens in 23 h")
    }

    @Test func aSwitchBetweenTimeAndOpensChanges() throws {
        let limit = try youTube()
        let opens = Change.updateLimit(limitID: limit.id, definition: try Fixture.opensLimit("YouTube", site: "youtube.com"))
        let today = try pending(opens, at: "2026-11-19T20:55:00Z")
        let wait = PendingText.wait(of: today, in: try FixedContext.british())
        #expect(LimitText.pending(today, on: limit, in: try FixedContext.british()) == "Changes in \(wait)",
                "never a time of day, unlike a raise")
        let tomorrow = try pending(opens, at: "2026-11-20T09:00:00Z")
        #expect(LimitText.pending(tomorrow, on: limit, in: try FixedContext.british()) == "Changes in 23 h")
    }

    @Test func todayIsTheContextsDay() throws {
        let limit = try youTube()
        let raise = Change.updateLimit(limitID: limit.id, definition: try youTube(minutes: 45).definition)
        // 23:30 UTC on the 19th is still today in UTC, but 08:30 tomorrow in Tokyo.
        let lateEvening = try pending(raise, at: "2026-11-19T23:30:00Z")
        #expect(LimitText.pending(lateEvening, on: limit, in: try FixedContext.british()) == "Rises to 45 min at 23:30")
        let tokyo = try FixedContext.british(timeZone: "Asia/Tokyo")
        #expect(LimitText.pending(lateEvening, on: limit, in: tokyo) == "Rises to 45 min in 13 h")
    }

    @Test func theWaitCountsDownFromTheContextsMoment() throws {
        let limit = try youTube()
        let deletion = try pending(.deleteLimit(limitID: limit.id), at: "2026-11-20T09:00:00Z")
        #expect(LimitText.pending(deletion, on: limit, in: try FixedContext.british(at: "2026-11-20T08:15:00Z"))
            == "Deleted in 45 min")
    }

    @Test func aDeletionAndAChangeOfSubject() throws {
        let limit = try youTube()
        let deletion = try pending(.deleteLimit(limitID: limit.id), at: "2026-11-20T09:00:00Z")
        #expect(LimitText.pending(deletion, on: limit, in: try FixedContext.british()) == "Deleted in 23 h")
        let moved = Change.updateLimit(
            limitID: limit.id, definition: try Fixture.limit("YouTube", site: "x.com", minutes: 30)
        )
        let move = try pending(moved, at: "2026-11-19T10:30:00Z")
        #expect(LimitText.pending(move, on: limit, in: try FixedContext.british()) == "Changes in 30 min")
    }

    @Test func aMixedRaiseRisesAndADroppedSiteChanges() throws {
        let limit = DailyLimit(
            id: UUID(), definition: try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com"], minutes: 30)
        )
        let raise = Change.updateLimit(
            limitID: limit.id,
            definition: try Fixture.limit("Mixed", lists: [social.id], sites: ["x.com", "reddit.com"], minutes: 45)
        )
        let raisePending = try pending(raise, at: "2026-11-20T09:00:00Z")
        #expect(try LimitText.pending(raisePending, on: limit, in: FixedContext.british())
            == "Rises to 45 min in 23 h")
        let dropped = Change.updateLimit(
            limitID: limit.id, definition: try Fixture.limit("Mixed", lists: [social.id], sites: [], minutes: 45)
        )
        let droppedPending = try pending(dropped, at: "2026-11-20T09:00:00Z")
        #expect(try LimitText.pending(droppedPending, on: limit, in: FixedContext.british())
            == "Changes in 23 h")
        // A legacy site limit raised through its mixed form is still a raise.
        let site = try youTube()
        let legacyRaise = Change.updateLimit(
            limitID: site.id, definition: try Fixture.limit("YouTube", lists: [], sites: ["youtube.com"], minutes: 45)
        )
        let legacyRaisePending = try pending(legacyRaise, at: "2026-11-20T09:00:00Z")
        #expect(try LimitText.pending(legacyRaisePending, on: site, in: FixedContext.british())
            == "Rises to 45 min in 23 h")
    }

    @Test func todayAddsUpEveryLimit() throws {
        let youTube = status(try youTube(), usedMinutes: 12)
        let videoLimit = DailyLimit(id: UUID(), definition: Fixture.limit("Video", list: UUID(), minutes: 60))
        let video = status(videoLimit, usedMinutes: 30)
        #expect(LimitText.todayHeadline(of: []) == "No limits yet")
        #expect(LimitText.todayHeadline(of: [youTube, video]) == "42 of 90 minutes used")
    }

    /// An opens limit of 5 opens of 20 min with a gap of 30, as the daemon reports it.
    private func opens(
        _ name: String = "X", site: String = "x.com", count: Int = 5, used: Int,
        openEnd: String? = nil, nextOpen: String? = nil
    ) throws -> LimitStatus {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.opensLimit(name, site: site, count: count))
        let opens = OpensStatus(
            used: used, openEndTime: try openEnd.map(Fixture.date), nextOpenTime: try nextOpen.map(Fixture.date)
        )
        return LimitStatus(limit: limit, usedSeconds: 0, isUsedUp: used >= count && openEnd == nil, opens: opens)
    }

    @Test func anOpensLimitSaysWhatEachOpenGives() throws {
        #expect(LimitText.allowance(of: try Fixture.opensLimit("X", site: "x.com")) == "5 opens of 20 min")
        #expect(LimitText.allowance(of: try Fixture.opensLimit("X", site: "x.com", count: 1, minutesEach: 45))
            == "1 open of 45 min")
        #expect(LimitText.allowance(of: try youTube().definition) == nil)
        #expect(LimitText.openButtonTitle(minutesEach: 20) == "Open for 20 min")
        #expect(LimitText.openButtonAccessibilityLabel(name: "X", minutesEach: 20) == "Open X for 20 min")
    }

    @Test func theUsageOfAnOpensLimit() throws {
        #expect(LimitText.usage(of: try opens(used: 2)) == "2 of 5 opens")
        #expect(LimitText.usage(of: try opens(used: 7)) == "5 of 5 opens", "never more than the count")
    }

    /// Each opens case words the same whether or not usage is measured; a time limit beside
    /// it is blocked for now while it is not.
    private func expectOpensWording(
        _ status: LimitStatus, state: String, brief: String, briefest: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let context = try FixedContext.british()
        for isUsageMeasured in [true, false] {
            #expect(LimitText.state(of: status, isUsageMeasured: isUsageMeasured, in: context) == state,
                    sourceLocation: sourceLocation)
            #expect(LimitText.brief(of: status, isUsageMeasured: isUsageMeasured, in: context) == brief,
                    sourceLocation: sourceLocation)
            #expect(LimitText.briefest(of: status, isUsageMeasured: isUsageMeasured, in: context) == briefest,
                    sourceLocation: sourceLocation)
        }
        let beside = self.status(try youTube(), usedMinutes: 12)
        #expect(LimitText.state(of: beside, isUsageMeasured: false, in: context) == "Blocked for now",
                sourceLocation: sourceLocation)
    }

    @Test func anOpenThatRuns() throws {
        try expectOpensWording(
            try opens(used: 2, openEnd: "2026-11-19T10:14:00Z"),
            state: "Open · 14 min left", brief: "Open · 14 min left · 3 of 5 left", briefest: "Open · 14 min left"
        )
    }

    @Test func anOpensLimitWaitingOutItsGap() throws {
        try expectOpensWording(
            try opens(used: 2, nextOpen: "2026-11-19T10:31:00Z"),
            state: "Can open again at 10:31", brief: "Next open at 10:31", briefest: "Next at 10:31"
        )
        let status = try opens(used: 2, nextOpen: "2026-11-19T15:31:00Z")
        #expect(LimitText.state(of: status, isUsageMeasured: true, in: try FixedContext.american())
            == "Can open again at \(FixedContext.twelveHour("3:31", "PM"))")
    }

    @Test func anOpensLimitWithNoOpensLeft() throws {
        try expectOpensWording(
            try opens(used: 5, nextOpen: "2026-11-19T10:31:00Z"),
            state: "Blocked until tomorrow", brief: "No opens left", briefest: "No opens left"
        )
    }

    @Test func anIdleOpensLimit() throws {
        try expectOpensWording(
            try opens(used: 2), state: "3 of 5 left", brief: "3 of 5 opens left", briefest: "3 of 5 left"
        )
    }

    @Test func todayAddsUpTimeAndOpensApart() throws {
        let timeLimit = status(
            DailyLimit(id: UUID(), definition: Fixture.limit("Video", list: UUID(), minutes: 60)), usedMinutes: 21
        )
        let x = try opens(used: 2)
        let reddit = try opens("Reddit", site: "reddit.com", count: 7, used: 5)
        #expect(LimitText.todayHeadline(of: [timeLimit]) == "21 of 60 minutes used")
        #expect(LimitText.todayHeadline(of: [x, reddit]) == "7 of 12 opens used")
        #expect(LimitText.todayHeadline(of: [x, timeLimit, reddit]) == "21 of 60 minutes and 7 of 12 opens used")
        #expect(LimitText.todayHeadline(of: [try opens(count: 1, used: 0)]) == "0 of 1 open used")
        #expect(LimitText.todayHeadline(of: []) == "No limits yet")
    }

    @Test func theOpensThatRunOrAreUsedUpAreSummed() throws {
        let context = try FixedContext.british()
        let running = try opens(used: 2, openEnd: "2026-11-19T14:20:00Z")
        let usedUp = try opens("Video", site: "youtube.com", used: 5)
        let idle = try opens("Reddit", site: "reddit.com", used: 1)
        let waiting = try opens("News", site: "example.org", used: 1, nextOpen: "2026-11-19T10:31:00Z")
        let timeLimit = status(try youTube(), usedMinutes: 30, isUsedUp: true)
        #expect(LimitText.opensSummary(of: [running, idle, usedUp], in: context)
            == "X is open until 14:20. Video has no opens left until tomorrow.")
        #expect(LimitText.opensSummary(of: [usedUp], in: context) == "Video has no opens left until tomorrow.")
        #expect(LimitText.opensSummary(of: [idle, waiting, timeLimit], in: context) == nil)
        #expect(LimitText.opensSummary(of: [], in: context) == nil)
    }

    @Test func usedUpLimitsAreNamedUpToTwo() throws {
        let context = try FixedContext.british()
        let named = { (name: String, isUsedUp: Bool) in
            self.status(
                DailyLimit(id: UUID(), definition: Fixture.limit(name, list: UUID(), minutes: 30)),
                usedMinutes: isUsedUp ? 30 : 0, isUsedUp: isUsedUp
            )
        }
        #expect(LimitText.usedUpSummary(of: [named("YouTube", false)], in: context) == "Nothing is used up yet.")
        #expect(LimitText.usedUpSummary(of: [named("YouTube", true), named("Video", false)], in: context)
            == "YouTube is used up and blocked until tomorrow.")
        #expect(LimitText.usedUpSummary(of: [named("YouTube", true), named("Video", true)], in: context)
            == "YouTube and Video are used up and blocked until tomorrow.")
        #expect(LimitText.usedUpSummary(of: ["YouTube", "Video", "News"].map { named($0, true) }, in: context)
            == "3 limits are used up and blocked until tomorrow.")
    }

    @Test func anOpensLimitWithEveryOpenUsedIsNotCalledUsedUpTwice() throws {
        let context = try FixedContext.british()
        let usedUpOpens = try opens("Video", site: "youtube.com", used: 5)
        let usedUpTime = status(try youTube(), usedMinutes: 30, isUsedUp: true)
        #expect(LimitText.usedUpSummary(of: [usedUpOpens], in: context) == nil)
        #expect(LimitText.usedUpSummary(of: [usedUpOpens, usedUpTime], in: context)
            == "YouTube is used up and blocked until tomorrow.")
    }

    @Test func nothingIsNotSaidWhileAnOpensLimitHasNoneLeft() throws {
        let context = try FixedContext.british()
        let usedUpOpens = try opens("Video", site: "youtube.com", used: 5)
        let openOpens = try opens("Social", site: "x.com", used: 2)
        let timeLeft = status(try youTube(), usedMinutes: 12)
        #expect(LimitText.usedUpSummary(of: [usedUpOpens, timeLeft], in: context)
            == "No time limit is used up yet.")
        #expect(LimitText.usedUpSummary(of: [openOpens, timeLeft], in: context) == "Nothing is used up yet.")
        #expect(LimitText.usedUpSummary(of: [openOpens], in: context) == "Nothing is used up yet.")
    }

    @Test func unmeasuredUsageNamesOnlyTheLimitsItBlocks() throws {
        let context = try FixedContext.british()
        let youTube = status(try youTube(), usedMinutes: 12)
        let usedUp = status(
            DailyLimit(id: UUID(), definition: Fixture.limit("Video", list: UUID(), minutes: 30)),
            usedMinutes: 30, isUsedUp: true
        )
        let news = status(
            DailyLimit(id: UUID(), definition: Fixture.limit("News", list: UUID(), minutes: 30)), usedMinutes: 0
        )
        let social = status(
            DailyLimit(id: UUID(), definition: Fixture.limit("Social", list: UUID(), minutes: 30)), usedMinutes: 0
        )
        let x = try opens(used: 2)
        let measuring = "Bastion cannot measure usage right now, so"
        #expect(LimitText.unmeasuredSummary(of: [], hasBrowserProblem: false, in: context) == nil)
        #expect(
            LimitText.unmeasuredSummary(of: [x], hasBrowserProblem: false, in: context) == nil, "opens count no time"
        )
        #expect(LimitText.unmeasuredSummary(of: [usedUp], hasBrowserProblem: false, in: context) == nil)
        #expect(LimitText.unmeasuredSummary(of: [youTube, usedUp], hasBrowserProblem: false, in: context)
            == "\(measuring) every site with a limit is blocked for now.")
        #expect(LimitText.unmeasuredSummary(of: [youTube], hasBrowserProblem: true, in: context)
            == "Bastion cannot read every browser, so every site with a limit is blocked for now. Settings says why.")
        #expect(LimitText.unmeasuredSummary(of: [youTube, x], hasBrowserProblem: false, in: context)
            == "\(measuring) YouTube is blocked for now.")
        #expect(LimitText.unmeasuredSummary(of: [youTube, news, x], hasBrowserProblem: false, in: context)
            == "\(measuring) YouTube and News are blocked for now.")
        #expect(LimitText.unmeasuredSummary(of: [youTube, news, social, x], hasBrowserProblem: false, in: context)
            == "\(measuring) 3 limits are blocked for now.")
    }

    @Test func whyALimitCannotBeSaved() {
        #expect(LimitText.reason(for: .missingName) == "Give the limit a name.")
        #expect(LimitText.reason(for: .nameTooLong) == "That name is too long.")
        #expect(LimitText.reason(for: .minutesOutOfRange) == "Choose between 1 minute and 24 hours a day.")
        #expect(LimitText.reason(for: .nothingChosen) == "Choose lists or add sites.")
        #expect(LimitText.reason(for: .tooManySites) == "A limit can cover at most 100 sites of its own.")
        #expect(LimitText.reason(for: .opensOutOfRange) == "Choose between 1 and 50 opens a day.")
        #expect(LimitText.reason(for: .openMinutesOutOfRange) == "Each open lasts between 1 minute and 4 hours.")
        #expect(LimitText.reason(for: .gapOutOfRange) == "The gap between opens can be at most 24 hours.")
    }
}
