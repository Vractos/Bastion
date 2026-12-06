import Foundation

/// What a recurring schedule says: which lists and sites of its own it blocks, on which days,
/// between which times.
///
/// The times are minutes after midnight on the local clock. An end at or before the start
/// means the window runs past midnight into the next day ("22:00–07:00"); the days are then
/// the days it *starts* on.
public struct ScheduleDefinition: Sendable, Codable, Equatable {
    public var name: String
    public var listIDs: Set<UUID>
    /// Sites this schedule blocks on its own, outside its lists. They belong to the schedule
    /// and are never saved into a list.
    public var rules: [DomainRule]
    public var weekdays: Set<Weekday>
    public var startMinute: Int
    public var endMinute: Int

    public init(
        name: String,
        listIDs: Set<UUID>,
        rules: [DomainRule] = [],
        weekdays: Set<Weekday>,
        startMinute: Int,
        endMinute: Int
    ) {
        self.name = name
        self.listIDs = listIDs
        self.rules = rules
        self.weekdays = weekdays
        self.startMinute = startMinute
        self.endMinute = endMinute
    }

    public var runsPastMidnight: Bool {
        endMinute <= startMinute
    }

    /// How long one window lasts, in minutes.
    public var lengthInMinutes: Int {
        runsPastMidnight ? WeekMoment.minutesPerDay - startMinute + endMinute : endMinute - startMinute
    }

    /// No list and no site of its own at all (`NamedSelection.choosesNothing(listIDs:rules:)`).
    public var choosesNothing: Bool {
        NamedSelection.choosesNothing(listIDs: listIDs, rules: rules)
    }

    /// A schedule without lists or sites of its own, or without days, never blocks anything.
    public var blocksNothing: Bool {
        choosesNothing || weekdays.isEmpty
    }

    /// What is wrong with it, or `nil` when it is complete. Whether its lists exist is for
    /// the daemon to say.
    public var problem: ScheduleProblem? {
        switch PolicyLimits.nameProblem(of: name) {
        case .missing: return .missingName
        case .tooLong: return .nameTooLong
        case nil: break
        }
        if choosesNothing {
            return .nothingChosen
        }
        if rules.count > PolicyLimits.maximumRulesPerChange {
            return .tooManySites
        }
        if weekdays.isEmpty {
            return .noDays
        }
        let minutes = 0..<WeekMoment.minutesPerDay
        guard minutes.contains(startMinute), minutes.contains(endMinute) else {
            return .minuteOutOfRange
        }
        return startMinute == endMinute ? .sameStartAndEnd : nil
    }

    /// The schedule's lists among `lists`, in the order given (the user's own).
    public func lists(in lists: [BlockList]) -> [BlockList] {
        lists.chosen(listIDs)
    }

    /// Whether a window is open at this moment. Says nothing about the lists.
    public func isOpen(at moment: WeekMoment) -> Bool {
        let minute = moment.minuteOfDay
        if !runsPastMidnight {
            return weekdays.contains(moment.weekday) && minute >= startMinute && minute < endMinute
        }
        let startedToday = weekdays.contains(moment.weekday) && minute >= startMinute
        let startedYesterday = weekdays.contains(moment.weekday.previous) && minute < endMinute
        return startedToday || startedYesterday
    }

    /// Whether this names every list and every site of its own that `other` names, whatever
    /// the hours (`NamedSelection.names(listIDs:rules:atLeast:_:)`).
    public func coversEverySite(of other: ScheduleDefinition) -> Bool {
        NamedSelection.names(listIDs: listIDs, rules: rules, atLeast: other.listIDs, other.rules)
    }

    /// Whether this schedule blocks at least everything `other` blocks: every list and every
    /// site of its own, at every minute of the week. This is what decides if an edit is a
    /// loosening.
    public func covers(_ other: ScheduleDefinition) -> Bool {
        if other.blocksNothing {
            return true
        }
        guard coversEverySite(of: other) else {
            return false
        }
        for weekday in Weekday.allCases {
            for minute in 0..<WeekMoment.minutesPerDay {
                let moment = WeekMoment(weekday: weekday, minuteOfDay: minute)
                if other.isOpen(at: moment), !isOpen(at: moment) {
                    return false
                }
            }
        }
        return true
    }

    /// Whether replacing `old` with this definition blocks less anywhere: such an edit waits
    /// out the cooldown as a whole, a mixed edit included (the same hours moved an hour later).
    public func blocksLess(than old: ScheduleDefinition) -> Bool {
        !covers(old)
    }

    /// When the window that is open at `date` closes, or `nil` when none is open.
    public func closingTime(after date: Date, timeZone: TimeZone) -> Date? {
        guard let minutes = minutesUntilClose(from: WeekMoment(date: date, timeZone: timeZone)) else {
            return nil
        }
        let startOfMinute = (date.timeIntervalSince1970 / 60).rounded(.down) * 60
        return Date(timeIntervalSince1970: startOfMinute + Double(minutes) * 60)
    }

    /// Minutes until the open window closes, or `nil` when no window is open.
    public func minutesUntilClose(from moment: WeekMoment) -> Int? {
        guard isOpen(at: moment) else {
            return nil
        }
        if moment.minuteOfDay < endMinute {
            return endMinute - moment.minuteOfDay
        }
        return WeekMoment.minutesPerDay - moment.minuteOfDay + endMinute
    }

    /// Minutes until the next window opens, counted from `moment`; zero is never returned.
    /// `nil` when the schedule has no days.
    public func minutesUntilNextOpening(from moment: WeekMoment) -> Int? {
        for daysAhead in 0...7 {
            guard weekdays.contains(moment.weekday.advanced(by: daysAhead)) else {
                continue
            }
            let minutes = daysAhead * WeekMoment.minutesPerDay + startMinute - moment.minuteOfDay
            if minutes > 0 {
                return minutes
            }
        }
        return nil
    }
}

extension ScheduleDefinition {
    private enum CodingKeys: String, CodingKey {
        case name, listIDs, rules, weekdays, startMinute, endMinute
    }

    /// Encoding stays synthesized and always writes `rules`.
    ///
    /// Gotcha: a definition is decoded from the state file, from queued `.addSchedule` and
    /// `.updateSchedule` changes and from app requests, all of which may predate `rules`, so
    /// a missing `rules` means none.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try container.decode(String.self, forKey: .name),
            listIDs: try container.decode(Set<UUID>.self, forKey: .listIDs),
            rules: try container.decodeIfPresent([DomainRule].self, forKey: .rules) ?? [],
            weekdays: try container.decode(Set<Weekday>.self, forKey: .weekdays),
            startMinute: try container.decode(Int.self, forKey: .startMinute),
            endMinute: try container.decode(Int.self, forKey: .endMinute)
        )
    }
}
