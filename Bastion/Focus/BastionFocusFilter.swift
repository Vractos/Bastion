import AppIntents
import BastionCore
import Foundation

/// Bastion's Focus filter, added in System Settings › Focus › (a Focus) › Focus filters. When
/// that Focus turns on, the chosen preset's session starts; when it turns off, a Normal
/// session it started asks to end, after the usual wait (`FocusFilterDecision`).
struct BastionFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Start a Bastion preset"
    static let description: IntentDescription? = IntentDescription(
        "Starts a session preset when this Focus turns on. Turning the Focus off asks a Normal session it started to end, after the usual wait."
    )

    @Parameter(title: "Preset")
    var preset: SessionPresetEntity?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: preset.map { "Start \($0.name)" } ?? "Start no preset")
    }

    func perform() async throws -> some IntentResult {
        await FocusFilterBridge.shared.focusChanged(presetID: preset?.id)
        return .result()
    }
}
