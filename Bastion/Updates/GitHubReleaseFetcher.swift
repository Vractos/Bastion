import BastionCore
import Foundation

/// Asks GitHub about the latest release of the pinned repository (`UpdateSource`): one
/// unauthenticated GET that sends nothing but a generic User-Agent. The answer is judged by
/// `UpdateCheckResult.of(statusCode:body:installed:)`.
///
/// Gotcha: `nonisolated`, and the request `@concurrent`, so the answer is read off the main
/// thread, where the rest of the app runs by default.
nonisolated struct GitHubReleaseFetcher: Sendable {
    /// How long the request may wait for the next bytes, and how long it may take in all.
    private static let idleTimeout: TimeInterval = 30
    private static let totalTimeout: TimeInterval = 60

    private let session: URLSession

    init() {
        // Ephemeral: no cookies, no cache and no credentials are kept or sent.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Self.idleTimeout
        configuration.timeoutIntervalForResource = Self.totalTimeout
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = ["User-Agent": UpdateSource.userAgent]
        session = URLSession(configuration: configuration)
    }

    /// GitHub's answer: its status and at most one byte more than
    /// `UpdateSource.maximumReleaseInfoBytes` of the body, so a larger answer is seen to be
    /// too large without being read whole.
    @concurrent func fetchLatestRelease() async throws -> (statusCode: Int, body: Data) {
        guard let url = UpdateSource.latestReleaseURL else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url?.scheme == "https" else {
            throw URLError(.badServerResponse)
        }
        var body = Data()
        for try await byte in bytes {
            body.append(byte)
            if body.count > UpdateSource.maximumReleaseInfoBytes {
                break
            }
        }
        return (http.statusCode, body)
    }
}
