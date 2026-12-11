import AppKit
import BastionCore
import OSLog

/// Where bastion:// links land: the Open button of an opens shield. Holds the app's one-time
/// tokens (`OpenTokenBook`, in memory only) and sends `.startOpen` for a link it issued.
///
/// Gotcha: any web page can link to bastion://, and the browser hands the link over the same
/// way. The token is the only fence: a link starts something only when it carries the token
/// this app put on one of its own shields. Even then the app decides nothing: the daemon
/// decides whether an open may start (`OpenAvailability`), and refuses one that may not. Any
/// other link shows nothing and gives focus back (`LinkFocus`), so no page can bring Bastion up.
@MainActor final class OpenLinkInbox {
    static let shared = OpenLinkInbox()

    /// How many links may wait for the model at launch. A click launches the app with one;
    /// more than a few means something is sending them, and they are dropped.
    private static let mostWaiting = 8
    /// Used when the app's Info.plist names none of `OpenLink.schemes`.
    private static let fallbackScheme = "bastion"

    /// This build's own scheme (bastion-dev in Debug), read from CFBundleURLTypes;
    /// "bastion" if missing (logged).
    let linkScheme: String

    private var book = OpenTokenBook()
    private weak var model: AppModel?
    /// Links that arrived before the model existed: a click on the button can launch the app.
    private var waiting: [URL] = []

    private init() {
        linkScheme = OpenLinkInbox.registeredScheme()
    }

    /// Hands the inbox the model it starts opens through, and takes the links that waited.
    func connect(_ model: AppModel) {
        self.model = model
        let links = waiting
        waiting = []
        for url in links {
            // It launched the app, so no app was seen in front before it.
            receive(url, from: nil)
        }
    }

    /// The token the limit's shields carry now (`OpenTokenBook`).
    func token(for limitID: UUID) -> OpenToken {
        var generator = SystemRandomNumberGenerator()
        return book.token(for: limitID, using: &generator)
    }

    /// Keeps the tokens of the opens limits among `statuses` only: a deleted limit, or one
    /// that is no longer an opens limit, keeps no token.
    func keepTokens(forLimitsIn statuses: [LimitStatus]) {
        book.keepOnly(Set(statuses.filter(\.limit.definition.allowance.isOpens).map(\.id)))
    }

    /// A link the system handed the app, and the app to give focus back to unless there is
    /// something to show (`LinkFocus`). Never logs the token or the limit.
    func receive(_ url: URL, from previousApplication: NSRunningApplication?) {
        guard let model else {
            guard waiting.count < OpenLinkInbox.mostWaiting else {
                AppLog.links.error("Dropped a link that came before the app was ready: too many are waiting.")
                return
            }
            waiting.append(url)
            return
        }
        if let link = IntegrationLink(url: url) {
            startPreset(for: link, from: previousApplication, model: model)
            return
        }
        guard let limitID = limitToStart(for: url) else {
            LinkFocus.giveBack(to: previousApplication)
            return
        }
        Task {
            // `perform` puts a refusal in the main window's alert; a double click's
            // "already running" is not reported (`onlySaysAlreadyDone`).
            let started = await model.perform(.startOpen(limitID: limitID))
            book.finish(limitID, accepted: started)
            if started {
                // Nothing is shown: the tab goes back to the site by itself
                // (`ShieldReturn`), and the person stays in the browser.
                LinkFocus.giveBack(to: previousApplication)
            } else {
                MainWindowOpener.shared.open(on: .limits)
            }
        }
    }

    /// A start link from a local integration: a saved preset, only with the integration's
    /// token, started as from the menu bar (`AppModel.startOrConfirm`): a Normal preset at once,
    /// and focus goes back; a Locked one opens Now. Never logs the token or the preset.
    private func startPreset(for link: IntegrationLink, from previousApplication: NSRunningApplication?, model: AppModel) {
        guard let presetID = model.integration.presetID(allowedBy: link),
              let preset = model.presets.preset(id: presetID)
        else {
            AppLog.links.notice("Ignored a start link: the integration is off, or the token or preset is unknown.")
            LinkFocus.giveBack(to: previousApplication)
            return
        }
        Task {
            if let failure = await model.startOrConfirm(preset) {
                AppLog.links.notice("A start link's preset was refused: \(failure.message, privacy: .public)")
                MainWindowOpener.shared.open(on: .now)
            } else if preset.strictness == .normal {
                LinkFocus.giveBack(to: previousApplication)
            }
        }
    }

    /// Claims the link's token, and answers the limit to start an open of. `nil` when the
    /// link starts nothing.
    private func limitToStart(for url: URL) -> UUID? {
        guard let link = OpenLink(url: url) else {
            AppLog.links.notice("Ignored a link that is not an open link.")
            return nil
        }
        switch book.claim(link) {
        case .start(let limitID):
            return limitID
        case .alreadyStarting:
            // A second click while the first waits for the daemon.
            return nil
        case .unknownToken:
            // A shield from before the app restarted (or from before the last open of the
            // limit started), or a link some page made up. The watcher gives such a shield
            // the current token within a look, so the next click works.
            AppLog.links.notice("Ignored an open link whose token this app did not give out.")
            return nil
        }
    }

    /// The first of `OpenLink.schemes` the app's Info.plist registers
    /// (Support/Bastion-Info.plist, with `BASTION_URL_SCHEME` from the build settings).
    private static func registeredScheme() -> String {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        guard let scheme = schemes.first(where: { OpenLink.schemes.contains($0) }) else {
            AppLog.links.error("The app registers no open link scheme; the shield's button uses the default.")
            return fallbackScheme
        }
        return scheme
    }
}
