/// A day of the week. The raw values are the calendar's own (Sunday is 1), and they are what
/// the state file stores.
public enum Weekday: Int, Sendable, Codable, CaseIterable {
    case sunday = 1
    case monday
    case tuesday
    case wednesday
    case thursday
    case friday
    case saturday

    /// The order days are shown in: Monday first, so a weekend reads "Sat and Sun".
    public static let mondayFirst: [Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    public static let workdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]

    public var previous: Weekday {
        advanced(by: -1)
    }

    /// The day `days` later; a negative number goes back.
    public func advanced(by days: Int) -> Weekday {
        let index = ((rawValue - 1 + days) % 7 + 7) % 7
        return Weekday.allCases[index]
    }
}
