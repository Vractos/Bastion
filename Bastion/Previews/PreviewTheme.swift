#if DEBUG
    import AppKit

    /// The two appearances every preview is rendered in.
    enum PreviewTheme: String, CaseIterable {
        case dark
        case light

        var appearanceName: NSAppearance.Name {
            switch self {
            case .dark: .darkAqua
            case .light: .aqua
            }
        }
    }
#endif
