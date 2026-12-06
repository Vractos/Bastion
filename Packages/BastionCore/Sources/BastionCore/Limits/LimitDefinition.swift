import Foundation

/// What a daily limit says: how its subject may be used each day (`allowance`). With time a
/// day, the sites are open under the budget and blocked until local midnight once it is used.
/// With opens a day, they are blocked except while an open runs, and an open can start while
/// today has opens left and the gap after the last one is over.
public struct LimitDefinition: Sendable, Codable, Equatable {
    public var name: String
    public var subject: LimitSubject
    /// Time a day only. An opens limit keeps it (the editor sends its time value, so switching
    /// back is always valid) and it is still validated, but never counted.
    public var minutesPerDay: Int
    /// Minutes a day or a number of opens a day. A limit saved before opens existed is time a
    /// day.
    public var allowance: LimitAllowance

    public init(name: String, subject: LimitSubject, minutesPerDay: Int, allowance: LimitAllowance = .timePerDay) {
        self.name = name
        self.subject = subject
        self.minutesPerDay = minutesPerDay
        self.allowance = allowance
    }

    /// `minutesPerDay` in seconds; time a day only.
    public var secondsPerDay: TimeInterval {
        Double(minutesPerDay) * 60
    }

    /// What is wrong with it, or `nil` when it is complete. Whether its lists exist is for
    /// the daemon to say.
    public var problem: LimitProblem? {
        LimitDefinition.nameProblem(name) ?? subjectProblem
            ?? LimitDefinition.valueProblem(minutesPerDay: minutesPerDay, allowance: allowance)
    }

    private static func nameProblem(_ name: String) -> LimitProblem? {
        switch PolicyLimits.nameProblem(of: name) {
        case .missing: .missingName
        case .tooLong: .nameTooLong
        case nil: nil
        }
    }

    private var subjectProblem: LimitProblem? {
        if subject.choosesNothing {
            return .nothingChosen
        }
        return subject.ownRules.count > PolicyLimits.maximumRulesPerChange ? .tooManySites : nil
    }

    /// The minutes first (an opens limit keeps them too), then for opens the count, the
    /// minutes each and the gap, in that order.
    private static func valueProblem(minutesPerDay: Int, allowance: LimitAllowance) -> LimitProblem? {
        guard PolicyLimits.dailyLimitMinutes.contains(minutesPerDay) else {
            return .minutesOutOfRange
        }
        switch allowance {
        case .timePerDay:
            return nil
        case .opens(let count, let minutesEach, let gapMinutes):
            if !PolicyLimits.opensPerDay.contains(count) {
                return .opensOutOfRange
            }
            if !PolicyLimits.openMinutes.contains(minutesEach) {
                return .openMinutesOutOfRange
            }
            return PolicyLimits.openGapMinutes.contains(gapMinutes) ? nil : .gapOutOfRange
        }
    }

    /// A limit that covers no site (its lists are empty) blocks nothing, so deleting it does
    /// not have to wait. The lists are taken as they are now.
    public func blocksNothing(in lists: [BlockList]) -> Bool {
        subject.rules(in: lists).isEmpty
    }

    /// Why replacing `old` with this definition blocks less, or `nil` when it does not: a
    /// subject that drops a list or a site of its own, a switch between time and opens (either
    /// way), more minutes, or more opens, longer opens or a shorter gap.
    ///
    /// Gotcha: the minutes of an opens limit are never counted, so they are not compared
    /// between two opens limits.
    public func loosening(from old: LimitDefinition) -> LimitLoosening? {
        if !subject.covers(old.subject) {
            return .dropsSites
        }
        switch (allowance, old.allowance) {
        case (.timePerDay, .timePerDay):
            return minutesPerDay > old.minutesPerDay ? .raisesMinutes : nil
        case (.opens(let count, let each, let gap), .opens(let oldCount, let oldEach, let oldGap)):
            return count > oldCount || each > oldEach || gap < oldGap ? .raisesOpens : nil
        case (.timePerDay, .opens), (.opens, .timePerDay):
            return .changesKind
        }
    }

    /// Whether replacing `old` with this definition blocks less (`loosening(from:)`). Such an
    /// edit waits out the cooldown as a whole.
    ///
    /// Gotcha: the comparison is structural on purpose: it looks at the lists and sites each
    /// subject names, never at the sites the lists hold now, which would have to be redone
    /// whenever a list changes. So a `.site(x)` swapped for a list that contains x still
    /// waits (the names differ), while `.list(id)` and `.listsAndSites([id], [])`, or
    /// `.site(r)` and `.listsAndSites([], [r])`, cover each other and are neutral. The time
    /// used today stays with the limit: the new subject starts with what the old one used,
    /// and is blocked at once if that was the whole budget.
    public func blocksLess(than old: LimitDefinition) -> Bool {
        loosening(from: old) != nil
    }
}

extension LimitDefinition {
    private enum CodingKeys: String, CodingKey {
        case name, subject, minutesPerDay, allowance
    }

    /// Gotcha: written by hand only so that `allowance` has a default. Limits saved, and edits
    /// queued, before opens existed have none and are time a day.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        subject = try container.decode(LimitSubject.self, forKey: .subject)
        minutesPerDay = try container.decode(Int.self, forKey: .minutesPerDay)
        allowance = try container.decodeIfPresent(LimitAllowance.self, forKey: .allowance) ?? .timePerDay
    }
}
