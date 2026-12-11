#if DEBUG
    import BastionCore
    import Foundation

    /// The fixed picture behind every preview: four lists, an Always-on list of 12 sites,
    /// Adult content on, two pending changes, three schedules with "Work hours" open (with
    /// example.org as a site of its own), and four daily limits. The opens scenes take the
    /// opens limits instead (`opensLimits`).
    ///
    /// Gotcha: countdowns are computed by the views from the end time, so every time in here
    /// is counted from the moment of rendering, never a fixed date.
    enum PreviewSampleData {
        static let social = list("Social", ["x.com", "instagram.com", "reddit.com", "facebook.com", "discord.com", "tiktok.com"])
        static let video = list("Video", ["youtube.com", "twitch.tv", "vimeo.com"])
        static let news = list(
            "News",
            ["nytimes.com", "theguardian.com", "bbc.com", "cnn.com", "reuters.com", "apnews.com", "bloomberg.com", "washingtonpost.com"]
        )
        static let shopping = list("Shopping", ["amazon.com", "ebay.com", "etsy.com", "aliexpress.com", "walmart.com"])

        static let lists = [social, video, news, shopping]
        /// Not on any screen: the empty list of the `listDeleteAlertEmpty` scene.
        static let reading = list("Reading", [])
        /// Seventeen lists: the four, Reading, and News 1 to News 12 with one to four sites
        /// each, so the chips of "Block during this session" have to wrap.
        static let manyLists = lists + [reading] + (1...12).map { number in
            list("News \(number)", Array(["youtube.com", "x.com", "reddit.com", "example.org"].prefix(number % 4 + 1)))
        }
        /// The lists chosen on the idle Now screen and blocked by the running sessions.
        static let sessionLists = [social, video]

        /// The presets of the "(Presets)" artboards: Work, Study and Deep work.
        static let workPreset = SessionPreset(
            name: "Work", listIDs: [social.id, video.id], rules: Array(extraRules.prefix(1)), duration: 50 * 60,
            strictness: .normal, focusName: "Work"
        )
        static let presets = [
            workPreset,
            SessionPreset(name: "Study", listIDs: [social.id, news.id], rules: [], duration: 25 * 60, strictness: .normal),
            SessionPreset(
                name: "Deep work", listIDs: [social.id, video.id, news.id], rules: [], duration: 90 * 60,
                strictness: .locked
            ),
        ]

        static let alwaysOnRules = rules([
            "linkedin.com", "pinterest.com", "tumblr.com", "threads.net", "snapchat.com", "netflix.com",
            "hulu.com", "primevideo.com", "imgur.com", "quora.com", "buzzfeed.com", "9gag.com",
        ])

        /// Social, Video and example.org as a site of its own.
        ///
        /// Gotcha: example.org, not reddit.com, which Social holds already: the picker would
        /// call it "already in Social", and the caption would count it once.
        static let workHours = schedule(
            "Work hours", [social, video], rules: rules(["example.org"]), Weekday.workdays, from: 9, to: 18
        )
        /// Work hours with its lists only, no sites of its own: what the `scheduleEditorEdit`
        /// scene is open on.
        static let workHoursBeforeSites = Schedule(
            id: workHours.id,
            definition: ScheduleDefinition(
                name: workHours.definition.name, listIDs: workHours.definition.listIDs,
                weekdays: workHours.definition.weekdays, startMinute: workHours.definition.startMinute,
                endMinute: workHours.definition.endMinute
            )
        )
        static let schedules = [
            workHours,
            schedule("Evening wind-down", [social, video, news], Set(Weekday.allCases), from: 22, to: 7),
            schedule("Weekend mornings", [news, shopping], [.saturday, .sunday], from: 8, to: 12),
        ]

        static let youtubeLimit = limit("YouTube", site: "youtube.com", minutes: 30)
        private static let xLimit = limit("X", site: "x.com", minutes: 15)
        private static let redditLimit = limit("Reddit", site: "reddit.com", minutes: 20)
        static let newsLimit = DailyLimit(
            id: UUID(), definition: LimitDefinition(name: "News", subject: .list(listID: news.id), minutesPerDay: 20)
        )
        /// The limits with the minutes used today: Reddit is
        /// used up, and News is one budget for a whole list.
        private static let limits = [
            LimitStatus(limit: youtubeLimit, usedSeconds: 12 * 60, isUsedUp: false),
            LimitStatus(limit: xLimit, usedSeconds: 3 * 60, isUsedUp: false),
            LimitStatus(limit: redditLimit, usedSeconds: 20 * 60, isUsedUp: true),
            LimitStatus(limit: newsLimit, usedSeconds: 9 * 60, isUsedUp: false),
        ]

        /// Names of two and more words, each in a state whose wording
        /// competes with the name for the width of "Today's limits" on the Now screen.
        static let longNamedLimits = [
            LimitStatus(limit: limit("Social media", site: "x.com", minutes: 15), usedSeconds: 15 * 60, isUsedUp: true),
            LimitStatus(
                limit: limit("Evening wind-down reading", site: "reddit.com", minutes: 20), usedSeconds: 20 * 60,
                isUsedUp: true
            ),
            LimitStatus(
                limit: limit("Video and streaming sites", site: "youtube.com", minutes: 30), usedSeconds: 12 * 60,
                isUsedUp: false
            ),
            LimitStatus(limit: newsLimit, usedSeconds: 20 * 60, isUsedUp: true),
        ]

        /// What the limit editor's sites scene is open on: News plus example.org, 30 minutes a
        /// day, one budget for both.
        static let newsAndSitesLimit = DailyLimit(
            id: UUID(),
            definition: LimitDefinition(
                name: "News", subject: .listsAndSites(listIDs: [news.id], rules: rules(["example.org"])),
                minutesPerDay: 30
            )
        )
        /// What the limit editor's opens scene is open on: x.com, 3 opens a day of 20 minutes
        /// with a 30-minute gap.
        static let xThreeOpensLimit = opensLimit("X", site: "x.com", count: 3)
        private static let xOpensLimit = opensLimit("X", site: "x.com", count: 5)
        /// A second opens limit on x.com, for the scenes of two that share a site.
        static let secondXOpensLimit = opensLimit("X in the evening", site: "x.com", count: 5)
        private static let redditOpensLimit = opensLimit("Reddit", site: "reddit.com", count: 5)
        private static let youtubeOpensLimit = opensLimit("YouTube", site: "youtube.com", count: 5)

        /// The limits of the opens scenes, 5 opens a day of 20 minutes each: X idle with 2 used
        /// (or, with `isXInGap`, waiting out its gap for 25 more minutes), Reddit with an open
        /// running for 14 more minutes and 3 used, YouTube with all 5 used. And News plus
        /// example.org, 30 minutes a day with 9 used.
        static func opensLimits(at now: Date, isXInGap: Bool = false) -> [LimitStatus] {
            // Gotcha: no `renderingDelay` here. Minutes left are rounded up, so 14 minutes and a
            // fraction would read "15 min left".
            let xNextOpen = isXInGap ? now.addingTimeInterval(25 * 60) : nil
            return [
                LimitStatus(
                    limit: xOpensLimit, usedSeconds: 0, isUsedUp: false,
                    opens: OpensStatus(used: 2, openEndTime: nil, nextOpenTime: xNextOpen)
                ),
                LimitStatus(
                    limit: redditOpensLimit, usedSeconds: 0, isUsedUp: false,
                    opens: OpensStatus(
                        used: 3, openEndTime: now.addingTimeInterval(14 * 60), nextOpenTime: nil
                    )
                ),
                LimitStatus(
                    limit: youtubeOpensLimit, usedSeconds: 0, isUsedUp: true,
                    opens: OpensStatus(used: 5, openEndTime: nil, nextOpenTime: nil)
                ),
                LimitStatus(limit: newsAndSitesLimit, usedSeconds: 9 * 60, isUsedUp: false),
            ]
        }

        /// The limits of the opens scenes, and a second one on x.com.
        static func overlappingLimits(at now: Date) -> [LimitStatus] {
            opensLimits(at: now) + [
                LimitStatus(
                    limit: secondXOpensLimit, usedSeconds: 0, isUsedUp: false,
                    opens: OpensStatus(used: 0, openEndTime: nil, nextOpenTime: nil)
                ),
            ]
        }

        /// The usual limits without News, for a picture with no lists.
        static let siteLimits = limits.filter { $0.limit.definition.subject.listIDs.isEmpty }

        /// The sites of their own of the sites scenes, beside Social: youtube.com and
        /// example.org.
        ///
        /// Gotcha: not reddit.com, which Social holds already (see `workHours`).
        static let extraRules = rules(["youtube.com", "example.org"])
        /// Six sites for the picker's wrapping scene, beside News and Shopping. Only the
        /// neutral sample domains, so three are hosts under example.org, none covering another.
        static let sixExtraRules = rules([
            "youtube.com", "x.com", "reddit.com", "news.example.org", "shop.example.org", "mail.example.org",
        ])

        private static let lockedSessionID = UUID()
        private static let normalSessionID = UUID()
        private static let removalID = UUID()
        private static let shorterWaitID = UUID()
        private static let adultSwitchOffID = UUID()
        private static let limitRaiseID = UUID()
        private static let limitMoveID = UUID()
        private static let limitDeletionID = UUID()
        private static let socialDeletionID = UUID()

        /// Added to every countdown so the first frame, drawn a moment after the sample is
        /// built, still rounds to the intended second.
        private static let renderingDelay = 0.4

        // MARK: - Snapshots

        /// `isAdultSwitchOffPending` adds a third pending change: Adult content switched off,
        /// about 23 hours from applying. `isQueueEmpty` leaves out the two usual ones.
        /// `limitChanges` are queued on top (`limitRaise`, `everyKindOfLimitChange`).
        /// `isUsageMeasured` is `false` for the state in which every limited site is blocked
        /// because usage cannot be seen. `limits` stands in for the usual four
        /// (`longNamedLimits`). `isSocialDeletionPending` adds the deletion of Social, about
        /// 23 hours from applying ("delete pending"). `lists` stands in for the usual four
        /// (`manyLists`). `activeScheduleIDs` are the schedules whose hours are on, Work hours
        /// unless the scene says otherwise; their lists and sites are blocked as the daemon
        /// would block them.
        static func snapshot(
            at now: Date, session: SessionStatus?, isAdultSwitchOffPending: Bool = false, isQueueEmpty: Bool = false,
            limitChanges: [PendingChangeStatus] = [], isUsageMeasured: Bool = true, limits: [LimitStatus] = limits,
            isSocialDeletionPending: Bool = false, lists: [BlockList] = lists, update: UpdateStatus = .idle,
            activeScheduleIDs: Set<UUID> = [workHours.id]
        ) -> StatusSnapshot {
            var pendingChanges = isQueueEmpty ? [] : pendingChanges(at: now)
            if isAdultSwitchOffPending {
                pendingChanges.append(pending(adultSwitchOffID, .setAdultPreset(enabled: false), hours: 23, at: now))
            }
            if isSocialDeletionPending {
                pendingChanges.append(pending(socialDeletionID, .deleteList(listID: social.id), hours: 23, at: now))
            }
            pendingChanges += limitChanges
            return StatusSnapshot(
                lists: lists,
                alwaysOnRules: alwaysOnRules,
                isAdultPresetEnabled: true,
                cooldowns: Cooldowns(),
                session: session,
                pendingChanges: pendingChanges,
                schedules: schedules,
                // Gotcha: fixed, whatever the time of rendering: the daemon is the one
                // that says which schedule is open, and the previews show "Work hours" open.
                activeScheduleIDs: activeScheduleIDs,
                limits: limits,
                // Gotcha: said out loud. Left out, a picture counts as not measured.
                isUsageMeasured: isUsageMeasured,
                activeBlocks: activeBlocks(
                    session: session, activeScheduleIDs: activeScheduleIDs, limits: limits, lists: lists,
                    isUsageMeasured: isUsageMeasured
                ),
                update: update,
                // One pass a week, not used: Settings shows the section as it usually is.
                emergencyPasses: EmergencyPassStatus(
                    perWeek: 1, left: 1, nextBackTime: nil, liftedLimitIDs: [], liftedScheduleIDs: []
                )
            )
        }

        /// The version the previews run, whatever the build's own, and the newer one the
        /// update scenes offer.
        static let installedVersion = AppVersion(major: 0, minor: 1, patch: 0)
        static let newerVersion = AppVersion(major: 0, minor: 2, patch: 0)

        /// The raise of the YouTube limit to 45 minutes that the Limits screen shows
        /// waiting, about 23 hours from applying.
        static func limitRaise(at now: Date) -> [PendingChangeStatus] {
            var raised = youtubeLimit.definition
            raised.minutesPerDay = 45
            return [
                pending(limitRaiseID, .updateLimit(limitID: youtubeLimit.id, definition: raised), hours: 23, at: now)
            ]
        }

        /// One queued change of each kind a limit can have, to read their
        /// wording in the pending-changes list. The raise, the X limit moved to the Social
        /// list, and the News limit deleted.
        static func everyKindOfLimitChange(at now: Date) -> [PendingChangeStatus] {
            var moved = xLimit.definition
            moved.subject = .list(listID: social.id)
            return limitRaise(at: now) + [
                pending(limitMoveID, .updateLimit(limitID: xLimit.id, definition: moved), hours: 12, at: now),
                pending(limitDeletionID, .deleteLimit(limitID: newsLimit.id), hours: 2, at: now),
            ]
        }

        /// A Locked session of 50 minutes with 37:42 left.
        static func lockedSession(at now: Date) -> SessionStatus {
            session(
                id: lockedSessionID, strictness: .locked, plannedDuration: 50 * 60, remaining: 37 * 60 + 42, at: now
            )
        }

        /// A Normal session of 1 h 30 with 1:17:42 left.
        static func normalSession(at now: Date) -> SessionStatus {
            session(
                id: normalSessionID, strictness: .normal, plannedDuration: 90 * 60, remaining: 77 * 60 + 42, at: now
            )
        }

        /// The same Normal session started with Social and two sites of its own (`extraRules`).
        static func normalSessionWithSites(at now: Date) -> SessionStatus {
            session(
                id: normalSessionID, strictness: .normal, plannedDuration: 90 * 60, remaining: 77 * 60 + 42, at: now,
                lists: [social], rules: extraRules
            )
        }

        /// The same Normal session after an early end was asked for: 8:24 of the 10-minute
        /// wait left, and still 1:17:42 before the end it was started with, so 12:18 of
        /// what is now 20:42 have passed (59.4 % of the progress line).
        static func endingSession(at now: Date) -> SessionStatus {
            session(
                id: normalSessionID, strictness: .normal, plannedDuration: 90 * 60, remaining: 8 * 60 + 24, at: now,
                plannedRemaining: 77 * 60 + 42
            )
        }

        // MARK: - Parts

        private static func session(
            id: UUID, strictness: SessionStrictness, plannedDuration: Double, remaining: Double, at now: Date,
            plannedRemaining: Double? = nil, lists: [BlockList] = sessionLists, rules: [DomainRule] = []
        ) -> SessionStatus {
            SessionStatus(
                id: id,
                strictness: strictness,
                lists: lists,
                rules: rules,
                plannedDuration: plannedDuration,
                endTime: now.addingTimeInterval(remaining + renderingDelay),
                isEndingEarly: plannedRemaining != nil,
                plannedEndTime: now.addingTimeInterval((plannedRemaining ?? remaining) + renderingDelay)
            )
        }

        /// The removal of tiktok.com from Social in about 23 hours, and a shorter end-early
        /// wait in about 6 hours.
        private static func pendingChanges(at now: Date) -> [PendingChangeStatus] {
            var changes: [PendingChangeStatus] = []
            if let tiktok = social.rules.last {
                changes.append(
                    pending(removalID, .removeRule(rule: tiktok, from: .list(listID: social.id)), hours: 23, at: now)
                )
            }
            changes.append(pending(shorterWaitID, .setEndEarlyWait(seconds: 5 * 60), hours: 6, at: now))
            return changes
        }

        private static func pending(_ id: UUID, _ change: Change, hours: Double, at now: Date) -> PendingChangeStatus {
            // A few minutes past the whole hour, so "in 23 hours" does not round down to 22.
            let remaining = hours * 3_600 + 10 * 60
            return PendingChangeStatus(
                id: id, change: change, takesEffectAt: now.addingTimeInterval(remaining)
            )
        }

        /// What the daemon would block in that snapshot: Always-on, the session's lists and
        /// sites, each active schedule's lists and sites, and the limits that block now.
        private static func activeBlocks(
            session: SessionStatus?, activeScheduleIDs: Set<UUID>, limits: [LimitStatus], lists: [BlockList],
            isUsageMeasured: Bool
        ) -> ActiveBlocks {
            var sources = [ActiveBlocks.Source(reason: .alwaysOn, rules: alwaysOnRules)]
            if let session {
                sources += session.lists.map { list in
                    ActiveBlocks.Source(reason: .session(sessionID: session.id, listID: list.id), rules: list.rules)
                }
                if !session.rules.isEmpty {
                    sources.append(
                        ActiveBlocks.Source(reason: .sessionSite(sessionID: session.id), rules: session.rules)
                    )
                }
            }
            for schedule in schedules where activeScheduleIDs.contains(schedule.id) {
                sources += lists.filter { schedule.definition.listIDs.contains($0.id) }.map { list in
                    ActiveBlocks.Source(reason: .schedule(scheduleID: schedule.id, listID: list.id), rules: list.rules)
                }
                if !schedule.definition.rules.isEmpty {
                    sources.append(
                        ActiveBlocks.Source(
                            reason: .scheduleSite(scheduleID: schedule.id), rules: schedule.definition.rules
                        )
                    )
                }
            }
            sources += limits.compactMap { limitSource(for: $0, lists: lists, isUsageMeasured: isUsageMeasured) }
            return ActiveBlocks(sources: sources, includesAdultPreset: true)
        }

        /// What the daemon blocks for a limit, by the daemon's own rule
        /// (`LimitStatus.blockReason(isUsageMeasured:)`): a time limit while usage is not
        /// measured or once it is used up, an opens limit whenever no open runs.
        private static func limitSource(
            for status: LimitStatus, lists: [BlockList], isUsageMeasured: Bool
        ) -> ActiveBlocks.Source? {
            let rules = status.limit.definition.subject.rules(in: lists)
            guard !rules.isEmpty else {
                return nil
            }
            return status.blockReason(isUsageMeasured: isUsageMeasured).map {
                ActiveBlocks.Source(reason: $0, rules: rules)
            }
        }

        private static func limit(_ name: String, site: String, minutes: Int) -> DailyLimit {
            // The fallback is never used: `rules` asserts that the sample name is a domain.
            let subject = rules([site]).first.map { LimitSubject.site(rule: $0) } ?? .list(listID: UUID())
            return DailyLimit(
                id: UUID(), definition: LimitDefinition(name: name, subject: subject, minutesPerDay: minutes)
            )
        }

        /// Opens of 20 minutes with a 30-minute gap.
        private static func opensLimit(_ name: String, site: String, count: Int) -> DailyLimit {
            let base = limit(name, site: site, minutes: LimitPresets.defaultMinutes)
            var definition = base.definition
            definition.allowance = .opens(count: count, minutesEach: 20, gapMinutes: 30)
            return DailyLimit(id: base.id, definition: definition)
        }

        private static func schedule(
            _ name: String, _ lists: [BlockList], rules: [DomainRule] = [], _ weekdays: Set<Weekday>,
            from start: Int, to end: Int
        ) -> Schedule {
            Schedule(id: UUID(), definition: ScheduleDefinition(
                name: name, listIDs: Set(lists.map(\.id)), rules: rules, weekdays: weekdays, startMinute: start * 60,
                endMinute: end * 60
            ))
        }

        private static func list(_ name: String, _ hosts: [String]) -> BlockList {
            BlockList(id: UUID(), name: name, rules: rules(hosts))
        }

        /// Gotcha: `discord.com` is the one "This domain only" rule.
        private static func rules(_ hosts: [String]) -> [DomainRule] {
            let rules = hosts.compactMap { host in
                Domain(host: host).map { DomainRule(domain: $0, scope: host == "discord.com" ? .domainOnly : .includingSubdomains) }
            }
            assert(rules.count == hosts.count, "A sample host name is not a valid domain.")
            return rules
        }
    }
#endif
