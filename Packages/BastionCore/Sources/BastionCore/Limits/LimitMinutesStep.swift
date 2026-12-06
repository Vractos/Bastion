/// The steps of the control that sets a daily limit's minutes by hand: fives, between the
/// two ends of `PolicyLimits.dailyLimitMinutes`. The same steps set an open's minutes each,
/// within `PolicyLimits.openMinutes` (`up(from:within:)`, `down(from:within:)`).
///
/// Gotcha: not the system stepper's own arithmetic. That adds and subtracts five from
/// wherever it stands, so after touching the lower end (1) it goes 6, 11, 16 and never
/// finds 10 or 15 again. These steps always land on a multiple of five, or on an end.
public enum LimitMinutesStep {
    public static let size = 5

    /// The next multiple of five above `minutes`, or the upper end of the daily range.
    public static func up(from minutes: Int) -> Int {
        up(from: minutes, within: PolicyLimits.dailyLimitMinutes)
    }

    /// The next multiple of five below `minutes`, or the lower end of the daily range.
    public static func down(from minutes: Int) -> Int {
        down(from: minutes, within: PolicyLimits.dailyLimitMinutes)
    }

    /// The next multiple of five above `value`, or the upper end of `range`.
    public static func up(from value: Int, within range: ClosedRange<Int>) -> Int {
        guard range.contains(value) else {
            return nearestEnd(of: range, to: value)
        }
        return min((value / size + 1) * size, range.upperBound)
    }

    /// The next multiple of five below `value`, or the lower end of `range`.
    public static func down(from value: Int, within range: ClosedRange<Int>) -> Int {
        guard range.contains(value) else {
            return nearestEnd(of: range, to: value)
        }
        return max((value - 1) / size * size, range.lowerBound)
    }

    /// A number outside the range (a field left empty, or a typed 5000) first comes back to
    /// the end it is nearest to, whichever way the step goes.
    private static func nearestEnd(of range: ClosedRange<Int>, to value: Int) -> Int {
        value < range.lowerBound ? range.lowerBound : range.upperBound
    }
}
