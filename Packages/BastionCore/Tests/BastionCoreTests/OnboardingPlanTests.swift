import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct OnboardingPlanTests {
    /// A fresh Mac: the service answers, nothing else is done.
    private var fresh: OnboardingFacts {
        OnboardingFacts(
            isProtectionRunning: true, browserConsents: [.notAsked, .allowed], isNotificationPermissionAnswered: false,
            hasBlocks: false
        )
    }

    @Test func aStepWhoseJobIsDoneIsSkipped() {
        // The service answers, so Get started goes straight to the browsers.
        #expect(OnboardingPlan.step(after: .welcome, facts: fresh) == .browsers)
        #expect(OnboardingPlan.step(after: .browsers, facts: fresh) == .notifications)
        #expect(OnboardingPlan.step(after: .notifications, facts: fresh) == .firstList)
        #expect(OnboardingPlan.step(after: .firstList, facts: fresh) == .menuBar)
    }

    @Test func theProtectionStepIsShownWhileTheServiceDoesNotAnswer() {
        var facts = fresh
        facts.isProtectionRunning = false
        #expect(OnboardingPlan.step(after: .welcome, facts: facts) == .protection)
    }

    @Test func browsersAreDoneOnlyWhenEveryOneIsAllowed() {
        var facts = fresh
        facts.browserConsents = [.allowed, .denied]
        #expect(!OnboardingPlan.isDone(.browsers, facts: facts))
        facts.browserConsents = [.allowed, .notRunning]
        #expect(!OnboardingPlan.isDone(.browsers, facts: facts))
        facts.browserConsents = [.allowed, .allowed]
        #expect(OnboardingPlan.isDone(.browsers, facts: facts))
    }

    @Test func noBrowserToAskAboutSkipsTheBrowserStep() {
        var facts = fresh
        facts.browserConsents = []
        #expect(OnboardingPlan.step(after: .protection, facts: facts) == .notifications)
    }

    @Test func anAnsweredPermissionAndExistingListsAreSkipped() {
        var facts = fresh
        facts.isNotificationPermissionAnswered = true
        facts.hasBlocks = true
        #expect(OnboardingPlan.step(after: .browsers, facts: facts) == .menuBar)
    }

    @Test func theMenuBarIsNeverSkippedAndNothingComesAfterIt() {
        let everythingDone = OnboardingFacts(
            isProtectionRunning: true, browserConsents: [.allowed], isNotificationPermissionAnswered: true,
            hasBlocks: true
        )
        #expect(OnboardingPlan.step(after: .welcome, facts: everythingDone) == .menuBar)
        #expect(OnboardingPlan.step(after: .menuBar, facts: everythingDone) == nil)
    }

    @Test func theProgressLineFillsUpToTheStepItselfAndHasNoSegmentForTheWelcome() {
        #expect(OnboardingStep.progressSteps.count == 5)
        #expect(OnboardingStep.welcome.filledProgressSegments == 0)
        #expect(OnboardingStep.protection.filledProgressSegments == 1)
        #expect(OnboardingStep.browsers.filledProgressSegments == 2)
        #expect(OnboardingStep.menuBar.filledProgressSegments == 5)
    }

    @Test func aMacWithNothingSetUpIsShownOnboarding() {
        #expect(!OnboardingPlan.isAlreadySetUp(StatusPicture().snapshot))
    }

    @Test func anyListScheduleOrLimitMeansTheMacWasSetUpBefore() throws {
        let social = BlockList(id: UUID(), name: "Social", rules: [try Fixture.rule("x.com")])
        #expect(OnboardingPlan.isAlreadySetUp(StatusPicture(lists: [social]).snapshot))
        let schedule = Schedule(
            id: UUID(), definition: Fixture.schedule("Work hours", lists: [social.id], on: [.monday], from: 9, to: 18)
        )
        #expect(OnboardingPlan.isAlreadySetUp(StatusPicture(schedules: [schedule]).snapshot))
    }

    @Test func anAlwaysOnSiteOrThePresetAloneMeansTheMacWasSetUpBefore() throws {
        func snapshot(alwaysOn: [DomainRule], preset: Bool) -> StatusSnapshot {
            StatusSnapshot(
                lists: [], alwaysOnRules: alwaysOn, isAdultPresetEnabled: preset, cooldowns: Cooldowns(), session: nil,
                pendingChanges: [], activeBlocks: ActiveBlocks(sources: [], includesAdultPreset: preset)
            )
        }
        #expect(OnboardingPlan.isAlreadySetUp(snapshot(alwaysOn: [try Fixture.rule("example.org")], preset: false)))
        #expect(OnboardingPlan.isAlreadySetUp(snapshot(alwaysOn: [], preset: true)))
    }
}
