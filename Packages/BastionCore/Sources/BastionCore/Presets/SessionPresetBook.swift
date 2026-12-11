import Foundation

/// The saved presets, in the order the person made them. App only: the app keeps them in its
/// own defaults (`SessionPresetStore`), and the daemon never sees them.
public struct SessionPresetBook: Codable, Sendable, Equatable {
    /// Enough for every kind of day; the menus that list them stay short.
    public static let maximumPresets = 12

    public private(set) var presets: [SessionPreset]

    public init(presets: [SessionPreset] = []) {
        self.presets = presets
    }

    public func preset(id: UUID) -> SessionPreset? {
        presets.first { $0.id == id }
    }

    /// What stops `preset` from being saved, as a new preset or over the one with its id.
    /// Lists are not checked: one deleted later is left out when the preset starts.
    public func problem(saving preset: SessionPreset) -> SessionPresetProblem? {
        switch PolicyLimits.nameProblem(of: preset.name) {
        case .missing: return .nameMissing
        case .tooLong: return .nameTooLong
        case nil: break
        }
        // The same rule as list names: case and spacing aside.
        let key = PolicyLimits.nameComparisonKey(preset.name)
        if presets.contains(where: { $0.id != preset.id && PolicyLimits.nameComparisonKey($0.name) == key }) {
            return .nameTaken
        }
        if NamedSelection.choosesNothing(listIDs: preset.listIDs, rules: preset.rules) {
            return .nothingToBlock
        }
        if preset.rules.count > PolicyLimits.maximumRulesPerChange {
            return .tooManySites
        }
        if !PolicyLimits.sessionDuration.contains(preset.duration) {
            return .invalidDuration
        }
        if let focusName = preset.focusName, PolicyLimits.nameProblem(of: focusName) == .tooLong {
            return .focusNameTooLong
        }
        if self.preset(id: preset.id) == nil, presets.count >= SessionPresetBook.maximumPresets {
            return .tooManyPresets
        }
        return nil
    }

    /// Saves `preset` with its names trimmed (a blank Focus name is none): in place of the one with its id, or at the end.
    /// Does nothing and returns the problem when it cannot be saved.
    @discardableResult
    public mutating func save(_ preset: SessionPreset) -> SessionPresetProblem? {
        if let problem = problem(saving: preset) {
            return problem
        }
        var preset = preset
        preset.name = PolicyLimits.trimmedName(preset.name)
        preset.focusName = preset.focusName.map(PolicyLimits.trimmedName).flatMap { $0.isEmpty ? nil : $0 }
        if let index = presets.firstIndex(where: { $0.id == preset.id }) {
            presets[index] = preset
        } else {
            presets.append(preset)
        }
        return nil
    }

    public mutating func delete(id: UUID) {
        presets.removeAll { $0.id == id }
    }

    /// Forgets lists that no longer exist. Returns whether anything changed. A preset left
    /// with nothing to block stays, so the person can see it and fix it.
    @discardableResult
    public mutating func forgetLists(notIn lists: [BlockList]) -> Bool {
        let existing = Set(lists.map(\.id))
        var changed = false
        for index in presets.indices where !presets[index].listIDs.isSubset(of: existing) {
            presets[index].listIDs.formIntersection(existing)
            changed = true
        }
        return changed
    }
}
