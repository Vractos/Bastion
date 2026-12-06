/// The visible tab of one browser window, as the browser reports it.
public struct OpenTab: Sendable, Equatable {
    /// The browser's own identifier of the window: text in some browsers, a number in others.
    public let windowID: String
    public let pageURL: String

    public init(windowID: String, pageURL: String) {
        self.windowID = windowID
        self.pageURL = pageURL
    }
}
