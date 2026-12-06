import BastionTestSupport
import Testing

@testable import BastionEngine

@Suite struct HostsSectionTests {
    private let systemHosts = """
        ##
        # Host Database
        ##
        127.0.0.1\tlocalhost
        255.255.255.255\tbroadcasthost
        ::1             localhost

        """

    private func section(_ names: String...) throws -> HostsSection {
        HostsSection(blocking: try names.map(Fixture.domain))
    }

    @Test func writesBothAddressFamiliesSortedAndWithoutDuplicates() throws {
        #expect(try section("x.com", "reddit.com", "x.com").text == """
            \(HostsSection.beginMarker)
            0.0.0.0 reddit.com
            :: reddit.com
            0.0.0.0 x.com
            :: x.com
            \(HostsSection.endMarker)

            """)
    }

    @Test func writesNothingWhenNothingIsBlocked() throws {
        let empty = try section()
        #expect(empty.text.isEmpty)
        #expect(empty.applied(to: systemHosts) == systemHosts)
        #expect(empty.isApplied(in: systemHosts))
    }

    @Test func appendsTheSectionAndKeepsTheRestUntouched() throws {
        let blocked = try section("x.com")
        let result = blocked.applied(to: systemHosts)
        #expect(result == systemHosts + blocked.text)
        #expect(blocked.isApplied(in: result))
        #expect(blocked.applied(to: result) == result)
    }

    @Test func replacesAnExistingSection() throws {
        let first = try section("x.com").applied(to: systemHosts)
        let second = try section("reddit.com")
        #expect(second.applied(to: first) == systemHosts + second.text)
        #expect(!second.isApplied(in: first))
    }

    @Test func removingEverythingRestoresTheOriginalFile() throws {
        let blocked = try section("x.com").applied(to: systemHosts)
        #expect(try !section().isApplied(in: blocked))
        #expect(try section().applied(to: blocked) == systemHosts)
    }

    @Test func detectsAndRepairsTampering() throws {
        let blocked = try section("x.com", "reddit.com")
        let applied = blocked.applied(to: systemHosts)
        let tampered = applied.replacingOccurrences(of: "0.0.0.0 x.com\n", with: "")
        #expect(!blocked.isApplied(in: tampered))
        #expect(blocked.applied(to: tampered) == applied)
    }

    @Test func aSecondSectionAboveOursCountsAsTampering() throws {
        let blocked = try section("x.com")
        let doubled = try section("reddit.com").applied(to: systemHosts) + blocked.text
        #expect(!blocked.isApplied(in: doubled))
        #expect(blocked.applied(to: doubled) == systemHosts + blocked.text)
    }

    @Test func keepsTheUsersLinesWhenTheEndMarkerWasDeleted() throws {
        let broken = """
            127.0.0.1\tlocalhost
            \(HostsSection.beginMarker)
            0.0.0.0 x.com
            :: x.com
            10.0.0.5 my-server.internal
            """
        let blocked = try section("x.com")
        #expect(blocked.applied(to: broken) == "127.0.0.1\tlocalhost\n10.0.0.5 my-server.internal\n" + blocked.text)
    }

    @Test func handlesAFileWithoutATrailingNewline() throws {
        let blocked = try section("x.com")
        #expect(blocked.applied(to: "127.0.0.1 localhost") == "127.0.0.1 localhost\n" + blocked.text)
    }

    @Test func readsBackTheNamesAFileAlreadyBlocks() throws {
        let applied = try section("x.com", "reddit.com").applied(to: systemHosts + "0.0.0.0 the-users-own.example\n")
        let found = HostsSection(existingIn: applied)
        #expect(found.names == ["reddit.com", "x.com"])
        #expect(found.isApplied(in: applied))
        #expect(HostsSection(existingIn: systemHosts).isEmpty)
    }

    @Test func staysFastWithAFullPreset() throws {
        let names = try (1...77_000).map { try Fixture.domain("site-\($0).example") }
        let blocked = HostsSection(blocking: names)
        let applied = blocked.applied(to: systemHosts)

        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0..<20 {
                #expect(blocked.isApplied(in: applied))
            }
        }
        // The check runs often in the daemon. Rendering the whole file each time took about
        // 100 ms per call; comparing the stored text takes well under a tenth of that.
        // Gotcha: the one test that measures speed, so its bound is loose on purpose. Suites
        // run in parallel and machines can be loaded; 20 renders (about 2 s) would still
        // fail it, which is the mistake it is here to catch.
        #expect(elapsed < .seconds(1.5), "20 tamper checks took \(elapsed)")
    }
}
