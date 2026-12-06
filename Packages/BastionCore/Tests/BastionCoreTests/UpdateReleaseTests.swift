import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// Reading GitHub's answer about the latest release and choosing what to download from it.
@Suite struct UpdateReleaseTests {
    private func release(tag: String, assets: [GitHubReleaseAsset]) throws -> GitHubRelease? {
        try GitHubRelease.latest(statusCode: 200, body: try ReleaseFixture.json(tag: tag, assets: assets))
    }

    // MARK: - The source

    @Test func everythingPointsAtThePinnedRepository() throws {
        let version = try ReleaseFixture.version("0.2.0")
        #expect(UpdateSource.owner == "Vractos")
        #expect(UpdateSource.repository == "Bastion")
        #expect(UpdateSource.latestReleaseURL?.absoluteString
            == "https://api.github.com/repos/Vractos/Bastion/releases/latest")
        #expect(UpdateSource.releasePageURL(for: version)?.absoluteString
            == "https://github.com/Vractos/Bastion/releases/tag/v0.2.0")
        #expect(UpdateSource.downloadAddress(for: version)
            == "https://github.com/Vractos/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip")
        #expect(UpdateSource.downloadAddress(for: version).hasPrefix(UpdateSource.downloadPrefix(for: version)))
    }

    @Test func releaseNamesUseAllThreeParts() throws {
        let version = try ReleaseFixture.version("0.2")
        #expect(UpdateSource.tag(for: version) == "v0.2.0")
        #expect(UpdateSource.archiveName(for: version) == "Bastion-0.2.0.zip")
        #expect(UpdateSource.checksumName(for: version) == "Bastion-0.2.0.zip.sha256")
        #expect(UpdateSource.releaseFolderName(for: version) == "Bastion-0.2.0")
    }

    @Test func aTagIsExactlyVAndAThreePartVersion() throws {
        #expect(UpdateSource.version(ofTag: "v0.2.0") == (try ReleaseFixture.version("0.2.0")))
        for tag in ["0.2.0", "v0.2", "V0.2.0", "v0.2.0-beta", "release-0.2.0", "v", "", "vv0.2.0", "v 0.2.0"] {
            #expect(UpdateSource.version(ofTag: tag) == nil, "\(tag)")
        }
    }

    @Test func theUserAgentSaysWhatAsksNotWho() {
        #expect(UpdateSource.userAgent == "Bastion-Updater")
    }

    // MARK: - GitHub's answer

    @Test func readsTheFieldsItNeedsAndIgnoresTheRest() throws {
        let version = try ReleaseFixture.version("0.2.0")
        let body = try ReleaseFixture.json(for: version)
        let decoded = try #require(try GitHubRelease.latest(statusCode: 200, body: body))
        #expect(decoded == GitHubRelease(tagName: "v0.2.0", assets: ReleaseFixture.assets(for: version)))
    }

    @Test func aMissingReleaseIsNoReleaseNotAFailure() throws {
        // GitHub's 404 for a repository with no release, or none at all yet.
        let body = Data(#"{"message":"Not Found","status":"404"}"#.utf8)
        #expect(try GitHubRelease.latest(statusCode: 404, body: body) == nil)
    }

    @Test(arguments: [403, 429, 500, 502, 301, 0])
    func anyOtherStatusIsAFailedCheck(statusCode: Int) throws {
        let body = try ReleaseFixture.json(for: try ReleaseFixture.version("0.2.0"))
        #expect(throws: UpdateFailure.releaseCheckFailed) {
            try GitHubRelease.latest(statusCode: statusCode, body: body)
        }
    }

    @Test func anUnreadableAnswerIsRefused() throws {
        for body in ["", "not json", "[]", #"{"tag_name":"v0.2.0"}"#, #"{"tag_name":7,"assets":[]}"#] {
            #expect(throws: UpdateFailure.releaseUnreadable, "\(body)") {
                try GitHubRelease.latest(statusCode: 200, body: Data(body.utf8))
            }
        }
    }

    @Test func anAnswerLargerThanAnyReleaseIsRefusedUnread() {
        let body = Data(repeating: UInt8(ascii: " "), count: UpdateSource.maximumReleaseInfoBytes + 1)
        #expect(throws: UpdateFailure.releaseUnreadable) {
            try GitHubRelease.latest(statusCode: 200, body: body)
        }
    }

    // MARK: - Choosing the archive

    @Test func choosesTheArchiveOfTheTaggedVersion() throws {
        let version = try ReleaseFixture.version("0.2.0")
        let release = try #require(try release(tag: "v0.2.0", assets: ReleaseFixture.assets(for: version)))
        let candidate = try UpdateCandidate.choose(from: release)
        #expect(candidate.version == version)
        #expect(candidate.archiveURL.absoluteString
            == "https://github.com/Vractos/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip")
        #expect(candidate.archiveSize == 4_200_000)
    }

    @Test func aTagThatIsNotAThreePartVersionIsUnreadable() throws {
        let version = try ReleaseFixture.version("0.2.0")
        for tag in ["v0.2", "0.2.0", "nightly"] {
            let release = try #require(try release(tag: tag, assets: ReleaseFixture.assets(for: version)))
            #expect(throws: UpdateFailure.releaseUnreadable, "\(tag)") { try UpdateCandidate.choose(from: release) }
        }
    }

    @Test func theArchiveIsFoundByItsExactNameOnly() throws {
        let version = try ReleaseFixture.version("0.2.0")
        let address = UpdateSource.downloadAddress(for: version)
        let lookalikes = [
            "bastion-0.2.0.zip", "Bastion-0.2.zip", "Bastion-0.2.0.zip.sha256", "Bastion-0.1.0.zip",
            "Bastion-0.2.0.ZIP",
        ].map { GitHubReleaseAsset(name: $0, downloadAddress: address, size: 10) }
        let release = try #require(try release(tag: "v0.2.0", assets: lookalikes))
        #expect(throws: UpdateFailure.archiveMissing) { try UpdateCandidate.choose(from: release) }
    }

    @Test func theArchiveMustComeFromTheReleaseItself() throws {
        let version = try ReleaseFixture.version("0.2.0")
        let name = UpdateSource.archiveName(for: version)
        let addresses = [
            "http://github.com/Vractos/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip",
            "https://github.com/someone/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip",
            "https://github.com/Vractos/Other/releases/download/v0.2.0/Bastion-0.2.0.zip",
            "https://github.com/Vractos/Bastion/releases/download/v0.1.0/Bastion-0.2.0.zip",
            "https://github.com/Vractos/Bastion/releases/download/v0.2.0/other/Bastion-0.2.0.zip",
            "https://github.com/Vractos/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip?x=1",
            "https://github.com/Vractos/Bastion/releases/download/v0.2.0/../v0.1.0/Bastion-0.2.0.zip",
            "https://github.com.example.org/Vractos/Bastion/releases/download/v0.2.0/Bastion-0.2.0.zip",
            "https://example.org/Bastion-0.2.0.zip",
            "",
        ]
        for address in addresses {
            let release = try #require(try release(
                tag: "v0.2.0", assets: [GitHubReleaseAsset(name: name, downloadAddress: address, size: 10)]
            ))
            #expect(throws: UpdateFailure.untrustedDownloadAddress, "\(address)") {
                try UpdateCandidate.choose(from: release)
            }
        }
    }

    @Test(arguments: [0, -1, UpdateSource.maximumArchiveBytes + 1])
    func anEmptyOrHugeArchiveIsRefused(size: Int) throws {
        let version = try ReleaseFixture.version("0.2.0")
        let release = try #require(try release(
            tag: "v0.2.0", assets: ReleaseFixture.assets(for: version, archiveSize: size)
        ))
        #expect(throws: UpdateFailure.archiveTooLarge) { try UpdateCandidate.choose(from: release) }
    }

    @Test func anArchiveOfTheLargestSizeAllowedIsChosen() throws {
        let version = try ReleaseFixture.version("0.2.0")
        let release = try #require(try release(
            tag: "v0.2.0", assets: ReleaseFixture.assets(for: version, archiveSize: UpdateSource.maximumArchiveBytes)
        ))
        #expect(try UpdateCandidate.choose(from: release).archiveSize == UpdateSource.maximumArchiveBytes)
    }
}
