import BastionCore
import BastionTestSupport
import Foundation
import Testing

/// These types are saved to disk and sent between app and daemon, so their JSON is a contract.
@Suite struct ServiceCodingTests {
    @Test func changesAreSavedWithNamedFields() throws {
        let change = Change.removeRule(rule: try Fixture.rule("x.com"), from: .alwaysOnList)
        #expect(
            try Fixture.json(change)
                == #"{"removeRule":{"from":{"alwaysOnList":{}},"rule":{"domain":"x.com","scope":"includingSubdomains"}}}"#
        )
        #expect(try Fixture.json(Change.setEndEarlyWait(seconds: 300)) == #"{"setEndEarlyWait":{"seconds":300}}"#)
    }

    @Test func changesWithSeveralRulesAreSentWithNamedFields() throws {
        let listID = try #require(UUID(uuidString: "11111111-2222-3333-4444-555555555555"))
        let rule = try Fixture.rule("x.com")
        #expect(
            try Fixture.json(Change.addListWithRules(name: "Social", rules: [rule]))
                == #"{"addListWithRules":{"name":"Social","rules":[{"domain":"x.com","scope":"includingSubdomains"}]}}"#
        )
        #expect(
            try Fixture.json(Change.addRules(rules: [rule], to: .list(listID: listID)))
                == #"{"addRules":{"rules":[{"domain":"x.com","scope":"includingSubdomains"}],"to":{"list":{"listID":"11111111-2222-3333-4444-555555555555"}}}}"#
        )
    }

    /// An older app sends a new list and its sites as separate requests. Those cases stay,
    /// so its requests still decode.
    @Test func theChangesOfAnOlderAppStillDecode() throws {
        #expect(
            try decodedRequest(#"{"submit":{"change":{"addList":{"name":"Social"}}}}"#)
                == .submit(change: .addList(name: "Social"))
        )
        #expect(
            try decodedRequest(
                #"{"submit":{"change":{"addRule":{"rule":{"domain":"x.com","scope":"includingSubdomains"},"to":{"alwaysOnList":{}}}}}}"#
            ) == .submit(change: .addRule(rule: try Fixture.rule("x.com"), to: .alwaysOnList))
        )
    }

    /// The largest change there is: the longest name and as many rules as one change may
    /// carry, each on a domain name as long as a name can be (253 bytes).
    @Test func theLargestChangeFitsInOneRequest() throws {
        let rules = try (0..<PolicyLimits.maximumRulesPerChange).map { number in
            let first = String(number) + String(repeating: "a", count: 63 - String(number).count)
            let name = [first, String(repeating: "b", count: 63), String(repeating: "c", count: 63),
                        String(repeating: "d", count: 61)].joined(separator: ".")
            return try Fixture.rule(name)
        }
        #expect(rules.allSatisfy { $0.domain.name.utf8.count == 253 })
        #expect(Set(rules).count == rules.count)
        let name = String(repeating: "a", count: PolicyLimits.maximumNameBytes)
        let changes = [
            Change.addListWithRules(name: name, rules: rules), .addRules(rules: rules, to: .list(listID: UUID())),
        ]
        for change in changes {
            let request = try BastionJSON.makeWireEncoder().encode(DaemonRequest.submit(change: change))
            #expect(request.count <= DaemonService.maximumRequestBytes)
        }
        let session = DaemonRequest.startSessionWithSites(
            listIDs: Set((0..<PolicyLimits.maximumLists).map { _ in UUID() }), rules: rules, duration: 86_400,
            strictness: .locked
        )
        #expect(try BastionJSON.makeWireEncoder().encode(session).count <= DaemonService.maximumRequestBytes)
        let manyLists = Set((0..<PolicyLimits.maximumLists).map { _ in UUID() })
        let definitions = [
            DaemonRequest.submit(change: .updateLimit(limitID: UUID(), definition: LimitDefinition(
                name: name, subject: .listsAndSites(listIDs: manyLists, rules: rules), minutesPerDay: 1_440
            ))),
            DaemonRequest.submit(change: .updateSchedule(scheduleID: UUID(), definition: ScheduleDefinition(
                name: name, listIDs: manyLists, rules: rules, weekdays: Set(Weekday.allCases), startMinute: 0,
                endMinute: 60
            ))),
        ]
        for request in definitions {
            #expect(try BastionJSON.makeWireEncoder().encode(request).count <= DaemonService.maximumRequestBytes)
        }
    }

    @Test func severalRulesOverlapEachOfThemInTheSamePlace() throws {
        let listID = UUID()
        let x = try Fixture.rule("x.com")
        let reddit = try Fixture.rule("reddit.com")
        let youtube = try Fixture.rule("youtube.com")
        let several = Change.addRules(rules: [x, reddit], to: .list(listID: listID)).target
        #expect(several == .rules([x, reddit], .list(listID: listID)))
        #expect(several.overlaps(Change.removeRule(rule: x, from: .list(listID: listID)).target))
        #expect(Change.removeRule(rule: reddit, from: .list(listID: listID)).target.overlaps(several))
        #expect(several.overlaps(.rules([reddit, youtube], .list(listID: listID))))
        #expect(!several.overlaps(.rule(youtube, .list(listID: listID))))
        #expect(!several.overlaps(.rule(x, .alwaysOnList)))
        #expect(!several.overlaps(.rules([youtube], .list(listID: listID))))
        #expect(!several.overlaps(.list(listID: listID)), "adding sites leaves a queued deletion of the list")
        #expect(Change.addListWithRules(name: "Social", rules: [x]).target == .newList)
        #expect(ChangeTarget.newList.overlaps(.newList))
    }

    @Test func aScheduleIsSavedWithNamedFields() throws {
        let definition = ScheduleDefinition(
            name: "Work hours", listIDs: [], weekdays: [.monday], startMinute: 540, endMinute: 1_080
        )
        #expect(
            try Fixture.json(Change.addSchedule(definition: definition))
                == #"{"addSchedule":{"definition":{"endMinute":1080,"listIDs":[],"name":"Work hours","rules":[],"startMinute":540,"weekdays":[2]}}}"#
        )
    }

    @Test func aLimitIsSavedWithNamedFields() throws {
        let listID = try #require(UUID(uuidString: "11111111-2222-3333-4444-555555555555"))
        let limitID = try #require(UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))
        let youtube = try Fixture.limit("YouTube", site: "youtube.com", minutes: 30)
        let news = LimitDefinition(name: "News", subject: .list(listID: listID), minutesPerDay: 20)
        let mixed = LimitDefinition(
            name: "Mixed", subject: .listsAndSites(listIDs: [listID], rules: [try Fixture.rule("x.com")]),
            minutesPerDay: 25
        )
        #expect(
            try Fixture.json(Change.addLimit(definition: youtube))
                == #"{"addLimit":{"definition":{"allowance":{"timePerDay":{}},"minutesPerDay":30,"name":"YouTube","subject":{"site":{"rule":{"domain":"youtube.com","scope":"includingSubdomains"}}}}}}"#
        )
        #expect(
            try Fixture.json(Change.updateLimit(limitID: limitID, definition: news))
                == #"{"updateLimit":{"definition":{"allowance":{"timePerDay":{}},"minutesPerDay":20,"name":"News","subject":{"list":{"listID":"11111111-2222-3333-4444-555555555555"}}},"limitID":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"}}"#
        )
        #expect(
            try Fixture.json(Change.addLimit(definition: mixed))
                == #"{"addLimit":{"definition":{"allowance":{"timePerDay":{}},"minutesPerDay":25,"name":"Mixed","subject":{"listsAndSites":{"listIDs":["11111111-2222-3333-4444-555555555555"],"rules":[{"domain":"x.com","scope":"includingSubdomains"}]}}}}}"#
        )
        #expect(
            try Fixture.json(Change.addLimit(definition: try Fixture.opensLimit("X", site: "x.com")))
                == #"{"addLimit":{"definition":{"allowance":{"opens":{"count":5,"gapMinutes":30,"minutesEach":20}},"minutesPerDay":30,"name":"X","subject":{"site":{"rule":{"domain":"x.com","scope":"includingSubdomains"}}}}}}"#
        )
        #expect(
            try Fixture.json(Change.deleteLimit(limitID: limitID))
                == #"{"deleteLimit":{"limitID":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"}}"#
        )
    }

    @Test func aUsageReportIsSentWithNamedFields() throws {
        let limitID = try #require(UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"))
        #expect(
            try Fixture.json(DaemonRequest.reportUsage(limitIDs: [limitID], measurement: .measuring))
                == #"{"reportUsage":{"limitIDs":["AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"],"measurement":"measuring"}}"#
        )
        #expect(
            try Fixture.json(DaemonRequest.reportUsage(limitIDs: [], measurement: .interrupted))
                == #"{"reportUsage":{"limitIDs":[],"measurement":"interrupted"}}"#
        )
        #expect(
            try Fixture.json(DaemonRequest.reportUsage(limitIDs: [], measurement: .unmeasurable))
                == #"{"reportUsage":{"limitIDs":[],"measurement":"unmeasurable"}}"#
        )
    }

    private func decodedRequest(_ json: String) throws -> DaemonRequest {
        try BastionJSON.makeDecoder().decode(DaemonRequest.self, from: Data(json.utf8))
    }

    @Test func aRequestToInstallAnUpdateNamesOnlyTheVersion() throws {
        let request = DaemonRequest.installUpdate(version: try ReleaseFixture.version("0.2"))
        #expect(try Fixture.json(request) == #"{"installUpdate":{"version":"0.2.0"}}"#)
        #expect(try decodedRequest(#"{"installUpdate":{"version":"0.2"}}"#) == request)
        let encoded = try BastionJSON.makeWireEncoder().encode(request)
        #expect(encoded.count <= DaemonService.maximumRequestBytes)
    }

    @Test func aRequestToInstallSomethingThatIsNotAVersionIsMalformed() {
        // An address in place of a version, or a version with a suffix, does not decode, so
        // the daemon answers `malformedRequest` and starts nothing.
        for json in [
            #"{"installUpdate":{"version":"https://example.org/Bastion.zip"}}"#,
            #"{"installUpdate":{"version":"0.2.0-beta"}}"#,
            #"{"installUpdate":{"version":2}}"#,
            #"{"installUpdate":{}}"#,
        ] {
            #expect(throws: DecodingError.self, "\(json)") { try decodedRequest(json) }
        }
    }

    @Test func anUpdateStatusIsSentWithNamedFields() throws {
        let version = try ReleaseFixture.version("0.2.0")
        #expect(try Fixture.json(UpdateStatus.idle) == #"{"idle":{}}"#)
        #expect(try Fixture.json(UpdateStatus.downloading(version: version)) == #"{"downloading":{"version":"0.2.0"}}"#)
        #expect(
            try Fixture.json(UpdateStatus.failed(version: version, reason: .signatureCheckFailed))
                == #"{"failed":{"reason":"signatureCheckFailed","version":"0.2.0"}}"#
        )
        let statuses: [UpdateStatus] = [
            .idle, .downloading(version: version), .verifying(version: version), .installing(version: version),
            .failed(version: version, reason: .latestReleaseChanged),
        ]
        #expect(try Fixture.roundTripped(statuses) == statuses)
        #expect(statuses.map(\.isInProgress) == [false, true, true, true, false])
        #expect(statuses.map(\.version) == [nil, version, version, version, version])
    }

    @Test func anUnknownUpdateFailureIsReadAsUnexpected() throws {
        #expect(
            try BastionJSON.makeDecoder().decode(
                UpdateStatus.self, from: Data(#"{"failed":{"reason":"somethingNew","version":"0.2.0"}}"#.utf8)
            ) == .failed(version: try ReleaseFixture.version("0.2.0"), reason: .unexpected)
        )
    }

    @Test func aPictureCarriesTheUpdatesProgress() throws {
        let snapshot = StatusPicture().snapshot
        #expect(snapshot.update == .idle)
        let installing = snapshot.withUpdate(.installing(version: try ReleaseFixture.version("0.2.0")))
        #expect(installing.update == .installing(version: try ReleaseFixture.version("0.2.0")))
        #expect(installing.withUpdate(.idle) == snapshot, "nothing else changes")
        #expect(try Fixture.roundTripped(installing) == installing)
    }

    @Test func anUnknownMeasurementIsReadAsUnmeasurable() throws {
        // A value this build does not know falls on the side that blocks at once.
        #expect(
            try decodedRequest(#"{"reportUsage":{"limitIDs":[],"measurement":"somethingNew"}}"#)
                == .reportUsage(limitIDs: [], measurement: .unmeasurable)
        )
        #expect(
            try BastionJSON.makeDecoder().decode(
                [UsageMeasurement].self, from: Data(#"["measuring","","MEASURING"]"#.utf8)
            ) == [.measuring, .unmeasurable, .unmeasurable]
        )
    }

    @Test func aUsageReportFromAnOlderAppIsRefused() {
        // App and daemon are installed together: a report without `measurement` fails to
        // decode, and the daemon answers `malformedRequest`. Not counted as a sign that
        // usage is measured, it is silence, which blocks limited sites after the allowance.
        #expect(throws: DecodingError.self) {
            try decodedRequest(#"{"reportUsage":{"isMeasuring":true,"limitIDs":[]}}"#)
        }
        #expect(throws: DecodingError.self) {
            try decodedRequest(#"{"reportUsage":{"limitIDs":[],"measurement":true}}"#)
        }
    }

    @Test func aUsageReportForEveryLimitFitsInOneRequest() throws {
        let everyLimit = Set((0..<PolicyLimits.maximumLimits).map { _ in UUID() })
        let request = try BastionJSON.makeWireEncoder().encode(
            DaemonRequest.reportUsage(limitIDs: everyLimit, measurement: .measuring)
        )
        #expect(request.count <= DaemonService.maximumRequestBytes)
    }

    @Test func theChangesAboutOneLimitShareATarget() throws {
        let limitID = UUID()
        let definition = try Fixture.limit("YouTube", site: "youtube.com", minutes: 30)
        #expect(Change.addLimit(definition: definition).target == .newLimit)
        #expect(Change.updateLimit(limitID: limitID, definition: definition).target == .limit(limitID: limitID))
        #expect(Change.deleteLimit(limitID: limitID).target == .limit(limitID: limitID))
        #expect(Change.deleteLimit(limitID: UUID()).target != .limit(limitID: limitID))
    }

    @Test func aPictureThatDoesNotSayIsNotTakenToMeasureUsage() {
        let snapshot = StatusSnapshot(
            lists: [], alwaysOnRules: [], isAdultPresetEnabled: false, cooldowns: Cooldowns(), session: nil,
            pendingChanges: [], activeBlocks: ActiveBlocks(sources: [], includesAdultPreset: false)
        )
        #expect(!snapshot.isUsageMeasured)
        #expect(snapshot.limits.isEmpty)
    }

    @Test func aPictureWithLimitsRoundTrips() throws {
        let definition = LimitDefinition(name: "News", subject: .list(listID: UUID()), minutesPerDay: 20)
        let limit = DailyLimit(id: UUID(), definition: definition)
        let opensLimit = DailyLimit(id: UUID(), definition: try Fixture.opensLimit("X", site: "x.com"))
        let opens = OpensStatus(
            used: 2, openEndTime: try Fixture.date("2026-11-21T14:00:00Z"),
            nextOpenTime: try Fixture.date("2026-11-21T14:30:00Z")
        )
        let snapshot = StatusSnapshot(
            lists: [], alwaysOnRules: [], isAdultPresetEnabled: false, cooldowns: Cooldowns(), session: nil,
            pendingChanges: [],
            limits: [
                LimitStatus(limit: limit, usedSeconds: 540.5, isUsedUp: false),
                LimitStatus(limit: opensLimit, usedSeconds: 0, isUsedUp: false, opens: opens),
            ],
            isUsageMeasured: false,
            activeBlocks: ActiveBlocks(
                sources: [
                    .init(reason: .usageUnmeasured(limitID: limit.id), rules: [try Fixture.rule("reddit.com")]),
                    .init(reason: .dailyLimit(limitID: UUID()), rules: [try Fixture.rule("x.com")]),
                    .init(reason: .sessionSite(sessionID: UUID()), rules: [try Fixture.rule("youtube.com")]),
                    .init(reason: .scheduleSite(scheduleID: UUID()), rules: [try Fixture.rule("example.org")]),
                    .init(reason: .opensLimit(limitID: opensLimit.id), rules: [try Fixture.rule("x.com")]),
                ],
                includesAdultPreset: false
            )
        )
        #expect(try Fixture.roundTripped(snapshot) == snapshot)
    }

    /// The status carries end times only. A time left would differ on every status, and
    /// the app counts down from the end times itself.
    @Test func aStatusCarriesNoTimeLeft() throws {
        let end = try Fixture.date("2026-11-21T14:00:00Z")
        let session = SessionStatus(
            id: UUID(), strictness: .locked, lists: [], plannedDuration: 1_500, endTime: end, isEndingEarly: false,
            plannedEndTime: end
        )
        let pending = PendingChangeStatus(id: UUID(), change: .setAdultPreset(enabled: false), takesEffectAt: end)
        let sessionKeys = try #require(
            try JSONSerialization.jsonObject(with: try BastionJSON.makeWireEncoder().encode(session)) as? [String: Any]
        ).keys
        let pendingKeys = try #require(
            try JSONSerialization.jsonObject(with: try BastionJSON.makeWireEncoder().encode(pending)) as? [String: Any]
        ).keys
        #expect(Set(sessionKeys) == [
            "id", "strictness", "lists", "rules", "plannedDuration", "endTime", "isEndingEarly", "plannedEndTime",
        ])
        #expect(Set(pendingKeys) == ["id", "change", "takesEffectAt"])
        #expect(try Fixture.roundTripped(session) == session)
    }

    @Test func aStatusFromAnOlderDaemonHasNoSitesOfItsOwn() throws {
        let end = try Fixture.date("2026-11-21T14:00:00Z")
        let session = SessionStatus(
            id: UUID(), strictness: .normal, lists: [], rules: [try Fixture.rule("x.com")], plannedDuration: 1_500,
            endTime: end, isEndingEarly: false, plannedEndTime: end
        )
        var object = try #require(
            try JSONSerialization.jsonObject(with: try BastionJSON.makeWireEncoder().encode(session)) as? [String: Any]
        )
        #expect(object.removeValue(forKey: "rules") != nil)
        let decoded = try BastionJSON.makeDecoder().decode(
            SessionStatus.self, from: try JSONSerialization.data(withJSONObject: object)
        )
        #expect(decoded.rules == [])
        #expect(decoded.id == session.id)
        #expect(decoded.endTime == end)
    }

    @Test func aWaitingChangeKeepsWhenItWasAskedFor() throws {
        let pending = PendingChangeStatus(
            id: UUID(), change: .setAdultPreset(enabled: false),
            takesEffectAt: try Fixture.date("2026-11-21T14:00:00Z"),
            requestedAt: try Fixture.date("2026-11-20T14:00:00Z")
        )
        #expect(try Fixture.roundTripped(pending) == pending)
    }

    @Test func aWaitingChangeFromAnOlderDaemonDecodesWithoutARequestTime() throws {
        let pending = PendingChangeStatus(
            id: UUID(), change: .setAdultPreset(enabled: false),
            takesEffectAt: try Fixture.date("2026-11-21T14:00:00Z")
        )
        let json = try Fixture.json(pending)
        #expect(!json.contains("requestedAt"))
        let decoded = try BastionJSON.makeDecoder().decode(PendingChangeStatus.self, from: Data(json.utf8))
        #expect(decoded == pending)
        #expect(decoded.requestedAt == nil)
    }

    /// A daemon of before sends no opens; its statuses still decode, as time a day.
    @Test func aLimitStatusWithoutOpensDecodes() throws {
        let limit = DailyLimit(id: UUID(), definition: try Fixture.youtubeLimit())
        let status = LimitStatus(limit: limit, usedSeconds: 60, isUsedUp: false)
        let json = try Fixture.json(status)
        #expect(!json.contains("opens"))
        let older = json.replacingOccurrences(of: #""allowance":{"timePerDay":{}},"#, with: "")
        #expect(!older.contains("allowance"))
        let decoded = try BastionJSON.makeDecoder().decode(LimitStatus.self, from: Data(older.utf8))
        #expect(decoded == status)
        #expect(decoded.opens == nil)
        #expect(decoded.limit.definition.allowance == .timePerDay)
    }

    @Test func changesRoundTrip() throws {
        let changes: [Change] = [
            .addList(name: "Social"),
            .addListWithRules(name: "Social", rules: [try Fixture.rule("x.com"), try Fixture.rule("reddit.com")]),
            .addRules(rules: [try Fixture.rule("youtube.com", .domainOnly)], to: .alwaysOnList),
            .removeRule(rule: try Fixture.rule("reddit.com", .domainOnly), from: .list(listID: UUID())),
            .setAdultPreset(enabled: false),
            .updateSchedule(scheduleID: UUID(), definition: ScheduleDefinition(
                name: "Wind-down", listIDs: [UUID(), UUID()], rules: [try Fixture.rule("reddit.com", .domainOnly)],
                weekdays: [.friday, .saturday], startMinute: 1_320, endMinute: 420
            )),
            .deleteSchedule(scheduleID: UUID()),
            .addLimit(definition: LimitDefinition(
                name: "YouTube", subject: .site(rule: try Fixture.rule("youtube.com", .domainOnly)), minutesPerDay: 30
            )),
            .updateLimit(limitID: UUID(), definition: LimitDefinition(
                name: "News", subject: .list(listID: UUID()), minutesPerDay: 1_440
            )),
            .updateLimit(limitID: UUID(), definition: LimitDefinition(
                name: "Mixed",
                subject: .listsAndSites(listIDs: [UUID(), UUID()], rules: [try Fixture.rule("x.com", .domainOnly)]),
                minutesPerDay: 25
            )),
            .deleteLimit(limitID: UUID()),
            .setEmergencyPasses(perWeek: 2),
        ]
        #expect(try Fixture.roundTripped(changes) == changes)
    }

    @Test func errorsRoundTripSoTheAppCanExplainARefusal() throws {
        let errors: [PolicyError] = [
            .sessionIsLocked, .unknownList(listID: UUID()), .invalidDuration, .invalidSchedule,
            .unknownSchedule(scheduleID: UUID()), .invalidLimit, .unknownLimit(limitID: UUID()), .nameTaken,
            .notAnOpensLimit(limitID: UUID()), .noOpensLeft, .openAlreadyRunning, .waitingForGap,
            .blockedForAnotherReason, .emergencyPassesOff, .noEmergencyPassLeft, .nothingToLift,
            .invalidEmergencyPassCount,
        ]
        #expect(try Fixture.roundTripped(errors) == errors)
    }

    @Test func requestsAndRepliesRoundTrip() throws {
        let requests: [DaemonRequest] = [
            .status,
            .submit(change: .setAdultPreset(enabled: true)),
            .cancelPendingChange(id: UUID()),
            .startSession(listIDs: [UUID(), UUID()], duration: 1_500, strictness: .locked),
            .startSessionWithSites(
                listIDs: [UUID()], rules: [try Fixture.rule("x.com")], duration: 1_500, strictness: .normal
            ),
            .requestSessionEnd,
            .cancelSessionEndRequest,
            .reportUsage(limitIDs: [UUID(), UUID()], measurement: .measuring),
            .reportUsage(limitIDs: [], measurement: .interrupted),
            .reportUsage(limitIDs: [], measurement: .unmeasurable),
            .installUpdate(version: try ReleaseFixture.version("0.2.0")),
            .startOpen(limitID: UUID()),
            .useEmergencyPass(target: .session(sessionID: UUID())),
            .useEmergencyPass(target: .limit(limitID: UUID())),
            .useEmergencyPass(target: .schedule(scheduleID: UUID())),
        ]
        #expect(try Fixture.roundTripped(requests) == requests)

        let replies: [DaemonReply] = [
            .refused(error: .sessionIsLocked),
            .unavailable(reason: "The saved state could not be read."),
            .malformedRequest,
        ]
        #expect(try Fixture.roundTripped(replies) == replies)
    }

    @Test func theTwoSigningRequirementsNameDifferentPrograms() {
        #expect(DaemonService.clientCodeSigningRequirement.contains(#"identifier "com.vinicius.Bastion" "#))
        #expect(DaemonService.daemonCodeSigningRequirement.contains(#"identifier "com.vinicius.Bastion.daemon" "#))
        #expect(DaemonService.clientCodeSigningRequirement != DaemonService.daemonCodeSigningRequirement)
    }

    @Test func cooldownsFallBackToDefaultsForMissingValues() throws {
        let decoded = try BastionJSON.makeDecoder().decode(Cooldowns.self, from: Data(#"{"endEarlyWait":120}"#.utf8))
        #expect(decoded == Cooldowns(endEarlyWait: 120, loosening: PolicyLimits.defaultLooseningCooldown))
    }

    @Test func theDefaultsLieInsideTheirLimits() {
        #expect(PolicyLimits.endEarlyWait.contains(PolicyLimits.defaultEndEarlyWait))
        #expect(PolicyLimits.looseningCooldown.contains(PolicyLimits.defaultLooseningCooldown))
    }

    @Test func aSilenceIsEitherChargedOrBlockedNeverNeither() {
        // A report after a silence is charged for all of the allowance; past the allowance
        // the sites were blocked. A shorter cap would leave seconds that cost nothing.
        #expect(PolicyLimits.longestCreditedUsageGap == PolicyLimits.usageSilenceBeforeBlocking)
        // And a pause of the daemon's own is told from silence well inside the allowance.
        #expect(PolicyLimits.longestGapWhileDaemonRuns < PolicyLimits.usageSilenceBeforeBlocking)
        #expect(PolicyLimits.dailyLimitMinutes == 1...1_440)
    }

    @Test(arguments: [-1, 61, .infinity, .nan] as [Double])
    func durationsOutsideARangeAreRefused(seconds: Double) {
        #expect(throws: PolicyError.invalidDuration) { try PolicyLimits.validate(seconds, in: 0...60) }
    }

    @Test(arguments: [0, 30, 60] as [Double])
    func durationsInsideARangeAreAccepted(seconds: Double) throws {
        try PolicyLimits.validate(seconds, in: 0...60)
    }
}
