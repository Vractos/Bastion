import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// Which requests to install an update start one, and which releases may be installed.
@Suite struct UpdateAdmissionTests {
    private func version(_ text: String) throws -> AppVersion {
        try ReleaseFixture.version(text)
    }

    @Test func aNewerVersionStarts() throws {
        #expect(UpdateAdmission.decide(requested: try version("0.2.0"), installed: try version("0.1.0"), current: .idle)
            == .start)
        #expect(UpdateAdmission.decide(requested: try version("0.1.1"), installed: try version("0.1"), current: .idle)
            == .start)
    }

    @Test(arguments: ["0.1.0", "0.1", "0.0.9", "0.0.1"])
    func theSameOrAnOlderVersionIsRefused(requested: String) throws {
        #expect(
            UpdateAdmission.decide(requested: try version(requested), installed: try version("0.1.0"), current: .idle)
                == .refuse(.notNewer)
        )
    }

    @Test func aDaemonThatCannotTellItsVersionUpdatesNothing() throws {
        #expect(UpdateAdmission.decide(requested: try version("9.0.0"), installed: nil, current: .idle)
            == .refuse(.installedVersionUnknown))
    }

    @Test func oneUpdateAtATime() throws {
        let running = try version("0.2.0")
        for current in [UpdateStatus.downloading(version: running), .verifying(version: running),
                        .installing(version: running)] {
            let decision = UpdateAdmission.decide(
                requested: try version("0.3.0"), installed: try version("0.1.0"), current: current
            )
            #expect(decision == .alreadyRunning)
        }
    }

    @Test func aFailedUpdateCanBeTriedAgain() throws {
        let failed = UpdateStatus.failed(version: try version("0.2.0"), reason: .downloadFailed)
        let decision = UpdateAdmission.decide(
            requested: try version("0.2.0"), installed: try version("0.1.0"), current: failed
        )
        #expect(decision == .start)
    }

    @Test func theFetchedReleaseMustBeExactlyTheOneAskedFor() throws {
        let candidate = UpdateCandidate(
            version: try version("0.3.0"),
            archiveURL: try #require(URL(string: UpdateSource.downloadAddress(for: try version("0.3.0")))),
            archiveSize: 10
        )
        #expect(throws: UpdateFailure.latestReleaseChanged) {
            try UpdateAdmission.check(candidate, requested: try version("0.2.0"), installed: try version("0.1.0"))
        }
        try UpdateAdmission.check(candidate, requested: try version("0.3.0"), installed: try version("0.1.0"))
        #expect(throws: UpdateFailure.notNewer) {
            try UpdateAdmission.check(candidate, requested: try version("0.3.0"), installed: try version("0.3.0"))
        }
    }
}
