import BastionCore

/// What a cooldown means where a change is made: that it is instant, or how long the part
/// that blocks less waits. A cooldown under a minute is worded as instant
/// (`DurationText.waitWords`, `DurationText.minuteAdjective`).
public enum CooldownText {
    private static let atOnce = "This takes effect at once."

    /// Under the field that adds a site: `Adding a site is instant. Removing one takes 24 hours.`
    public static func addSiteHelp(looseningCooldown seconds: Double) -> String {
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "Adding or removing a site is instant."
        }
        return "Adding a site is instant. Removing one takes \(wait)."
    }

    /// Under the Always-on list and the preset: `On at all times. Switching off or removing
    /// takes 24 hours.`
    public static func alwaysOnNote(looseningCooldown seconds: Double) -> String {
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "On at all times."
        }
        return "On at all times. Switching off or removing takes \(wait)."
    }

    /// The New list sheet's note once a starter is chosen.
    public static func newListNote(looseningCooldown seconds: Double) -> String {
        let untick = "Untick anything you don’t want; nothing is blocked yet."
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "\(untick) Once the list exists, adding and removing are instant."
        }
        return "\(untick) Once the list exists, adding is instant and removing takes \(wait)."
    }

    /// Under the limits: `Lowering a limit is instant. Raising one, or allowing more opens,
    /// takes 24 hours. Limits reset at midnight.`
    public static func limitsFootnote(looseningCooldown seconds: Double) -> String {
        let reset = "Limits reset at midnight."
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "Changes to a limit are instant. \(reset)"
        }
        return "Lowering a limit is instant. Raising one, or allowing more opens, takes \(wait). \(reset)"
    }

    /// Under the schedules, after what their lines show.
    public static func schedulesFootnote(looseningCooldown seconds: Double) -> String {
        let line = "Each line shows the blocked hours of a day, midnight to midnight."
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "\(line) Changes to a schedule are instant."
        }
        return "\(line) Making a schedule longer is instant. Shortening or deleting one takes \(wait)."
    }

    /// Under the cooldowns themselves: `Shortening a cooldown also waits 24 hours.`
    public static func cooldownsFootnote(looseningCooldown seconds: Double) -> String {
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "Shortening a cooldown applies at once."
        }
        return "Shortening a cooldown also waits \(wait)."
    }

    /// What a Normal session allows: `Can be ended early, after a 10-minute wait.`
    public static func normalSessionNote(endEarlyWait seconds: Double) -> String {
        guard let waitLength = DurationText.minuteAdjective(forDuration: seconds) else {
            return "Can be ended early at any time."
        }
        return "Can be ended early, after a \(waitLength) wait."
    }

    /// Beside End early: `Ends the session after a 10-minute wait.`
    public static func endEarlyNote(endEarlyWait seconds: Double) -> String {
        guard let waitLength = DurationText.minuteAdjective(forDuration: seconds) else {
            return "Ends the session right away."
        }
        return "Ends the session after a \(waitLength) wait."
    }

    /// What saving an edit of a schedule does, once it changes something: an edit that blocks
    /// less waits; one that only blocks more applies at once and says what would wait; one
    /// that is neither (a change of name alone) applies at once. Both directions are
    /// `ScheduleDefinition.blocksLess(than:)`, the daemon's rule.
    public static func scheduleEditNote(
        from existing: ScheduleDefinition, to new: ScheduleDefinition, looseningCooldown seconds: Double
    ) -> String {
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return atOnce
        }
        if new.blocksLess(than: existing) {
            return "This blocks less than before, so it takes effect in \(wait)."
        }
        if existing.blocksLess(than: new) {
            return "Saving applies at once: it only blocks more. Taking a site away, or shortening the hours, "
                + "takes \(wait)."
        }
        return atOnce
    }

    /// What saving an edit of a limit does, once it changes something: one that drops a site
    /// or a list, switches between time and opens, raises the limit, or gives more, longer or
    /// closer opens, waits. The reason is `LimitDefinition.loosening(from:)`,
    /// the daemon's rule.
    public static func limitEditNote(loosening: LimitLoosening?, looseningCooldown seconds: Double) -> String {
        guard let loosening, let wait = DurationText.waitWords(forDuration: seconds) else {
            return atOnce
        }
        switch loosening {
        case .dropsSites:
            return "Removing a site or a list blocks less than before, so this takes effect in \(wait)."
        case .changesKind:
            return "Switching between time and opens blocks less than before, so this takes effect in \(wait)."
        case .raisesMinutes:
            return "A higher limit blocks less than before, so this takes effect in \(wait)."
        case .raisesOpens:
            return "More, longer or closer opens than today’s take \(wait). "
                + "Fewer, shorter or further apart apply at once."
        }
    }
}
