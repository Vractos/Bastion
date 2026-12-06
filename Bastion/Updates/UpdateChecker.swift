import BastionCore
import Foundation
import Observation
import OSLog

/// Whether a newer version of Bastion has been released: asks GitHub about a minute after
/// launch and then once a day while "Check for updates automatically" is on, and whenever the
/// person clicks Check Now. Nothing about the person or their lists is sent
/// (`GitHubReleaseFetcher`).
///
/// It only offers. Installing is the daemon's (`DaemonRequest.installUpdate`), which fetches
/// the release again itself and checks it before it touches anything.
@Observable
final class UpdateChecker {
    /// Long enough for launch to settle, short enough that a new version shows the same day.
    private static let firstCheckDelay = Duration.seconds(60)
    private static let checkInterval = Duration.seconds(24 * 60 * 60)
    /// After a failed automatic check (no network yet after login, a rate limit), so the
    /// warning does not stay for a whole day.
    private static let retryInterval = Duration.seconds(60 * 60)

    private(set) var state = UpdateCheckState.notChecked
    /// The version that is running, from the bundle; `nil` when it cannot be read.
    let installedVersion: AppVersion?

    /// `nil` in the fixed checker of the preview renderer, which never asks anyone.
    @ObservationIgnored private let fetcher: GitHubReleaseFetcher?
    @ObservationIgnored private let preferences: AppPreferences?
    @ObservationIgnored private var schedule: Task<Void, Never>?

    init(preferences: AppPreferences) {
        self.preferences = preferences
        fetcher = GitHubReleaseFetcher()
        installedVersion = UpdateChecker.bundleVersion()
    }

    #if DEBUG
        /// A checker that shows one fixed state, for the preview renderer (`Bastion/Previews`):
        /// it never starts and Check Now does nothing.
        init(previewState: UpdateCheckState, installedVersion: AppVersion?) {
            preferences = nil
            fetcher = nil
            self.installedVersion = installedVersion
            state = previewState
        }
    #endif

    /// Starts the automatic checks. Each one asks only while the switch is on, so turning it
    /// on again takes effect with the next daily check, not at once. A failed check is tried
    /// again after an hour.
    ///
    /// Gotcha: `Task.sleep(for:)` counts on the continuous clock, which goes on while the Mac
    /// sleeps, so a Mac that slept through the day checks soon after it wakes.
    func start() {
        guard schedule == nil, fetcher != nil else {
            return
        }
        schedule = Task { [weak self] in
            var wait = UpdateChecker.firstCheckDelay
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: wait)
                } catch {
                    return
                }
                wait = UpdateChecker.checkInterval
                guard let self else {
                    return
                }
                if self.preferences?.checksForUpdatesAutomatically == true {
                    await self.check()
                    if case .finished(.failed) = self.state {
                        wait = UpdateChecker.retryInterval
                    }
                }
            }
        }
    }

    /// Check Now, and the check made again when the daemon found another latest release
    /// than the one offered (`UpdateOffer.callsForNewCheck`).
    func checkNow() {
        Task { await check() }
    }

    /// One check. A check asked for while one runs is dropped: its answer is coming.
    private func check() async {
        guard let fetcher, state != .checking else {
            return
        }
        state = .checking
        let result: UpdateCheckResult
        do {
            let answer = try await fetcher.fetchLatestRelease()
            result = UpdateCheckResult.of(statusCode: answer.statusCode, body: answer.body, installed: installedVersion)
        } catch {
            // Gotcha: the error's code only. Its text can carry the address it was asked for.
            let code = (error as? URLError)?.code.rawValue ?? 0
            AppLog.updates.error("GitHub could not be reached to check for updates (code \(code, privacy: .public))")
            result = .failed(reason: .releaseCheckFailed)
        }
        switch result {
        case .upToDate:
            AppLog.updates.info("Checked for updates: up to date")
        case .available(let version):
            AppLog.updates.info("Checked for updates: \(version.description, privacy: .public) is available")
        case .failed(let reason):
            AppLog.updates.error("The check for updates failed: \(reason.rawValue, privacy: .public)")
        }
        state = .finished(result)
    }

    /// Gotcha: Xcode writes `MARKETING_VERSION` here, set once for the whole project, so the
    /// app and the daemon carry the same version.
    private static func bundleVersion() -> AppVersion? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let version = AppVersion(text)
        else {
            AppLog.updates.error("The app's version could not be read from its bundle")
            return nil
        }
        return version
    }
}
