import BastionCore

/// The words for session presets.
public enum PresetText {
    /// `50 min`, `1 h 30 · Locked`: a preset's length, and its strictness when Locked.
    public static func detail(of preset: SessionPreset) -> String {
        let length = DurationText.label(forDuration: preset.duration)
        return preset.strictness == .locked ? "\(length) · Locked" : length
    }

    /// `50 min · Work Focus`: the detail with the macOS Focus it turns on, for the preset menu.
    public static func menuDetail(of preset: SessionPreset) -> String {
        guard let focusName = preset.focusName else {
            return detail(of: preset)
        }
        return "\(detail(of: preset)) · \(focusName) Focus"
    }

    /// What kind of session runs, above its countdown: `Work`, `Deep work · Locked`, or with
    /// no preset `Focus session`, `Locked session`.
    public static func sessionKind(presetName: String?, strictness: SessionStrictness) -> String {
        switch (presetName, strictness) {
        case (let name?, .normal): name
        case (let name?, .locked): "\(name) · Locked"
        case (nil, .normal): "Focus session"
        case (nil, .locked): "Locked session"
        }
    }

    /// Why a preset cannot be saved.
    public static func reason(for problem: SessionPresetProblem) -> String {
        switch problem {
        case .nameMissing:
            "Give the preset a name."
        case .nameTooLong:
            "This name is too long."
        case .nameTaken:
            "Another preset has this name."
        case .nothingToBlock:
            "Choose at least one list or site."
        case .tooManySites:
            "A preset can have at most \(PolicyLimits.maximumRulesPerChange) sites of its own."
        case .invalidDuration:
            "A session lasts from \(DurationText.words(forDuration: PolicyLimits.sessionDuration.lowerBound)) to "
                + "\(DurationText.words(forDuration: PolicyLimits.sessionDuration.upperBound))."
        case .focusNameTooLong:
            "This Focus name is too long."
        case .tooManyPresets:
            "You can keep up to \(SessionPresetBook.maximumPresets) presets. Delete one first."
        }
    }
}
