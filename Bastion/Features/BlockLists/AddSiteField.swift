import BastionCore
import BastionWording
import SwiftUI

/// The field that adds a site to the open list, with the line under it that says what
/// adding and removing cost.
struct AddSiteField: View {
    let location: RuleLocation
    let looseningCooldown: Double

    @Environment(AppModel.self) private var model
    @State private var site = ""
    @State private var siteIsInvalid = false
    /// `true` while the daemon has not yet answered an add, so Return twice sends it once.
    @State private var isAdding = false
    @FocusState private var fieldIsFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                field
                addButton
            }
            Text(siteIsInvalid ? AddSiteField.invalidSiteText : helper)
                .typeScale(.caption)
                .foregroundStyle(siteIsInvalid ? Color.bastionText : Color.bastionTextTertiary)
        }
    }

    private var field: some View {
        TextField(
            "Site",
            text: $site,
            prompt: Text("Add a site, e.g. example.com").foregroundStyle(Color.bastionTextTertiary)
        )
        .labelsHidden()
        .boxedField()
        .focused($fieldIsFocused)
        // Gotcha: the plain text field is only as large as its line of text; the box
        // around it is padding, so a click there has to hand the focus over.
        .contentShape(.rect(cornerRadius: 8))
        .onTapGesture { fieldIsFocused = true }
        .onSubmit(add)
        .onChange(of: site) { siteIsInvalid = false }
    }

    /// A flat pill: this is not the screen's primary action and not glass.
    private var addButton: some View {
        Button(action: add) {
            Text("Add")
                .typeScale(.body, weight: .medium)
                .foregroundStyle(Color.bastionText)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Color.bastionSurfaceSelected, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }

    private var helper: String {
        CooldownText.addSiteHelp(looseningCooldown: looseningCooldown)
    }

    private static let invalidSiteText = "That is not a site address."

    private func add() {
        guard !isAdding, !site.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        guard let domain = Domain(userInput: site) else {
            siteIsInvalid = true
            // The text under the field changes without the focus moving, so VoiceOver
            // would say nothing by itself.
            AccessibilityNotification.Announcement(AddSiteField.invalidSiteText).post()
            return
        }
        let rule = DomainRule(domain: domain, scope: .includingSubdomains)
        let submitted = site
        isAdding = true
        Task {
            let wasAdded = await model.perform(.submit(change: .addRule(rule: rule, to: location)))
            isAdding = false
            // Gotcha: emptied only once the site is on the list, so a failed add leaves it
            // there to try again. And only if it is still what was sent: the daemon takes a
            // moment, and the person may have typed on.
            if wasAdded, site == submitted {
                site = ""
            }
        }
    }
}
