/// A browser whose tabs Bastion does not read: it offers no AppleScript way to the address
/// of its visible tab, or nobody has yet checked that it does. While one is the application
/// in front, time on a limited site there cannot be measured, so usage is unmeasurable
/// (`UsagePass`, `UsageMeasurement.unmeasurable`): nothing is charged for that time, and the
/// daemon blocks every limited site at once (hosts file only, since no tab of it can be
/// replaced) until a browser Bastion can read, or any other application, is in front again.
///
/// Gotcha: one that only runs in the background changes nothing. Usage counts only for the
/// application in front, so a limited page open behind another app is not use.
///
/// Gotcha: the hosts file is the only block here, and it stops only new connections. A page
/// already open keeps its own, and a browser that resolves names elsewhere (through a proxy,
/// Tor, or its own DNS over HTTPS) is not stopped at all (`followsHostsFile`).
///
/// Gotcha: the bundle identifiers come from each browser's Homebrew cask (the preferences
/// and caches it removes), not from the apps themselves; none of them could be installed
/// and checked here. One that is wrong only means that browser is not recognised, and it
/// then counts like any other application (docs/ARCHITECTURE.md, "Known limits").
public struct UnreadableBrowser: Sendable, Equatable {
    /// The name shown in Settings.
    public let name: String
    /// Every bundle identifier the browser is known to have used. Some changed theirs over
    /// the years, and an older copy may still be installed.
    public let bundleIdentifiers: [String]
    /// `false` for a browser known not to look names up through this Mac, so the hosts file,
    /// the only block Bastion has for it, does nothing there.
    public let followsHostsFile: Bool

    public init(name: String, bundleIdentifiers: [String], followsHostsFile: Bool = true) {
        self.name = name
        self.bundleIdentifiers = bundleIdentifiers
        self.followsHostsFile = followsHostsFile
    }

    /// The browsers Bastion knows it cannot read, in the order Settings lists them.
    ///
    /// Firefox and the browsers built on it have no AppleScript way to a tab's address (Mozilla
    /// bugs 125419 and 369901, both still open); Opera's and Orion's dictionaries are not known
    /// to give the address of a window's visible tab; DuckDuckGo, Comet, Helium, Yandex,
    /// SigmaOS and Wavebox have not been checked and are treated as unreadable until someone
    /// does. The beta, developer and canary channels of Chrome, Edge, Brave, Vivaldi and Opera,
    /// Chrome for Testing, ungoogled-chromium and Safari Technology Preview probably answer
    /// like the browsers they come from, but each is an app of its own that nobody has tried;
    /// until one is, they block rather than go unmeasured.
    ///
    /// Gotcha: Tor Browser sends every name to the Tor network to be looked up (SOCKS with
    /// remote DNS), so the hosts file never applies there and its limits cannot be enforced.
    public static let all: [UnreadableBrowser] = [
        UnreadableBrowser(name: "Firefox", bundleIdentifiers: ["org.mozilla.firefox"]),
        UnreadableBrowser(
            name: "Firefox Developer Edition", bundleIdentifiers: ["org.mozilla.firefoxdeveloperedition"]
        ),
        UnreadableBrowser(name: "Firefox Nightly", bundleIdentifiers: ["org.mozilla.nightly"]),
        UnreadableBrowser(name: "Zen", bundleIdentifiers: ["app.zen-browser.zen", "org.mozilla.com.zen.browser"]),
        UnreadableBrowser(
            name: "LibreWolf", bundleIdentifiers: ["io.gitlab.librewolf-community.librewolf", "net.librewolf.librewolf"]
        ),
        UnreadableBrowser(
            name: "Waterfox", bundleIdentifiers: ["net.waterfox.waterfox", "org.waterfoxproject.waterfox"]
        ),
        // Gotcha: the older identifier has a space in it; the tor-browser cask removes both.
        UnreadableBrowser(
            name: "Tor Browser", bundleIdentifiers: ["org.torproject.torbrowser", "org.mozilla.tor browser"],
            followsHostsFile: false
        ),
        UnreadableBrowser(name: "Mullvad Browser", bundleIdentifiers: ["net.mullvad.mullvadbrowser"]),
        UnreadableBrowser(name: "Opera", bundleIdentifiers: ["com.operasoftware.Opera"]),
        UnreadableBrowser(name: "Opera GX", bundleIdentifiers: ["com.operasoftware.OperaGX"]),
        UnreadableBrowser(name: "Opera Beta", bundleIdentifiers: ["com.operasoftware.OperaNext"]),
        UnreadableBrowser(name: "Opera Developer", bundleIdentifiers: ["com.operasoftware.OperaDeveloper"]),
        UnreadableBrowser(name: "Orion", bundleIdentifiers: ["com.kagi.kagimacOS"]),
        UnreadableBrowser(name: "DuckDuckGo", bundleIdentifiers: ["com.duckduckgo.macos.browser"]),
        UnreadableBrowser(name: "Comet", bundleIdentifiers: ["ai.perplexity.comet"]),
        UnreadableBrowser(name: "Helium", bundleIdentifiers: ["net.imput.helium"]),
        UnreadableBrowser(name: "Yandex Browser", bundleIdentifiers: ["ru.yandex.desktop.yandex-browser"]),
        UnreadableBrowser(name: "SigmaOS", bundleIdentifiers: ["com.sigmaos.sigmaos.macos"]),
        UnreadableBrowser(name: "Wavebox", bundleIdentifiers: ["io.wavebox.wavebox", "com.bookry.wavebox"]),
        UnreadableBrowser(name: "Safari Technology Preview", bundleIdentifiers: ["com.apple.SafariTechnologyPreview"]),
        UnreadableBrowser(name: "ungoogled-chromium", bundleIdentifiers: ["io.ungoogled-software.ungoogled-chromium"]),
        UnreadableBrowser(name: "Chrome for Testing", bundleIdentifiers: ["com.google.chrome.for.testing"]),
        UnreadableBrowser(name: "Google Chrome Beta", bundleIdentifiers: ["com.google.Chrome.beta"]),
        UnreadableBrowser(name: "Google Chrome Dev", bundleIdentifiers: ["com.google.Chrome.dev"]),
        UnreadableBrowser(name: "Google Chrome Canary", bundleIdentifiers: ["com.google.Chrome.canary"]),
        UnreadableBrowser(name: "Microsoft Edge Beta", bundleIdentifiers: ["com.microsoft.edgemac.Beta"]),
        UnreadableBrowser(name: "Microsoft Edge Dev", bundleIdentifiers: ["com.microsoft.edgemac.Dev"]),
        UnreadableBrowser(name: "Microsoft Edge Canary", bundleIdentifiers: ["com.microsoft.edgemac.Canary"]),
        UnreadableBrowser(name: "Brave Browser Beta", bundleIdentifiers: ["com.brave.Browser.beta"]),
        UnreadableBrowser(name: "Brave Browser Nightly", bundleIdentifiers: ["com.brave.Browser.nightly"]),
        UnreadableBrowser(name: "Vivaldi Snapshot", bundleIdentifiers: ["com.vivaldi.Vivaldi.snapshot"]),
    ]

    /// Every bundle identifier in `all`, in lower case.
    private static let lowercasedIdentifiers: [String: UnreadableBrowser] = Dictionary(
        all.flatMap { browser in browser.bundleIdentifiers.map { ($0.lowercased(), browser) } },
        uniquingKeysWith: { first, _ in first }
    )

    /// What a site installed as an app of its own is called: Chrome's, Edge's or Brave's
    /// "Install as app", Safari's "Add to Dock". It shows web pages in a process of its own,
    /// with no tabs any browser's AppleScript reaches.
    public static let webApp = UnreadableBrowser(name: "Web app", bundleIdentifiers: [])

    /// The bundle identifiers of the browsers the app's watcher reads, for their web apps
    /// only. Must match `ScriptableBrowser.all` in the app target (which cannot be imported
    /// here); `UnreadableBrowserTests` lists them too.
    private static let readBrowserIdentifiers = [
        "company.thebrowser.dia", "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser",
        "com.brave.Browser", "com.microsoft.edgemac", "com.vivaldi.Vivaldi", "org.chromium.Chromium",
    ]

    /// How the bundle identifier of a web app starts, in lower case: `<browser id>.app.` for
    /// every browser Bastion knows, read or not, and Safari's own form.
    ///
    /// Gotcha: Chromium names an app's shim after the browser's own bundle identifier plus
    /// `.app.` and the app's id (`WebAppShortcutCreator::GetBundleIdentifier` in
    /// `web_app_shortcut_mac.mm`; the google-chrome cask removes
    /// `com.google.Chrome.app.*.savedState`). So a web app installed from Chrome Canary is
    /// `com.google.Chrome.canary.app.…`, which the stable prefix does not match: every
    /// channel needs its own. (A web app whose prefix is missing here, from Canary, Opera,
    /// Helium or Dia for example, counts as an ordinary app: never charged, never
    /// blocked.) Whether Dia, Arc and the Firefox family make web apps at all is not known;
    /// a prefix that never matches costs nothing. Safari's form, `com.apple.Safari.WebApp.`
    /// and a UUID, comes from Eclectic Light's look at Sonoma's web apps, not from Apple.
    /// None of them was checked on a real web app.
    private static let webAppPrefixes: [String] =
        (readBrowserIdentifiers + all.flatMap(\.bundleIdentifiers)).map { "\($0).app.".lowercased() }
            + ["com.apple.Safari.WebApp.".lowercased()]

    /// The browser with this bundle identifier, `webApp` for a web app, or `nil` when it is
    /// neither.
    ///
    /// Gotcha: compared without regard to case. Launch Services treats bundle identifiers
    /// that way, so an app that writes its own differently is still the same app.
    ///
    /// Gotcha: a browser that is on neither list counts like any other application, so time
    /// in it is not measured and nothing blocks there. Telling every browser apart by what
    /// it opens (`https` links) was weighed and left open: on a Mac it was tried on,
    /// an app that is no browser also registers for `https`, and limits would block while
    /// it is in front (docs/ARCHITECTURE.md, "Known limits").
    public static func named(bundleIdentifier: String) -> UnreadableBrowser? {
        let identifier = bundleIdentifier.lowercased()
        if let browser = lowercasedIdentifiers[identifier] {
            return browser
        }
        return webAppPrefixes.contains(where: identifier.hasPrefix) ? webApp : nil
    }
}
