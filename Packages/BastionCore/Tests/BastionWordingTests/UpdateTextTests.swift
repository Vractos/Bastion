import BastionCore
import BastionTestSupport
import BastionWording
import Testing

/// The Updates section's wording: the version, every status line and every reason.
@Suite struct UpdateTextTests {
    @Test func theVersionLine() throws {
        #expect(UpdateText.versionLine(try ReleaseFixture.version("0.1")) == "Version 0.1.0")
        #expect(UpdateText.versionLine(nil) == "Version unknown")
    }

    @Test func everyStatusLine() throws {
        let newer = try ReleaseFixture.version("0.2.0")
        let cases: [(UpdatePhase, String)] = [
            (.notChecked, "Not checked yet"),
            (.checking, "Checking for updates…"),
            (.upToDate, "Up to date"),
            (.available(version: newer), "Version 0.2.0 is available"),
            (.couldNotCheck(reason: .releaseCheckFailed), "Could not check for updates: GitHub did not answer"),
            (.downloading(version: newer), "Downloading version 0.2.0…"),
            (.verifying(version: newer), "Verifying version 0.2.0…"),
            (.installing(version: newer),
             "Installing version 0.2.0. Bastion’s window closes, and Bastion comes back in the menu bar when it is done."),
            (.failed(version: newer, reason: .signatureCheckFailed),
             "Version 0.2.0 was not installed: the signature check failed"),
            (.failed(version: newer, reason: .latestReleaseChanged),
             "Version 0.2.0 was not installed: a newer version appeared, check again"),
        ]
        for (phase, line) in cases {
            #expect(UpdateText.status(of: phase) == line)
        }
    }

    /// Every reason is a short lower-case clause, without a full stop, that reads after a
    /// colon, and no two reasons read alike.
    @Test func everyReasonReadsAfterAColon() {
        let reasons: [UpdateFailure] = [
            .installedVersionUnknown, .notNewer, .noRelease, .releaseCheckFailed, .latestReleaseChanged,
            .releaseUnreadable, .archiveMissing, .untrustedDownloadAddress, .archiveTooLarge, .downloadFailed,
            .extractionFailed, .signatureCheckFailed, .versionMismatch, .installFailed, .unexpected,
        ]
        let texts = reasons.map(UpdateText.reason)
        #expect(Set(texts).count == reasons.count)
        for (reason, text) in zip(reasons, texts) {
            #expect(!text.isEmpty, "\(reason)")
            #expect(!text.hasSuffix("."), "\(reason)")
            #expect(text.first?.isLowercase == true || text.hasPrefix("GitHub"), "\(reason)")
            #expect(text.count <= 45, "\(reason)")
        }
    }

    @Test func theLabelsNameTheVersion() throws {
        let newer = try ReleaseFixture.version("0.2.0")
        #expect(UpdateText.updateLabel(for: newer) == "Update to version 0.2.0")
        #expect(UpdateText.notesLabel(for: newer) == "What’s new in version 0.2.0")
    }
}
