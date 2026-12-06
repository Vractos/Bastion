#if DEBUG
    import BastionCore
    import BastionEngine
    import Foundation

    /// A release made of one local archive, for a rehearsal (`UpdateRehearsal`). It describes
    /// the archive as GitHub would describe a release of `version` in the pinned repository,
    /// and "downloads" it by copying it, so every check after the download runs as it would.
    /// Debug builds only: the installed daemon has no way to install from a local file.
    struct LocalReleaseSource: UpdateReleaseSource {
        let archive: URL
        let version: AppVersion

        func fetchLatestRelease() async throws -> (statusCode: Int, body: Data) {
            let release: [String: Any] = [
                "tag_name": UpdateSource.tag(for: version),
                "assets": [
                    [
                        "name": UpdateSource.archiveName(for: version),
                        "browser_download_url": UpdateSource.downloadAddress(for: version),
                        "size": try archiveSize(),
                    ],
                ],
            ]
            return (200, try JSONSerialization.data(withJSONObject: release))
        }

        func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int {
            guard url.absoluteString == UpdateSource.downloadAddress(for: version) else {
                throw UpdateEffectError.unexpectedAddress
            }
            let size = try archiveSize()
            guard size <= maximumBytes else {
                throw UpdateEffectError.tooLarge(limit: maximumBytes)
            }
            try FileManager.default.copyItem(at: archive, to: file)
            return size
        }

        private func archiveSize() throws -> Int {
            let attributes = try FileManager.default.attributesOfItem(atPath: archive.path)
            guard let size = attributes[.size] as? Int else {
                throw UpdateFileError("read the size of", archive.path)
            }
            return size
        }
    }
#endif
