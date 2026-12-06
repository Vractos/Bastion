import BastionCore
import Foundation
import Testing

/// The reasons logged for a message that could not be read: where it failed, never what it
/// said, because what it said can be a site from the user's lists.
@Suite struct DecodingReasonTests {
    private func reason(decoding text: String) -> String {
        do {
            _ = try BastionJSON.makeDecoder().decode(DaemonRequest.self, from: Data(text.utf8))
            return "decoded"
        } catch {
            return BastionJSON.reason(for: error)
        }
    }

    @Test func namesTheMissingKeyAndWhereItWasMissing() {
        // An older app's usage report has no measurement.
        #expect(
            reason(decoding: #"{"reportUsage":{"isMeasuring":true,"limitIDs":[]}}"#)
                == #"missing key "measurement" at reportUsage"#
        )
    }

    @Test func namesWhereAValueCouldNotBeReadWithoutQuotingIt() {
        let text = #"{"submit":{"change":{"addRule":{"rule":{"domain":"not a site!","scope":"includingSubdomains"},"to":{"alwaysOnList":{}}}}}}"#
        let reason = reason(decoding: text)
        #expect(reason.hasPrefix("unreadable value at submit.change.addRule.rule.domain"), "\(reason)")
        #expect(!reason.contains("not a site"))
    }

    @Test func numbersAnArrayIndex() {
        let text = #"{"reportUsage":{"limitIDs":["not a UUID"],"measurement":"measuring"}}"#
        let reason = reason(decoding: text)
        #expect(reason.contains("reportUsage.limitIDs[0]"), "\(reason)")
        #expect(!reason.contains("not a UUID"))
    }

    @Test func saysSoWhenTheTextIsNotJSON() {
        #expect(reason(decoding: "not json") == "unreadable value at the top level")
    }
}
