/// Which sentence the shield page shows at its foot: none, one of the presets, or the
/// person's own words (kept apart in `AppPreferences.ownShieldMessage`, so switching to a
/// preset and back does not lose them).
enum ShieldMessageChoice: Hashable {
    case none
    case preset(ShieldMessagePreset)
    case own

    /// A fresh install shows the first preset.
    static let standard = ShieldMessageChoice.preset(.notNow)

    /// What `PreferencesStore` writes. Gotcha: saved values, never rename them.
    var savedValue: String {
        switch self {
        case .none: "none"
        case .preset(let preset): preset.rawValue
        case .own: "own"
        }
    }

    /// The choice saved as `savedValue`, or `nil` for a value this version does not know.
    init?(savedValue: String) {
        switch savedValue {
        case "none":
            self = .none
        case "own":
            self = .own
        default:
            guard let preset = ShieldMessagePreset(rawValue: savedValue) else {
                return nil
            }
            self = .preset(preset)
        }
    }
}
