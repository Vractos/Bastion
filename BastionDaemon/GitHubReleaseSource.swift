import BastionCore
import BastionEngine
import Foundation

/// Fetches the latest release from the pinned repository (`UpdateSource`) and downloads its
/// archive: unauthenticated GET requests that send nothing but a generic User-Agent.
struct GitHubReleaseSource: UpdateReleaseSource {
    /// How long a request may wait for the next bytes, and how long a whole download may take.
    private static let idleTimeout: TimeInterval = 30
    private static let downloadTimeout: TimeInterval = 15 * 60
    /// The download is written in pieces of this size.
    private static let chunkBytes = 256 * 1024

    private let session: URLSession

    init() {
        // Ephemeral: no cookies, no cache and no credentials are kept or sent.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.idleTimeout
        configuration.timeoutIntervalForResource = Self.downloadTimeout
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = ["User-Agent": UpdateSource.userAgent]
        session = URLSession(configuration: configuration)
    }

    func fetchLatestRelease() async throws -> (statusCode: Int, body: Data) {
        guard let url = UpdateSource.latestReleaseURL else {
            throw UpdateEffectError.noAddress
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        let statusCode = try httpStatus(of: response)
        // One byte more than allowed, so `GitHubRelease.latest` sees that it is too large.
        var body = Data()
        for try await byte in bytes {
            body.append(byte)
            if body.count > UpdateSource.maximumReleaseInfoBytes {
                break
            }
        }
        return (statusCode, body)
    }

    func download(_ url: URL, to file: URL, maximumBytes: Int) async throws -> Int {
        let (bytes, response) = try await session.bytes(for: URLRequest(url: url))
        let statusCode = try httpStatus(of: response)
        guard statusCode == 200 else {
            throw UpdateEffectError.status(statusCode)
        }
        if response.expectedContentLength > Int64(maximumBytes) {
            throw UpdateEffectError.tooLarge(limit: maximumBytes)
        }
        // Gotcha: created empty and owner-only before a byte arrives, in the staging folder,
        // which only root can open; nothing is downloaded anywhere else first.
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else {
            throw UpdateFileError("create", file.path)
        }
        let handle = try FileHandle(forWritingTo: file)
        defer {
            // A failed close can lose nothing: what was written is synchronized below, and a
            // short or damaged file fails the size check or the unpacking.
            try? handle.close()
        }
        var written = 0
        var chunk = Data()
        chunk.reserveCapacity(Self.chunkBytes)
        for try await byte in bytes {
            chunk.append(byte)
            guard chunk.count == Self.chunkBytes else {
                continue
            }
            written += chunk.count
            guard written <= maximumBytes else {
                throw UpdateEffectError.tooLarge(limit: maximumBytes)
            }
            try handle.write(contentsOf: chunk)
            chunk.removeAll(keepingCapacity: true)
        }
        written += chunk.count
        guard written <= maximumBytes else {
            throw UpdateEffectError.tooLarge(limit: maximumBytes)
        }
        try handle.write(contentsOf: chunk)
        try handle.synchronize()
        return written
    }

    /// Gotcha: GitHub serves a release's files through a redirect to its file storage. That is
    /// followed (what is installed is judged by its signature), but only to HTTPS.
    private func httpStatus(of response: URLResponse) throws -> Int {
        guard let http = response as? HTTPURLResponse else {
            throw UpdateEffectError.notHTTP
        }
        guard http.url?.scheme == "https" else {
            throw UpdateEffectError.insecureAddress
        }
        return http.statusCode
    }
}
