import BastionCore
import Testing

@Suite struct UnreadableBrowserTests {
    @Test func eachBundleIdentifierBelongsToOneBrowserOnly() {
        let identifiers = UnreadableBrowser.all.flatMap(\.bundleIdentifiers).map { $0.lowercased() }
        #expect(Set(identifiers).count == identifiers.count)
        #expect(Set(UnreadableBrowser.all.map(\.name)).count == UnreadableBrowser.all.count)
        #expect(UnreadableBrowser.all.allSatisfy { !$0.bundleIdentifiers.isEmpty })
    }

    @Test func everyEditionOfFirefoxIsKnown() {
        #expect(UnreadableBrowser.named(bundleIdentifier: "org.mozilla.firefox")?.name == "Firefox")
        #expect(UnreadableBrowser.named(bundleIdentifier: "org.mozilla.firefoxdeveloperedition")?.name
            == "Firefox Developer Edition")
        #expect(UnreadableBrowser.named(bundleIdentifier: "org.mozilla.nightly")?.name == "Firefox Nightly")
    }

    @Test func aBrowserWithAnOlderIdentifierIsStillKnown() {
        #expect(UnreadableBrowser.named(bundleIdentifier: "org.mozilla.com.zen.browser")?.name == "Zen")
        #expect(UnreadableBrowser.named(bundleIdentifier: "app.zen-browser.zen")?.name == "Zen")
    }

    @Test func browsersBastionReadsAndOtherApplicationsAreNotListed() {
        for bundleIdentifier in [
            "company.thebrowser.dia", "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser",
            "com.brave.Browser", "com.microsoft.edgemac", "com.vivaldi.Vivaldi", "org.chromium.Chromium",
            "com.apple.finder", "",
        ] {
            #expect(UnreadableBrowser.named(bundleIdentifier: bundleIdentifier) == nil)
        }
    }

    @Test func webAppsCountAsBrowsersThatCannotBeRead() {
        for bundleIdentifier in [
            "com.google.Chrome.app.Default-abcdef", "com.google.chrome.app.xyz", "com.microsoft.edgemac.app.abc",
            "com.brave.Browser.app.abc", "com.vivaldi.Vivaldi.app.abc", "org.chromium.Chromium.app.abc",
            "com.apple.Safari.WebApp.0A1B2C3D",
        ] {
            #expect(UnreadableBrowser.named(bundleIdentifier: bundleIdentifier) == UnreadableBrowser.webApp)
        }
        // The browsers themselves and their helpers are not web apps.
        #expect(UnreadableBrowser.named(bundleIdentifier: "com.google.Chrome.helper") == nil)
        #expect(UnreadableBrowser.named(bundleIdentifier: "company.thebrowser.dia") == nil)
        #expect(UnreadableBrowser.named(bundleIdentifier: "com.google.Chrome.application") == nil)
    }

    @Test func webAppsOfEveryKnownBrowserCountToo() {
        // Chromium names a shim after the browser it came from, so a web app from Canary is
        // `com.google.Chrome.canary.app.…`, which the stable prefix does not match.
        for bundleIdentifier in [
            "com.google.Chrome.canary.app.Default-abcdef", "com.google.Chrome.beta.app.x",
            "com.microsoft.edgemac.Dev.app.x",
            "com.brave.Browser.nightly.app.x", "com.vivaldi.Vivaldi.snapshot.app.x",
            "com.google.chrome.for.testing.app.x",
            "com.operasoftware.Opera.app.x", "ru.yandex.desktop.yandex-browser.app.x", "net.imput.helium.app.x",
            "ai.perplexity.comet.app.x", "company.thebrowser.dia.app.x", "company.thebrowser.Browser.app.x",
        ] {
            #expect(
                UnreadableBrowser.named(bundleIdentifier: bundleIdentifier) == UnreadableBrowser.webApp,
                "\(bundleIdentifier)"
            )
        }
        // A browser that has the same id as a known one plus more is not a web app of it.
        #expect(UnreadableBrowser.named(bundleIdentifier: "com.google.Chrome.canary") != UnreadableBrowser.webApp)
    }

    @Test func browsersAddedLaterAreKnown() {
        #expect(UnreadableBrowser.named(
            bundleIdentifier: "com.apple.SafariTechnologyPreview"
        )?.name == "Safari Technology Preview")
        #expect(UnreadableBrowser.named(bundleIdentifier: "com.operasoftware.OperaNext")?.name == "Opera Beta")
        #expect(UnreadableBrowser.named(bundleIdentifier: "org.mozilla.tor browser")?.name == "Tor Browser")
        #expect(
            UnreadableBrowser.named(bundleIdentifier: "com.google.chrome.for.testing")?.name == "Chrome for Testing"
        )
    }

    @Test func onlyTorBrowserIsKnownToIgnoreTheHostsFile() {
        #expect(UnreadableBrowser.all.filter { !$0.followsHostsFile }.map(\.name) == ["Tor Browser"])
    }
}
