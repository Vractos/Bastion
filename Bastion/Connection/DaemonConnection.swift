import BastionCore
import Foundation
import Observation
import OSLog

/// The app's connection to the daemon. It makes the transport, and a new one when the
/// current one failed. It sends requests, keeps a late answer from replacing a newer one,
/// and says whether the daemon is answering (`state`). It does not know what the answers
/// mean for the app: `AppModel` takes in each status snapshot that gets through.
@Observable
final class DaemonConnection {
    enum State: Equatable {
        case connecting
        case connected
        /// The daemon answered but cannot serve requests right now.
        case daemonUnavailable(reason: String)
        /// No usable answer: not installed, not running, stuck, or it failed the signature check.
        case unreachable(detail: String)
    }

    /// What the latest real exchange with the daemon showed. The only state views read,
    /// through `AppModel.connection`.
    private(set) var state = State.connecting

    /// Gotcha: this and the other private state below are not observed. No view reads them,
    /// and some are written every second.
    @ObservationIgnored private var transport: any DaemonTransport {
        didSet {
            // The new transport numbers its requests from zero again.
            replyOrder = ReplyOrder()
        }
    }
    /// Which status reply of the current transport is the newest, so an older one that
    /// arrives late never replaces it (`ReplyOrder`).
    @ObservationIgnored private var replyOrder = ReplyOrder()
    /// Makes the transport, and a new one whenever the current one failed.
    private let makeTransport: () -> any DaemonTransport
    @ObservationIgnored private var lastAnswerTime: ContinuousClock.Instant?

    /// - Parameter makeTransport: called once now, and again each time a connection fails.
    init(makeTransport: @escaping () -> any DaemonTransport) {
        self.makeTransport = makeTransport
        transport = makeTransport()
    }

    #if DEBUG
        /// A connection that has already been answered, for the preview renderer's model
        /// (`Bastion/Previews`): it says "connected" from the start, without an exchange,
        /// unless the scene is about the daemon not answering (`state`).
        ///
        /// Gotcha: the state is set here, not through `setState`, so the preview model does
        /// not log it.
        init(previewTransport: any DaemonTransport, state: State = .connected) {
            makeTransport = { previewTransport }
            transport = previewTransport
            self.state = state
        }
    #endif

    /// Sends a request and takes in what the answer says about the connection. A status
    /// that is the newest from the current transport goes to `receive` before this returns,
    /// in the same turn of the main actor, so no other answer can come in between.
    ///
    /// Gotcha: a status that is not the newest is skipped whole. Its snapshot is older than
    /// one already applied, and applying it would hand the tab watcher blocks from before
    /// a change the person just made. The caller still gets the reply, so a refusal or a
    /// failure is shown as before.
    ///
    /// Gotcha: any reply from a transport that was replaced while it was on its way is
    /// skipped, whatever its kind. It is older than the current transport's answers, whose
    /// numbers start again, and a late "unavailable" from it would otherwise override a newer
    /// status.
    func exchange(
        _ request: DaemonRequest, receive: (StatusSnapshot, DaemonHealth) -> Void
    ) async -> Result<DaemonReply, DaemonClientError> {
        let sender = transport
        do {
            let answer = try await sender.sendNumbered(request, timeout: DaemonClient.defaultTimeout)
            take(answer, from: sender, receive: receive)
            return .success(answer.reply)
        } catch {
            if case .undecodable(let reason) = error {
                AppLog.connection.error("Could not read an exchange with the daemon: \(reason, privacy: .public)")
            }
            failed(error, on: sender)
            return .failure(error)
        }
    }

    /// Stops saying "connected" once the latest answer is too old to stand for the present.
    func expireOldAnswer() {
        guard state == .connected, let lastAnswerTime,
              ContinuousClock.now - lastAnswerTime > ConnectionTiming.answerLifetime
        else {
            return
        }
        setState(.unreachable(detail: "Bastion’s background service has stopped answering."))
    }

    private func take(
        _ answer: NumberedReply, from sender: any DaemonTransport, receive: (StatusSnapshot, DaemonHealth) -> Void
    ) {
        guard sender === transport else {
            return
        }
        if case .status = answer.reply {
            guard replyOrder.admits(answer) else {
                return
            }
        }
        switch answer.reply {
        case .status(let snapshot, let health):
            lastAnswerTime = .now
            setState(.connected)
            receive(snapshot, health)
        case .refused:
            lastAnswerTime = .now
            setState(.connected)
        case .unavailable(let reason):
            setState(.daemonUnavailable(reason: reason))
        case .malformedRequest:
            setState(.unreachable(detail: DaemonConnection.malformedRequestExplanation))
        }
    }

    /// Gotcha: a connection that failed once may never work again (the daemon was replaced,
    /// or its service name went away and came back), so the next request gets a new one.
    /// A failure on a transport that was already replaced is old news and changes nothing.
    private func failed(_ error: DaemonClientError, on failedTransport: any DaemonTransport) {
        guard failedTransport === transport else {
            return
        }
        setState(.unreachable(detail: DaemonConnection.explanation(of: error)))
        if error.callsForNewConnection {
            transport = makeTransport()
        }
    }

    /// Records what a real exchange with the daemon showed, and logs it when it changes.
    private func setState(_ newState: State) {
        guard newState != state else {
            return
        }
        state = newState
        AppLog.connection.notice("Connection: \(String(describing: newState), privacy: .public)")
    }

    // MARK: - Wording

    static let malformedRequestExplanation =
        "Bastion’s background service did not understand the request. The app and the service may be different versions."

    /// What went wrong with an exchange, in words. The connection's state says it, and so
    /// does the failure of a request (`AppModel`), each with its own ending.
    static func explanation(of error: DaemonClientError) -> String {
        switch error {
        case .connectionFailed(let detail):
            "Bastion’s background service is not answering. \(detail)"
        case .timedOut:
            "Bastion’s background service did not answer in time."
        case .undecodable:
            "Bastion’s background service sent an answer this version of the app cannot read."
        }
    }
}
