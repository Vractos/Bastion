import BastionCore
import Observation
import OSLog

/// What macOS says about Bastion controlling each browser it reads (System Settings › Privacy
/// & Security › Automation), for the tab watcher and onboarding's Browser step. The tab
/// watcher owns one (`TabWatcher.consents`).
///
/// This is the only place that asks. The watcher sends a browser no Apple Event until its
/// consent is answered (`ConsentAction`), so macOS's prompt never comes from a reading on the
/// main thread; and onboarding's Allow and the watcher cannot ask about the same browser
/// twice at once.
///
/// Answers are kept for as long as the app runs. Switching a browser off in System Settings
/// later is not missed: its scripts then answer "not permitted" at once, without a prompt.
/// Gotcha: only `tccutil reset` brings "not asked" back while the app runs, and the next
/// reading of that browser would then put the prompt up on the main thread. That is a
/// developer's tool, not something a person does by accident.
@Observable
final class BrowserConsents {
    /// The latest answer known for each browser, by bundle identifier. A browser not checked
    /// yet has none.
    private(set) var answers: [String: AutomationConsent] = [:]
    /// The browsers macOS is being asked about now: its prompt is up, or the browser is
    /// starting so it can be asked.
    private(set) var asking: Set<String> = []

    /// The browsers whose consent is being read, without asking.
    @ObservationIgnored private var checking: Set<String> = []
    /// The questions on their way, so a second `ask` waits for the same answer.
    @ObservationIgnored private var questions: [String: Task<AutomationConsent, Never>] = [:]

    init() {}

    #if DEBUG
        /// Fixed answers for the preview renderer (`Bastion/Previews`), which never asks.
        init(previewAnswers: [String: AutomationConsent], previewAsking: Set<String>) {
            answers = previewAnswers
            asking = previewAsking
        }
    #endif

    /// Whether a check or a question about this browser is on its way.
    func isInFlight(_ bundleIdentifier: String) -> Bool {
        asking.contains(bundleIdentifier) || checking.contains(bundleIdentifier)
    }

    /// Reads what macOS says about the browser, without asking and off the main actor. Does
    /// nothing while a check or a question about it is on its way.
    func check(_ bundleIdentifier: String) {
        guard !isInFlight(bundleIdentifier) else {
            return
        }
        checking.insert(bundleIdentifier)
        Task { [weak self] in
            let answer = await AutomationConsentChecker.consent(of: bundleIdentifier, askingIfNeeded: false)
            guard let self else {
                return
            }
            self.checking.remove(bundleIdentifier)
            self.record(answer, for: bundleIdentifier)
        }
    }

    /// Asks macOS, which shows its prompt if the person was never asked, and returns once it
    /// is answered. `opensBrowser` says whether a browser that is not running may be opened for it:
    /// only onboarding's Allow says so (`AutomationConsentChecker.ask`). A second call while
    /// the question is on its way waits for the same answer.
    func ask(_ browser: ScriptableBrowser, opensBrowser: Bool) async {
        let bundleIdentifier = browser.bundleIdentifier
        if let question = questions[bundleIdentifier] {
            _ = await question.value
            return
        }
        asking.insert(bundleIdentifier)
        // Gotcha: `ask` waits for the person off the main actor, so the app keeps answering
        // the daemon's poll while the prompt is up (`AutomationConsentChecker.consent`).
        let question = Task {
            await AutomationConsentChecker.ask(browser, opensBrowser: opensBrowser)
        }
        questions[bundleIdentifier] = question
        let answer = await question.value
        questions[bundleIdentifier] = nil
        asking.remove(bundleIdentifier)
        record(answer, for: bundleIdentifier)
    }

    /// Keeps an answer read elsewhere (the guide panel saw the switch turned on).
    ///
    /// Gotcha: a read never replaces the answer to a question still on its way, which is
    /// newer. And "not running" never replaces an answer: macOS says it for any browser that
    /// is not running, whatever the person decided, so a browser allowed and then quit would
    /// otherwise be checked as new on its next launch, and offered Allow again in onboarding.
    func record(_ consent: AutomationConsent, for bundleIdentifier: String) {
        guard questions[bundleIdentifier] == nil else {
            return
        }
        if consent == .notRunning, answers[bundleIdentifier]?.isAnswered == true {
            return
        }
        guard answers[bundleIdentifier] != consent else {
            return
        }
        answers[bundleIdentifier] = consent
        if consent.isAnswered {
            AppLog.watcher.notice(
                "Automation consent for \(bundleIdentifier, privacy: .public): \(String(describing: consent), privacy: .public)."
            )
        }
    }
}
