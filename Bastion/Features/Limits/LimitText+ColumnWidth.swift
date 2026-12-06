import BastionWording
import CoreGraphics

extension LimitText {
    /// Room for the longest status: `Rises to 45 min at 10:55 PM` after the pending clock,
    /// 170 pt with a 24-hour clock, more when times carry AM or PM.
    ///
    /// The opens states fit in the same widths, with no clock in front of them:
    /// `Can open again at 12:59 PM` measures the same as the raise without its clock, and
    /// `Blocked until tomorrow`, `Open · 14 min left` and `50 of 50 opens` are shorter. The
    /// Open button sits before this column, not in it.
    static var statusColumnWidth: CGFloat {
        ScheduleText.usesTwelveHourClock() ? 192 : 170
    }
}
