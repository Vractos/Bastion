import BastionCore
import BastionTestSupport
import BastionWording
import Foundation
import Testing

/// What a cooldown means where a change is made, with the usual waits and with none.
@Suite struct CooldownTextTests {
    private let day: Double = 24 * 60 * 60
    private let social = UUID()
    /// Mondays from 9:00 to 18:00, on Social.
    private var workHours: ScheduleDefinition {
        Fixture.schedule("Work hours", lists: [social], on: [.monday], from: 9, to: 18)
    }

    @Test func aWaitIsNamedWhereSomethingBlocksLess() {
        #expect(CooldownText.addSiteHelp(looseningCooldown: day) == "Adding a site is instant. Removing one takes 24 hours.")
        #expect(CooldownText.alwaysOnNote(looseningCooldown: day)
            == "On at all times. Switching off or removing takes 24 hours.")
        #expect(CooldownText.newListNote(looseningCooldown: day) == "Untick anything you don’t want; nothing is "
            + "blocked yet. Once the list exists, adding is instant and removing takes 24 hours.")
        #expect(CooldownText.limitsFootnote(looseningCooldown: day)
            == "Lowering a limit is instant. Raising one, or allowing more opens, takes 24 hours. Limits reset at midnight.")
        #expect(CooldownText.schedulesFootnote(looseningCooldown: day) == "Each line shows the blocked hours of a "
            + "day, midnight to midnight. Making a schedule longer is instant. Shortening or deleting one takes 24 hours.")
        #expect(CooldownText.cooldownsFootnote(looseningCooldown: day) == "Shortening a cooldown also waits 24 hours.")
    }

    @Test func aCooldownUnderAMinuteIsWordedAsInstant() {
        #expect(CooldownText.addSiteHelp(looseningCooldown: 0) == "Adding or removing a site is instant.")
        #expect(CooldownText.alwaysOnNote(looseningCooldown: 0) == "On at all times.")
        #expect(CooldownText.newListNote(looseningCooldown: 30) == "Untick anything you don’t want; nothing is "
            + "blocked yet. Once the list exists, adding and removing are instant.")
        #expect(CooldownText.limitsFootnote(looseningCooldown: 0) == "Changes to a limit are instant. Limits reset at midnight.")
        #expect(CooldownText.schedulesFootnote(looseningCooldown: 0) == "Each line shows the blocked hours of a day, "
            + "midnight to midnight. Changes to a schedule are instant.")
        #expect(CooldownText.cooldownsFootnote(looseningCooldown: 0) == "Shortening a cooldown applies at once.")
    }

    @Test func aScheduleEditThatOnlyBlocksMoreAppliesAtOnce() {
        let longer = Fixture.schedule("Work hours", lists: [social], on: [.monday, .tuesday], from: 9, to: 18)
        #expect(CooldownText.scheduleEditNote(from: workHours, to: longer, looseningCooldown: day)
            == "Saving applies at once: it only blocks more. Taking a site away, or shortening the hours, takes 24 hours.")
        #expect(CooldownText.scheduleEditNote(from: workHours, to: longer, looseningCooldown: 0)
            == "This takes effect at once.")
    }

    @Test func theEndEarlyWait() {
        #expect(CooldownText.normalSessionNote(endEarlyWait: 600) == "Can be ended early, after a 10-minute wait.")
        #expect(CooldownText.normalSessionNote(endEarlyWait: 0) == "Can be ended early at any time.")
        #expect(CooldownText.endEarlyNote(endEarlyWait: 600) == "Ends the session after a 10-minute wait.")
        #expect(CooldownText.endEarlyNote(endEarlyWait: 0) == "Ends the session right away.")
    }

    @Test func anEditWaitsOnlyWhenItBlocksLess() {
        let shorter = Fixture.schedule("Work hours", lists: [social], on: [.monday], from: 10, to: 18)
        let renamed = Fixture.schedule("Office", lists: [social], on: [.monday], from: 9, to: 18)
        #expect(CooldownText.scheduleEditNote(from: workHours, to: shorter, looseningCooldown: day)
            == "This blocks less than before, so it takes effect in 24 hours.")
        #expect(CooldownText.scheduleEditNote(from: workHours, to: renamed, looseningCooldown: day)
            == "This takes effect at once.", "a new name alone neither blocks less nor more")
        #expect(CooldownText.scheduleEditNote(from: workHours, to: shorter, looseningCooldown: 0)
            == "This takes effect at once.")
    }

    @Test func aLimitEditIsWordedByWhyItBlocksLess() {
        #expect(CooldownText.limitEditNote(loosening: .raisesMinutes, looseningCooldown: day)
            == "A higher limit blocks less than before, so this takes effect in 24 hours.")
        #expect(CooldownText.limitEditNote(loosening: .dropsSites, looseningCooldown: day)
            == "Removing a site or a list blocks less than before, so this takes effect in 24 hours.")
        #expect(CooldownText.limitEditNote(loosening: nil, looseningCooldown: day) == "This takes effect at once.")
        #expect(CooldownText.limitEditNote(loosening: .dropsSites, looseningCooldown: 0)
            == "This takes effect at once.")
    }

    @Test func anOpensEditIsWordedByWhyItBlocksLess() {
        #expect(CooldownText.limitEditNote(loosening: .changesKind, looseningCooldown: day)
            == "Switching between time and opens blocks less than before, so this takes effect in 24 hours.")
        #expect(CooldownText.limitEditNote(loosening: .raisesOpens, looseningCooldown: day)
            == "More, longer or closer opens than today’s take 24 hours. Fewer, shorter or further apart apply at once.")
        #expect(CooldownText.limitEditNote(loosening: .changesKind, looseningCooldown: 0) == "This takes effect at once.")
        #expect(CooldownText.limitEditNote(loosening: .raisesOpens, looseningCooldown: 0) == "This takes effect at once.")
    }
}
