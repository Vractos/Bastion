import BastionCore
import SwiftUI

/// The main window: a floating sidebar panel and one screen at a time.
struct MainWindow: View {
    enum Screen: String, CaseIterable, Identifiable {
        case now = "Now"
        case blockLists = "Block lists"
        case schedules = "Schedules"
        case limits = "Limits"
        case settings = "Settings"

        var id: Self { self }

        var icon: LineIcon.Glyph {
            switch self {
            case .now: .navClock
            case .blockLists: .navList
            case .schedules: .navCalendar
            case .limits: .navHourglass
            case .settings: .navSliders
            }
        }
    }

    /// The width of the sidebar panel.
    static let sidebarWidth: CGFloat = 220
    /// The window keeps the sidebar panel and the screen 8 pt from its edges, on top
    /// of the margins of a screen.
    static let contentInset: CGFloat = 8
    /// The margin under a screen, inside `contentInset`.
    static let screenBottomMargin: CGFloat = 48
    /// How far a scroll view reaches out of its column to the right, into a gap or margin.
    ///
    /// Gotcha: a scroll bar that takes up room (a mouse is connected, or "Show scroll bars:
    /// Always") would otherwise make the rows narrower than what is above them, or lie on
    /// their trailing buttons. This way it sits beside the rows.
    static let scrollBarRoom: CGFloat = 20
    /// What a title bar item needs on its outer side to line up with the content of a
    /// screen, which starts 48 pt inside the content column.
    ///
    /// Gotcha: measured in the running window, not chosen. The system puts the first item
    /// 96 pt from the leading edge of the window, after the window buttons, and the last one
    /// 8 pt from its trailing edge. The content of a screen starts at 8 + 220 + 48 = 276.
    static let titleBarLeadingPadding: CGFloat = contentInset + sidebarWidth + 48 - 96
    static let titleBarTrailingPadding: CGFloat = 40 + contentInset

    @Environment(AppModel.self) private var model
    @State private var screen: Screen
    private let startState: ScreenStartState

    /// The app opens the Now screen in its standard state; the preview renderer opens others.
    init(initialScreen: Screen = .now, startState: ScreenStartState = .standard) {
        _screen = State(initialValue: initialScreen)
        self.startState = startState
    }

    var body: some View {
        // Gotcha: a plain row, not a `NavigationSplitView`. The system's sidebar fills its
        // column from edge to edge and cannot be inset; this one is a floating panel. The
        // sidebar was already fixed (no resizing, no hiding), so nothing else is lost.
        HStack(spacing: 0) {
            Sidebar(
                selection: $screen,
                sessionEndTime: model.session?.endTime,
                pendingChangeCount: pendingChangeCount
            )
                // Inside the panel, which starts 8 pt above: the rows keep their distance
                // from its top edge.
                .padding(.top, MainWindow.contentInset)
                .frame(width: MainWindow.sidebarWidth)
                .background { SidebarPanel() }
                .padding([.leading, .bottom], MainWindow.contentInset)
            VStack(alignment: .leading, spacing: 16) {
                DaemonUnreachableBanner()
                detail
            }
                .mainWindowContentMargins()
                .padding([.top, .trailing, .bottom], MainWindow.contentInset)
        }
        // Still the window's name in the Window menu and for VoiceOver; the title bar item
        // below is what draws it.
        .navigationTitle(screen.rawValue)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar { titleBar }
        .containerBackground(for: .window) { WindowBackdrop() }
        // A screen asked for from outside the window: a click on a banner. Also read when
        // the window first appears, since that click may be what opened it.
        .onChange(of: MainWindowOpener.shared.requestedScreen, initial: true) {
            if let requested = MainWindowOpener.shared.takeRequestedScreen() {
                screen = requested
            }
        }
        // For the menu commands: New List needs the screens, which wait for the daemon.
        .focusedSceneValue(\.mainWindowShowsScreens, model.hasStatus)
        .onAppear { DockPresence.windowDidOpen() }
        .onDisappear { DockPresence.windowDidClose() }
        .alert("Not possible", isPresented: failureIsPresented, presenting: model.failure) { _ in
            Button("OK") { model.dismissFailure() }
        } message: { failure in
            Text(failure.message)
        }
        .followsAccentPreference()
    }

    @ViewBuilder private var detail: some View {
        if model.hasStatus {
            ScreenContent(screen: screen, startState: startState)
        } else {
            ConnectionNotice()
        }
    }

    /// The row level with the window buttons: the screen's name on the left and, on the Now
    /// screen, the date on the right. A screen adds its own item after the spacer (the
    /// "New list" button of the Block lists screen).
    ///
    /// Gotcha: real toolbar items, not text drawn under the toolbar. With the system title
    /// removed and no item left, the toolbar goes away, the title bar shrinks from 52 to
    /// 32 pt and the window buttons move up. And without the spacer a screen's own item
    /// lands on the left.
    @ToolbarContentBuilder private var titleBar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            WindowTitle(screen.rawValue)
                .padding(.leading, MainWindow.titleBarLeadingPadding)
        }
        .sharedBackgroundVisibility(.hidden)

        ToolbarSpacer(.flexible)

        if screen == .now {
            ToolbarItem(placement: .primaryAction) {
                CurrentDateText()
                    .padding(.trailing, MainWindow.titleBarTrailingPadding)
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    private var pendingChangeCount: Int {
        model.pendingChanges.count
    }

    private var failureIsPresented: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { if !$0 { model.dismissFailure() } })
    }
}

extension View {
    /// The space the main window leaves around a screen. Shared with the preview renderer,
    /// so a screen rendered on its own is laid out as it is in the window.
    func mainWindowContentMargins() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 48)
            .padding(.top, 24)
            .padding(.bottom, MainWindow.screenBottomMargin)
    }

    /// For a scroll view that ends where a screen does: lets it run on to the bottom edge of
    /// the window, so rows go out of sight under that edge instead of being cut off above
    /// an empty margin. The margin becomes room after the last row, which still comes to
    /// rest where the screen ends.
    func scrollsToWindowBottom() -> some View {
        let room = MainWindow.screenBottomMargin + MainWindow.contentInset
        return contentMargins(.bottom, room, for: .scrollContent)
            .padding(.bottom, -room)
    }
}
