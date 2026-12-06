import BastionCore
import BastionWording
import SwiftUI

/// Chooses what something blocks: any number of lists, plus sites of its own typed in place.
/// Used for a focus session, a schedule and a limit; the caller says what the caption under the
/// chips reads while no site is being typed.
///
/// A typed site stays the picker's own: it is never added to a list. Each one is built with
/// subdomains; the sites already there are never parsed again, so they keep their scope.
struct ListsAndSitesPicker: View {
    let lists: [BlockList]
    @Binding var listIDs: Set<UUID>
    @Binding var rules: [DomainRule]
    /// What the line under the chips says while no site is being typed.
    let caption: String
    /// The site being typed. The screen's own, so its button counts the site and adds it
    /// (`SiteEntry`), and a sheet can let Return and Esc reach the field (`EditorSheet`'s
    /// `suspendsShortcuts`).
    @Binding var entry: SiteEntry

    @FocusState private var fieldIsFocused: Bool

    var body: some View {
        // Worked out once for every chip and the caption, not once per list.
        let chosenIDs = listIDs
        VStack(alignment: .leading, spacing: 10) {
            // Wraps: the daemon allows up to `PolicyLimits.maximumLists`, and a plain row
            // ran out of width after a few names.
            WrappingRow(spacing: 8) {
                ForEach(lists) { list in
                    ListChip(list: list, isChosen: chosenIDs.contains(list.id)) {
                        listIDs.toggle(list.id)
                    }
                }
                ForEach(rules, id: \.self) { rule in
                    SiteChip(rule: rule) {
                        rules.removeAll { $0 == rule }
                    }
                }
                AddSiteChip(
                    text: $entry.text, isTyping: entry.isTyping, isFocused: $fieldIsFocused,
                    open: { entry.open() }, submit: add, cancel: cancel
                )
            }
            captionLine(chosenIDs: chosenIDs)
        }
        .onChange(of: entry.rejections, announceRejection)
    }

    // MARK: - Caption

    /// One line, worked out each time: the caller's caption, or what Return would do with
    /// the text typed so far.
    @ViewBuilder private func captionLine(chosenIDs: Set<UUID>) -> some View {
        if entry.isTyping {
            switch entry.outcome(chosenLists: lists.chosen(chosenIDs), added: rules) {
            case .invalid where entry.isRejected:
                Text(ListsAndSitesPicker.invalidSiteText)
                    .typeScale(.caption)
                    .foregroundStyle(Color.bastionText)
            case .covered(let coverage, let domain):
                // Never the error colour: the site is blocked already, nothing went wrong.
                Text(SelectionText.coverage(coverage, domain: domain.name) ?? "")
                    .typeScale(.caption, weight: .medium)
                    .foregroundStyle(Color.bastionTextSecondary)
            case .empty, .invalid, .new, .atCap:
                quietCaption(SiteEntry.isFull(rules) ? SelectionText.atSiteCap : SelectionText.typing(entry.text))
            }
        } else {
            quietCaption(caption)
        }
    }

    private func quietCaption(_ text: String) -> some View {
        Text(text)
            .typeScale(.caption)
            .foregroundStyle(Color.bastionTextTertiary)
    }

    // MARK: - Typing

    private static let invalidSiteText = "That is not a site address."

    /// Return.
    private func add() {
        entry.submit(into: &rules, chosenLists: lists.chosen(listIDs))
    }

    /// Esc: the text goes and the field closes back into "+ Site".
    private func cancel() {
        entry.cancel()
        fieldIsFocused = false
    }

    /// Return, or the screen's button, refused the text: the focus goes back to it.
    ///
    /// Announced because the caption changes without the focus moving, so VoiceOver would say
    /// nothing by itself.
    private func announceRejection() {
        fieldIsFocused = true
        switch entry.outcome(chosenLists: lists.chosen(listIDs), added: rules) {
        case .invalid:
            AccessibilityNotification.Announcement(ListsAndSitesPicker.invalidSiteText).post()
        case .atCap:
            AccessibilityNotification.Announcement(SelectionText.atSiteCap).post()
        case .empty, .new, .covered:
            break
        }
    }
}
