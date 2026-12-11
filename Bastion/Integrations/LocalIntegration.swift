import BastionCore
import Foundation
import Observation
import OSLog

/// The Raycast extension's side in the app, off unless switched on in Settings: it writes
/// `IntegrationStatus` for the extension to read, and checks the token of its start links
/// (`IntegrationLink`). It never sends the daemon anything of its own: a start goes through
/// the model as a saved preset, like a click in the menu bar.
@Observable
final class LocalIntegration {
    #if DEBUG
        private static let enabledKey = "raycastIntegrationEnabled.development"
    #else
        private static let enabledKey = "raycastIntegrationEnabled"
    #endif

    private(set) var isEnabled: Bool

    /// `nil` for the preview renderer, which writes nothing.
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let files = IntegrationFiles()
    @ObservationIgnored private var token: OpenToken?
    /// What was written last, so an unchanged status is not written again.
    @ObservationIgnored private var lastWritten: IntegrationStatus?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: LocalIntegration.enabledKey)
        if isEnabled {
            token = files.readToken() ?? makeToken()
        }
    }

    #if DEBUG
        init(previewEnabled: Bool) {
            defaults = nil
            isEnabled = previewEnabled
        }
    #endif

    func setEnabled(_ isOn: Bool) {
        isEnabled = isOn
        guard let defaults else {
            return
        }
        defaults.set(isOn, forKey: LocalIntegration.enabledKey)
        lastWritten = nil
        if isOn {
            token = makeToken()
        } else {
            token = nil
            files.removeAll()
        }
    }

    /// Called with each snapshot; writes the status when it changed.
    func update(_ status: IntegrationStatus) {
        guard isEnabled, defaults != nil, status != lastWritten else {
            return
        }
        do {
            try files.writeStatus(status.encoded())
            lastWritten = status
        } catch {
            AppLog.integrations.error("Could not write the integration status: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The preset a start link may start: only with the integration on and its token.
    func presetID(allowedBy link: IntegrationLink) -> UUID? {
        guard isEnabled, let token, link.carries(token) else {
            return nil
        }
        return link.presetID
    }

    private func makeToken() -> OpenToken? {
        var generator = SystemRandomNumberGenerator()
        let token = OpenToken.random(using: &generator)
        do {
            try files.writeToken(token)
            return token
        } catch {
            AppLog.integrations.error("Could not write the integration token: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
