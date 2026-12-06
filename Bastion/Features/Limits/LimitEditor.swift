import BastionCore
import BastionWording
import SwiftUI

/// The sheet that creates or edits a daily limit: its name, the lists and sites it covers,
/// and its allowance, minutes a day or a number of opens a day. It says before saving
/// whether the edit applies at once or has to wait, and offers the deletion.
struct LimitEditor: View {
    /// A preset number or the user's own, for the controls that offer "Custom…".
    private enum PresetChoice: Hashable {
        case preset(Int)
        case custom
    }

    private enum Field {
        case name
        case minutes
        case opensCount
        case minutesEach
    }

    let subject: EditorSubject<DailyLimit>
    let lists: [BlockList]
    /// Every limit there is, to say when an opens limit shares sites with another.
    let limits: [DailyLimit]
    let looseningCooldown: Double

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LimitDraft
    /// Each `true` once "Custom…" was chosen, and from the start for a limit whose value is
    /// none of the presets.
    @State private var usesCustomMinutes: Bool
    @State private var usesCustomCount: Bool
    @State private var usesCustomMinutesEach: Bool
    @State private var submission = ChangeSubmission()
    /// The site being typed in the picker; Create and Save add it. While it is typed, Return
    /// and Esc are the field's, not the sheet's.
    @State private var siteEntry = SiteEntry()
    @FocusState private var focusedField: Field?

    /// - Parameter initialDraft: the form as it starts, instead of the subject's own. `nil` in
    ///   the app; the preview renderer draws the sheet part way through an edit.
    init(
        subject: EditorSubject<DailyLimit>, lists: [BlockList], limits: [DailyLimit], looseningCooldown: Double,
        initialDraft: LimitDraft? = nil
    ) {
        self.subject = subject
        self.lists = lists
        self.limits = limits
        self.looseningCooldown = looseningCooldown
        let draft = initialDraft ?? subject.item.map { LimitDraft($0.definition) } ?? LimitDraft()
        _draft = State(initialValue: draft)
        _usesCustomMinutes = State(initialValue: !LimitPresets.minutes.contains(draft.minutes))
        _usesCustomCount = State(initialValue: !OpensPresets.counts.contains(draft.opensCount))
        _usesCustomMinutesEach = State(initialValue: !OpensPresets.minutesEach.contains(draft.minutesEach))
    }

    var body: some View {
        EditorSheet(
            title: subject.item == nil ? "New limit" : "Edit limit",
            failure: submission.failure,
            note: note,
            deletion: subject.item.map { ("Delete limit", deletionHelp(for: $0)) },
            canSave: canSave,
            suspendsShortcuts: siteEntry.isTyping,
            delete: deleteLimit,
            save: save
        ) {
            nameField
            coverage
            allowance
            switch draft.allowanceKind {
            case .timePerDay:
                minutes
            case .opens:
                opens
            }
        }
        .onChange(of: draft) { submission.failure = nil }
        .onAppear { focusedField = subject.item == nil ? .name : nil }
    }

    // MARK: - Fields

    private var nameField: some View {
        EditorGroup("Name") {
            TextField("Name", text: $draft.name, prompt: Text("YouTube").foregroundStyle(Color.bastionTextTertiary))
                .labelsHidden()
                .boxedField()
                .focused($focusedField, equals: .name)
        }
    }

    /// The lists and the sites of its own the limit covers, all sharing the one allowance.
    private var coverage: some View {
        EditorGroup("Applies to") {
            ListsAndSitesPicker(
                lists: lists, listIDs: $draft.listIDs, rules: $draft.rules, caption: coverageCaption,
                entry: $siteEntry
            )
        }
    }

    private var allowance: some View {
        EditorGroup("Allowance") {
            GlassSegmentedPicker(
                "Allowance",
                options: [
                    .init(value: LimitDraft.AllowanceKind.timePerDay, title: "Time a day"),
                    .init(value: .opens, title: "Opens a day"),
                ],
                selection: $draft.allowanceKind,
                optionWidth: 112
            )
        }
    }

    // MARK: Time a day

    private var minutes: some View {
        EditorGroup("Minutes a day") {
            GlassSegmentedPicker(
                "Minutes a day",
                options: minutesOptions,
                selection: choice(of: \.minutes, usesCustom: $usesCustomMinutes)
            )
            if usesCustomMinutes {
                // Gotcha: the steps are `LimitMinutesStep`, not the stepper's own arithmetic,
                // which leaves the fives for good once it has touched the lower end (1, 6, 11…).
                customNumber(
                    "Minutes a day", value: \.minutes, digits: 4, prompt: "30", field: .minutes,
                    unit: CountText.form(draft.minutes, one: "minute", other: "minutes")
                ) {
                    Stepper(
                        "Minutes a day",
                        onIncrement: { draft.minutes = LimitMinutesStep.up(from: draft.minutes) },
                        onDecrement: { draft.minutes = LimitMinutesStep.down(from: draft.minutes) }
                    )
                }
            }
            explainer(LimitText.explainer(of: draftToSave.definition(keeping: lists)))
        }
    }

    private var minutesOptions: [GlassSegmentedPicker<PresetChoice>.Option] {
        LimitPresets.minutes.map {
            .init(value: .preset($0), title: DurationText.label(forDuration: Double($0) * 60))
        } + [.init(value: .custom, title: "Custom…")]
    }

    // MARK: Opens a day

    /// Gotcha: with the usual inset of 14 the opens a day and the minutes each are 457 pt
    /// side by side, wider than the sheet's 424, and both "Custom…" were cut short.
    private static let sharedRowInset: CGFloat = 10

    private var opens: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .top, spacing: 28) {
                opensCount
                minutesEach
            }
            gap
        }
    }

    private var opensCount: some View {
        EditorGroup("Opens a day") {
            GlassSegmentedPicker(
                "Opens a day",
                options: presetOptions(OpensPresets.counts),
                selection: choice(of: \.opensCount, usesCustom: $usesCustomCount),
                optionInset: Self.sharedRowInset
            )
            if usesCustomCount {
                customNumber(
                    "Opens a day", value: \.opensCount, digits: 2, prompt: "5", field: .opensCount,
                    unit: CountText.form(draft.opensCount, one: "open", other: "opens")
                ) {
                    Stepper("Opens a day", value: $draft.opensCount, in: PolicyLimits.opensPerDay, step: 1)
                }
            }
        }
    }

    private var minutesEach: some View {
        EditorGroup("Minutes each") {
            GlassSegmentedPicker(
                "Minutes each",
                options: presetOptions(OpensPresets.minutesEach),
                selection: choice(of: \.minutesEach, usesCustom: $usesCustomMinutesEach),
                optionInset: Self.sharedRowInset
            )
            if usesCustomMinutesEach {
                customNumber(
                    "Minutes each", value: \.minutesEach, digits: 3, prompt: "20", field: .minutesEach,
                    unit: CountText.form(draft.minutesEach, one: "minute", other: "minutes")
                ) {
                    Stepper(
                        "Minutes each",
                        onIncrement: {
                            draft.minutesEach = LimitMinutesStep.up(
                                from: draft.minutesEach, within: PolicyLimits.openMinutes
                            )
                        },
                        onDecrement: {
                            draft.minutesEach = LimitMinutesStep.down(
                                from: draft.minutesEach, within: PolicyLimits.openMinutes
                            )
                        }
                    )
                }
            }
        }
    }

    /// The gap offers its presets only. A limit saved with another gap shows none of them
    /// chosen, and keeps its gap until one is.
    private var gap: some View {
        EditorGroup("Gap between opens") {
            GlassSegmentedPicker(
                "Gap between opens",
                options: OpensPresets.gaps.map {
                    .init(value: $0, title: DurationText.label(forDuration: Double($0) * 60))
                },
                selection: $draft.gapMinutes
            )
            explainer(LimitText.explainer(of: draftToSave.definition(keeping: lists)))
            if let overlapWarning {
                // Never the error colour: the limit can be saved like this.
                Text(overlapWarning)
                    .typeScale(.caption, weight: .medium)
                    .foregroundStyle(Color.bastionTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The presets as bare numbers, then "Custom…".
    private func presetOptions(_ presets: [Int]) -> [GlassSegmentedPicker<PresetChoice>.Option] {
        presets.map { .init(value: .preset($0), title: String($0)) } + [.init(value: .custom, title: "Custom…")]
    }

    // MARK: Shared parts

    private func explainer(_ text: String) -> some View {
        Text(text)
            .typeScale(.caption)
            .foregroundStyle(Color.bastionTextTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Any number: typed, or stepped with `stepper`.
    private func customNumber(
        _ title: String, value: WritableKeyPath<LimitDraft, Int>, digits: Int, prompt: String, field: Field,
        unit: String, @ViewBuilder stepper: () -> some View
    ) -> some View {
        HStack(spacing: 10) {
            TextField(
                title, text: typed(value, digits: digits), prompt: Text(prompt).foregroundStyle(Color.bastionTextTertiary)
            )
                .labelsHidden()
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .boxedField()
                .frame(width: 64)
                .focused($focusedField, equals: field)
                .contentShape(.rect(cornerRadius: 8))
                .onTapGesture { focusedField = field }
            Text(unit)
                .typeScale(.body)
                .foregroundStyle(Color.bastionTextSecondary)
            stepper()
                .labelsHidden()
        }
    }

    /// A number as text for its field. An empty field is 0, which the draft reports as out
    /// of range like any other number the daemon would refuse.
    ///
    /// Gotcha: nothing is clamped while typing. Pulling a half-typed number into the range
    /// would change the digits under the cursor; the line under the fields says what is
    /// wrong instead, and the button stays disabled. `digits` keeps the number an `Int`
    /// (four are enough for a whole day, 1440 minutes).
    private func typed(_ value: WritableKeyPath<LimitDraft, Int>, digits: Int) -> Binding<String> {
        Binding(
            get: { draft[keyPath: value] == 0 ? "" : String(draft[keyPath: value]) },
            set: { text in draft[keyPath: value] = Int(text.filter(\.isWholeNumber).prefix(digits)) ?? 0 }
        )
    }

    /// The picker's choice for one of the draft's numbers: a preset, or "Custom…" once chosen.
    private func choice(
        of value: WritableKeyPath<LimitDraft, Int>, usesCustom: Binding<Bool>
    ) -> Binding<PresetChoice> {
        Binding(
            get: { usesCustom.wrappedValue ? .custom : .preset(draft[keyPath: value]) },
            set: { choice in
                switch choice {
                case .preset(let number):
                    usesCustom.wrappedValue = false
                    draft[keyPath: value] = number
                case .custom:
                    usesCustom.wrappedValue = true
                }
            }
        )
    }

    // MARK: - What saving will do

    /// The draft with the site being typed, as Create or Save would send it.
    private var draftToSave: LimitDraft {
        var draft = draft
        draft.rules = siteEntry.rules(addingTo: draft.rules, chosenLists: lists.chosen(draft.listIDs))
        return draft
    }

    /// What the chosen lists and sites add up to, the lists in the user's order.
    private var coverageCaption: String {
        SelectionText.limitSubject(lists: lists.chosen(draft.listIDs), extraRules: draft.rules)
    }

    /// That the limit as it would be saved shares sites with another opens limit, or `nil`.
    private var overlapWarning: String? {
        let edited = DailyLimit(id: subject.item?.id ?? UUID(), definition: draftToSave.definition(keeping: lists))
        return OpensOverlap.of(edited, among: limits, lists: lists).map { LimitText.overlap($0) }
    }

    /// Gotcha: whether an edit has to wait, and why, is `LimitDefinition.loosening(from:)`,
    /// the function the daemon decides by. The wording is `CooldownText.limitEditNote`.
    private var note: String {
        let draft = draftToSave
        if let problem = draft.problem(keeping: lists) {
            return problem
        }
        guard let existing = subject.item?.definition else {
            return "It counts from the moment it is created. Limits reset at midnight."
        }
        let definition = draft.definition(keeping: lists)
        if definition == existing {
            return "Nothing changed yet."
        }
        return CooldownText.limitEditNote(
            loosening: definition.loosening(from: existing), looseningCooldown: looseningCooldown
        )
    }

    private var canSave: Bool {
        let draft = draftToSave
        return draft.problem(keeping: lists) == nil && draft.definition(keeping: lists) != subject.item?.definition
    }

    // MARK: - Buttons

    /// A limit that covers no site is deleted at once, like any change that is no loosening.
    private func deletionHelp(for limit: DailyLimit) -> String {
        DurationText.deletionHelp(isInstant: limit.definition.blocksNothing(in: lists), cooldown: looseningCooldown)
    }

    private func deleteLimit() {
        if let existing = subject.item {
            send(.deleteLimit(limitID: existing.id))
        }
    }

    /// A typed site is added first; text that cannot be added keeps the sheet open.
    private func save() {
        guard siteEntry.commit(into: &draft.rules, chosenLists: lists.chosen(draft.listIDs)) else {
            return
        }
        let definition = draft.definition(keeping: lists)
        if let existing = subject.item {
            send(.updateLimit(limitID: existing.id, definition: definition))
        } else {
            send(.addLimit(definition: definition))
        }
    }

    private func send(_ change: Change) {
        submission.send(change, with: model, then: dismiss)
    }
}
