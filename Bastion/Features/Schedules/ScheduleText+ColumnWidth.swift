import BastionWording
import CoreGraphics

extension ScheduleText {
    /// Room for the longest status (`Starts Wednesday at 10:00 PM`): 150 pt with
    /// a 24-hour clock, more when times carry AM or PM.
    static var statusColumnWidth: CGFloat {
        usesTwelveHourClock() ? 184 : 150
    }
}
