import BastionCore
import Foundation

/// The words of the alert that confirms deleting a list. What happens is taken from
/// `ListDeletionConsequences`, which runs the functions the daemon's `apply(.deleteList)`
/// runs; only the wording is chosen here.
public struct ListDeletionText: Sendable {
    let listName: String
    let siteCount: Int
    let consequences: ListDeletionConsequences
    let looseningCooldown: Double
    /// Its locale joins the names of several schedules: `Work hours and Evening wind-down`.
    let context: WordingContext

    /// The words for deleting `list` as things stand in `snapshot`. The Block lists screen's
    /// alert and its preview both build them here, so the preview shows the screen's words.
    public init(deleting list: BlockList, in snapshot: StatusSnapshot, context: WordingContext = .current) {
        self.init(
            deleting: list, schedules: snapshot.schedules, limits: snapshot.limits.map(\.limit),
            looseningCooldown: snapshot.cooldowns.loosening, context: context
        )
    }

    /// The same from the parts of a snapshot the words depend on, for a screen that keeps
    /// them apart (`AppModel`).
    public init(
        deleting list: BlockList, schedules: [Schedule], limits: [DailyLimit], looseningCooldown: Double,
        context: WordingContext = .current
    ) {
        listName = list.name
        siteCount = list.rules.count
        consequences = ListDeletionConsequences(deleting: list, schedules: schedules, limits: limits)
        self.looseningCooldown = looseningCooldown
        self.context = context
    }

    /// `Delete “Social”?`
    public var title: String {
        "Delete “\(listName)”?"
    }

    /// `Delete in 24 hours`, or `Delete` when it goes at once.
    public var deleteButtonTitle: String {
        guard let wait else {
            return "Delete"
        }
        return "Delete in \(wait)"
    }

    /// "It has 6 sites, so deleting it takes 24 hours. Until then it blocks exactly as it
    /// does now. After that, Work hours stops blocking these sites." and, when they apply,
    /// "Work hours will have no lists left.", "Its daily limit is deleted too." and "The
    /// “Mixed” limit keeps its other sites."
    public var message: String {
        var sentences: [String]
        if let wait {
            sentences = [
                "It has \(SiteCountText.text(siteCount)), so deleting it takes \(wait).",
                "Until then it blocks exactly as it does now.",
                "After that, \(schedulesThatStop ?? "it stops") blocking these sites.",
            ]
        } else if siteCount > 0 {
            // A cooldown under a minute is worded as instant everywhere.
            sentences = ["It has \(SiteCountText.text(siteCount)), and it is deleted right away."]
            if let stopping = schedulesThatStop {
                sentences.append("\(stopping) blocking these sites.")
            }
        } else {
            sentences = ["It has no sites, so it is deleted right away."]
            if let stopping = schedulesThatStop {
                sentences.append("\(stopping) using it.")
            }
        }
        if let emptied = scheduleNames(consequences.schedulesLeftWithoutLists) {
            sentences.append("\(emptied) will have no lists left.")
        }
        let limitCount = consequences.deletedLimits.count
        if limitCount > 0 {
            sentences.append(CountText.form(
                limitCount,
                one: "Its daily limit is deleted too.",
                other: "Its \(limitCount) daily limits are deleted too."
            ))
        }
        let losing = consequences.limitsLosingList
        if let first = losing.first {
            sentences.append(CountText.form(
                losing.count,
                one: "The “\(first.definition.name)” limit keeps its other sites.",
                other: "\(losing.count) daily limits keep their other sites."
            ))
        }
        return sentences.joined(separator: " ")
    }

    /// The cooldown in words when the deletion waits for it; `nil` when it goes at once.
    private var wait: String? {
        guard consequences.waitsForCooldown else {
            return nil
        }
        return DurationText.waitWords(forDuration: looseningCooldown)
    }

    /// `Work hours stops` or `Work hours and Evening wind-down stop`; `nil` when no schedule
    /// uses the list.
    private var schedulesThatStop: String? {
        let schedules = consequences.schedulesLosingList
        guard let names = scheduleNames(schedules) else {
            return nil
        }
        return CountText.form(schedules.count, one: "\(names) stops", other: "\(names) stop")
    }

    private func scheduleNames(_ schedules: [Schedule]) -> String? {
        schedules.isEmpty ? nil : NamesText.joined(schedules.map(\.definition.name), in: context)
    }
}
