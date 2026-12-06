import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The order of an update's steps and checks, against fake effects: nothing installed is
/// touched before every check passed, and the daemon is replaced last.
@Suite struct UpdateInstallerTests {
    private let layout = UpdateLayout(root: URL(filePath: "/scratch/root"))
    private let installed: AppVersion
    private let offered: AppVersion

    init() throws {
        installed = try ReleaseFixture.version("0.1.0")
        offered = try ReleaseFixture.version("0.2.0")
    }

    private func run(
        _ script: FakeUpdateEffects.Script, installing version: AppVersion? = nil
    ) async -> (outcome: UpdateOutcome, effects: FakeUpdateEffects, statuses: [UpdateStatus], steps: [UpdateStep]) {
        let effects = FakeUpdateEffects(script)
        let statuses = Recorder<UpdateStatus>()
        let steps = Recorder<UpdateStep>()
        let outcome = await UpdateInstaller(effects: effects, layout: layout).install(
            version ?? offered, over: installed,
            report: { statuses.record($0) },
            onStep: { steps.record($0) }
        )
        return (outcome, effects, statuses.values, steps.values)
    }

    private func script() throws -> FakeUpdateEffects.Script {
        try FakeUpdateEffects.Script(releasing: offered)
    }

    // MARK: - A proper release

    @Test func aProperReleaseIsCheckedThenInstalledDaemonLast() async throws {
        let (outcome, effects, statuses, steps) = await run(try script())
        #expect(outcome == .installed(offered))
        #expect(effects.calls.values == [
            .fetchLatestRelease, .prepareStaging, .download, .extract, .itemExists, .itemExists, .itemExists,
            .checkAppSignature, .bundleVersion, .checkDaemonSignature, .embeddedVersion,
            .installPresetList, .replaceApp, .replaceDaemon,
        ])
        #expect(steps == UpdateStep.allCases)
        #expect(statuses == [
            .downloading(version: offered), .verifying(version: offered), .installing(version: offered),
        ])
    }

    @Test func theStepsThatTouchTheInstalledCopyComeAfterEveryCheck() {
        #expect(Array(UpdateStep.allCases.suffix(5)) == [
            .verifyApp, .verifyDaemon, .installPresetList, .replaceApp, .replaceDaemon,
        ])
        #expect(UpdateStep.allCases.filter(\.movesInstalledApp) == [.replaceApp, .replaceDaemon])
    }

    @Test func everythingIsStagedInsideTheRootOnlyFolderAndInstalledFromThere() async throws {
        let (_, effects, _, _) = await run(try script())
        let staging = layout.stagingDirectory.path
        #expect(effects.url(passedTo: .prepareStaging) == [layout.stagingDirectory])
        let address = try #require(URL(string: UpdateSource.downloadAddress(for: offered)))
        #expect(effects.url(passedTo: .download) == [address, layout.archive(for: offered)])
        #expect(effects.url(passedTo: .extract) == [layout.archive(for: offered), layout.extractedDirectory])
        // What is checked is what is installed: the same files in the staging folder.
        let checked = effects.url(passedTo: .checkAppSignature) + effects.url(passedTo: .checkDaemonSignature)
        #expect(checked == [layout.newApp(for: offered), layout.newDaemon(for: offered)])
        #expect(effects.url(passedTo: .replaceApp) == [
            layout.installedApp, layout.newApp(for: offered), layout.previousApp,
        ])
        #expect(effects.url(passedTo: .installPresetList) == [
            layout.newPresetList(for: offered), layout.installedPresetList,
        ])
        #expect(effects.url(passedTo: .replaceDaemon) == [
            layout.installedDaemon, layout.newDaemon(for: offered), layout.incomingDaemon,
        ])
        let installedSources = [layout.newApp(for: offered), layout.newPresetList(for: offered)]
        for url in checked + installedSources + [layout.archive(for: offered), layout.previousApp] {
            #expect(url.path.hasPrefix(staging + "/"), "\(url.path)")
        }
    }

    @Test func aBundleThatWritesTheVersionWithTwoPartsIsThatVersion() async throws {
        var script = try script()
        script.appVersion = "0.2"
        #expect(await run(script).outcome == .installed(offered))
    }

    // MARK: - Failures before the install steps

    /// The failure, and that nothing installed was touched.
    private func expectRefusal(
        _ script: FakeUpdateEffects.Script, _ reason: UpdateFailure, at step: UpdateStep,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        let (outcome, effects, statuses, _) = await run(script)
        guard case .failed(let failure, let failedStep, _) = outcome else {
            Issue.record("expected a failure, got \(outcome)", sourceLocation: sourceLocation)
            return
        }
        #expect(failure == reason, sourceLocation: sourceLocation)
        #expect(failedStep == step, sourceLocation: sourceLocation)
        #expect(effects.installCalls.isEmpty, "nothing installed is touched", sourceLocation: sourceLocation)
        #expect(statuses.last == .failed(version: offered, reason: reason), sourceLocation: sourceLocation)
        #expect(!statuses.contains(.installing(version: offered)), sourceLocation: sourceLocation)
    }

    @Test func noReleaseYetStopsBeforeDownloading() async throws {
        var script = try script()
        script.releaseStatusCode = 404
        script.releaseBody = Data(#"{"message":"Not Found"}"#.utf8)
        await expectRefusal(script, .noRelease, at: .fetchRelease)
    }

    @Test func gitHubOutOfReachStopsBeforeDownloading() async throws {
        var script = try script()
        script.failing = [.fetchLatestRelease]
        await expectRefusal(script, .releaseCheckFailed, at: .fetchRelease)
        script.failing = []
        script.releaseStatusCode = 403
        await expectRefusal(script, .releaseCheckFailed, at: .fetchRelease)
    }

    @Test func aNewerReleaseThanTheOneOfferedIsNotInstalled() async throws {
        var script = try script()
        script.releaseBody = try ReleaseFixture.json(for: try ReleaseFixture.version("0.3.0"))
        await expectRefusal(script, .latestReleaseChanged, at: .fetchRelease)
    }

    @Test func anOlderReleaseIsNeverInstalled() async throws {
        // The latest release is the installed version, or older, while an app asks for it.
        for latest in ["0.1.0", "0.0.9"] {
            let version = try ReleaseFixture.version(latest)
            var script = try FakeUpdateEffects.Script(releasing: version)
            script.releaseBody = try ReleaseFixture.json(for: version)
            let (outcome, effects, _, _) = await run(script, installing: version)
            #expect(outcome == .failed(.notNewer, step: .fetchRelease, detail: nil))
            #expect(effects.calls.values == [.fetchLatestRelease])
        }
    }

    @Test func aReleaseThatFailsTheChecksBeforeDownloadingIsNotDownloaded() async throws {
        var script = try script()
        let address = "https://example.org/Bastion-0.2.0.zip"
        script.releaseBody = try ReleaseFixture.json(tag: "v0.2.0", assets: [
            GitHubReleaseAsset(name: UpdateSource.archiveName(for: offered), downloadAddress: address, size: 10),
        ])
        await expectRefusal(script, .untrustedDownloadAddress, at: .fetchRelease)
        script.releaseBody = try ReleaseFixture.json(for: offered, archiveSize: UpdateSource.maximumArchiveBytes + 1)
        await expectRefusal(script, .archiveTooLarge, at: .fetchRelease)
        script.releaseBody = try ReleaseFixture.json(tag: "v0.2.0", assets: [])
        await expectRefusal(script, .archiveMissing, at: .fetchRelease)
        script.releaseBody = Data("{}".utf8)
        await expectRefusal(script, .releaseUnreadable, at: .fetchRelease)
    }

    @Test func aDownloadOfAnotherSizeThanAnnouncedIsRefused() async throws {
        var script = try script()
        script.downloadedBytes = 4_199_999
        await expectRefusal(script, .downloadFailed, at: .download)
        script.downloadedBytes = nil
        script.failing = [.download]
        await expectRefusal(script, .downloadFailed, at: .download)
        script.failing = [.prepareStaging]
        await expectRefusal(script, .downloadFailed, at: .prepareStaging)
    }

    @Test func aBrokenArchiveIsRefused() async throws {
        var script = try script()
        script.failing = [.extract]
        await expectRefusal(script, .extractionFailed, at: .extract)
        for missing in ["Bastion.app", "BastionDaemon", "adult-content.txt"] {
            script.failing = []
            script.missingItems = [missing]
            await expectRefusal(script, .extractionFailed, at: .extract)
        }
    }

    @Test func anAppOrDaemonNotSignedAsOursIsRefused() async throws {
        for check in [CodeSignatureCheck.notSatisfied, .debuggable] {
            var script = try script()
            script.appSignature = check
            await expectRefusal(script, .signatureCheckFailed, at: .verifyApp)
            script.appSignature = .valid
            script.daemonSignature = check
            await expectRefusal(script, .signatureCheckFailed, at: .verifyDaemon)
        }
    }

    @Test func anAppOrDaemonOfAnotherVersionIsRefused() async throws {
        for found in ["0.1.0", "0.3.0", "0.2.0-beta", "", nil] as [String?] {
            var script = try script()
            script.appVersion = found
            await expectRefusal(script, .versionMismatch, at: .verifyApp)
            script.appVersion = offered.description
            script.daemonVersion = found
            await expectRefusal(script, .versionMismatch, at: .verifyDaemon)
        }
    }

    // MARK: - Failures while installing

    @Test func aDaemonThatCannotBeReplacedPutsThePreviousAppBack() async throws {
        var script = try script()
        script.failing = [.replaceDaemon]
        let (outcome, effects, statuses, _) = await run(script)
        #expect(outcome == .failed(.installFailed, step: .replaceDaemon, detail: "replaceDaemon failed"))
        #expect(effects.installCalls.last == .restorePreviousApp)
        #expect(effects.url(passedTo: .restorePreviousApp) == [layout.previousApp, layout.installedApp])
        #expect(statuses.last == .failed(version: offered, reason: .installFailed))
    }

    @Test func aListThatCannotBeInstalledLeavesTheAppAndTheDaemonAlone() async throws {
        var script = try script()
        script.failing = [.installPresetList]
        let (outcome, effects, statuses, _) = await run(script)
        #expect(outcome == .failed(.installFailed, step: .installPresetList, detail: "installPresetList failed"))
        #expect(effects.installCalls == [.installPresetList], "nothing was moved, so nothing is put back")
        #expect(statuses.last == .failed(version: offered, reason: .installFailed))
    }

    @Test func aFailedAppReplacementLeavesTheRestAlone() async throws {
        var script = try script()
        script.failing = [.replaceApp]
        let (outcome, effects, _, _) = await run(script)
        #expect(outcome == .failed(.installFailed, step: .replaceApp, detail: "replaceApp failed"))
        #expect(effects.installCalls == [.installPresetList, .replaceApp], "replaceApp puts the installed app back itself")
    }

    @Test func aPreviousAppThatCannotBePutBackIsInTheLog() async throws {
        var script = try script()
        script.failing = [.replaceDaemon, .restorePreviousApp]
        let (outcome, _, _, _) = await run(script)
        guard case .failed(.installFailed, .replaceDaemon, let detail) = outcome else {
            Issue.record("expected an install failure, got \(outcome)")
            return
        }
        #expect(detail?.contains("could not be put back") == true)
    }
}
