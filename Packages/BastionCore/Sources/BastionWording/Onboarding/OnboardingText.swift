import BastionCore

/// The onboarding sentences built from data. The fixed ones stay with the views.
public enum OnboardingText {
    /// Under the notifications title: `A banner when a session ends, 5 minutes before a daily
    /// limit runs out, and when a waiting change takes effect. Never a sound.` The warning's
    /// time is the decider's own threshold (`NotificationText.lowRemainingWords`), so this
    /// cannot name a different one from the banner and its setting.
    public static var notificationsLede: String {
        "A banner when a session ends, \(NotificationText.lowRemainingWords) before a daily limit runs out, "
            + "and when a waiting change takes effect. Never a sound."
    }

    /// Under the first-list title: `Pick where to start. You can change the sites later:
    /// adding one is instant, taking one away waits 24 hours.`
    public static func firstListLede(looseningCooldown seconds: Double) -> String {
        let start = "Pick where to start. You can change the sites later"
        guard let wait = DurationText.waitWords(forDuration: seconds) else {
            return "\(start), at any time."
        }
        return "\(start): adding one is instant, taking one away waits \(wait)."
    }

    /// What the choice will do, under it: `Creates “Social” and “Video” with 9 sites. They’re
    /// blocked during sessions you start.` `nil` while nothing is chosen.
    public static func firstListSummary(_ choice: FirstListChoice, in context: WordingContext = .current) -> String? {
        var sentences: [String] = []
        if !choice.starters.isEmpty {
            let names = NamesText.joined(choice.starters.map { "“\($0.name)”" }, in: context)
            let sites = SiteCountText.text(choice.siteCount)
            let blocked = CountText.form(
                choice.starters.count, one: "It’s blocked", other: "They’re blocked"
            )
            sentences.append("Creates \(names) with \(sites). \(blocked) during sessions you start.")
        }
        if choice.includesAdultPreset {
            sentences.append("Adult content is blocked at all times.")
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: " ")
    }

    /// The step's main button: `Create 2 lists`, `Create list`, `Turn on Adult content`;
    /// `Create lists` (disabled) while nothing is chosen.
    public static func firstListAction(_ choice: FirstListChoice) -> String {
        switch choice.starters.count {
        case 0:
            choice.includesAdultPreset ? "Turn on Adult content" : "Create lists"
        case 1:
            "Create list"
        default:
            "Create \(choice.starters.count) lists"
        }
    }
}
