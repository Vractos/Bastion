import BastionCore
import BastionWording
import SwiftUI

/// The idle Now screen: pick a duration, lists and sites, and strictness, then start.
struct StartSessionView: View {
    /// A preset length or the user's own.
    private enum DurationChoice: Hashable {
        case preset(seconds: Double)
        case custom
    }

    let lists: [BlockList]
    let cooldowns: Cooldowns

    @Environment(AppModel.self) private var model
    @State private var durationChoice = DurationChoice.preset(seconds: SessionPresets.defaultDuration)
    @State private var customMinutes = 45
    @State private var selectedListIDs: Set<UUID>
    /// The session's sites of its own, in the order they were added.
    @State private var addedRules: [DomainRule]
    /// The site being typed in the picker; Start adds it.
    @State private var siteEntry: SiteEntry
    @State private var strictness = SessionStrictness.normal

    /// - Parameters:
    ///   - initiallyChosen: the lists chosen when the view first appears. None in the app;
    ///     the preview renderer draws the screen with some chosen.
    ///   - initiallyAddedRules: the same for the sites of its own.
    ///   - initialSiteText: the same for a site being typed; `nil` leaves the field closed.
    init(
        lists: [BlockList], cooldowns: Cooldowns, initiallyChosen: Set<UUID> = [],
        initiallyAddedRules: [DomainRule] = [], initialSiteText: String? = nil
    ) {
        self.lists = lists
        self.cooldowns = cooldowns
        _selectedListIDs = State(initialValue: initiallyChosen)
        _addedRules = State(initialValue: initiallyAddedRules)
        _siteEntry = State(initialValue: SiteEntry(text: initialSiteText))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            durationGroup
            listsGroup
            strictnessGroup
            startRow
        }
    }

    // MARK: - Duration

    private var durationGroup: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel("Focus session")
                CountdownNumeral(seconds: duration, size: 88, lineHeight: 92)
            }
            GlassSegmentedPicker("Duration", options: durationOptions, selection: $durationChoice)
            if durationChoice == .custom {
                Stepper(
                    CountText.text(customMinutes, one: "minute", other: "minutes"),
                    value: $customMinutes, in: customMinutesRange, step: 5
                )
                    .fixedSize()
            }
        }
    }

    private var duration: Double {
        switch durationChoice {
        case .preset(let seconds): seconds
        case .custom: Double(customMinutes) * 60
        }
    }

    private var durationOptions: [GlassSegmentedPicker<DurationChoice>.Option] {
        SessionPresets.durations.map { .init(value: .preset(seconds: $0), title: DurationText.label(forDuration: $0)) }
            + [.init(value: .custom, title: "Custom…")]
    }

    private var customMinutesRange: ClosedRange<Int> {
        Int(PolicyLimits.sessionDuration.lowerBound / 60)...Int(PolicyLimits.sessionDuration.upperBound / 60)
    }

    // MARK: - Lists and sites

    private var listsGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupLabel("Block during this session")
            ListsAndSitesPicker(
                lists: lists, listIDs: $selectedListIDs, rules: $addedRules, caption: selectionSummary,
                entry: $siteEntry
            )
        }
    }

    /// The chosen lists that still exist.
    ///
    /// Gotcha: `selectedListIDs` keeps the identifier of a list that was deleted while it was
    /// chosen. Counting those, Start would be enabled with nothing real chosen and the
    /// daemon would refuse the session.
    private var chosenListIDs: Set<UUID> {
        selectedListIDs.intersection(lists.map(\.id))
    }

    private var selectionSummary: String {
        SelectionText.session(lists: lists.chosen(selectedListIDs), extraRules: addedRules)
    }

    /// Counts the site being typed, which Start adds.
    private var hasSomethingToBlock: Bool {
        let rules = siteEntry.rules(addingTo: addedRules, chosenLists: lists.chosen(selectedListIDs))
        return !NamedSelection.choosesNothing(listIDs: chosenListIDs, rules: rules)
    }

    // MARK: - Strictness

    private var strictnessGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupLabel("Strictness")
            GlassSegmentedPicker("Strictness", options: strictnessOptions, selection: $strictness, optionWidth: 92)
            Text(strictnessExplanation)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
        }
    }

    private var strictnessOptions: [GlassSegmentedPicker<SessionStrictness>.Option] {
        [
            .init(value: .normal, title: "Normal"),
            .init(value: .locked, title: "Locked", icon: .smallPadlock),
        ]
    }

    private var strictnessExplanation: String {
        switch strictness {
        case .locked:
            return "Cannot be ended until the timer runs out."
        case .normal:
            return CooldownText.normalSessionNote(endEarlyWait: cooldowns.endEarlyWait)
        }
    }

    // MARK: - Start

    private var startRow: some View {
        HStack(spacing: 16) {
            Button(action: start) {
                Text(strictness == .locked ? "Start locked session" : "Start session")
                    // Gotcha: the system's largest glass button is 36 pt high with 18 pt
                    // beside its label; this one is 40 pt with 22 pt.
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2)
            }
            .primaryGlassButton()
            .disabled(!hasSomethingToBlock)
            // Redrawn each minute so the end time stays true while the screen sits open.
            TimelineView(.everyMinute) { context in
                Text("Ends at \(context.date.addingTimeInterval(duration).clockTime())")
                    .typeScale(.body)
                    .foregroundStyle(Color.bastionTextTertiary)
            }
        }
        .padding(.top, 8)
    }

    /// Gotcha: a typed site is added first, and text that cannot be added stops the start.
    /// A locked session could not be given the site afterwards.
    private func start() {
        guard siteEntry.commit(into: &addedRules, chosenLists: lists.chosen(selectedListIDs)) else {
            return
        }
        let request = DaemonRequest.startSessionWithSites(
            listIDs: chosenListIDs, rules: addedRules, duration: duration, strictness: strictness
        )
        Task { await model.perform(request) }
    }
}
