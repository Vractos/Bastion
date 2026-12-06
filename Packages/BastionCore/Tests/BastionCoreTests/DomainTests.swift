import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct DomainTests {
    @Test(arguments: [
        ("youtube.com", "youtube.com"),
        ("  YouTube.COM  ", "youtube.com"),
        ("youtube.com.", "youtube.com"),
        ("youtube.com/", "youtube.com"),
        ("https://m.youtube.com/watch?v=1#t", "m.youtube.com"),
        ("www.youtube.com", "www.youtube.com"),
        ("http://user:secret@news.example.co.uk:8080/a", "news.example.co.uk"),
        ("example.com/?next=https://x.com", "example.com"),
        ("xn--bcher-kva.example", "xn--bcher-kva.example"),
        ("bücher.example", "xn--bcher-kva.example"),
    ])
    func acceptsWhatPeopleTypeOrPaste(input: String, expected: String) {
        #expect(Domain(userInput: input)?.name == expected)
    }

    @Test(arguments: [
        "",
        "   ",
        "https://",
        "localhost",
        "192.168.0.1",
        "exa mple.com",
        "-bad.example.com",
        "bad-.example.com",
        "double..dot.com",
        "[::1]",
        "example.com\n0.0.0.0 other.com",
        "example.com # comment",
    ])
    func rejectsInvalidNames(input: String) {
        #expect(Domain(userInput: input) == nil)
    }

    @Test func aBareHostMustAlreadyBeAPlainASCIIName() {
        #expect(Domain(host: "YouTube.com.")?.name == "youtube.com")
        #expect(Domain(host: "bücher.example") == nil)
        #expect(Domain(host: "https://youtube.com") == nil)
    }

    @Test func rejectsOverlongNames() {
        let longLabel = String(repeating: "a", count: 64)
        #expect(Domain(host: "\(longLabel).com") == nil)
        let manyLabels = Array(repeating: "abcdefghi", count: 26).joined(separator: ".")
        #expect(Domain(host: "\(manyLabels).com") == nil)
    }

    @Test func readsTheHostOfWebPagesOnly() {
        #expect(Domain(pageURL: "https://www.reddit.com/r/swift")?.name == "www.reddit.com")
        #expect(Domain(pageURL: "HTTP://X.com")?.name == "x.com")
        #expect(Domain(pageURL: "file:///Users/someone/shield.html?domain=x.com") == nil)
        #expect(Domain(pageURL: "about:blank") == nil)
        #expect(Domain(pageURL: "chrome://settings") == nil)
        #expect(Domain(pageURL: "") == nil)
    }

    @Test func readsInternationalisedPageHostsInTheirASCIIForm() {
        #expect(Domain(pageURL: "https://xn--bcher-kva.example/")?.name == "xn--bcher-kva.example")
        #expect(Domain(pageURL: "https://bücher.example/")?.name == "xn--bcher-kva.example")
    }

    @Test func listsItselfAndItsParents() throws {
        let domain = try Fixture.domain("a.b.example.com")
        #expect(domain.selfAndParents == ["a.b.example.com", "b.example.com", "example.com"])
    }

    @Test func siteNamesAreTheDomainAndItsWWWForm() throws {
        #expect(try Fixture.domain("example.com").siteNames.map(\.name) == ["example.com", "www.example.com"])
        #expect(try Fixture.domain("www.example.com").siteNames.map(\.name) == ["www.example.com"])
    }

    @Test func dropsALeadingWWWWhenSomethingValidIsLeft() throws {
        #expect(try Fixture.domain("www.example.com").withoutWWWPrefix.name == "example.com")
        #expect(try Fixture.domain("example.com").withoutWWWPrefix.name == "example.com")
        #expect(try Fixture.domain("www.com").withoutWWWPrefix.name == "www.com")
    }

    @Test func roundTripsThroughJSON() throws {
        let domain = try Fixture.domain("example.com")
        #expect(try Fixture.json([domain]) == #"["example.com"]"#)
        #expect(try Fixture.roundTripped([domain]) == [domain])
    }

    @Test func refusesToDecodeAnInvalidName() {
        let data = Data(#"["not a domain"]"#.utf8)
        #expect(throws: DecodingError.self) {
            try BastionJSON.makeDecoder().decode([Domain].self, from: data)
        }
    }
}
