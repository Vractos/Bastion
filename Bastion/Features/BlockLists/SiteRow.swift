import BastionCore
import BastionWording
import SwiftUI

/// One site of the open list: its name, what the rule covers, and the way to remove it. A
/// site whose removal is waiting out the cooldown says when it goes, and can be kept.
struct SiteRow: View {
    let rule: DomainRule
    let pendingRemoval: PendingChangeStatus?
    /// The last row also closes the list with a hairline under it.
    let isLast: Bool
    let remove: () -> Void
    let keep: (PendingChangeStatus) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(rule.domain.name)
                .typeScale(.body, weight: .medium)
                .foregroundStyle(pendingRemoval == nil ? Color.bastionText : Color.bastionTextSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            status
                .frame(width: 150, alignment: .leading)
            action
                .buttonStyle(.plain)
                .frame(width: 52, alignment: .trailing)
        }
        .frame(height: 40)
        .overlay(alignment: .top) { Hairline() }
        .overlay(alignment: .bottom) {
            if isLast {
                Hairline()
            }
        }
    }

    @ViewBuilder private var status: some View {
        if let pendingRemoval {
            PendingWaitLabel { now in PendingText.siteRemoval(pendingRemoval, in: WordingContext(now: now)) }
        } else {
            Text(scopeText)
                .typeScale(.caption)
                .foregroundStyle(Color.bastionTextSecondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder private var action: some View {
        if let pendingRemoval {
            Button { keep(pendingRemoval) } label: {
                RowActionLabel("Keep", isProminent: true)
            }
            // Every row has the same button, so the label says which site it is about.
            .accessibilityLabel("Keep \(rule.domain.name)")
        } else {
            Button(action: remove) {
                RowActionLabel("Remove", isProminent: false)
            }
            .accessibilityLabel("Remove \(rule.domain.name)")
        }
    }

    /// There is no request that changes the scope of an existing rule, so this is text only.
    private var scopeText: String {
        switch rule.scope {
        case .includingSubdomains: "Includes subdomains"
        case .domainOnly: "This domain only"
        }
    }
}
