/// One file attached to a GitHub release, as the release's JSON describes it. Only the fields
/// the updater reads; the rest of the JSON is ignored.
public struct GitHubReleaseAsset: Sendable, Equatable, Decodable {
    public let name: String
    /// Where GitHub serves the file (`browser_download_url`). Text, not a `URL`: it is
    /// checked against `UpdateSource.downloadAddress(for:)` before anything uses it.
    public let downloadAddress: String
    /// In bytes.
    public let size: Int

    public init(name: String, downloadAddress: String, size: Int) {
        self.name = name
        self.downloadAddress = downloadAddress
        self.size = size
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case downloadAddress = "browser_download_url"
        case size
    }
}
