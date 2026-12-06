import BastionCore
import SwiftUI

/// Browser access: one row for each browser Bastion reads that is installed or running, in
/// the order Settings lists them, each with its own Allow. Browsers Bastion cannot read are
/// not shown here (Settings still lists them). Once every row is allowed while the person
/// watches, the step moves on by itself.
struct BrowserAccessStep: View {
    /// How tall the fade at the foot of the list is while more rows wait below.
    private static let fadeHeight: CGFloat = 28
    /// The width of the rows.
    private static let columnWidth: CGFloat = 540
    /// The room right of the rows for the scroller.
    private static let scrollerMargin: CGFloat = 24

    let flow: OnboardingFlow

    @Environment(BrowserPresence.self) private var browserPresence
    @State private var hasMoreBelow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingStepHeader(
                label: "Browser access",
                title: "Let Bastion see the page in front",
                lede: "Bastion reads only the address of the tab you’re looking at, so it can send a blocked site to the shield. macOS asks once for each browser."
            )
            // Gotcha: in a scroll view. About four rows fit above the footer, and Bastion
            // reads eight browsers; the rest would run under the footer's buttons.
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(browsers, id: \.bundleIdentifier) { browser in
                        BrowserAccessRow(
                            name: browser.name,
                            icon: flow.icon(for: browser),
                            state: flow.accessState(of: browser.bundleIdentifier),
                            isLive: !flow.isFixed,
                            allow: { flow.allow(browser) },
                            openSystemSettings: { flow.openAutomationSettings(for: browser) }
                        )
                    }
                    if !browsers.isEmpty {
                        Hairline()
                    }
                }
                .frame(width: BrowserAccessStep.columnWidth)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height - geometry.contentOffset.y > geometry.containerSize.height + 1
            } action: { _, hasMoreBelow in
                self.hasMoreBelow = hasMoreBelow
            }
            // While more rows wait below, the last visible one fades out, so the list reads as
            // one that goes on rather than one cut off by the footer.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: hasMoreBelow ? BrowserAccessStep.fadeHeight : 0)
                }
            }
            // Wider than the rows by a margin on the right, where the scroller goes: with a
            // mouse, macOS shows a scroller that takes room, and the rows would shrink for it.
            .frame(width: BrowserAccessStep.columnWidth + BrowserAccessStep.scrollerMargin, alignment: .leading)
            .padding(.top, 28)
        }
        .onChange(of: isEveryBrowserAllowed) { _, isAllowed in
            if isAllowed {
                flow.moveOnSoon(from: .browsers)
            }
        }
    }

    private var browsers: [ScriptableBrowser] {
        browserPresence.presentScriptableBrowsers
    }

    private var isEveryBrowserAllowed: Bool {
        let browsers = browsers
        return !browsers.isEmpty && browsers.allSatisfy { flow.accessState(of: $0.bundleIdentifier) == .allowed }
    }
}
