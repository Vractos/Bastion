#if DEBUG
    import AppKit
    import BastionCore
    import SwiftUI

    // The Xcode canvas (and the Xcode tools' RenderPreview) show `#Preview` blocks. These are
    // built from the same scenes and sample data as the preview renderer
    // (`PreviewRenderer.prepared(_:for:)`), so the canvas and the rendered PNGs show the
    // same states. A screen is shown on its own at the size it has in the window, without
    // the sidebar and the title bar; `Window, Now` shows the whole window.
    //
    // Gotcha: no daemon, no polling and no tab watcher run here. The model holds a fixed
    // snapshot, so buttons that would ask the daemon for something do nothing.

    // MARK: - Screens

    #Preview(
        "Now, idle",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(
            ScreenPreview(screen: .now, startState: PreviewScene.nowIdle.startState), for: .nowIdle
        )
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, idle, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(
            ScreenPreview(screen: .now, startState: PreviewScene.nowIdle.startState), for: .nowIdle
        )
            .preferredColorScheme(.light)
    }

    #Preview(
        "Now, many lists",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(
            ScreenPreview(screen: .now, startState: PreviewScene.nowIdleManyLists.startState), for: .nowIdleManyLists
        )
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, locked session",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .now), for: .nowLocked)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, locked session, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .now), for: .nowLocked)
            .preferredColorScheme(.light)
    }

    #Preview(
        "Block lists",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .blockLists), for: .blockLists)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Block lists, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .blockLists), for: .blockLists)
            .preferredColorScheme(.light)
    }

    #Preview(
        "Schedules",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .schedules), for: .schedules)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Schedules, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .schedules), for: .schedules)
            .preferredColorScheme(.light)
    }

    #Preview(
        "Limits",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .limits), for: .limits)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Limits, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .limits), for: .limits)
            .preferredColorScheme(.light)
    }

    #Preview(
        "Settings",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .settings), for: .settings)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Settings, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.prepared(ScreenPreview(screen: .settings), for: .settings)
            .preferredColorScheme(.light)
    }

    #Preview("Settings, below Cooldowns", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(SettingsPreferencesPreview(), for: .settingsPreferences)
            .preferredColorScheme(.dark)
    }

    #Preview("Settings, update available", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(SettingsUpdatesPreview(), for: .settingsUpdateAvailable)
            .preferredColorScheme(.dark)
    }

    // MARK: - The whole window

    #Preview(
        "Window, Now",
        traits: .fixedLayout(width: PreviewRenderer.windowSize.width, height: PreviewRenderer.windowSize.height)
    ) {
        PreviewRenderer.prepared(
            MainWindow(initialScreen: .now, startState: PreviewScene.nowIdle.startState)
                .background { PreviewRenderer.windowBackdrop },
            for: .nowIdle
        )
        .preferredColorScheme(.dark)
    }

    // MARK: - Sheets

    #Preview("New list", traits: .sizeThatFitsLayout) {
        if let sheet = PreviewRenderer.newListSheet(for: .newList) {
            PreviewRenderer.prepared(sheet, for: .newList)
                .preferredColorScheme(.dark)
        }
    }

    #Preview("New list, light", traits: .sizeThatFitsLayout) {
        if let sheet = PreviewRenderer.newListSheet(for: .newList) {
            PreviewRenderer.prepared(sheet, for: .newList)
                .preferredColorScheme(.light)
        }
    }

    #Preview("New schedule", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(
            ScheduleEditor(
                subject: .new, lists: PreviewSampleData.lists, looseningCooldown: PreviewRenderer.sheetCooldown
            ),
            for: .scheduleEditorNew
        )
        .preferredColorScheme(.dark)
    }

    #Preview("Edit schedule, light", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(
            ScheduleEditor(
                subject: .existing(PreviewSampleData.workHours), lists: PreviewSampleData.lists,
                looseningCooldown: PreviewRenderer.sheetCooldown
            ),
            for: .scheduleEditorEdit
        )
        .preferredColorScheme(.light)
    }

    #Preview("New limit", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(
            LimitEditor(
                subject: .new, lists: PreviewSampleData.lists, limits: [],
                looseningCooldown: PreviewRenderer.sheetCooldown
            ),
            for: .limitEditorNew
        )
        .preferredColorScheme(.dark)
    }

    #Preview("Edit limit, light", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(
            LimitEditor(
                subject: .existing(PreviewSampleData.newsLimit), lists: PreviewSampleData.lists, limits: [],
                looseningCooldown: PreviewRenderer.sheetCooldown
            ),
            for: .limitEditorEdit
        )
        .preferredColorScheme(.light)
    }

    // MARK: - Menu bar panel

    #Preview("Menu bar, idle", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(MenuBarPreview(), for: .menuBarIdle)
            .preferredColorScheme(.dark)
    }

    #Preview("Menu bar, session running", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(MenuBarPreview(), for: .menuBarRunning)
            .preferredColorScheme(.dark)
    }

    #Preview("Menu bar, session running, light", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(MenuBarPreview(), for: .menuBarRunning)
            .preferredColorScheme(.light)
    }

    // MARK: - Lists and sites, opens

    #Preview(
        "Now, extra sites",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdleExtraSites)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, extra sites, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdleExtraSites)
            .preferredColorScheme(.light)
    }

    #Preview(
        "Now, typing a site",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdlePickerTyping)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, site already in a list",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdlePickerAlreadyIn)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, lists and sites wrapping",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdlePickerWrapping)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, no lists",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdlePickerNoLists)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, opens limits",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowIdleOpensLimit)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Now, session with extra sites",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .nowNormalExtraSites)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Limits, opens",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .limitsOpens)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Limits, opens, light",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .limitsOpens)
            .preferredColorScheme(.light)
    }

    #Preview(
        "Limits, opens gap",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .limitsOpensGap)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Limits, opens, unmeasured",
        traits: .fixedLayout(width: PreviewRenderer.contentSize.width, height: PreviewRenderer.contentSize.height)
    ) {
        PreviewRenderer.preparedScreen(for: .limitsUnmeasuredOpens)
            .preferredColorScheme(.dark)
    }

    #Preview("Edit schedule, sites", traits: .sizeThatFitsLayout) {
        if let editor = PreviewRenderer.scheduleEditor(for: .scheduleEditorSites) {
            PreviewRenderer.prepared(editor, for: .scheduleEditorSites)
                .preferredColorScheme(.dark)
        }
    }

    #Preview("Edit limit, lists and sites", traits: .sizeThatFitsLayout) {
        if let editor = PreviewRenderer.limitEditor(for: .limitEditorListsAndSites) {
            PreviewRenderer.prepared(editor, for: .limitEditorListsAndSites)
                .preferredColorScheme(.dark)
        }
    }

    #Preview("Edit limit, opens raised", traits: .sizeThatFitsLayout) {
        if let editor = PreviewRenderer.limitEditor(for: .limitEditorOpens) {
            PreviewRenderer.prepared(editor, for: .limitEditorOpens)
                .preferredColorScheme(.dark)
        }
    }

    #Preview("Edit limit, opens raised, light", traits: .sizeThatFitsLayout) {
        if let editor = PreviewRenderer.limitEditor(for: .limitEditorOpens) {
            PreviewRenderer.prepared(editor, for: .limitEditorOpens)
                .preferredColorScheme(.light)
        }
    }

    #Preview("New limit, opens", traits: .sizeThatFitsLayout) {
        if let editor = PreviewRenderer.limitEditor(for: .limitEditorOpensNew) {
            PreviewRenderer.prepared(editor, for: .limitEditorOpensNew)
                .preferredColorScheme(.dark)
        }
    }

    #Preview("Menu bar, idle, with sites", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(MenuBarPreview(), for: .menuBarIdleWithSites)
            .preferredColorScheme(.dark)
    }

    // Gotcha: the alert is `NSAlert`'s, not a SwiftUI view, so the canvas shows the picture the
    // renderer draws of it.
    #Preview("Delete list, limit keeps its sites", traits: .sizeThatFitsLayout) {
        // A failure to draw it is shown, not dropped, so an empty canvas never hides one.
        let picture = Result { try ListDeletionAlertPreview(scene: .listDeleteAlertLimitKeepsSites)?.png(in: .dark) }
        switch picture {
        case .success(let png):
            if let png, let image = NSImage(data: png) {
                Image(nsImage: image)
            } else {
                Text("The alert has no picture for this scene.")
            }
        case .failure(let error):
            Text(String(describing: error))
        }
    }

    // MARK: - Onboarding

    #Preview(
        "Onboarding, Welcome",
        traits: .fixedLayout(width: OnboardingWindow.size.width, height: OnboardingWindow.size.height)
    ) {
        PreviewRenderer.preparedOnboarding(for: .onboardingWelcome)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Onboarding, Browser access",
        traits: .fixedLayout(width: OnboardingWindow.size.width, height: OnboardingWindow.size.height)
    ) {
        PreviewRenderer.preparedOnboarding(for: .onboardingBrowsers)
            .preferredColorScheme(.dark)
    }

    #Preview(
        "Onboarding, First block list, light",
        traits: .fixedLayout(width: OnboardingWindow.size.width, height: OnboardingWindow.size.height)
    ) {
        PreviewRenderer.preparedOnboarding(for: .onboardingFirstList)
            .preferredColorScheme(.light)
    }

    #Preview("Guide panel, waiting", traits: .sizeThatFitsLayout) {
        PreviewRenderer.prepared(SettingsGuidePreview(isDone: false), for: .guidePanel)
            .preferredColorScheme(.dark)
    }
#endif
