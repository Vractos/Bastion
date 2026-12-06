import Foundation

/// The host of a web page as the app's tab watcher treats it: the name it asks the
/// `BlockDecider` about, and the name the shield page shows.
///
/// The two differ only for a host that is not a valid `Domain`, such as `my_app.example.com`
/// or `-a.example.com`. Browsers open those, and a rule on `example.com` that includes
/// subdomains covers them.
public struct WatchedHost: Sendable, Equatable {
    /// Stands for the labels that had to be dropped.
    private static let placeholderLabel = "invalid-label"

    public let checked: Domain
    public let shown: Domain

    /// `nil` for anything that is not a web page, and for a host with no valid parent (an IP
    /// address, `localhost`), which no rule can cover.
    ///
    /// Gotcha: for an invalid host, `checked` is not the valid parent itself but a made-up
    /// name under it. Asking about the parent would also match a "this domain only" rule on
    /// it, which does not cover subdomains.
    public init?(pageURL: String) {
        if let domain = Domain(pageURL: pageURL) {
            checked = domain
            shown = domain
            return
        }
        guard let host = WatchedHost.webHost(of: pageURL),
              let parent = WatchedHost.closestValidParent(of: host),
              let standIn = Domain(host: "\(WatchedHost.placeholderLabel).\(parent.name)")
        else {
            return nil
        }
        checked = standIn
        shown = parent
    }

    /// The host of an `http` or `https` address, in the ASCII form rules are stored in.
    private static func webHost(of pageURL: String) -> String? {
        guard let components = URLComponents(string: pageURL), components.isWebPage else {
            return nil
        }
        return components.encodedHost
    }

    /// Drops leading labels until what is left is a valid domain.
    private static func closestValidParent(of host: String) -> Domain? {
        var remainder = Substring(host)
        while let dot = remainder.firstIndex(of: ".") {
            remainder = remainder[remainder.index(after: dot)...]
            if let domain = Domain(host: String(remainder)) {
                return domain
            }
        }
        return nil
    }
}
