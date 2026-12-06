import BastionCore
import BastionWording

/// Why a browser's tabs are not being watched, or not all of them.
///
/// Gotcha: `text` is fixed wording plus an error number, never AppleScript's own message.
/// That message can quote the script, and with it the address of a page; it is only logged,
/// as private (`TabWatcher`).
enum WatchProblem: Error {
    /// The browser's tabs could not be read at all.
    case unreadable(AppleScriptRunner.Failure)
    /// Some windows were read and these were not.
    case windowsUnreadable(count: Int, errorNumber: Int)
    /// A blocked page was found and could not be sent to the shield page.
    case redirectFailed(AppleScriptRunner.Failure)
    case shieldPageMissing
    /// More than one copy of the browser is running, and only one of them was read.
    case severalCopies
    /// The browser answered, but reading its tabs took this long, over
    /// `BrowserPauses.slowLookBudget`, so it is left alone for a while like after a timeout.
    case slowLook(Duration)
    /// The browser is held until onboarding has asked macOS whether Bastion may control it
    /// (`TabWatcher.hold`), so no Apple Event is sent to it yet and its tabs are not read.
    case consentNotAskedYet
    /// macOS is asking the person whether Bastion may control the browser
    /// (`BrowserConsents.ask`); its tabs are read once they answer.
    case consentPending
    /// macOS has not said for a while whether Bastion may control the browser
    /// (`ConsentWait`): it gave an answer Bastion does not know, with this number, or
    /// none at all.
    case consentUnanswered(status: Int?)

    /// What a reading left unseen: windows that should have had a tab, or a whole second
    /// copy of the browser. `nil` when there is nothing of the kind.
    static func unseen(in reading: TabReading, runningCopies: Int) -> WatchProblem? {
        if let errorNumber = reading.failureNumbers.first {
            return .windowsUnreadable(count: reading.failureNumbers.count, errorNumber: errorNumber)
        }
        return runningCopies > 1 ? .severalCopies : nil
    }

    /// The AppleScript failure behind the problem, if there was one.
    var cause: AppleScriptRunner.Failure? {
        switch self {
        case .unreadable(let failure), .redirectFailed(let failure): failure
        case .windowsUnreadable, .shieldPageMissing, .severalCopies, .slowLook, .consentNotAskedYet, .consentPending,
             .consentUnanswered: nil
        }
    }

    /// `true` when the browser did not answer in time, so it is left alone for a while.
    var isTimeout: Bool {
        cause?.number == AppleScriptRunner.Failure.timedOut
    }

    /// `true` when the browser is left alone for a while after this look: it timed out, or
    /// took too long. Its looks count as `BrowserLook.unread` until then.
    var pausesBrowser: Bool {
        if case .slowLook = self {
            return true
        }
        return isTimeout
    }

    /// `false` when nothing is known about the browser's tabs after this look at it.
    var leavesTabsRead: Bool {
        switch self {
        case .unreadable, .slowLook, .consentNotAskedYet, .consentPending, .consentUnanswered: false
        case .redirectFailed: !isTimeout
        case .windowsUnreadable, .shieldPageMissing, .severalCopies: true
        }
    }

    func text(for browserName: String) -> String {
        if cause?.number == AppleScriptRunner.Failure.notPermitted {
            return "Bastion is not allowed to control \(browserName). Allow it in System Settings › Privacy & Security › Automation."
        }
        let pause = BrowserPauses.length.components.seconds
        if isTimeout {
            return "\(browserName) did not answer in time. Bastion looks at its tabs again in about \(pause) seconds."
        }
        switch self {
        case .unreadable(let failure):
            return "\(browserName)’s tabs could not be read (error \(failure.number))."
        case .windowsUnreadable(let count, let errorNumber):
            return CountText.form(
                count,
                one: "One of \(browserName)’s windows could not be read (error \(errorNumber)).",
                other: "\(count) of \(browserName)’s windows could not be read (error \(errorNumber))."
            )
        case .redirectFailed(let failure):
            return "A blocked page in \(browserName) could not be replaced (error \(failure.number))."
        case .shieldPageMissing:
            return "The page shown in place of a blocked site is missing from the app."
        case .severalCopies:
            return "More than one copy of \(browserName) is running, and Bastion can read the tabs of only one. Quit the others."
        case .slowLook:
            return "\(browserName) answered too slowly. Bastion looks at its tabs again in about \(pause) seconds."
        case .consentNotAskedYet:
            return "Bastion asks to control \(browserName) during setup."
        case .consentPending:
            return "macOS is asking whether Bastion may control \(browserName). Its tabs are read once you answer."
        case .consentUnanswered(let status):
            let number = status.map { " (error \($0))" } ?? ""
            return "macOS has not said whether Bastion may control \(browserName)\(number). Its tabs are read once it does."
        }
    }
}
