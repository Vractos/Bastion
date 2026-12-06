import SwiftUI

/// The app's type scale below the large numerals: a font size in a fixed line box.
enum TypeScale {
    /// 12 in a 16 pt line: captions, counts, helper lines.
    case caption
    /// 13 in an 18 pt line: rows and controls.
    case body
    /// 15 in a 20 pt line: the one-line summary at the top of a side column.
    case headline
    /// 20 in a 24 pt line: the title of an open list.
    case title

    var size: CGFloat {
        switch self {
        case .caption: 12
        case .body: 13
        case .headline: 15
        case .title: 20
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .caption: 16
        case .body: 18
        case .headline: 20
        case .title: 24
        }
    }
}

extension View {
    /// Sets text in one step of the type scale.
    ///
    /// Gotcha: the system's own line for 13 pt text is 16 pt, the scale's is 18. Without the
    /// exact line height every wrapped caption and every stacked row ends up shorter than
    /// intended.
    func typeScale(_ scale: TypeScale, weight: Font.Weight = .regular) -> some View {
        font(.system(size: scale.size, weight: weight))
            .lineHeight(.exact(points: scale.lineHeight))
    }
}
