import Foundation

/// The way back out of a shield page, read from the address of a browser tab.
///
/// The page never opens the blocked site by itself any more. The app's tab watcher sees the
/// shield in a tab, asks whether the page behind it is open now, and only then sends the tab
/// back, so a block that has not quite ended can never make the tab flash between the site
/// and the shield.
public enum ShieldReturn {
    /// The page a shield goes back to, or `nil` when `pageURL` is not the shield page at
    /// `shieldPage`, or names no web address to go back to (a permanent block).
    ///
    /// Gotcha: only `http` and `https` are ever handed back, whatever the address says. Any
    /// page can link to the shield's file with its own query, and a `javascript:` or `file:`
    /// address must not be opened on its behalf.
    ///
    /// Gotcha: it runs for every visible tab once a second, so an address that cannot be a
    /// file is turned away before it is parsed. `URLComponents` refuses leading whitespace,
    /// so every `file` address starts with those five letters.
    public static func address(in pageURL: String, shieldPage: URL) -> String? {
        guard pageURL.prefix(5).lowercased() == "file:",
              let components = URLComponents(string: pageURL),
              components.scheme?.lowercased() == "file",
              components.path == shieldPage.path,
              let back = components.queryItems?.first(where: { $0.name == "url" })?.value,
              let backComponents = URLComponents(string: back), backComponents.isWebPage
        else {
            return nil
        }
        return back
    }
}
