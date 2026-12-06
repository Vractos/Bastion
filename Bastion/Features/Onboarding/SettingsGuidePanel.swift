import AppKit
import BastionCore
import OSLog
import SwiftUI

/// The small floating panel that sits beside System Settings while the person turns on a
/// switch there for Bastion (`SettingsGuideView`). It opens the right pane, points at the
/// switch, and goes away by itself once the switch is on.
///
/// A non-activating panel on every Space: it floats above System Settings without taking
/// focus from it, and Bastion stays in the background while the person works there.
@MainActor
final class SettingsGuidePanel {
    static let shared = SettingsGuidePanel()

    /// Between the panel and System Settings' window.
    private static let gapToSettings: CGFloat = 16
    /// From the right edge of the screen, when System Settings' window cannot be found.
    private static let screenEdgeInset: CGFloat = 24
    /// How far the panel slides as it comes in and goes out.
    private static let slideDistance: CGFloat = 12
    private static let systemSettingsBundleIdentifier = "com.apple.systempreferences"

    private var panel: NSPanel?
    private var hostingView: NSHostingView<SettingsGuidePanelRoot>?
    private var guide: SettingsGuide?
    private var accent = AccentPreset.standard
    private var isDone: (@MainActor () async -> Bool)?
    private var onDone: (@MainActor () -> Void)?
    /// Where the panel comes in from and goes back to: 12 pt toward System Settings.
    private var slideOffset: CGFloat = 0

    private var presentationTask: Task<Void, Never>?
    private var checkingTask: Task<Void, Never>?
    private var doneTask: Task<Void, Never>?
    private var activationObserver: (any NSObjectProtocol)?
    private var isChecking = false
    private var hasSeenDone = false
    /// Counts the guides shown. A check or a wait that belongs to an earlier guide finds a
    /// newer number here and does nothing.
    private var generation = 0

    private init() {}

    /// Opens `guide.settingsURL`, shows the panel beside System Settings, re-checks `isDone`
    /// about once a second and whenever Bastion becomes active; once it answers true it shows
    /// the done state ("Bastion is allowed" / "You can close System Settings." / "Back to
    /// Bastion…") for 1 s, closes, brings Bastion back to the front and calls `onDone`.
    /// Closing it with its × calls nothing. A guide already up is replaced.
    func show(
        _ guide: SettingsGuide, isDone: @escaping @MainActor () async -> Bool,
        onDone: @escaping @MainActor () -> Void
    ) {
        dismiss(animated: false)
        let current = generation
        self.guide = guide
        self.isDone = isDone
        self.onDone = onDone
        hasSeenDone = false
        // Read from the saved choice: the panel is not a SwiftUI scene, so nothing hands it
        // the preferences' environment. Settings cannot change it while onboarding is up.
        accent = PreferencesStore(defaults: .standard).loadAccent()

        if !NSWorkspace.shared.open(guide.settingsURL) {
            AppLog.window.error("Could not open System Settings for the guide panel.")
        }
        presentationTask = Task { [weak self] in
            let settingsFrame = await SettingsGuidePanel.waitForSystemSettingsWindow()
            guard let self, self.generation == current else {
                return
            }
            self.present(beside: settingsFrame)
            self.startChecking(generation: current)
        }
    }

    /// Takes the panel away (sliding back toward System Settings) and stops checking. Calls
    /// nothing: for the panel's × and for a step that moves on by other means.
    func close() {
        guard guide != nil else {
            return
        }
        AppLog.window.notice("Guide panel closed.")
        dismiss(animated: true)
    }

    // MARK: - Showing

    private func present(beside settingsFrame: CGRect?) {
        guard let guide else {
            return
        }
        let hostingView = NSHostingView(rootView: root(for: guide, isDone: false))
        // The window's size is set here once; the view does not resize it.
        hostingView.sizingOptions = []
        let fittingSize = hostingView.fittingSize
        let room = SettingsGuidePanelRoot.shadowRoom
        let panelSize = CGSize(
            width: fittingSize.width - room.leading - room.trailing,
            height: fittingSize.height - room.top - room.bottom
        )
        let placement = SettingsGuidePanel.placement(of: panelSize, beside: settingsFrame)
        slideOffset = placement.slideOffset
        let restingFrame = CGRect(
            x: placement.frame.minX - room.leading,
            y: placement.frame.minY - room.bottom,
            width: fittingSize.width,
            height: fittingSize.height
        )

        let panel = SettingsGuidePanel.makePanel()
        panel.contentView = hostingView
        self.panel = panel
        self.hostingView = hostingView

        // Comes in from the side of System Settings and fades in; with Reduce Motion it
        // only fades.
        let reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(reducesMotion ? restingFrame : restingFrame.offsetBy(dx: slideOffset, dy: 0), display: false)
        panel.alphaValue = 0
        // Gotcha: `orderFrontRegardless`, because Bastion is not the active app here (System
        // Settings is), and a plain `orderFront` may leave the panel behind it.
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(restingFrame, display: true)
            panel.animator().alphaValue = 1
        }
        AppLog.window.notice(
            "Guide panel shown \(settingsFrame == nil ? "at the screen edge" : "beside System Settings", privacy: .public)."
        )
    }

    private func root(for guide: SettingsGuide, isDone: Bool) -> SettingsGuidePanelRoot {
        SettingsGuidePanelRoot(guide: guide, isDone: isDone, accent: accent) { [weak self] in
            self?.close()
        }
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Gotcha: a panel hides whenever its app is not active, by default. This one is
        // only ever seen while System Settings is the active app.
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        // Transparent around the panel: the view draws its own corners, edge and shadow.
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.animationBehavior = .none
        // Gotcha: the default for a window made in code is to release itself on close,
        // which over-releases under ARC.
        panel.isReleasedWhenClosed = false
        panel.title = "Bastion"
        return panel
    }

    // MARK: - Placement

    /// Where the panel goes (its own frame, without the shadow room), and the side it slides
    /// in from. Beside System Settings' window, 16 pt to its right, or to its left when the
    /// screen has no room on the right, top edges aligned. Without that window (or with no
    /// room on either side), at the right edge of the main screen, 24 pt in, centred up and
    /// down.
    private static func placement(
        of size: CGSize, beside settingsFrame: CGRect?
    ) -> (frame: CGRect, slideOffset: CGFloat) {
        if let settingsFrame, let screen = screen(showingMostOf: settingsFrame) {
            let visible = screen.visibleFrame
            let top = min(settingsFrame.maxY, visible.maxY)
            let y = max(top - size.height, visible.minY)
            let rightX = settingsFrame.maxX + gapToSettings
            if rightX + size.width <= visible.maxX {
                return (CGRect(origin: CGPoint(x: rightX, y: y), size: size), -slideDistance)
            }
            let leftX = settingsFrame.minX - gapToSettings - size.width
            if leftX >= visible.minX {
                return (CGRect(origin: CGPoint(x: leftX, y: y), size: size), slideDistance)
            }
        }
        guard let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else {
            return (CGRect(origin: .zero, size: size), 0)
        }
        let origin = CGPoint(x: visible.maxX - screenEdgeInset - size.width, y: visible.midY - size.height / 2)
        // System Settings, wherever it is, is somewhere to the left of the screen's edge.
        return (CGRect(origin: origin, size: size), -slideDistance)
    }

    private static func screen(showingMostOf frame: CGRect) -> NSScreen? {
        let shown = NSScreen.screens.map { screen in
            (screen: screen, area: area(of: screen.frame.intersection(frame)))
        }
        guard let best = shown.max(by: { $0.area < $1.area }), best.area > 0 else {
            return nil
        }
        return best.screen
    }

    private static func area(of rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }

    /// Looks for System Settings' window for up to 1.5 s: opening the pane launches it, or
    /// switches it to the pane, and its window can take a moment to come up.
    private static func waitForSystemSettingsWindow() async -> CGRect? {
        for _ in 0..<15 {
            if let frame = systemSettingsWindowFrame() {
                return frame
            }
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                // Cancelled: a newer guide or a close took over, and the caller checks that.
                return nil
            }
        }
        AppLog.window.notice("System Settings' window was not found; the guide panel goes to the screen edge.")
        return nil
    }

    /// The frame of System Settings' frontmost window in AppKit's screen coordinates, or
    /// `nil` when it cannot be found.
    ///
    /// Gotcha: the window server lists other apps' windows with their owner and bounds
    /// without the Screen Recording permission (only their names are withheld), which is
    /// all this needs. It is matched by process, not by name. If a future macOS withholds
    /// the bounds too, this finds nothing and the panel goes to the screen edge.
    private static func systemSettingsWindowFrame() -> CGRect? {
        let processes = Set(
            NSRunningApplication.runningApplications(withBundleIdentifier: systemSettingsBundleIdentifier)
                .map(\.processIdentifier)
        )
        guard !processes.isEmpty,
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else {
            return nil
        }
        // Front to back, so the first match is the window the person sees.
        for window in windows {
            guard let owner = window[kCGWindowOwnerPID as String] as? pid_t, processes.contains(owner),
                let layer = window[kCGWindowLayer as String] as? Int, layer == 0,
                let boundsDictionary = window[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsDictionary as CFDictionary),
                bounds.width >= 300, bounds.height >= 200
            else {
                continue
            }
            return appKitFrame(fromWindowServer: bounds)
        }
        return nil
    }

    /// Gotcha: the window server measures from the top-left corner of the primary screen,
    /// with y going down; AppKit from its bottom-left corner, with y going up.
    private static func appKitFrame(fromWindowServer bounds: CGRect) -> CGRect? {
        guard let primary = NSScreen.screens.first else {
            return nil
        }
        return CGRect(
            x: bounds.minX, y: primary.frame.maxY - bounds.maxY, width: bounds.width, height: bounds.height
        )
    }

    // MARK: - Checking

    private func startChecking(generation current: Int) {
        // Also when Bastion comes back to the front: the person may have turned the switch
        // on and clicked back, and should not wait for the next second.
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.check(generation: current)
            }
        }
        checkingTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else {
                    return
                }
                await self.check(generation: current)
                do {
                    try await Task.sleep(for: .seconds(1))
                } catch {
                    return
                }
            }
        }
    }

    /// Asks once whether the switch is on. Only one question at a time: the answer can take
    /// longer than the second between two checks.
    private func check(generation current: Int) async {
        guard current == generation, !isChecking, !hasSeenDone, let isDone else {
            return
        }
        isChecking = true
        let answer = await isDone()
        isChecking = false
        guard answer, current == generation, !hasSeenDone else {
            return
        }
        showDone(generation: current)
    }

    /// The switch is on: the panel says so for a second, then goes, and the step moves on.
    private func showDone(generation current: Int) {
        hasSeenDone = true
        stopChecking()
        if let guide {
            hostingView?.rootView = root(for: guide, isDone: true)
        }
        AppLog.window.notice("Guide panel: the switch is on.")
        doneTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                // Cancelled by a close or a newer guide, which took the panel away.
                return
            }
            guard let self, self.generation == current else {
                return
            }
            let onDone = self.onDone
            self.doneTask = nil
            self.dismiss(animated: true)
            NSApplication.shared.activate()
            onDone?()
        }
    }

    private func stopChecking() {
        checkingTask?.cancel()
        checkingTask = nil
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
        activationObserver = nil
    }

    // MARK: - Closing

    /// Forgets the guide and takes the panel away: at once, or sliding back the way it came
    /// in and fading (0.2 s; fade only with Reduce Motion).
    private func dismiss(animated: Bool) {
        generation += 1
        presentationTask?.cancel()
        presentationTask = nil
        doneTask?.cancel()
        doneTask = nil
        stopChecking()
        isChecking = false
        guide = nil
        isDone = nil
        onDone = nil
        hostingView = nil
        guard let panel else {
            return
        }
        self.panel = nil
        guard animated else {
            panel.orderOut(nil)
            return
        }
        let exitFrame = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? panel.frame : panel.frame.offsetBy(dx: slideOffset, dy: 0)
        Task {
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(exitFrame, display: true)
                panel.animator().alphaValue = 0
            }
            panel.orderOut(nil)
        }
    }
}
