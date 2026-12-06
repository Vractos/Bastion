import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// The app's own check for a new version, and what Settings shows and allows from that check
/// and the daemon's update status.
@Suite struct UpdateOfferTests {
    private func version(_ text: String) throws -> AppVersion {
        try ReleaseFixture.version(text)
    }

    // MARK: - The app's check

    @Test func aNewerProperReleaseIsOffered() throws {
        let body = try ReleaseFixture.json(for: try version("0.2.0"))
        #expect(UpdateCheckResult.of(statusCode: 200, body: body, installed: try version("0.1.0"))
            == .available(version: try version("0.2.0")))
    }

    @Test func theSameOrAnOlderReleaseIsUpToDate() throws {
        let body = try ReleaseFixture.json(for: try version("0.2.0"))
        #expect(UpdateCheckResult.of(statusCode: 200, body: body, installed: try version("0.2.0")) == .upToDate)
        #expect(UpdateCheckResult.of(statusCode: 200, body: body, installed: try version("0.2")) == .upToDate)
        #expect(UpdateCheckResult.of(statusCode: 200, body: body, installed: try version("1.0.0")) == .upToDate)
    }

    @Test func noReleaseYetIsUpToDate() throws {
        #expect(UpdateCheckResult.of(statusCode: 404, body: Data(), installed: try version("0.1.0")) == .upToDate)
    }

    @Test func anErrorFromGitHubIsAFailedCheck() throws {
        for status in [403, 429, 500, 301] {
            #expect(UpdateCheckResult.of(statusCode: status, body: Data(), installed: try version("0.1.0"))
                == .failed(reason: .releaseCheckFailed), "\(status)")
        }
        #expect(UpdateCheckResult.of(statusCode: 200, body: Data("not json".utf8), installed: try version("0.1.0"))
            == .failed(reason: .releaseUnreadable))
    }

    @Test func aNewerReleaseWithWrongFilesIsNotOffered() throws {
        let newer = try version("0.2.0")
        let installed = try version("0.1.0")
        let noArchive = try ReleaseFixture.json(tag: "v0.2.0", assets: [])
        #expect(UpdateCheckResult.of(statusCode: 200, body: noArchive, installed: installed)
            == .failed(reason: .archiveMissing))
        let elsewhere = [GitHubReleaseAsset(
            name: UpdateSource.archiveName(for: newer),
            downloadAddress: "https://github.com/someone-else/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip",
            size: 4_200_000
        )]
        #expect(UpdateCheckResult.of(
            statusCode: 200, body: try ReleaseFixture.json(tag: "v0.2.0", assets: elsewhere), installed: installed
        ) == .failed(reason: .untrustedDownloadAddress))
        let tooLarge = try ReleaseFixture.json(for: newer, archiveSize: UpdateSource.maximumArchiveBytes + 1)
        #expect(UpdateCheckResult.of(statusCode: 200, body: tooLarge, installed: installed)
            == .failed(reason: .archiveTooLarge))
    }

    @Test func aTagThatIsNotAVersionIsUnreadable() throws {
        let body = try ReleaseFixture.json(tag: "v0.2", assets: [])
        #expect(UpdateCheckResult.of(statusCode: 200, body: body, installed: try version("0.1.0"))
            == .failed(reason: .releaseUnreadable))
    }

    @Test func nothingIsNewerThanAnUnknownVersion() throws {
        let body = try ReleaseFixture.json(for: try version("0.2.0"))
        #expect(UpdateCheckResult.of(statusCode: 200, body: body, installed: nil)
            == .failed(reason: .installedVersionUnknown))
    }

    // MARK: - What Settings shows

    @Test func withoutAnUpdateTheCheckSpeaks() throws {
        let installed = try version("0.1.0")
        let newer = try version("0.2.0")
        let cases: [(UpdateCheckState, UpdatePhase)] = [
            (.notChecked, .notChecked),
            (.checking, .checking),
            (.finished(.upToDate), .upToDate),
            (.finished(.available(version: newer)), .available(version: newer)),
            (.finished(.failed(reason: .releaseCheckFailed)), .couldNotCheck(reason: .releaseCheckFailed)),
        ]
        for (check, phase) in cases {
            #expect(UpdateOffer(check: check, update: .idle, installed: installed).phase == phase, "\(check)")
        }
    }

    @Test func onlyAnAvailableVersionCanBeInstalled() throws {
        let installed = try version("0.1.0")
        let newer = try version("0.2.0")
        #expect(UpdateOffer(check: .finished(.available(version: newer)), update: .idle, installed: installed)
            .installableVersion == newer)
        for check in [UpdateCheckState.notChecked, .checking, .finished(.upToDate),
                      .finished(.failed(reason: .releaseCheckFailed))] {
            #expect(UpdateOffer(check: check, update: .idle, installed: installed).installableVersion == nil)
        }
    }

    @Test func whileTheDaemonInstallsThatIsAllThereIs() throws {
        let installed = try version("0.1.0")
        let newer = try version("0.2.0")
        let check = UpdateCheckState.finished(.available(version: newer))
        let cases: [(UpdateStatus, UpdatePhase)] = [
            (.downloading(version: newer), .downloading(version: newer)),
            (.verifying(version: newer), .verifying(version: newer)),
            (.installing(version: newer), .installing(version: newer)),
        ]
        for (update, phase) in cases {
            let offer = UpdateOffer(check: check, update: update, installed: installed)
            #expect(offer.phase == phase)
            #expect(offer.installableVersion == nil)
            #expect(!offer.canCheck)
            #expect(offer.notesVersion == newer)
        }
    }

    @Test func aFailedUpdateCanBeTriedAgain() throws {
        let installed = try version("0.1.0")
        let newer = try version("0.2.0")
        let offer = UpdateOffer(
            check: .finished(.available(version: newer)),
            update: .failed(version: newer, reason: .signatureCheckFailed),
            installed: installed
        )
        #expect(offer.phase == .failed(version: newer, reason: .signatureCheckFailed))
        #expect(offer.installableVersion == newer)
        #expect(offer.canCheck)
    }

    @Test func aFailedUpdateStaysUntilAnotherVersionIsFound() throws {
        let installed = try version("0.1.0")
        let failed = try version("0.2.0")
        let newest = try version("0.3.0")
        let update = UpdateStatus.failed(version: failed, reason: .latestReleaseChanged)
        #expect(UpdateOffer(check: .checking, update: update, installed: installed).phase
            == .failed(version: failed, reason: .latestReleaseChanged))
        #expect(UpdateOffer(check: .finished(.upToDate), update: update, installed: installed).phase
            == .failed(version: failed, reason: .latestReleaseChanged))
        let found = UpdateOffer(check: .finished(.available(version: newest)), update: update, installed: installed)
        #expect(found.phase == .available(version: newest))
        #expect(found.installableVersion == newest)
    }

    @Test func checkNowWaitsForTheCheckBeforeIt() throws {
        let installed = try version("0.1.0")
        #expect(!UpdateOffer(check: .checking, update: .idle, installed: installed).canCheck)
        #expect(UpdateOffer(check: .notChecked, update: .idle, installed: installed).canCheck)
        #expect(UpdateOffer(check: .finished(.upToDate), update: .idle, installed: installed).canCheck)
    }

    @Test func theNotesAreOfTheVersionInQuestionElseOfThisOne() throws {
        let installed = try version("0.1.0")
        let newer = try version("0.2.0")
        #expect(UpdateOffer(check: .finished(.upToDate), update: .idle, installed: installed).notesVersion == installed)
        #expect(UpdateOffer(check: .finished(.available(version: newer)), update: .idle, installed: installed)
            .notesVersion == newer)
        #expect(UpdateOffer(check: .notChecked, update: .idle, installed: nil).notesVersion == nil)
    }

    @Test func onlyAChangedReleaseCallsForANewCheck() throws {
        let newer = try version("0.2.0")
        #expect(UpdateOffer.callsForNewCheck(.failed(version: newer, reason: .latestReleaseChanged)))
        for update in [UpdateStatus.idle, .downloading(version: newer), .installing(version: newer),
                       .failed(version: newer, reason: .signatureCheckFailed)] {
            #expect(!UpdateOffer.callsForNewCheck(update))
        }
    }
}
