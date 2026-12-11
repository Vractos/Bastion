import BastionCore
import BastionTestSupport
import Foundation
import Testing

@Suite struct IntegrationLinkTests {
    private let presetID = UUID()
    private let token = String(repeating: "ab", count: 16)

    @Test func readsAStartLink() throws {
        let url = try #require(URL(string: "bastion://start?preset=\(presetID.uuidString)&token=\(token)"))
        let link = try #require(IntegrationLink(url: url))
        #expect(link.presetID == presetID)
        #expect(link.carries(try #require(OpenToken(text: token))))
        #expect(!link.carries(try #require(OpenToken(text: String(repeating: "cd", count: 16)))))
    }

    @Test func refusesAnythingElse() throws {
        let bad = [
            "https://start?preset=\(presetID.uuidString)&token=\(token)",
            "bastion://open?preset=\(presetID.uuidString)&token=\(token)",
            "bastion://start?preset=\(presetID.uuidString)",
            "bastion://start?preset=\(presetID.uuidString)&token=\(token)&duration=60",
            "bastion://start?preset=not-a-uuid&token=\(token)",
            "bastion://start?preset=\(presetID.uuidString)&token=\(token.uppercased())",
            "bastion://start/x?preset=\(presetID.uuidString)&token=\(token)",
            "bastion://start?preset=\(presetID.uuidString)&token=\(token)#x",
        ]
        for text in bad {
            let url = try #require(URL(string: text))
            #expect(IntegrationLink(url: url) == nil, "\(text)")
        }
    }
}

@Suite struct IntegrationStatusTests {
    @Test func holdsNamesNeverSites() throws {
        let end = Date(timeIntervalSince1970: 1_800_000_000.4)
        let session = StatusPicture.session(endingAt: end, rules: [try Fixture.rule("example.org")])
        let preset = SessionPreset(
            name: "Work", listIDs: [UUID()], rules: [try Fixture.rule("reddit.com")], duration: 50 * 60,
            strictness: .locked
        )
        let limit = LimitStatus(
            limit: DailyLimit(id: UUID(), definition: try Fixture.youtubeLimit(minutes: 30)), usedSeconds: 12 * 60,
            isUsedUp: false
        )
        let status = IntegrationStatus(
            linkScheme: "bastion", session: session, runningPreset: preset, presets: [preset], limits: [limit]
        )
        #expect(status.session?.presetName == "Work")
        #expect(status.session?.endTime == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(status.presets.first?.minutes == 50)
        #expect(status.presets.first?.isLocked == true)
        let limitEntry = try #require(status.limits.first)
        #expect(limitEntry.name == "YouTube")
        #expect(limitEntry.unit == .minutes)
        #expect(limitEntry.used == 12)
        #expect(limitEntry.allowed == 30)
        let usedUp = LimitStatus(limit: limit.limit, usedSeconds: 30 * 60, isUsedUp: true, liftedByPass: true)
        let lifted = IntegrationStatus(linkScheme: "bastion", session: nil, runningPreset: nil, presets: [], limits: [usedUp])
        #expect(lifted.limits.first?.isUsedUp == false, "a pass lifted it for today")
        let text = String(decoding: try status.encoded(), as: UTF8.self)
        #expect(!text.contains("example.org"))
        #expect(!text.contains("reddit.com"))
        #expect(!text.lowercased().contains("pass"))
        #expect(text.contains("\"endTime\" : \"2027-01-15T08:00:00Z\""))
    }
}
