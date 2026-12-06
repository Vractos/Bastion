import BastionCore
import SwiftUI

/// Whether the pieces that make blocking work are in place: the background service, and
/// each browser on this Mac, whether Bastion watches its tabs or cannot.
struct SystemColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(TabWatcher.self) private var tabWatcher
    /// Which browsers are on this Mac. It looks only while this column is on screen.
    @Environment(BrowserPresence.self) private var browserPresence
    /// Whether this column counts among the presence's watchers, so each start is paired
    /// with exactly one stop (`BrowserPresence.startWatching`).
    @State private var isWatchingPresence = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StatusColumnHeader(
                label: "System",
                headline: model.isProtectionAllWell ? "Everything is in place" : "Something needs attention"
            )
            // Gotcha: a scroll view, because every browser on the Mac adds a row. Without it a
            // Mac with many browsers made the column taller than the window, and with it the
            // window's least height (seen in a preview with fourteen browsers: 1,063 pt).
            ScrollView {
                rows
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollsToWindowBottom()
        }
        .onAppear {
            guard !isWatchingPresence else {
                return
            }
            isWatchingPresence = true
            browserPresence.startWatching()
        }
        .onDisappear {
            guard isWatchingPresence else {
                return
            }
            isWatchingPresence = false
            browserPresence.stopWatching()
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            SystemStatusRow(
                title: "Background protection",
                detail: model.serviceProblem ?? "Running",
                condition: model.serviceProblem == nil ? .well : .problem
            )
            ForEach(ScriptableBrowser.all.filter(isListed), id: \.name) { browser in
                browserRow(browser)
            }
            ForEach(UnreadableBrowser.all.filter(isListed), id: \.name) { browser in
                SystemStatusRow(title: browser.name, detail: unreadableDetail(for: browser), condition: .notChecked)
            }
        }
    }

    /// A browser Bastion watches is listed when it is installed or running, and always when
    /// the watcher has something to say about it.
    private func isListed(_ browser: ScriptableBrowser) -> Bool {
        browserPresence.isPresent(browser.bundleIdentifier)
            || tabWatcher.status.readableBrowsers.contains(browser.name)
            || tabWatcher.status.problems[browser.name] != nil
    }

    private func isListed(_ browser: UnreadableBrowser) -> Bool {
        browser.bundleIdentifiers.contains(where: browserPresence.isPresent)
    }

    /// What limits do in a browser whose tabs Bastion cannot see. Only what holds: its time
    /// is not counted, and the daemon blocks limited sites while it is in front
    /// (`UsageMeasurement.unmeasurable`).
    ///
    /// Gotcha: two lines at most. A third one for each such browser made the column scroll
    /// in the `settings-browsers` preview, and the scroll bar covered the check marks. What
    /// the block cannot stop (a page already open) is under "Known limits" in
    /// docs/ARCHITECTURE.md.
    private func unreadableDetail(for browser: UnreadableBrowser) -> String {
        guard browser.followsHostsFile else {
            return "Time here is not counted, and limits cannot be enforced in it."
        }
        return "Time here is not counted, so limited sites are blocked while it is in front."
    }

    /// Gotcha: the watcher never looks at a browser that is not running, because asking would
    /// start it. So "access granted" is only said of a browser whose tabs were just read, and
    /// one that is not running gets no check mark: nothing is known about it.
    private func browserRow(_ browser: ScriptableBrowser) -> SystemStatusRow {
        if let problem = tabWatcher.status.problems[browser.name] {
            return SystemStatusRow(title: browser.name, detail: problem, condition: .problem)
        }
        if tabWatcher.status.readableBrowsers.contains(browser.name) {
            return SystemStatusRow(title: browser.name, detail: "Browser access granted", condition: .well)
        }
        return SystemStatusRow(title: browser.name, detail: "Not running", condition: .notChecked)
    }
}
