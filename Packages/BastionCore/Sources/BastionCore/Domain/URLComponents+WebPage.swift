import Foundation

extension URLComponents {
    /// Whether the address is a web page: `http` or `https`, in any case.
    ///
    /// Gotcha: the one gate for what counts as a web page. Only these are ever checked
    /// against the blocks, and only these are handed back from the shield, so a
    /// `javascript:` or `file:` address is never opened on a page's behalf.
    var isWebPage: Bool {
        guard let scheme = scheme?.lowercased() else {
            return false
        }
        return scheme == "http" || scheme == "https"
    }
}
