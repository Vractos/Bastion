import BastionCore
import Foundation

/// Installs one update, step by step (`UpdateStep`), with every check before anything
/// installed is touched. What it does to the world comes in as `UpdateEffects`, so the order
/// and the checks are tested with a fake; the daemon runs it with the real effects, one at a
/// time (`BlockingCoordinator` admits a single update).
///
/// The order, and why:
///
/// 1. Fetch the latest release from the pinned repository and choose its archive
///    (`UpdateCandidate.choose`). It must be exactly the version asked for and newer than the
///    installed one (`UpdateAdmission.check`).
/// 2. Download into a staging folder only root can open, refusing more bytes than the release
///    announced, and fewer.
/// 3. Unpack there, and check that the release folder holds the app, the daemon and the
///    Adult content list.
/// 4. Check the new app's signature against `DaemonService.clientCodeSigningRequirement` and
///    the new daemon's against `daemonCodeSigningRequirement`, refuse debuggable builds, and
///    check that both carry the version asked for.
/// 5. Only then install from the staging folder: the Adult content list, the app (keeping the
///    old one), and the daemon last.
///
/// Gotcha: the files installed are the very files checked, in a folder no one but root can
/// write, never downloaded or copied again in between. The state file, the hosts file and the
/// launchd job files are never touched, so an update cannot loosen any block.
public struct UpdateInstaller: Sendable {
    private let effects: any UpdateEffects
    private let layout: UpdateLayout

    public init(effects: any UpdateEffects, layout: UpdateLayout) {
        self.effects = effects
        self.layout = layout
    }

    /// Why a step stopped the update.
    private struct StepFailure: Error {
        let reason: UpdateFailure
        let step: UpdateStep
        let detail: String?
    }

    /// Installs `version` over `installed`.
    ///
    /// - Parameters:
    ///   - report: called with each new status (`.downloading`, `.verifying`, `.installing`,
    ///     or `.failed` at the end); the daemon passes it on to the coordinator.
    ///   - onStep: called as each step starts, for the log.
    public func install(
        _ version: AppVersion,
        over installed: AppVersion,
        report: @Sendable (UpdateStatus) async -> Void,
        onStep: @Sendable (UpdateStep) -> Void = { _ in }
    ) async -> UpdateOutcome {
        do throws(StepFailure) {
            await report(.downloading(version: version))
            let candidate = try await fetchCandidate(version, installed: installed, onStep: onStep)
            try await download(candidate, onStep: onStep)
            await report(.verifying(version: version))
            try await extract(version, onStep: onStep)
            try await verify(version, onStep: onStep)
            await report(.installing(version: version))
            try await replaceInstalledCopy(with: version, onStep: onStep)
            return .installed(version)
        } catch {
            await report(.failed(version: version, reason: error.reason))
            return .failed(error.reason, step: error.step, detail: error.detail)
        }
    }

    // MARK: - Steps

    private func fetchCandidate(
        _ version: AppVersion, installed: AppVersion, onStep: (UpdateStep) -> Void
    ) async throws(StepFailure) -> UpdateCandidate {
        let answer = try await attempt(.fetchRelease, failing: .releaseCheckFailed, onStep: onStep) {
            try await effects.fetchLatestRelease()
        }
        do throws(UpdateFailure) {
            guard let release = try GitHubRelease.latest(statusCode: answer.statusCode, body: answer.body) else {
                throw .noRelease
            }
            let candidate = try UpdateCandidate.choose(from: release)
            try UpdateAdmission.check(candidate, requested: version, installed: installed)
            return candidate
        } catch {
            throw StepFailure(reason: error, step: .fetchRelease, detail: nil)
        }
    }

    private func download(_ candidate: UpdateCandidate, onStep: (UpdateStep) -> Void) async throws(StepFailure) {
        let staging = layout.stagingDirectory
        try await attempt(.prepareStaging, failing: .downloadFailed, onStep: onStep) {
            try await effects.prepareStaging(staging)
        }
        let archive = layout.archive(for: candidate.version)
        let bytes = try await attempt(.download, failing: .downloadFailed, onStep: onStep) {
            try await effects.download(candidate.archiveURL, to: archive, maximumBytes: candidate.archiveSize)
        }
        guard bytes == candidate.archiveSize else {
            throw StepFailure(
                reason: .downloadFailed, step: .download,
                detail: "got \(bytes) bytes, the release announced \(candidate.archiveSize)"
            )
        }
    }

    private func extract(_ version: AppVersion, onStep: (UpdateStep) -> Void) async throws(StepFailure) {
        let archive = layout.archive(for: version)
        let destination = layout.extractedDirectory
        try await attempt(.extract, failing: .extractionFailed, onStep: onStep) {
            try await effects.extract(archive, into: destination)
        }
        let expectedItems = [
            layout.newApp(for: version), layout.newDaemon(for: version), layout.newPresetList(for: version),
        ]
        for expected in expectedItems where await !effects.itemExists(at: expected) {
            throw StepFailure(
                reason: .extractionFailed, step: .extract, detail: "the release has no \(expected.lastPathComponent)"
            )
        }
    }

    private func verify(_ version: AppVersion, onStep: (UpdateStep) -> Void) async throws(StepFailure) {
        onStep(.verifyApp)
        let app = layout.newApp(for: version)
        try await checkSignature(of: app, requirement: DaemonService.clientCodeSigningRequirement, at: .verifyApp)
        try check(await effects.bundleVersion(ofApp: app), is: version, at: .verifyApp)

        onStep(.verifyDaemon)
        let daemon = layout.newDaemon(for: version)
        try await checkSignature(of: daemon, requirement: DaemonService.daemonCodeSigningRequirement, at: .verifyDaemon)
        try check(await effects.embeddedVersion(ofTool: daemon), is: version, at: .verifyDaemon)
    }

    /// Gotcha: the Adult content list goes first, from the app that was checked. Moving the app
    /// into place takes it out of the staging folder, and /Applications is writable by the admin
    /// group, so a list read from there afterwards may not be the one that was checked. A
    /// failure here leaves the app and the daemon as they were, so there is nothing to put back.
    ///
    /// Gotcha: the daemon goes last. Until it is renamed into place, a restart (a crash, a
    /// power cut) runs the old daemon with the old state and the new app, which talk as long
    /// as the request format did not change; the other way round, a new daemon would start
    /// next to an app that may not understand it.
    private func replaceInstalledCopy(
        with version: AppVersion, onStep: (UpdateStep) -> Void
    ) async throws(StepFailure) {
        let presetSource = layout.newPresetList(for: version)
        let presetDestination = layout.installedPresetList
        try await attempt(.installPresetList, failing: .installFailed, onStep: onStep) {
            try await effects.installPresetList(from: presetSource, to: presetDestination)
        }
        let installedApp = layout.installedApp
        let newApp = layout.newApp(for: version)
        let previousApp = layout.previousApp
        try await attempt(.replaceApp, failing: .installFailed, onStep: onStep) {
            try await effects.replaceApp(at: installedApp, with: newApp, keepingPreviousAt: previousApp)
        }
        do throws(StepFailure) {
            let installedDaemon = layout.installedDaemon
            let newDaemon = layout.newDaemon(for: version)
            let incomingDaemon = layout.incomingDaemon
            try await attempt(.replaceDaemon, failing: .installFailed, onStep: onStep) {
                try await effects.replaceDaemon(at: installedDaemon, with: newDaemon, copyingThrough: incomingDaemon)
            }
        } catch {
            throw await restoringPreviousApp(after: error)
        }
    }

    /// Puts the old app back after the daemon could not be replaced, so the app and the daemon
    /// stay a matching pair. The Adult content list stays the new one: it is the same preset, and
    /// the daemon reads it only when it starts.
    private func restoringPreviousApp(after failure: StepFailure) async -> StepFailure {
        do {
            try await effects.restorePreviousApp(from: layout.previousApp, to: layout.installedApp)
            return failure
        } catch {
            let detail = [failure.detail, "the previous app could not be put back: \(ProblemText.describing(error))"]
                .compactMap(\.self).joined(separator: "; ")
            return StepFailure(reason: failure.reason, step: failure.step, detail: detail)
        }
    }

    // MARK: - Checks

    private func checkSignature(
        of code: URL, requirement: String, at step: UpdateStep
    ) async throws(StepFailure) {
        switch await effects.checkSignature(of: code, requirement: requirement) {
        case .valid:
            return
        case .notSatisfied:
            throw StepFailure(reason: .signatureCheckFailed, step: step, detail: "not signed as required")
        case .debuggable:
            throw StepFailure(reason: .signatureCheckFailed, step: step, detail: "a debuggable build")
        }
    }

    /// Gotcha: compared as versions, not as text, so a bundle that says `0.2` is release
    /// 0.2.0. Text that is not a version at all fails like another version.
    private func check(_ found: String?, is version: AppVersion, at step: UpdateStep) throws(StepFailure) {
        guard let found, AppVersion(found) == version else {
            throw StepFailure(reason: .versionMismatch, step: step, detail: "found version \(found ?? "none")")
        }
    }

    /// Runs one effect as `step`, turning whatever it throws into `failure`.
    private func attempt<Value>(
        _ step: UpdateStep,
        failing failure: UpdateFailure,
        onStep: (UpdateStep) -> Void,
        _ effect: () async throws -> Value
    ) async throws(StepFailure) -> Value {
        onStep(step)
        do {
            return try await effect()
        } catch {
            throw StepFailure(reason: failure, step: step, detail: ProblemText.describing(error))
        }
    }
}
