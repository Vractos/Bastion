/// Why a preset cannot be saved (`SessionPresetBook.problem(saving:)`). Worded in the app by
/// `PresetText.reason(for:)`.
public enum SessionPresetProblem: Sendable, Equatable {
    case nameMissing
    case nameTooLong
    /// Another preset already has this name, compared like list names
    /// (`PolicyLimits.nameComparisonKey`).
    case nameTaken
    case nothingToBlock
    /// More sites of its own than one request carries (`PolicyLimits.maximumRulesPerChange`).
    case tooManySites
    case invalidDuration
    /// The macOS Focus name is longer than a name may be.
    case focusNameTooLong
    /// `SessionPresetBook.maximumPresets` are saved already.
    case tooManyPresets
}
