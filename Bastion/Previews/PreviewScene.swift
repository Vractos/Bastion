#if DEBUG
    import BastionCore
    import Foundation

    /// One screen in one state, as the preview renderer draws it. The raw value is the start
    /// of the file name.
    enum PreviewScene: String, CaseIterable {
        case nowIdle = "now-idle"
        /// No list chosen yet, so the Start button is disabled.
        case nowIdleNothingChosen = "now-idle-nothing-chosen"
        /// Limits with names too long for "Today's limits" to show the
        /// name and the full state side by side.
        case nowIdleLongLimitNames = "now-idle-long-limit-names"
        /// Seventeen lists, so the chips of "Block during this session" wrap onto more lines.
        case nowIdleManyLists = "now-idle-many-lists"
        /// Social plus youtube.com and example.org, the Start caption counting them.
        case nowIdleExtraSites = "now-idle-extra-sites"
        /// Social chosen and "+ Site" open with example.org typed: what Return would do.
        case nowIdlePickerTyping = "now-idle-picker-typing"
        /// Social chosen and x.com typed: "x.com is already in Social."
        case nowIdlePickerAlreadyIn = "now-idle-picker-already-in"
        /// The seventeen lists, News and Shopping chosen, and six sites wrapping after them.
        case nowIdlePickerWrapping = "now-idle-picker-wrapping"
        /// No lists at all: only "+ Site", and the caption for nothing chosen.
        case nowIdlePickerNoLists = "now-idle-picker-no-lists"
        /// Today's limits with the opens limits: idle, running, used up, and a time limit.
        case nowIdleOpensLimit = "now-idle-opens-limit"
        /// Three presets saved and Work chosen: the preset menu on the "Focus session" line.
        case nowIdlePresets = "now-idle-presets"
        /// The preset editor open on Work.
        case presetEditor = "preset-editor"
        case nowLocked = "now-locked"
        /// The Locked session with the blue accent, to see the accent
        /// follow the choice in labels, the progress line, chips and the sidebar.
        case nowLockedBlue = "now-locked-blue"
        case nowNormal = "now-normal"
        /// The Normal session started with Social and two sites of its own: the "Extra sites"
        /// row of Blocking now.
        case nowNormalExtraSites = "now-normal-extra-sites"
        case nowEnding = "now-ending"
        case blockLists = "block-lists"
        case blockListsAlwaysOn = "block-lists-always-on"
        /// Social with the Social category, so its suggestions show.
        case blockListsSuggestions = "block-lists-suggestions"
        /// Social's title turned into a field, as "rename inline". The renderer draws no focus
        /// ring and no selection (the window is never key).
        case blockListsRename = "block-lists-rename"
        /// The two refused names of "rename, refused": empty, and taken by Video.
        case blockListsRenameEmpty = "block-lists-rename-empty"
        case blockListsRenameTaken = "block-lists-rename-taken"
        /// Social waiting to be deleted, about 23 hours from going, as "delete pending".
        case blockListsDeletePending = "block-lists-delete-pending"
        /// The New list sheet on its own: Social chosen with two sites unticked, and Empty
        /// chosen with no name yet.
        case newList = "new-list"
        case newListEmpty = "new-list-empty"
        /// The delete alert with the words the screen gives it, drawn by `NSAlert` itself as
        /// a stand-in for SwiftUI's `.alert`: Social (6 sites, used by two schedules), and an
        /// empty list nothing uses.
        case listDeleteAlert = "list-delete-alert"
        case listDeleteAlertEmpty = "list-delete-alert-empty"
        /// Deleting News, whose limit also covers example.org: the limit keeps that site.
        case listDeleteAlertLimitKeepsSites = "list-delete-alert-limit-keeps-sites"
        case schedules = "schedules"
        /// The sheet that creates a schedule, and the one that edits one.
        case scheduleEditorNew = "schedule-editor-new"
        case scheduleEditorEdit = "schedule-editor-edit"
        /// The editor open on Work hours as it is now, with example.org as a site of its own.
        case scheduleEditorSites = "schedule-editor-sites"
        /// Four limits, the raise of the first one waiting.
        case limits = "limits"
        /// Usage cannot be measured, so every limited site is blocked.
        case limitsUnmeasured = "limits-unmeasured"
        /// The opens limits (`PreviewSampleData.opensLimits`): X idle with its Open button,
        /// Reddit with an open running, YouTube used up, and the News plus example.org time
        /// limit.
        case limitsOpens = "limits-opens"
        /// The same with X waiting out its gap: "Can open again at …", and no button.
        case limitsOpensGap = "limits-opens-gap"
        /// The same while usage cannot be measured: the time limit is blocked for now, the
        /// opens rows read as they do measured.
        case limitsUnmeasuredOpens = "limits-unmeasured-opens"
        /// The opens limits and a second one on x.com: both rows say that neither can open.
        case limitsOverlap = "limits-overlap"
        /// The sheet that creates a limit, and the one that edits one. The
        /// first has nothing chosen and a preset; the second is open on the News limit, a legacy
        /// `.list` subject, with minutes that are no preset.
        case limitEditorNew = "limit-editor-new"
        case limitEditorEdit = "limit-editor-edit"
        /// The editor open on News plus example.org, 30 minutes a day, with the time explainer.
        case limitEditorListsAndSites = "limit-editor-lists-and-sites"
        /// The editor open on the X limit of 3 opens a day, raised to 5 but not saved, so the
        /// note says the raise waits out the cooldown.
        case limitEditorOpens = "limit-editor-opens"
        /// A new limit with Opens a day chosen.
        case limitEditorOpensNew = "limit-editor-opens-new"
        /// The X limit of 3 opens a day beside another opens limit on x.com: the warning that
        /// neither can open.
        case limitEditorOverlap = "limit-editor-overlap"
        case settings = "settings"
        /// The three kinds of queued change a limit can have, on top of
        /// the two usual ones.
        case settingsLimitChanges = "settings-limit-changes"
        /// Nothing queued, the daemon reporting both of its problems, and
        /// Safari not running.
        case settingsAttention = "settings-attention"
        /// More browsers on the Mac. Dia, Safari and Chrome read, Arc
        /// installed and not running, Firefox and Zen, whose tabs Bastion cannot see.
        case settingsBrowsers = "settings-browsers"
        /// The three sections under Cooldowns at the column's width, drawn on their own
        /// (a scrolled screen only renders its top): amber, the first message
        /// preset, the default switches.
        case settingsPreferences = "settings-preferences"
        /// The same with the person's own words chosen.
        case settingsPreferencesOwnMessage = "settings-preferences-own-message"
        /// The same with Bastion's banners switched off in System Settings.
        case settingsNotificationsOff = "settings-notifications-off"
        /// The same at the column's width in a window at its minimum
        /// width (960 pt), where the preview goes under the message choices.
        case settingsPreferencesNarrow = "settings-preferences-narrow"
        /// The Updates section at the column's width, drawn on its own like the three above:
        /// version 0.1.0 up to date, 0.2.0 available, 0.2.0 being installed by the daemon, and
        /// 0.2.0 refused by the daemon's signature check (still offered, to try again).
        case settingsUpdatesUpToDate = "settings-updates-up-to-date"
        case settingsUpdateAvailable = "settings-update-available"
        case settingsUpdateInstalling = "settings-update-installing"
        case settingsUpdateFailed = "settings-update-failed"
        case menuBarIdle = "menu-bar-idle"
        /// The quick start reusing Social and youtube.com from the last session.
        case menuBarIdleWithSites = "menu-bar-idle-with-sites"
        /// Three presets saved: they take the place of the three lengths.
        case menuBarPresets = "menu-bar-presets"
        case menuBarRunning = "menu-bar-running"
        /// The running panel with the blue accent.
        case menuBarRunningBlue = "menu-bar-running-blue"
        /// A Normal session of more than an hour in the panel.
        case menuBarNormal = "menu-bar-normal"
        /// The panel before any session was ever started, so the quick
        /// start has no lists to reuse.
        case menuBarFirstUse = "menu-bar-first-use"
        /// The 18 pt menu bar glyph, idle and running, at its size and enlarged without
        /// smoothing, to check that its edges fall on whole pixels.
        case menuBarGlyph = "menu-bar-glyph"
        /// The onboarding window (720 × 520) on each step. The Welcome at rest, and its intro
        /// frozen at 0.35 s (the arch half drawn) and at 0.8 s (the door rising).
        case onboardingWelcome = "onboarding-welcome"
        case onboardingWelcomeArch = "onboarding-welcome-arch"
        case onboardingWelcomeDoor = "onboarding-welcome-door"
        /// Background protection: the service answering, still being looked for, and not
        /// answering, with the Terminal command of a Debug build.
        case onboardingProtection = "onboarding-protection"
        case onboardingProtectionChecking = "onboarding-protection-checking"
        case onboardingProtectionMissing = "onboarding-protection-missing"
        /// Browser access with Dia allowed, Safari waiting for macOS and Google Chrome not
        /// asked yet; then Safari not allowed, and Chrome allowed; then every browser Bastion
        /// reads, more than fit above the footer, so the list scrolls.
        case onboardingBrowsers = "onboarding-browsers"
        case onboardingBrowsersDenied = "onboarding-browsers-denied"
        case onboardingBrowsersMany = "onboarding-browsers-many"
        case onboardingNotifications = "onboarding-notifications"
        /// First block list with Social and Video chosen and Adult content off; then the same
        /// with the preset on and refused, as by a daemon with no preset list loaded.
        case onboardingFirstList = "onboarding-first-list"
        case onboardingFirstListRefused = "onboarding-first-list-refused"
        case onboardingMenuBar = "onboarding-menu-bar"
        /// The guide panel beside System Settings, waiting for Dia's Automation switch, and
        /// once it is on.
        case guidePanel = "guide-panel"
        case guidePanelDone = "guide-panel-done"

        /// The main-window screen this scene shows, or `nil` for the menu bar panel.
        var screen: MainWindow.Screen? {
            switch self {
            case .nowIdle, .nowIdleNothingChosen, .nowIdleLongLimitNames, .nowIdleManyLists, .nowIdleExtraSites,
                 .nowIdlePickerTyping, .nowIdlePickerAlreadyIn, .nowIdlePickerWrapping, .nowIdlePickerNoLists,
                 .nowIdleOpensLimit, .nowLocked, .nowLockedBlue, .nowNormal, .nowNormalExtraSites, .nowEnding,
                 .nowIdlePresets:
                .now
            case .blockLists, .blockListsAlwaysOn, .blockListsSuggestions, .blockListsRename, .blockListsRenameEmpty,
                 .blockListsRenameTaken, .blockListsDeletePending:
                .blockLists
            case .schedules: .schedules
            case .limits, .limitsUnmeasured, .limitsOpens, .limitsOpensGap, .limitsUnmeasuredOpens, .limitsOverlap:
                .limits
            case .settings, .settingsAttention, .settingsLimitChanges, .settingsBrowsers: .settings
            case .menuBarIdle, .menuBarRunning, .menuBarRunningBlue, .menuBarNormal, .menuBarFirstUse, .menuBarGlyph,
                 .scheduleEditorNew, .scheduleEditorEdit, .limitEditorNew, .limitEditorEdit, .settingsPreferences,
                 .settingsPreferencesOwnMessage, .settingsNotificationsOff, .settingsPreferencesNarrow, .newList,
                 .newListEmpty, .listDeleteAlert, .listDeleteAlertEmpty, .settingsUpdatesUpToDate,
                 .settingsUpdateAvailable, .settingsUpdateInstalling, .settingsUpdateFailed, .scheduleEditorSites,
                 .limitEditorListsAndSites, .limitEditorOpens, .limitEditorOpensNew, .limitEditorOverlap,
                 .menuBarIdleWithSites, .menuBarPresets, .presetEditor,
                 .listDeleteAlertLimitKeepsSites, .onboardingWelcome, .onboardingWelcomeArch, .onboardingWelcomeDoor,
                 .onboardingProtection, .onboardingProtectionChecking, .onboardingProtectionMissing,
                 .onboardingBrowsers, .onboardingBrowsersDenied, .onboardingBrowsersMany, .onboardingNotifications,
                 .onboardingFirstList,
                 .onboardingFirstListRefused, .onboardingMenuBar, .guidePanel, .guidePanelDone:
                nil
            }
        }

        /// The onboarding window's fixed flow for the scenes that show it, or `nil`.
        var onboardingFlow: OnboardingFlow? {
            let dia = ScriptableBrowser.dia.bundleIdentifier
            let safari = ScriptableBrowser.safari.bundleIdentifier
            let chrome = ScriptableBrowser.chrome.bundleIdentifier
            let socialAndVideo: Set = ["social", "video"]
            switch self {
            case .onboardingWelcome: return OnboardingFlow(previewStep: .welcome)
            case .onboardingWelcomeArch: return OnboardingFlow(previewStep: .welcome, welcomeFrozenAt: 0.35)
            case .onboardingWelcomeDoor: return OnboardingFlow(previewStep: .welcome, welcomeFrozenAt: 0.8)
            case .onboardingProtection, .onboardingProtectionChecking, .onboardingProtectionMissing:
                return OnboardingFlow(previewStep: .protection)
            case .onboardingBrowsers:
                return OnboardingFlow(
                    previewStep: .browsers, consents: [dia: .allowed, chrome: .notAsked], askingBrowsers: [safari]
                )
            case .onboardingBrowsersDenied:
                return OnboardingFlow(
                    previewStep: .browsers, consents: [dia: .allowed, safari: .denied, chrome: .allowed]
                )
            case .onboardingBrowsersMany:
                return OnboardingFlow(previewStep: .browsers, consents: [dia: .allowed, safari: .denied])
            case .onboardingNotifications: return OnboardingFlow(previewStep: .notifications)
            case .onboardingFirstList: return OnboardingFlow(previewStep: .firstList, chosenStarterIDs: socialAndVideo)
            case .onboardingFirstListRefused:
                return OnboardingFlow(
                    previewStep: .firstList, chosenStarterIDs: socialAndVideo, includesAdultPreset: true,
                    firstListFailure: .refused(.adultPresetUnavailable)
                )
            case .onboardingMenuBar: return OnboardingFlow(previewStep: .menuBar)
            default: return nil
            }
        }

        /// Whether the guide panel shows its done state, for the two scenes of the panel;
        /// `nil` for the others.
        var guidePanelIsDone: Bool? {
            switch self {
            case .guidePanel: false
            case .guidePanelDone: true
            default: nil
            }
        }

        /// What the latest exchange with the daemon showed: an answer, except where the scene
        /// is about the daemon not answering yet or at all.
        var connection: DaemonConnection.State {
            switch self {
            case .onboardingProtectionChecking: .connecting
            case .onboardingProtectionMissing:
                .unreachable(detail: "The background service is not installed or not running.")
            default: .connected
            }
        }

        /// Whether the scene draws the Updates section of Settings on its own.
        var showsUpdatesSection: Bool {
            switch self {
            case .settingsUpdatesUpToDate, .settingsUpdateAvailable, .settingsUpdateInstalling, .settingsUpdateFailed:
                true
            default: false
            }
        }

        /// What the app's own check found: up to date, except where the scene is about a
        /// newer version.
        var updateChecker: UpdateChecker {
            let installed = PreviewSampleData.installedVersion
            switch self {
            case .settingsUpdateAvailable, .settingsUpdateInstalling, .settingsUpdateFailed:
                return UpdateChecker(
                    previewState: .finished(.available(version: PreviewSampleData.newerVersion)),
                    installedVersion: installed
                )
            default:
                return UpdateChecker(previewState: .finished(.upToDate), installedVersion: installed)
            }
        }

        /// Where the daemon is with an update: nowhere, except where the scene shows one.
        var update: UpdateStatus {
            switch self {
            case .settingsUpdateInstalling: .installing(version: PreviewSampleData.newerVersion)
            case .settingsUpdateFailed: .failed(version: PreviewSampleData.newerVersion, reason: .signatureCheckFailed)
            default: .idle
            }
        }

        /// Whether the scene draws the three preference sections of Settings on their own.
        var showsPreferenceSections: Bool {
            switch self {
            case .settingsPreferences, .settingsPreferencesOwnMessage, .settingsNotificationsOff,
                 .settingsPreferencesNarrow:
                true
            default: false
            }
        }

        /// What the schedule editor is open on, for the scenes that show it.
        var editorSubject: EditorSubject<Schedule>? {
            switch self {
            case .scheduleEditorNew: .new
            case .scheduleEditorEdit: .existing(PreviewSampleData.workHoursBeforeSites)
            case .scheduleEditorSites: .existing(PreviewSampleData.workHours)
            default: nil
            }
        }

        /// What the limit editor is open on, for the scenes that show it.
        var limitEditorSubject: EditorSubject<DailyLimit>? {
            switch self {
            case .limitEditorNew, .limitEditorOpensNew: .new
            case .limitEditorEdit: .existing(PreviewSampleData.newsLimit)
            case .limitEditorListsAndSites: .existing(PreviewSampleData.newsAndSitesLimit)
            case .limitEditorOpens, .limitEditorOverlap: .existing(PreviewSampleData.xThreeOpensLimit)
            default: nil
            }
        }

        /// The limits the limit editor knows of, for its warning about shared sites.
        var limitEditorLimits: [DailyLimit] {
            self == .limitEditorOverlap ? [PreviewSampleData.secondXOpensLimit] : []
        }

        /// The limit editor's form part way through an edit, or `nil` to start from the
        /// subject: the X limit raised to 5 opens, and a new limit switched to opens.
        var limitEditorDraft: LimitDraft? {
            switch self {
            case .limitEditorOpens:
                var draft = LimitDraft(PreviewSampleData.xThreeOpensLimit.definition)
                draft.opensCount = 5
                return draft
            case .limitEditorOpensNew:
                var draft = LimitDraft()
                draft.allowanceKind = .opens
                return draft
            default:
                return nil
            }
        }

        /// The picture from the daemon for this scene, with every time counted from `now`.
        func snapshot(at now: Date) -> StatusSnapshot {
            switch self {
            case .nowIdle, .nowIdleNothingChosen, .blockLists, .schedules, .settings, .menuBarIdle, .menuBarFirstUse,
                 .scheduleEditorNew, .scheduleEditorEdit, .limitEditorNew, .limitEditorEdit, .settingsPreferences,
                 .settingsPreferencesOwnMessage, .settingsNotificationsOff, .settingsPreferencesNarrow, .menuBarGlyph,
                 .blockListsSuggestions, .blockListsRename, .blockListsRenameEmpty, .blockListsRenameTaken, .newList,
                 .newListEmpty, .listDeleteAlert, .listDeleteAlertEmpty, .nowIdleExtraSites, .nowIdlePickerTyping,
                 .nowIdlePickerAlreadyIn, .scheduleEditorSites, .limitEditorListsAndSites, .limitEditorOpens,
                 .limitEditorOpensNew, .limitEditorOverlap, .menuBarIdleWithSites, .nowIdlePresets, .presetEditor,
                 .menuBarPresets, .onboardingWelcome, .onboardingWelcomeArch,
                 .onboardingWelcomeDoor, .onboardingProtection, .onboardingProtectionChecking,
                 .onboardingProtectionMissing, .onboardingBrowsers, .onboardingBrowsersDenied, .onboardingBrowsersMany,
                 .onboardingNotifications, .onboardingFirstList, .onboardingFirstListRefused, .onboardingMenuBar,
                 .guidePanel, .guidePanelDone:
                PreviewSampleData.snapshot(at: now, session: nil)
            case .settingsUpdatesUpToDate, .settingsUpdateAvailable, .settingsUpdateInstalling, .settingsUpdateFailed:
                PreviewSampleData.snapshot(at: now, session: nil, update: update)
            case .blockListsDeletePending:
                PreviewSampleData.snapshot(at: now, session: nil, isSocialDeletionPending: true)
            case .nowIdleLongLimitNames:
                PreviewSampleData.snapshot(at: now, session: nil, limits: PreviewSampleData.longNamedLimits)
            case .nowIdleManyLists, .nowIdlePickerWrapping:
                PreviewSampleData.snapshot(at: now, session: nil, lists: PreviewSampleData.manyLists)
            case .nowIdlePickerNoLists:
                PreviewSampleData.snapshot(at: now, session: nil, limits: PreviewSampleData.siteLimits, lists: [])
            case .nowIdleOpensLimit, .listDeleteAlertLimitKeepsSites:
                PreviewSampleData.snapshot(at: now, session: nil, limits: PreviewSampleData.opensLimits(at: now))
            // Gotcha: no schedule on in the opens scenes of Limits, which shows no schedule.
            // Work hours blocks Social, so X's open would be "blocked elsewhere" and the
            // pictures would have no Open button to show.
            case .limitsOpens:
                PreviewSampleData.snapshot(
                    at: now, session: nil, limits: PreviewSampleData.opensLimits(at: now), activeScheduleIDs: []
                )
            case .limitsOpensGap:
                PreviewSampleData.snapshot(
                    at: now, session: nil, limits: PreviewSampleData.opensLimits(at: now, isXInGap: true),
                    activeScheduleIDs: []
                )
            case .limitsOverlap:
                PreviewSampleData.snapshot(
                    at: now, session: nil, limits: PreviewSampleData.overlappingLimits(at: now), activeScheduleIDs: []
                )
            case .limitsUnmeasuredOpens:
                PreviewSampleData.snapshot(
                    at: now, session: nil, isUsageMeasured: false, limits: PreviewSampleData.opensLimits(at: now),
                    activeScheduleIDs: []
                )
            case .limits:
                PreviewSampleData.snapshot(at: now, session: nil, limitChanges: PreviewSampleData.limitRaise(at: now))
            case .limitsUnmeasured:
                PreviewSampleData.snapshot(at: now, session: nil, isUsageMeasured: false)
            case .settingsLimitChanges:
                PreviewSampleData.snapshot(
                    at: now, session: nil, limitChanges: PreviewSampleData.everyKindOfLimitChange(at: now)
                )
            case .blockListsAlwaysOn:
                PreviewSampleData.snapshot(at: now, session: nil, isAdultSwitchOffPending: true)
            case .settingsAttention, .settingsBrowsers:
                PreviewSampleData.snapshot(at: now, session: nil, isQueueEmpty: true)
            case .nowLocked, .nowLockedBlue, .menuBarRunning, .menuBarRunningBlue:
                PreviewSampleData.snapshot(at: now, session: PreviewSampleData.lockedSession(at: now))
            case .nowNormal, .menuBarNormal:
                PreviewSampleData.snapshot(at: now, session: PreviewSampleData.normalSession(at: now))
            case .nowNormalExtraSites:
                PreviewSampleData.snapshot(at: now, session: PreviewSampleData.normalSessionWithSites(at: now))
            case .nowEnding:
                PreviewSampleData.snapshot(at: now, session: PreviewSampleData.endingSession(at: now))
            }
        }

        /// What the daemon says about itself: all well, except where the scene is about a problem.
        var health: DaemonHealth {
            self == .settingsAttention ? DaemonHealth(isStateSaved: false, isHostsFileEnforced: false) : .healthy
        }

        /// The browsers whose tabs the watcher has read: both, except where
        /// the scene shows one that is not running.
        var readableBrowsers: Set<String> {
            switch self {
            case .settingsAttention: [ScriptableBrowser.dia.name]
            case .settingsBrowsers: [
                ScriptableBrowser.dia.name, ScriptableBrowser.safari.name, ScriptableBrowser.chrome.name
            ]
            default: [ScriptableBrowser.dia.name, ScriptableBrowser.safari.name]
            }
        }

        /// The bundle identifiers of the browsers installed on the Mac: Dia and Safari,
        /// except where the scene is about more of them.
        var presentBrowsers: Set<String> {
            let diaAndSafari: Set = [ScriptableBrowser.dia.bundleIdentifier, ScriptableBrowser.safari.bundleIdentifier]
            if self == .onboardingBrowsersMany {
                return Set(ScriptableBrowser.all.map(\.bundleIdentifier))
            }
            if self == .onboardingBrowsers || self == .onboardingBrowsersDenied {
                return diaAndSafari.union([ScriptableBrowser.chrome.bundleIdentifier])
            }
            guard self == .settingsBrowsers else {
                return diaAndSafari
            }
            return diaAndSafari.union([
                ScriptableBrowser.chrome.bundleIdentifier, ScriptableBrowser.arc.bundleIdentifier,
                "org.mozilla.firefox", "app.zen-browser.zen",
            ])
        }

        /// The lists that start out chosen on the idle Now screen and that the menu bar's
        /// quick start reuses: Social and Video, except where the scene is about another choice.
        var chosenListIDs: Set<UUID> {
            switch self {
            case .menuBarFirstUse, .nowIdleNothingChosen, .nowIdlePickerNoLists: []
            case .nowIdleExtraSites, .nowIdlePickerTyping, .nowIdlePickerAlreadyIn, .menuBarIdleWithSites:
                [PreviewSampleData.social.id]
            case .nowIdlePickerWrapping: [PreviewSampleData.news.id, PreviewSampleData.shopping.id]
            default: Set(PreviewSampleData.sessionLists.map(\.id))
            }
        }

        /// The sites of their own chosen beside those lists, in the order they were added:
        /// none, except where the scene is about them.
        var chosenRules: [DomainRule] {
            switch self {
            case .nowIdleExtraSites: PreviewSampleData.extraRules
            case .menuBarIdleWithSites: Array(PreviewSampleData.extraRules.prefix(1))
            case .nowIdlePickerWrapping: PreviewSampleData.sixExtraRules
            default: []
            }
        }

        /// What the Now screen's site field starts with, for the scenes of a site being
        /// typed; `nil` leaves the field closed.
        var siteText: String? {
            switch self {
            case .nowIdlePickerTyping: "example.org"
            case .nowIdlePickerAlreadyIn: "x.com"
            default: nil
            }
        }

        /// The choices from Settings: amber, the first message preset and the default
        /// notification switches, except where the scene is about another choice.
        var preferences: AppPreferences {
            switch self {
            case .nowLockedBlue, .menuBarRunningBlue:
                AppPreferences(previewAccent: .blue)
            case .settingsPreferencesOwnMessage:
                AppPreferences(
                    previewAccent: .standard, shieldMessageChoice: .own, ownShieldMessage: "Finish the chapter first."
                )
            default:
                AppPreferences(previewAccent: .standard)
            }
        }

        /// Whether macOS shows Bastion's banners: allowed, except where the scene shows
        /// them switched off in System Settings.
        var notificationAuthorization: NotificationAuthorization.Status {
            self == .settingsNotificationsOff ? .off : .allowed
        }

        /// What the screens start with: the chosen lists and sites, a site being typed, the open
        /// list and the rename.
        var startState: ScreenStartState {
            ScreenStartState(
                chosenListIDs: chosenListIDs, chosenRules: chosenRules, siteText: siteText, openList: openList,
                renameText: renamingText
            )
        }

        /// The list the Block lists screen opens: the first one, unless the
        /// scene is about another.
        var openList: RuleLocation? {
            self == .blockListsAlwaysOn ? .alwaysOnList : nil
        }

        /// What the open list's title field starts with, for the scenes of a rename.
        var renamingText: String? {
            switch self {
            case .blockListsRename: PreviewSampleData.social.name
            case .blockListsRenameEmpty: ""
            case .blockListsRenameTaken: PreviewSampleData.video.name
            default: nil
            }
        }

        /// Each list's category: None everywhere, except
        /// in the scene about suggestions.
        /// The saved presets: none, except in the scenes about them.
        var presets: SessionPresetLibrary {
            switch self {
            case .nowIdlePresets:
                SessionPresetLibrary(
                    previewPresets: PreviewSampleData.presets, presetToConfirm: PreviewSampleData.workPreset.id
                )
            case .menuBarPresets, .presetEditor:
                SessionPresetLibrary(previewPresets: PreviewSampleData.presets)
            default:
                SessionPresetLibrary(previewPresets: [])
            }
        }

        var listPreferences: ListPreferences {
            switch self {
            case .blockListsSuggestions: ListPreferences(previewCategories: [PreviewSampleData.social.id: "social"])
            default: ListPreferences(previewCategories: [:])
            }
        }
    }
#endif
