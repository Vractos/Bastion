import BastionCore

/// The Updates section of Settings: the running version, the status line and the labels
/// that name a version. The fixed sentences (the footnote, the button titles) stay with the
/// section.
public enum UpdateText {
    /// The row's title: `Version 0.1.0`.
    public static func versionLine(_ installed: AppVersion?) -> String {
        guard let installed else {
            return "Version unknown"
        }
        return "Version \(installed)"
    }

    /// The line under the version: `Up to date`, `Version 0.2.0 is available`,
    /// `Version 0.2.0 was not installed: the signature check failed`.
    public static func status(of phase: UpdatePhase) -> String {
        switch phase {
        case .notChecked:
            "Not checked yet"
        case .checking:
            "Checking for updates…"
        case .upToDate:
            "Up to date"
        case .available(let version):
            "Version \(version) is available"
        case .couldNotCheck(let reason):
            "Could not check for updates: \(UpdateText.reason(reason))"
        case .downloading(let version):
            "Downloading version \(version)…"
        case .verifying(let version):
            "Verifying version \(version)…"
        case .installing(let version):
            // Gotcha: the restarted app starts in the background (its launchd job passes
            // `--background`), so the window the person clicked Update in goes away.
            "Installing version \(version). Bastion’s window closes, and Bastion comes back in the menu bar"
                + " when it is done."
        case .failed(let version, let reason):
            "Version \(version) was not installed: \(UpdateText.reason(reason))"
        }
    }

    /// Why an update or a check did not happen, in a few words after a colon. Never an
    /// address, a path or an error's own text.
    public static func reason(_ failure: UpdateFailure) -> String {
        switch failure {
        case .installedVersionUnknown: "the installed version could not be read"
        case .notNewer: "it is not newer than this one"
        case .noRelease: "no release was found"
        case .releaseCheckFailed: "GitHub did not answer"
        case .latestReleaseChanged: "a newer version appeared, check again"
        case .releaseUnreadable: "the release could not be read"
        case .archiveMissing: "the release has no download"
        case .untrustedDownloadAddress: "the download is not from Bastion’s releases"
        case .archiveTooLarge: "the download is too large"
        case .downloadFailed: "the download failed"
        case .extractionFailed: "the download could not be unpacked"
        case .signatureCheckFailed: "the signature check failed"
        case .versionMismatch: "the download is another version"
        case .installFailed: "the installed copy could not be replaced"
        case .unexpected: "something unexpected went wrong"
        }
    }

    /// What VoiceOver says for the Update button: `Update to version 0.2.0`.
    public static func updateLabel(for version: AppVersion) -> String {
        "Update to version \(version)"
    }

    /// What VoiceOver says for the "What's new" link: `What’s new in version 0.2.0`.
    public static func notesLabel(for version: AppVersion) -> String {
        "What’s new in version \(version)"
    }
}
