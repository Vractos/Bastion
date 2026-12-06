import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

@Suite struct OnboardingTextTests {
    private let day: Double = 24 * 60 * 60

    private func starter(_ name: String, sites: Int) throws -> StarterList {
        let domains = try (0..<sites).map { try Fixture.domain("site\($0).example.org") }
        return StarterList(id: name.lowercased(), name: name, sites: domains.map { StarterSite(domain: $0) })
    }

    @Test func theLedeNamesTheWaitFromTheCooldown() {
        #expect(OnboardingText.firstListLede(looseningCooldown: day)
            == "Pick where to start. You can change the sites later: adding one is instant, taking one away waits 24 hours.")
        #expect(OnboardingText.firstListLede(looseningCooldown: 0)
            == "Pick where to start. You can change the sites later, at any time.")
    }

    @Test func theNotificationsLedeNamesTheDecidersWarningTime() {
        #expect(OnboardingText.notificationsLede
            == "A banner when a session ends, 5 minutes before a daily limit runs out, and when a waiting change takes effect. Never a sound.")
        #expect(OnboardingText.notificationsLede.contains(NotificationText.lowRemainingWords))
    }

    @Test func theSummaryNamesTheListsAndCountsTheirSites() throws {
        let context = try FixedContext.british()
        let two = FirstListChoice(
            starters: [try starter("Social", sites: 6), try starter("Video", sites: 3)], includesAdultPreset: false
        )
        #expect(OnboardingText.firstListSummary(two, in: context)
            == "Creates “Social” and “Video” with 9 sites. They’re blocked during sessions you start.")
        let one = FirstListChoice(starters: [try starter("News", sites: 1)], includesAdultPreset: true)
        #expect(OnboardingText.firstListSummary(one, in: context)
            == "Creates “News” with 1 site. It’s blocked during sessions you start. Adult content is blocked at all times.")
    }

    @Test func thePresetAloneAndNothingChosen() throws {
        let context = try FixedContext.british()
        let preset = FirstListChoice(starters: [], includesAdultPreset: true)
        #expect(OnboardingText.firstListSummary(preset, in: context) == "Adult content is blocked at all times.")
        #expect(OnboardingText.firstListSummary(FirstListChoice(starters: [], includesAdultPreset: false), in: context) == nil)
    }

    @Test func theButtonSaysWhatItCreates() throws {
        let social = try starter("Social", sites: 6)
        let video = try starter("Video", sites: 3)
        #expect(OnboardingText.firstListAction(FirstListChoice(starters: [social, video], includesAdultPreset: true))
            == "Create 2 lists")
        #expect(OnboardingText.firstListAction(FirstListChoice(starters: [social], includesAdultPreset: false))
            == "Create list")
        #expect(OnboardingText.firstListAction(FirstListChoice(starters: [], includesAdultPreset: true))
            == "Turn on Adult content")
        #expect(OnboardingText.firstListAction(FirstListChoice(starters: [], includesAdultPreset: false))
            == "Create lists")
    }
}
