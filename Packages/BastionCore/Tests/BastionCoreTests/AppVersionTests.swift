import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct AppVersionTests {
    @Test(arguments: [
        ("0.1.0", "0.1.0"), ("0.1", "0.1.0"), ("1", "1.0.0"), ("10.20.30", "10.20.30"), ("0.01.0", "0.1.0"),
    ])
    func readsOneToThreeParts(text: String, canonical: String) throws {
        let version = try #require(AppVersion(text))
        #expect(version.description == canonical)
    }

    @Test(arguments: [
        "", ".", "0.", ".1", "0..1", "0.1.0.0", "v0.1.0", " 0.1.0", "0.1.0 ", "+1.0.0", "-1.0.0", "0.1.0-beta",
        "0.1.0+build", "a.b.c", "1234567890.0.0", "0.1,0", "٣.0.0",
    ])
    func refusesAnythingElse(text: String) {
        #expect(AppVersion(text) == nil)
    }

    @Test func comparesPartByPartAsNumbers() throws {
        let ordered = try ["0.0.1", "0.1", "0.1.1", "0.2.0", "0.10.0", "1.0.0", "1.0.10", "2"].map {
            try #require(AppVersion($0))
        }
        #expect(ordered == ordered.sorted())
        for (earlier, later) in zip(ordered, ordered.dropFirst()) {
            #expect(earlier < later)
        }
        #expect(AppVersion("0.1") == AppVersion("0.1.0"))
    }

    @Test func aVersionFromItsPartsIsTheSameAsFromItsText() throws {
        #expect(AppVersion(major: 0, minor: 2, patch: 0) == (try #require(AppVersion("0.2"))))
        #expect(AppVersion(major: -1, minor: 3, patch: -7).description == "0.3.0")
    }

    @Test func travelsAsItsText() throws {
        let version = try #require(AppVersion("0.2"))
        #expect(try Fixture.json([version]) == #"["0.2.0"]"#)
        #expect(try Fixture.roundTripped(version) == version)
        #expect(try BastionJSON.makeDecoder().decode([AppVersion].self, from: Data(#"["0.1"]"#.utf8)) == [
            try #require(AppVersion("0.1.0"))
        ])
    }

    @Test func textThatIsNotAVersionDoesNotDecode() {
        for json in [#"["0.1.0-beta"]"#, #"[""]"#, "[1]"] {
            #expect(throws: DecodingError.self) {
                try BastionJSON.makeDecoder().decode([AppVersion].self, from: Data(json.utf8))
            }
        }
    }
}
