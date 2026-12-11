#if DEBUG
    import AppKit
    import BastionCore
    import SwiftUI

    /// Draws every screen and state to PNG files, in dark and in light, without showing
    /// anything: no window on screen, no Dock icon, no menu bar item, no daemon connection.
    /// Agents cannot take screenshots of the running app; this is how they look at it.
    ///
    ///     Bastion.app/Contents/MacOS/Bastion --render-previews build/previews
    enum PreviewRenderer {
        /// The main window as `BastionApp` opens it.
        static let windowSize = CGSize(width: 1040, height: 700)
        /// A screen on its own: the window without its sidebar (220), its title bar (52) and
        /// the 8 pt it keeps free at its right and bottom edges.
        static let contentSize = CGSize(
            width: windowSize.width - MainWindow.sidebarWidth - MainWindow.contentInset,
            height: windowSize.height - 52 - MainWindow.contentInset
        )

        /// The cooldown the editor sheets word their notes with: the default.
        static let sheetCooldown = PolicyLimits.defaultLooseningCooldown

        static func run(outputDirectory: URL) -> Never {
            // Gotcha: before anything is drawn. A prohibited application gets no Dock icon and
            // cannot come to the front, and this process never runs the application's event
            // loop, so `BastionApp` (polling, menu bar item, tab watcher) never starts.
            NSApplication.shared.setActivationPolicy(.prohibited)
            do {
                try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
                for scene in PreviewScene.allCases {
                    for theme in PreviewTheme.allCases {
                        try render(scene, in: theme, to: outputDirectory)
                    }
                }
                for file in try ShieldPreview.renderAll(to: outputDirectory) {
                    print(file.path)
                }
            } catch {
                fail("Rendering previews failed: \(error.localizedDescription)")
            }
            exit(0)
        }

        static func fail(_ message: String) -> Never {
            FileHandle.standardError.write(Data("\(message)\n".utf8))
            exit(1)
        }

        /// Writes the scene on its own and, for a main-window screen, inside the whole window.
        private static func render(_ scene: PreviewScene, in theme: PreviewTheme, to directory: URL) throws {
            let name = "\(scene.rawValue)-\(theme.rawValue).png"
            // A sheet or the menu bar panel: drawn alone, at the size it asks for.
            let alone = OffscreenSnapshot(size: nil, theme: theme, showsWindowFrame: false)
            if let editor = scheduleEditor(for: scene) {
                try write(alone.png(of: prepared(editor, for: scene)), to: directory.appending(path: name))
                return
            }
            if let editor = limitEditor(for: scene) {
                try write(alone.png(of: prepared(editor, for: scene)), to: directory.appending(path: name))
                return
            }
            if scene == .presetEditor {
                let editor = PresetEditor(
                    editing: PresetEditing(preset: PreviewSampleData.workPreset, isNew: false),
                    lists: PreviewSampleData.lists
                )
                try write(alone.png(of: prepared(editor, for: scene)), to: directory.appending(path: name))
                return
            }
            if let sheet = newListSheet(for: scene) {
                try write(alone.png(of: prepared(sheet, for: scene)), to: directory.appending(path: name))
                return
            }
            if let alert = ListDeletionAlertPreview(scene: scene) {
                try write(alert.png(in: theme), to: directory.appending(path: name))
                return
            }
            if scene.showsPreferenceSections {
                let columnWidth = scene == .settingsPreferencesNarrow
                    ? SettingsPreferencesPreview.narrowColumnWidth : SettingsPreferencesPreview.columnWidth
                let preview = SettingsPreferencesPreview(columnWidth: columnWidth)
                try write(alone.png(of: prepared(preview, for: scene)), to: directory.appending(path: name))
                return
            }
            if scene.showsUpdatesSection {
                try write(
                    alone.png(of: prepared(SettingsUpdatesPreview(), for: scene)), to: directory.appending(path: name)
                )
                return
            }
            if scene.onboardingFlow != nil {
                // Without the system's window buttons: the window is borderless here.
                let window = OffscreenSnapshot(size: OnboardingWindow.size, theme: theme, showsWindowFrame: false)
                try write(window.png(of: preparedOnboarding(for: scene)), to: directory.appending(path: name))
                return
            }
            if let isDone = scene.guidePanelIsDone {
                try write(
                    alone.png(of: prepared(SettingsGuidePreview(isDone: isDone), for: scene)),
                    to: directory.appending(path: name)
                )
                return
            }
            if scene == .menuBarGlyph {
                try write(
                    alone.png(of: prepared(MenuBarGlyphPreview(), for: scene)), to: directory.appending(path: name)
                )
                return
            }
            guard let screen = scene.screen else {
                try write(alone.png(of: prepared(MenuBarPreview(), for: scene)), to: directory.appending(path: name))
                return
            }
            let content = OffscreenSnapshot(size: contentSize, theme: theme, showsWindowFrame: false)
            try write(
                content.png(of: prepared(ScreenPreview(screen: screen, startState: scene.startState), for: scene)),
                to: directory.appending(path: name)
            )

            let window = OffscreenSnapshot(size: windowSize, theme: theme, showsWindowFrame: true)
            let mainWindow = MainWindow(initialScreen: screen, startState: scene.startState)
            try write(
                window.png(of: prepared(mainWindow.background { windowBackdrop }, for: scene)),
                to: directory.appending(path: "window-\(name)")
            )
        }

        /// The scene's main-window screen on its own, ready to draw, as the canvas previews show
        /// it (`CanvasPreviews.swift`); nothing for a scene without a screen.
        @ViewBuilder static func preparedScreen(for scene: PreviewScene) -> some View {
            if let screen = scene.screen {
                prepared(ScreenPreview(screen: screen, startState: scene.startState), for: scene)
            }
        }

        /// The onboarding window on the scene's step, ready to draw, on the backdrop its window
        /// scene gives it; nothing for a scene without one. Also used by the canvas previews
        /// (`CanvasPreviews.swift`).
        @ViewBuilder static func preparedOnboarding(for scene: PreviewScene) -> some View {
            if let flow = scene.onboardingFlow {
                prepared(OnboardingWindow(flow: flow).background { windowBackdrop }, for: scene)
            }
        }

        /// The schedule editor open on the scene's subject, or `nil` for other scenes. Also used
        /// by the canvas previews (`CanvasPreviews.swift`).
        static func scheduleEditor(for scene: PreviewScene) -> ScheduleEditor? {
            scene.editorSubject.map {
                ScheduleEditor(subject: $0, lists: PreviewSampleData.lists, looseningCooldown: sheetCooldown)
            }
        }

        /// The limit editor open on the scene's subject, with the scene's form, or `nil` for
        /// other scenes. Also used by the canvas previews (`CanvasPreviews.swift`).
        static func limitEditor(for scene: PreviewScene) -> LimitEditor? {
            scene.limitEditorSubject.map {
                LimitEditor(
                    subject: $0, lists: PreviewSampleData.lists, limits: scene.limitEditorLimits,
                    looseningCooldown: sheetCooldown, initialDraft: scene.limitEditorDraft
                )
            }
        }

        /// The New list sheet in the state the scene is about, or `nil` for other scenes. Also
        /// used by the canvas previews (`CanvasPreviews.swift`).
        static func newListSheet(for scene: PreviewScene) -> NewListSheet? {
            let lists = PreviewSampleData.lists
            let social = catalog.starter(id: "social")
            // Two of Social's twelve sites unticked.
            var socialDraft = NewListDraft(starter: social, lists: lists)
            socialDraft.ticked.subtract(["linkedin.com", "tumblr.com"].compactMap { Domain(host: $0) })
            let draft: NewListDraft
            switch scene {
            case .newList:
                draft = socialDraft
            case .newListEmpty:
                draft = NewListDraft(starter: nil, lists: lists)
            default:
                return nil
            }
            return NewListSheet(lists: lists, looseningCooldown: sheetCooldown, draft: draft, onCreated: { _ in })
        }

        /// The catalog in the app bundle, as the app reads it.
        static let catalog = StarterCatalogFile.load()

        /// Stands in for `containerBackground(for: .window)`, which only a SwiftUI window
        /// scene honours: the same backdrop, behind the whole window.
        static var windowBackdrop: some View {
            WindowBackdrop().ignoresSafeArea()
        }

        /// Gives a view its fixed picture. Built anew for every file, because the sample
        /// times count from now and drawing one file takes a moment. Also used by the canvas
        /// previews (`CanvasPreviews.swift`).
        static func prepared(_ view: some View, for scene: PreviewScene) -> some View {
            let snapshot = scene.snapshot(at: .now)
            let tabWatcher = TabWatcher(previewReadableBrowsers: scene.readableBrowsers)
            let model = AppModel(
                fixedSnapshot: snapshot,
                health: scene.health,
                connection: DaemonConnection(
                    previewTransport: FixedAnswerTransport(snapshot: snapshot, health: scene.health),
                    state: scene.connection
                ),
                tabWatcher: tabWatcher,
                notifier: SilentNotifier(),
                lastSessionListStore: FixedLastSessionListStore(listIDs: scene.chosenListIDs, rules: scene.chosenRules),
                presets: scene.presets,
                focusSync: FocusSync(previewEnabled: scene.presets.presets.isEmpty == false, shortcutStatus: .found),
                integration: LocalIntegration(previewEnabled: false)
            )
            return view
                // The main window and the menu bar panel apply it themselves; a screen or a
                // sheet drawn alone needs it here. Gotcha: inside the `.environment` that
                // hands over the preferences, since it reads them.
                .followsAccentPreference()
                .environment(model)
                .environment(tabWatcher)
                .environment(BrowserPresence(previewPresent: scene.presentBrowsers))
                .environment(scene.preferences)
                .environment(NotificationAuthorization(previewStatus: scene.notificationAuthorization))
                .environment(scene.listPreferences)
                .environment(scene.updateChecker)
                .environment(\.starterCatalog, catalog)
        }

        private static func write(_ png: Data, to file: URL) throws {
            try png.write(to: file, options: .atomic)
            print(file.path)
        }
    }
#endif
