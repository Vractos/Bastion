import SwiftUI

extension View {
    /// Sets one line of large numerals in a line of a fixed height (60 for 56 pt, 92 for
    /// 88 pt, 148 for 144 pt).
    ///
    /// Gotcha: the system's own line for these sizes is far taller than these, and an
    /// exact line height puts the numerals too low in it (7 pt at 56 pt). The text keeps its
    /// own height (without `fixedSize` the shorter frame would make it shrink instead) and is
    /// hung in the fixed line by its baseline, where a browser puts it: half of the
    /// difference to the font's own line above the text. A browser does this in whole
    /// points (ascent and descent rounded, the half rounded down), which is a full point at
    /// 56 pt. 1950 and 494 of 2048 are the ascent and descent of SF Pro.
    func numeralLine(height: CGFloat, fontSize: CGFloat) -> some View {
        let ascent = (1950 / 2048 * fontSize).rounded()
        let descent = (494 / 2048 * fontSize).rounded()
        let baselineOffset = ((height - ascent - descent) / 2).rounded(.down) + ascent
        return fixedSize(horizontal: false, vertical: true)
            .alignmentGuide(.top) { $0[.firstTextBaseline] - baselineOffset }
            .frame(height: height, alignment: .topLeading)
    }
}
