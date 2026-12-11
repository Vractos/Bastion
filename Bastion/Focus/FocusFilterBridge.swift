import BastionCore
import Foundation
import OSLog

/// Where the Focus filter (`BastionFocusFilter`) reaches the app's model. The system runs the
/// intent in the app's own process; the model is handed over at launch.
final class FocusFilterBridge {
    static let shared = FocusFilterBridge()

    private weak var model: AppModel?

    func connect(_ model: AppModel) {
        self.model = model
    }

    /// Acts on a Focus turning on (with its preset) or off (`nil`).
    func focusChanged(presetID: UUID?) async {
        guard let model else {
            AppLog.focus.error("A Focus changed before the model was ready; ignoring it.")
            return
        }
        switch FocusFilterDecision.decide(presetID: presetID, session: model.session, mark: model.presets.mark) {
        case .start(let presetID):
            guard let preset = model.presets.preset(id: presetID) else {
                AppLog.focus.error("The Focus filter names a preset that no longer exists.")
                return
            }
            if let failure = await model.start(preset, startedByFocus: true) {
                AppLog.focus.error("A Focus could not start its preset: \(failure.message, privacy: .public)")
            }
        case .requestEnd:
            if let failure = await model.performReturningFailure(.requestSessionEnd) {
                AppLog.focus.error("A Focus could not end its session: \(failure.message, privacy: .public)")
            }
        case .nothing:
            break
        }
    }
}
