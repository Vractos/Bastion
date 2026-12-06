import BastionCore
import SwiftUI

/// The Background protection step's one row: a round 28 pt icon, what the background
/// service is doing, and a line under it, between two hairlines, 460 pt wide. The row never
/// moves when the condition changes; the icon crossfades, and a check that lands draws on.
struct ProtectionStatusRow: View {
    /// What the row says about the background service.
    enum Condition: Equatable {
        /// No answer yet: a spinner.
        case looking
        /// It answers and reports no problem: the accent check.
        case on
        /// It answered but cannot serve requests yet, with its reason.
        case starting(reason: String)
        /// It answers but reports a problem, in words.
        case troubled(problem: String)
        /// No usable answer: not installed, not running, or stuck.
        case notAnswering
    }

    private let condition: Condition
    /// `false` in the preview renderer: the spinner stands still.
    private let isLive: Bool

    @Environment(\.bastionAccent) private var accent
    /// Set once the row is on screen, so only a check that lands afterwards draws on.
    @State private var hasAppeared = false

    init(condition: Condition, isLive: Bool) {
        self.condition = condition
        self.isLive = isLive
    }

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 14) {
                icon
                    .id(iconKind)
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .typeScale(.body, weight: .medium)
                        .foregroundStyle(Color.bastionText)
                    Text(detail)
                        .typeScale(.caption)
                        .foregroundStyle(Color.bastionTextTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14)
            .animation(.easeInOut(duration: CheckMark.crossfadeDuration), value: iconKind)
            Hairline()
        }
        .frame(width: 460)
        .accessibilityElement(children: .combine)
        .onAppear { hasAppeared = true }
    }

    /// Which icon the condition has, so a change of the words alone does not crossfade it.
    private var iconKind: Int {
        switch condition {
        case .looking: 0
        case .on: 1
        case .starting, .troubled: 2
        case .notAnswering: 3
        }
    }

    @ViewBuilder private var icon: some View {
        switch condition {
        case .looking:
            iconCircle(Color.bastionSurfaceSelected) {
                SpinnerRing(size: 14, spins: isLive)
            }
        case .on:
            iconCircle(accent.fill.opacity(0.16)) {
                DrawnCheckMark(size: 14, color: accent.foreground, drawsOn: hasAppeared)
            }
        case .starting, .troubled:
            iconCircle(Color.bastionSurfaceSelected) {
                WarningMark()
            }
        case .notAnswering:
            iconCircle(Color.bastionSurfaceSelected) {
                LineIcon(.attention)
                    .sized()
                    .foregroundStyle(Color.bastionTextSecondary)
            }
        }
    }

    private func iconCircle(_ fill: Color, @ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(width: 28, height: 28)
            .background(fill, in: .circle)
            .accessibilityHidden(true)
    }

    private var title: String {
        switch condition {
        case .looking: "Looking for the background service…"
        case .on: "Protection is on"
        case .starting: "The background service is starting"
        case .troubled: "Protection needs attention"
        case .notAnswering: "The background service isn’t answering"
        }
    }

    private var detail: String {
        switch condition {
        case .looking: "This takes a moment."
        case .on: "The background service is running and answering."
        case .starting(let reason): reason
        case .troubled(let problem): problem
        case .notAnswering: "Run this in Terminal. Setup carries on here once it’s done."
        }
    }
}
