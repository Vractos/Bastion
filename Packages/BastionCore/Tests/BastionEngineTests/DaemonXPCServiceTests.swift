import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

/// The translation layer between XPC bytes and the coordinator, exercised without a real
/// connection: what matters here is that every message gets a decodable answer, in order.
@Suite struct DaemonXPCServiceTests {
    private let harness: CoordinatorHarness

    init() throws {
        harness = try CoordinatorHarness()
    }

    private func makeService() async throws -> DaemonXPCService {
        DaemonXPCService(coordinator: try await harness.makeCoordinator())
    }

    private func reply(to request: Data, from service: DaemonXPCService) async throws -> DaemonReply {
        let data = await withCheckedContinuation { continuation in
            service.handle(request) { continuation.resume(returning: $0) }
        }
        return try BastionJSON.makeDecoder().decode(DaemonReply.self, from: data)
    }

    private func reply(to request: Data, through connection: DaemonXPCConnection) async throws -> DaemonReply {
        let data = await withCheckedContinuation { continuation in
            connection.handle(request) { continuation.resume(returning: $0) }
        }
        return try BastionJSON.makeDecoder().decode(DaemonReply.self, from: data)
    }

    private func encoded(_ request: DaemonRequest) throws -> Data {
        try BastionJSON.makeEncoder().encode(request)
    }

    @Test func answersARequestWithTheNewPictureAndTheHealth() async throws {
        let service = try await makeService()
        let request = DaemonRequest.submit(change: .addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))

        guard case .status(let snapshot, let health) = try await reply(to: try encoded(request), from: service) else {
            Issue.record("expected a status reply")
            return
        }
        #expect(snapshot.alwaysOnRules == [try Fixture.rule("x.com")])
        #expect(health == .healthy)
    }

    @Test func passesARefusalBackToTheApp() async throws {
        let service = try await makeService()
        #expect(
            try await reply(to: try encoded(.cancelSessionEndRequest), from: service)
                == .refused(error: .noSessionRunning)
        )
    }

    @Test(arguments: ["", "not json", #"{"setState":{}}"#, #"{"submit":{"change":{"removeEverything":{}}}}"#])
    func answersGarbageWithMalformedRequest(text: String) async throws {
        let service = try await makeService()
        #expect(try await reply(to: Data(text.utf8), from: service) == .malformedRequest)
        #expect(try harness.hostsText() == CoordinatorHarness.originalHosts)
    }

    @Test func refusesAUsageReportFromAnOlderApp() async throws {
        // App and daemon are installed together. To the daemon such an app is silent.
        let service = try await makeService()
        let older = Data(#"{"reportUsage":{"isMeasuring":true,"limitIDs":[]}}"#.utf8)
        #expect(try await reply(to: older, from: service) == .malformedRequest)
        let current = Data(#"{"reportUsage":{"limitIDs":[],"measurement":"measuring"}}"#.utf8)
        #expect(try await reply(to: current, from: service) != .malformedRequest)
    }

    @Test func refusesAnOversizedMessageWithoutDecodingIt() async throws {
        let service = try await makeService()
        let padding = String(repeating: " ", count: DaemonService.maximumRequestBytes)
        let oversized = Data((padding + #"{"status":{}}"#).utf8)
        #expect(try await reply(to: oversized, from: service) == .malformedRequest)
        #expect(try await reply(to: Data(#"{"status":{}}"#.utf8), from: service) != .malformedRequest)
    }

    @Test func reportsWhyARequestWasMalformedOnceUntilOneDecodesAgain() async throws {
        // An older app polls every second; the log gets one line, not one a second.
        let reasons = Recorder<String>()
        let service = DaemonXPCService(
            coordinator: try await harness.makeCoordinator(),
            reportMalformedRequest: { reasons.record($0) }
        )
        let older = Data(#"{"reportUsage":{"isMeasuring":true,"limitIDs":[]}}"#.utf8)
        for _ in 0..<3 {
            #expect(try await reply(to: older, from: service) == .malformedRequest)
        }
        #expect(reasons.values == [#"missing key "measurement" at reportUsage"#])

        #expect(try await reply(to: try encoded(.status), from: service) != .malformedRequest)
        #expect(try await reply(to: older, from: service) == .malformedRequest)
        #expect(reasons.values.count == 2, "reported again after a request that decoded")
    }

    @Test func anotherClientsRequestDoesNotReportTheSameReasonAgain() async throws {
        // An older app in another login session polls next to a current one.
        let reasons = Recorder<String>()
        let service = DaemonXPCService(
            coordinator: try await harness.makeCoordinator(),
            reportMalformedRequest: { reasons.record($0) }
        )
        let olderApp = service.makeConnection()
        let currentApp = service.makeConnection()
        let older = Data(#"{"reportUsage":{"isMeasuring":true,"limitIDs":[]}}"#.utf8)
        for _ in 0..<3 {
            #expect(try await reply(to: older, through: olderApp) == .malformedRequest)
            #expect(try await reply(to: try encoded(.status), through: currentApp) != .malformedRequest)
        }
        #expect(reasons.values.count == 1)

        olderApp.ended()
        let olderAgain = service.makeConnection()
        #expect(try await reply(to: older, through: olderAgain) == .malformedRequest)
        #expect(reasons.values.count == 2, "a new connection is reported on its own")
    }

    @Test func aMalformedRequestIsReportedWithoutTheSitesItNames() async throws {
        let reasons = Recorder<String>()
        let service = DaemonXPCService(
            coordinator: try await harness.makeCoordinator(),
            reportMalformedRequest: { reasons.record($0) }
        )
        let text = #"{"submit":{"change":{"addRule":{"rule":{"domain":"reddit.com/x y","scope":"includingSubdomains"},"to":{"alwaysOnList":{}}}}}}"#
        #expect(try await reply(to: Data(text.utf8), from: service) == .malformedRequest)
        #expect(reasons.values.count == 1)
        #expect(!reasons.values.contains { $0.contains("reddit") })
    }

    @Test func handlesRequestsInTheOrderTheyWereSent() async throws {
        let service = try await makeService()
        let names = (1...PolicyLimits.maximumLists).map { "List \($0)" }
        let requests = try names.map { try encoded(.submit(change: .addList(name: $0))) }
        let replies = Recorder<Data>()

        // Sent back to back without waiting, as a client firing requests would. The status
        // request goes last, so its answer arriving means all the others were handled.
        for request in requests {
            service.handle(request) { replies.record($0) }
        }
        guard case .status(let snapshot, _) = try await reply(to: try encoded(.status), from: service) else {
            Issue.record("expected a status reply")
            return
        }
        #expect(snapshot.lists.map(\.name) == names)
        #expect(replies.values.count == names.count)
    }
}
