import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct PresetListTests {
    private func names(_ text: String) -> [String] {
        PresetList.domains(in: Data(text.utf8)).map(\.name)
    }

    @Test func readsOneNamePerLine() {
        #expect(names("example.org\nexample.net\n") == ["example.org", "example.net"])
    }

    @Test func readsHostsFileLinesToo() {
        #expect(names("0.0.0.0 example.org\n0.0.0.0\texample.net  # a note\n") == ["example.org", "example.net"])
    }

    @Test func skipsCommentsBlankLinesAndRepeats() {
        #expect(names("# Title\n\n  \nexample.org\r\nexample.org\n#example.net\n") == ["example.org"])
    }

    @Test func oneBadLineDoesNotCostTheRest() {
        #expect(names("example.org\nnot a host!!\n-bad-.example\nexample.net") == ["example.org", "example.net"])
    }

    @Test func aPresetMatcherBlocksEachNameAndWhatIsUnderIt() throws {
        let matcher = DomainMatcher(blockingWithSubdomains: PresetList.domains(in: Data("example.org\n".utf8)))
        #expect(matcher.blocks(try Fixture.domain("example.org")))
        #expect(matcher.blocks(try Fixture.domain("video.example.org")))
        #expect(!matcher.blocks(try Fixture.domain("example.net")))
    }
}
