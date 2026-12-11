import BastionCore
import BastionEngine
import BastionTestSupport
import Foundation
import Testing

@Suite struct StateFileTests {
    private var scenario = Scenario()

    /// A state with one of everything: a list made with its sites and one made empty, sites
    /// added in one go, an always-on rule, a queued removal, a schedule with a site of its
    /// own, open, with an edit waiting that drops the site, a daily limit on a site that has
    /// been used and has a raise waiting, a daily limit on a list whose deletion is waiting,
    /// a daily limit on a list plus sites of its own with an edit waiting that drops a site,
    /// an opens limit whose open has ended, its raise waiting, and a session with a site of
    /// its own that is ending early.
    private mutating func busyState() throws -> BlockingState {
        // Passes go on first: raising them waits the cooldown.
        try scenario.submit(.setEmergencyPasses(perWeek: 2))
        scenario.pass(24 * hour + 1)
        let social = try scenario.addList("Social", sites: "x.com")
        try scenario.submit(.addRules(rules: [try Fixture.rule("example.org")], to: .list(listID: social)))
        try scenario.submit(.addListWithRules(name: "Video", rules: [try Fixture.rule("youtube.com")]))
        let video = try #require(scenario.state.configuration.lists.last?.id)
        let alwaysOn = try Fixture.rule("reddit.com", .domainOnly)
        try scenario.submit(.addRule(rule: alwaysOn, to: .alwaysOnList))
        try scenario.submit(.removeRule(rule: alwaysOn, from: .alwaysOnList))
        let opens = try scenario.addOpensLimit("YouTube opens", site: "youtube.com")
        // Ends long before Monday (its end is recorded as its planned end), and midnight
        // clears its count, so usage keeps one entry.
        try scenario.startOpen(opens)
        scenario.pass(until: .monday, 10)
        let workHours = try scenario.addSchedule(
            "Work hours", lists: [social], rules: [try Fixture.rule("reddit.com")], on: [.monday], from: 9, to: 18
        )
        let limit = try scenario.addLimit("YouTube", site: "youtube.com", minutes: 30)
        let listLimit = try scenario.addLimit("Social", list: social, minutes: 20)
        scenario.reportUsage()
        scenario.use([limit], for: 90)
        try scenario.submit(
            .updateLimit(limitID: limit, definition: try Fixture.limit("YouTube", site: "youtube.com", minutes: 45))
        )
        try scenario.submit(.deleteLimit(limitID: listLimit))
        let mixed = try scenario.addLimit("Mixed", lists: [video], sites: ["example.org", "reddit.com"], minutes: 25)
        try scenario.submit(.updateLimit(
            limitID: mixed, definition: try Fixture.limit("Mixed", lists: [video], sites: ["example.org"], minutes: 25)
        ))
        try scenario.submit(.updateLimit(
            limitID: opens, definition: try Fixture.opensLimit("YouTube opens", site: "youtube.com", count: 10)
        ))
        try scenario.submit(.updateSchedule(
            scheduleID: workHours,
            definition: Fixture.schedule("Work hours", lists: [social], on: [.monday], from: 9, to: 18)
        ))
        try scenario.startSession([social], rules: [try Fixture.rule("reddit.com")], for: 50 * minute, .normal)
        scenario.pass(7 * minute)
        try scenario.requestSessionEnd()
        // One lift of each kind, so both shapes are in the file.
        try scenario.useEmergencyPass(on: .limit(limitID: limit))
        try scenario.useEmergencyPass(on: .schedule(scheduleID: workHours))
        return scenario.state
    }

    private mutating func busyFile() throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: try StateFile.encode(try busyState())) as? [String: Any])
    }

    /// The `state` object of the file a state is saved as.
    private func busyFileObject(of state: BlockingState) throws -> [String: Any] {
        let file = try #require(try JSONSerialization.jsonObject(with: try StateFile.encode(state)) as? [String: Any])
        return try #require(file["state"] as? [String: Any])
    }

    private func decode(_ object: Any) throws -> BlockingState {
        try StateFile.decode(try JSONSerialization.data(withJSONObject: object))
    }

    @Test mutating func aSavedStateLoadsBackIdentical() throws {
        let state = try busyState()
        #expect(try StateFile.decode(try StateFile.encode(state)) == state)
    }

    @Test mutating func timersKeepRunningAfterTheDaemonRestarts() throws {
        var restored = try StateFile.decode(try StateFile.encode(try busyState()))
        scenario.clock.reboot(after: 4 * minute)
        restored.advance(to: scenario.clock.reading)
        let session = restored.snapshot(at: scenario.clock.reading).session
        #expect(session?.remaining(at: scenario.clock.wallTime) == 6 * minute)
    }

    @Test mutating func theFileCarriesItsSchemaVersion() throws {
        #expect(try busyFile()["schemaVersion"] as? Int == StateFile.schemaVersion)
    }

    @Test mutating func aFileFromANewerVersionIsRefused() throws {
        var file = try busyFile()
        file["schemaVersion"] = StateFile.schemaVersion + 1
        #expect(
            throws: StateFileError.newerSchema(found: StateFile.schemaVersion + 1, supported: StateFile.schemaVersion)
        ) {
            try decode(file)
        }
    }

    @Test mutating func aFileFromBeforeDailyLimitsLoadsWithNothingUsedAndNothingMeasured() throws {
        var file = try busyFile()
        var state = try #require(file["state"] as? [String: Any])
        var configuration = try #require(state["configuration"] as? [String: Any])
        configuration.removeValue(forKey: "limits")
        state["configuration"] = configuration
        for key in ["usage", "lastMeasuredUsageReport", "isUsageUnmeasurable", "isUsageMeasured"] {
            state.removeValue(forKey: key)
        }
        file["state"] = state

        let loaded = try decode(file)
        #expect(loaded.configuration.limits.isEmpty)
        #expect(loaded.usage.entries.isEmpty)
        #expect(loaded.usage.day == loaded.clock.lastReading.localDay, "no reset is due on the first tick")
        #expect(loaded.lastMeasuredUsageReport == nil)
        #expect(!loaded.isUsageUnmeasurable)
        #expect(!loaded.isUsageMeasured)
    }

    @Test mutating func whetherUsageIsUnmeasurableIsSavedAndDefaultsToNo() throws {
        var file = try busyFile()
        var state = try #require(file["state"] as? [String: Any])
        #expect(state["isUsageUnmeasurable"] as? Bool == false)
        state["isUsageUnmeasurable"] = true
        file["state"] = state
        #expect(try decode(file).isUsageUnmeasurable)

        // A file from before it was saved: as it was then, with the silence rule only.
        state.removeValue(forKey: "isUsageUnmeasurable")
        file["state"] = state
        #expect(try !decode(file).isUsageUnmeasurable)
    }

    @Test mutating func aFileThatDoesNotSayWhetherUsageIsMeasuredLoadsAsUnmeasured() throws {
        var file = try busyFile()
        var state = try #require(file["state"] as? [String: Any])
        state["isUsageMeasured"] = true
        file["state"] = state
        #expect(try decode(file).isUsageMeasured)

        state.removeValue(forKey: "isUsageMeasured")
        file["state"] = state
        #expect(try !decode(file).isUsageMeasured, "limited sites stay blocked until the app reports")
    }

    @Test mutating func aFileThatDoesNotSayWhenTheDayStartedTakesTheLastLocalMidnight() throws {
        var file = try busyFile()
        var state = try #require(file["state"] as? [String: Any])
        state.removeValue(forKey: "usageDayStartedAt")
        file["state"] = state

        // Saved at 10:08:30 on a Monday, at UTC.
        let loaded = try decode(file)
        #expect(loaded.clock.lastReading.secondsIntoLocalDay == 10 * hour + 8 * minute + 30)
        #expect(loaded.usageDayStartedAt.seconds == loaded.clock.now.seconds - (10 * hour + 8 * minute + 30))
        #expect(loaded.usage == scenario.state.usage, "what was used is kept")
    }

    @Test mutating func usageIsSavedAsEntriesWithNamedFields() throws {
        let state = try busyState()
        // By name: the opens limit, added first, is never charged.
        let limit = try #require(state.configuration.limits.first { $0.definition.name == "YouTube" })
        let saved = try #require(try busyFileObject(of: state)["usage"] as? [String: Any])
        #expect(saved["day"] as? Int == state.usage.day)
        let entries = try #require(saved["entries"] as? [[String: Any]])
        #expect(entries.count == 1)
        #expect(entries.first?["limitID"] as? String == limit.id.uuidString)
        #expect(entries.first?["seconds"] as? Double == 90)
        #expect(entries.first?["opens"] as? Int == 0)
    }

    @Test mutating func aFileFromBeforeOpensLoadsWithNoOpenRunning() throws {
        var file = try busyFile()
        var state = try #require(file["state"] as? [String: Any])
        #expect((state["openTimers"] as? [Any])?.count == 1)
        state.removeValue(forKey: "openTimers")
        var usage = try #require(state["usage"] as? [String: Any])
        let entries = try #require(usage["entries"] as? [[String: Any]])
        usage["entries"] = entries.map { entry in
            var old = entry
            old.removeValue(forKey: "opens")
            return old
        }
        state["usage"] = usage
        file["state"] = state

        let loaded = try decode(file)
        #expect(loaded.openTimers.isEmpty)
        #expect(!loaded.usage.entries.isEmpty)
        #expect(loaded.usage.entries.allSatisfy { $0.opens == 0 })
    }

    /// A queued change as files have always saved it, written out by hand so that a change
    /// to how `Change` is coded cannot pass unnoticed.
    @Test mutating func aQueuedChangeSavedByAnEarlierVersionStillLoads() throws {
        var file = try busyFile()
        var state = try #require(file["state"] as? [String: Any])
        var pending = try #require((state["pendingChanges"] as? [[String: Any]])?.first)
        let earlier = #"{"removeRule":{"from":{"alwaysOnList":{}},"rule":{"domain":"reddit.com","scope":"domainOnly"}}}"#
        pending["change"] = try JSONSerialization.jsonObject(with: Data(earlier.utf8))
        state["pendingChanges"] = [pending]
        file["state"] = state

        let loaded = try decode(file)
        #expect(
            loaded.pendingChanges.map(\.change)
                == [.removeRule(rule: try Fixture.rule("reddit.com", .domainOnly), from: .alwaysOnList)]
        )
    }

    /// Changes that carry several sites only ever block more, so they are never queued and
    /// never saved: they add no key to the file.
    @Test mutating func sitesAddedInOneGoLeaveNoTraceOfTheChangeInTheFile() throws {
        let text = String(decoding: try StateFile.encode(try busyState()), as: UTF8.self)
        #expect(!text.contains("addRules"))
        #expect(!text.contains("addListWithRules"))
    }

    @Test func aDamagedFileFailsLoudly() {
        #expect(throws: DecodingError.self) { try StateFile.decode(Data("not json".utf8)) }
        #expect(throws: DecodingError.self) { try StateFile.decode(Data(#"{"schemaVersion":1}"#.utf8)) }
    }

    // MARK: - The file format as a contract

    /// Keys an older file may lack: each one has a default when it is missing.
    private static let keysWithDefaults: Set<String> = [
        "state.activeScheduleIDs",
        "state.clock.lastReading.utcOffset",
        "state.configuration.alwaysOnRules",
        "state.configuration.cooldowns",
        "state.configuration.cooldowns.endEarlyWait",
        "state.configuration.cooldowns.loosening",
        // Added with emergency passes: a file from before has them off, none used, none lifted.
        "state.configuration.emergencyPassesPerWeek",
        "state.emergencyPassUses",
        "state.passLifts",
        "state.configuration.isAdultPresetEnabled",
        "state.configuration.limits",
        // Added with opens limits: a limit saved before them is time a day.
        "state.configuration.limits.[].definition.allowance",
        "state.configuration.lists",
        "state.configuration.schedules",
        // Added with a schedule's sites of its own.
        "state.configuration.schedules.[].definition.rules",
        "state.isUsageMeasured",
        // Added with the rule that a browser Bastion cannot read in front blocks at once.
        "state.isUsageUnmeasurable",
        "state.lastMeasuredUsageReport",
        // Added with opens: a file from before has none running, none ended and none used.
        "state.openTimers",
        "state.openTimers.[].endedAt",
        "state.pendingChanges",
        // Display only; a change queued before it was recorded shows no request time.
        "state.pendingChanges.[].requestedAt",
        "state.pendingChanges.[].change.updateLimit.definition.allowance",
        "state.pendingChanges.[].change.updateSchedule.definition.rules",
        "state.session",
        "state.session.earlyEnd",
        // Added with a session's sites of its own.
        "state.session.rules",
        "state.usage",
        "state.usage.entries.[].opens",
        "state.usageDayStartedAt",
    ]

    /// Keys without which the file is refused. Adding a key here makes every file written
    /// before it unreadable, so it needs a `StateFile.schemaVersion` bump and a migration.
    /// A new field should normally get a default and go into `keysWithDefaults` instead.
    private static let requiredKeys: Set<String> = [
        "schemaVersion",
        "state",
        "state.clock",
        "state.clock.lastReading",
        "state.clock.lastReading.bootSession",
        "state.clock.lastReading.secondsSinceBoot",
        "state.clock.lastReading.wallTime",
        "state.clock.now",
        "state.clock.now.seconds",
        "state.configuration",
        "state.configuration.alwaysOnRules.[].domain",
        "state.configuration.alwaysOnRules.[].scope",
        "state.configuration.limits.[].definition",
        // Gotcha: `timePerDay` has no payload, and removing it leaves `{}`, which fails. So it
        // is required while `allowance` itself has a default. The same below.
        "state.configuration.limits.[].definition.allowance.opens",
        "state.configuration.limits.[].definition.allowance.opens.count",
        "state.configuration.limits.[].definition.allowance.opens.gapMinutes",
        "state.configuration.limits.[].definition.allowance.opens.minutesEach",
        "state.configuration.limits.[].definition.allowance.timePerDay",
        "state.configuration.limits.[].definition.minutesPerDay",
        "state.configuration.limits.[].definition.name",
        "state.configuration.limits.[].definition.subject",
        "state.configuration.limits.[].definition.subject.list",
        "state.configuration.limits.[].definition.subject.list.listID",
        "state.configuration.limits.[].definition.subject.listsAndSites",
        "state.configuration.limits.[].definition.subject.listsAndSites.listIDs",
        "state.configuration.limits.[].definition.subject.listsAndSites.rules",
        "state.configuration.limits.[].definition.subject.listsAndSites.rules.[].domain",
        "state.configuration.limits.[].definition.subject.listsAndSites.rules.[].scope",
        "state.configuration.limits.[].definition.subject.site",
        "state.configuration.limits.[].definition.subject.site.rule",
        "state.configuration.limits.[].definition.subject.site.rule.domain",
        "state.configuration.limits.[].definition.subject.site.rule.scope",
        "state.configuration.limits.[].id",
        "state.configuration.lists.[].id",
        "state.configuration.lists.[].name",
        "state.configuration.lists.[].rules",
        "state.configuration.lists.[].rules.[].domain",
        "state.configuration.lists.[].rules.[].scope",
        "state.configuration.schedules.[].definition",
        "state.configuration.schedules.[].definition.endMinute",
        "state.configuration.schedules.[].definition.listIDs",
        "state.configuration.schedules.[].definition.name",
        "state.configuration.schedules.[].definition.rules.[].domain",
        "state.configuration.schedules.[].definition.rules.[].scope",
        "state.configuration.schedules.[].definition.startMinute",
        "state.configuration.schedules.[].definition.weekdays",
        "state.configuration.schedules.[].id",
        "state.lastMeasuredUsageReport.seconds",
        "state.emergencyPassUses.[].seconds",
        "state.openTimers.[].endedAt.seconds",
        "state.openTimers.[].limitID",
        "state.openTimers.[].plannedEnd",
        "state.openTimers.[].plannedEnd.seconds",
        "state.openTimers.[].startedAt",
        "state.openTimers.[].startedAt.seconds",
        "state.passLifts.[].limit",
        "state.passLifts.[].limit.dayStartedAt",
        "state.passLifts.[].limit.dayStartedAt.seconds",
        "state.passLifts.[].limit.limitID",
        "state.passLifts.[].schedule",
        "state.passLifts.[].schedule.dayStartedAt",
        "state.passLifts.[].schedule.dayStartedAt.seconds",
        "state.passLifts.[].schedule.scheduleID",
        "state.pendingChanges.[].appliesAt",
        "state.pendingChanges.[].appliesAt.seconds",
        "state.pendingChanges.[].change",
        "state.pendingChanges.[].change.deleteLimit",
        "state.pendingChanges.[].change.deleteLimit.limitID",
        "state.pendingChanges.[].change.removeRule",
        "state.pendingChanges.[].change.removeRule.from",
        "state.pendingChanges.[].change.removeRule.from.alwaysOnList",
        "state.pendingChanges.[].change.removeRule.rule",
        "state.pendingChanges.[].change.removeRule.rule.domain",
        "state.pendingChanges.[].change.removeRule.rule.scope",
        "state.pendingChanges.[].change.updateLimit",
        "state.pendingChanges.[].change.updateLimit.definition",
        "state.pendingChanges.[].change.updateLimit.definition.allowance.opens",
        "state.pendingChanges.[].change.updateLimit.definition.allowance.opens.count",
        "state.pendingChanges.[].change.updateLimit.definition.allowance.opens.gapMinutes",
        "state.pendingChanges.[].change.updateLimit.definition.allowance.opens.minutesEach",
        "state.pendingChanges.[].change.updateLimit.definition.allowance.timePerDay",
        "state.pendingChanges.[].change.updateLimit.definition.minutesPerDay",
        "state.pendingChanges.[].change.updateLimit.definition.name",
        "state.pendingChanges.[].change.updateLimit.definition.subject",
        "state.pendingChanges.[].change.updateLimit.definition.subject.listsAndSites",
        "state.pendingChanges.[].change.updateLimit.definition.subject.listsAndSites.listIDs",
        "state.pendingChanges.[].change.updateLimit.definition.subject.listsAndSites.rules",
        "state.pendingChanges.[].change.updateLimit.definition.subject.listsAndSites.rules.[].domain",
        "state.pendingChanges.[].change.updateLimit.definition.subject.listsAndSites.rules.[].scope",
        "state.pendingChanges.[].change.updateLimit.definition.subject.site",
        "state.pendingChanges.[].change.updateLimit.definition.subject.site.rule",
        "state.pendingChanges.[].change.updateLimit.definition.subject.site.rule.domain",
        "state.pendingChanges.[].change.updateLimit.definition.subject.site.rule.scope",
        "state.pendingChanges.[].change.updateLimit.limitID",
        "state.pendingChanges.[].change.updateSchedule",
        "state.pendingChanges.[].change.updateSchedule.definition",
        "state.pendingChanges.[].change.updateSchedule.definition.endMinute",
        "state.pendingChanges.[].change.updateSchedule.definition.listIDs",
        "state.pendingChanges.[].change.updateSchedule.definition.name",
        "state.pendingChanges.[].change.updateSchedule.definition.startMinute",
        "state.pendingChanges.[].change.updateSchedule.definition.weekdays",
        "state.pendingChanges.[].change.updateSchedule.scheduleID",
        "state.pendingChanges.[].id",
        "state.pendingChanges.[].requestedAt.seconds",
        "state.session.earlyEnd.seconds",
        "state.session.id",
        "state.session.lists",
        "state.session.lists.[].id",
        "state.session.lists.[].name",
        "state.session.lists.[].rules",
        "state.session.lists.[].rules.[].domain",
        "state.session.lists.[].rules.[].scope",
        "state.session.plannedDuration",
        "state.session.plannedEnd",
        "state.session.plannedEnd.seconds",
        "state.session.rules.[].domain",
        "state.session.rules.[].scope",
        "state.session.strictness",
        "state.usage.day",
        "state.usage.entries",
        "state.usage.entries.[].limitID",
        "state.usage.entries.[].seconds",
        "state.usageDayStartedAt.seconds",
    ]

    /// Removes each key of a fully populated file in turn. This fails as soon as a saved type
    /// gains a field nobody classified, which is the moment to decide whether old files
    /// should still load.
    @Test mutating func everySavedKeyIsEitherRequiredOrHasADefault() throws {
        let file = try busyFile()
        for path in keyPaths(in: file) {
            let name = path.joined(separator: ".")
            let loadsWithoutIt = (try? decode(removing(path[...], from: file))) != nil
            if Self.keysWithDefaults.contains(name) {
                #expect(loadsWithoutIt, "\(name) is listed as having a default but the file no longer loads without it")
            } else if Self.requiredKeys.contains(name) {
                #expect(!loadsWithoutIt, "\(name) is listed as required but the file loads without it")
            } else {
                Issue.record("\(name) is a saved key that is not classified as required or defaulted")
            }
        }
    }

    @Test mutating func noUnnamedFieldsLeakIntoTheFile() throws {
        let names = keyPaths(in: try busyFile()).flatMap { $0 }
        #expect(!names.contains { $0.hasPrefix("_") })
    }

    /// Every key in the JSON tree as a path. An array is the step `[]`.
    ///
    /// Gotcha: the keys of *every* element are collected, not only those of the first. The
    /// elements of one array can be saved in different shapes (a limit on a site and one on
    /// a list, a queued removal and a queued raise), and each shape has keys of its own.
    private func keyPaths(in value: Any) -> [[String]] {
        if let object = value as? [String: Any] {
            return object.keys.sorted().flatMap { key in
                [[key]] + (object[key].map(keyPaths(in:)) ?? []).map { [key] + $0 }
            }
        }
        if let elements = value as? [Any] {
            var seen: Set<[String]> = []
            return elements.flatMap(keyPaths(in:)).filter { seen.insert($0).inserted }.map { ["[]"] + $0 }
        }
        return []
    }

    /// The JSON tree without the key at `path`, taken out of every array element that has it.
    private func removing(_ path: ArraySlice<String>, from value: Any) -> Any {
        guard let step = path.first else {
            return value
        }
        if step == "[]", let array = value as? [Any] {
            return array.map { removing(path.dropFirst(), from: $0) }
        }
        guard var object = value as? [String: Any] else {
            return value
        }
        if path.count == 1 {
            object.removeValue(forKey: step)
        } else if let child = object[step] {
            object[step] = removing(path.dropFirst(), from: child)
        }
        return object
    }
}
