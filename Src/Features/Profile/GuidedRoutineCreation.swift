// -------------------------------------------------------------------------------------------------
// @file       GuidedRoutineCreation.swift
// @brief      Guided creation of a user's own reusable Day or Week routine
// @details    Keeps unfinished writing in setup state, uses checked template storage, and makes
//             application a separate explicit action after the template has been saved
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Guided routine draft
///
/// @section    Purpose
///     Retain a personal routine draft without publishing it to the template library or live plans
///
struct GuidedRoutineDraft: Codable, Equatable
{
    ///
    /// Stage for GuidedRoutineDraft
    ///
    /// @section    Purpose
    ///     Separate choosing a scope, editing items, reviewing, and the saved-template outcome
    ///
    enum Stage: String, Codable { case beginning, editing, review, saved }
    var stage: Stage = .beginning
    var kind: PlanningRoutineTemplate.Kind = .week
    var name = ""
    var template: PlanningRoutineTemplate?
    var publishedTemplate: PlanningRoutineTemplate?
    var shape: RoutineShape?

    ///
    /// @fcn        GuidedRoutineDraft.shapedWeek(calendar:)
    /// @brief      Resolve shaped week for GuidedRoutineDraft
    /// @details    Sets `draft`, `draft.name` and `draft.shape` before returning
    ///
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Self) shaped week
    ///
    static func shapedWeek(calendar: Calendar) -> Self
    {
        var draft = Self()
        draft.name = "A week for me"
        draft.shape = RoutineShape(calendar: calendar)
        return draft
    }


    ///
    /// @fcn        GuidedRoutineDraft.begin(on:calendar:)
    /// @brief      Create empty reusable content for the chosen scope without copying an example
    ///             Week
    /// @details    Uses `DatedPlanningWeek.make` and `PlanningRoutineTemplate.capture`
    ///
    /// @param[in]  date      Reference day for relative schedule values
    /// @param[in]  calendar  Planning calendar supplying Week boundaries and timezone
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     The routine name or captured calendar mapping is invalid
    ///
    mutating func begin(on date: Date, calendar: Calendar) throws
    {
        let week = DatedPlanningWeek.make(for: date, calendar: calendar)
        template = try PlanningRoutineTemplate.capture(name: name, week: week,
            day: kind == .day ? date : nil, calendar: calendar)
        stage = .editing
    }


    ///
    /// @fcn        GuidedRoutineDraft.anchor(for:in:)
    /// @brief      Resolve each editable weekday's source day so times shift correctly when applied
    /// @details    Uses `PlanningDate.date`, `template.weekdays.first` and `PlanningDate.days`
    ///
    /// @param[in]  listID    List ID (Int)
    /// @param[in]  template  Template (PlanningRoutineTemplate)
    ///
    /// @return     (Date) Mapped local day, falling back to the template anchor for unmapped Lists
    ///
    static func anchor(for listID: Int, in template: PlanningRoutineTemplate) -> Date
    {
        let anchor = PlanningDate.date(template.anchorKey, calendar: template.calendar) ?? .now
        guard template.kind == .week,
              let weekday = template.weekdays.first(where: { $0.value == listID })?.key
        else { return anchor }
        return PlanningDate.days(in: template.anchorKey, calendar: template.calendar).first {
            template.calendar.component(.weekday, from: $0) == weekday
        } ?? anchor
    }


    ///
    /// @fcn        GuidedRoutineDraft.canPublish(_:)
    /// @brief      Require a named, structurally valid routine with at least one valid scheduled
    ///             item
    /// @details    Uses `template.collection.lists.flatMap`, `CardScheduleRules.isValid` and
    ///             `PlanningRoutineStore.validate`
    ///
    /// @param[in]  template  Template (PlanningRoutineTemplate)
    ///
    /// @return     (Bool) True when the draft can be saved as a reusable template
    ///
    static func canPublish(_ template: PlanningRoutineTemplate) -> Bool
    {
        guard template.itemCount > 0,
              template.collection.lists.flatMap(\.cards).allSatisfy({
                  CardScheduleRules.isValid($0, calendar: template.calendar)
              }) else { return false }
        return (try? PlanningRoutineStore.validate(
            PlanningRoutineLibrary(templates: [template], defaultWeekID: nil))) != nil
    }


    ///
    /// @fcn        GuidedRoutineDraft.publish(to:)
    /// @brief      Merge only this routine into the latest library and reject conflicting saved
    ///             edits
    /// @details    Uses `Self.canPublish`, `PlanningRoutineStore.load` and
    ///             `library.templates.firstIndex`
    ///
    /// @param[in]  defaults  Preference domain containing the template library
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Invalid draft, conflicting edits, or checked persistence failures
    ///
    mutating func publish(to defaults: UserDefaults = .standard) throws
    {
        guard let template, Self.canPublish(template) else
        { throw CocoaError(.validationMissingMandatoryProperty) }
        let baseline = try PlanningRoutineStore.load(from: defaults)
        var library = baseline
        if let index = library.templates.firstIndex(where: { $0.id == template.id })
        {
            guard library.templates[index] == publishedTemplate
                || library.templates[index] == template
            else { throw CocoaError(.fileWriteFileExists) }
            library.templates[index] = template
        }
        else { library.templates.append(template) }
        try PlanningRoutineStore.save(library, baseline: baseline, to: defaults)
        publishedTemplate = template
        stage = .saved
    }
}


extension Binding where Value == RoutineShape?
{
    ///
    /// @fcn        Binding.routineQuestions
    /// @brief      SwiftUI can still read the outgoing form after accepting a draft clears its
    ///             answers. Give those reads a snapshot and ignore late edits once review has taken
    ///             over
    /// @details    Requires a value from `wrappedValue` before continuing
    ///
    /// @return     (Binding<RoutineShape>?) routine questions when available
    ///
    var routineQuestions: Binding<RoutineShape>?
    {
        guard let snapshot = wrappedValue else { return nil }
        return Binding<RoutineShape>(
            get: { self.wrappedValue ?? snapshot },
            set: { answers in
                guard self.wrappedValue != nil else { return }
                self.wrappedValue = answers
            })
    }
}


///
/// Guided routine creation view
///
/// @section    Purpose
///     Guide a small personal routine from an empty draft to a saved, reusable template
///
struct GuidedRoutineCreationView: View
{
    let profile: LocalProfile?
    @Environment(\.colorScheme) private var scheme
    let initial: GuidedRoutineDraft
    let calendar: Calendar
    let examples: [PlanningRoutineTemplate]
    let onDraft: (GuidedRoutineDraft) -> Bool
    let onSaved: (GuidedRoutineDraft) -> Bool
    let onApply: (PlanningRoutineTemplate) -> Void
    let onDiscard: () -> Bool
    var defaults: UserDefaults = .standard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft: GuidedRoutineDraft
    @State private var editing: PlanningRoutineTemplate?
    @State private var showsExamples = false
    @State private var confirmsDiscard = false
    @State private var needsSetupSaveRetry = false
    @State private var message: String?
    @StateObject private var saves = TextEditSaveScheduler()
    @FocusState private var nameFocused: Bool

    ///
    /// @fcn        GuidedRoutineCreationView.init(initial:calendar:examples:onDraft:onSaved:onApply:onDiscard:defaults:profile:)
    /// @brief      Resume the draft with explicit callbacks for saving and application
    /// @details    Sets `profile`, `initial`, `calendar` and `examples` during construction
    ///
    /// @param[in]  initial    Initial (GuidedRoutineDraft)
    /// @param[in]  calendar   Calendar used for local date calculations
    /// @param[in]  examples   Examples ([PlanningRoutineTemplate])
    /// @param[in]  onDraft    Callback for on draft
    /// @param[in]  onSaved    Callback for on saved
    /// @param[in]  onApply    Callback for on apply
    /// @param[in]  onDiscard  Callback for on discard
    /// @param[in]  defaults   Preference store to read or update
    /// @param[in]  profile    Profile (LocalProfile?)
    ///
    /// @return     (GuidedRoutineCreationView) Initialized instance
    ///
    init(initial: GuidedRoutineDraft, calendar: Calendar, examples: [PlanningRoutineTemplate],
         onDraft: @escaping (GuidedRoutineDraft) -> Bool,
         onSaved: @escaping (GuidedRoutineDraft) -> Bool,
         onApply: @escaping (PlanningRoutineTemplate) -> Void,
         onDiscard: @escaping () -> Bool, defaults: UserDefaults = .standard, profile: LocalProfile? = nil)
    {
        self.profile = profile
        self.initial = initial
        self.calendar = calendar
        self.examples = examples
        self.onDraft = onDraft
        self.onSaved = onSaved
        self.onApply = onApply
        self.onDiscard = onDiscard
        self.defaults = defaults
        _draft = State(initialValue: initial)
    }


    ///
    /// @fcn        GuidedRoutineCreationView.retain
    /// @brief      Save the current draft before accepting an explicit navigation boundary
    /// @details    Uses `saves.flush` and `saves.cancel`
    ///
    /// @return     (Bool) True after pending writing and the current draft are retained
    ///
    private func retain() -> Bool
    {
        guard saves.flush(), (needsSetupSaveRetry ? onSaved(draft) : onDraft(draft)) else
        {
            message = "Your draft could not be saved. Keep this screen open and retry"
            return false
        }
        needsSetupSaveRetry = false
        saves.cancel()
        return true
    }


    ///
    /// @fcn        GuidedRoutineCreationView.begin
    /// @brief      Prepare the user's empty Day or Week before opening the shared item editor
    /// @details    Uses `draft.begin`
    ///
    /// @return     (Void) No return value
    ///
    private func begin()
    {
        do
        {
            try draft.begin(on: .now, calendar: calendar)
            if retain() { editing = draft.template }
        }
        catch { message = "Give your routine a name, then try again" }
    }


    ///
    /// @fcn        GuidedRoutineCreationView.publish
    /// @brief      Save only the reusable routine; leave applying it to a separate action
    /// @details    Requires `retain()` before continuing
    ///
    /// @return     (Void) No return value
    ///
    private func publish()
    {
        guard retain() else { return }
        do
        {
            try draft.publish(to: defaults)
            saves.cancel()
            if !onSaved(draft)
            {
                needsSetupSaveRetry = true
                message = "Your template is saved in Library. Setup progress needs another save"
            }
        }
        catch
        {
            message = """
            Your template could not be saved. Check its items or retry; your draft remains
            """
        }
    }


    ///
    /// @fcn        GuidedRoutineCreationView.acceptShape
    /// @brief      Handle accept shape for GuidedRoutineCreationView
    /// @details    Uses `shape.makeTemplate` and `saves.flush`
    ///
    /// @return     (Void) No return value
    ///
    private func acceptShape()
    {
        guard let shape = draft.shape, draft.stage == .beginning, draft.template == nil else { return }
        do
        {
            let template = try shape.makeTemplate(name: draft.name, date: .now, calendar: calendar)
            var proposed = draft
            proposed.template = template
            proposed.name = template.name
            proposed.shape = nil
            proposed.stage = .review
            guard saves.flush(), onDraft(proposed) else
            {
                message = "Your draft could not be saved. Your answers are still here. Please retry"
                return
            }
            message = nil
            draft = proposed
        }
        catch
        {
            message = "Your week could not be prepared. Check the days and times and try again. Your answers are still here"
        }
    }


    ///
    /// @fcn        GuidedRoutineCreationView.body
    /// @brief      Build the guided routine creation view interface
    /// @details    Includes “Start small. Your routine can grow with you”, “Choose your scope” and
    ///             “Start with” in the rendered content
    ///
    /// @return     (some View) guided routine creation view content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                if let shape = $draft.shape.routineQuestions
                {
                    RoutineShapeQuestions(shape: shape, name: $draft.name, profile: profile,
                                          calendar: calendar, accept: acceptShape)
                }
                else
                {
                    Section
                    {
                        Text("Start small. Your routine can grow with you").font(.title2.bold())
                        Text(
                            """
                            A template doesn't need to describe your whole life—just something you'd \
                            like to make easier next time. You can change it later
                            """
                        ).foregroundStyle(.secondary)
                    }
                    switch draft.stage
                    {
                    case .beginning:
                        Section("Choose your scope")
                        {
                            Picker("Start with", selection: $draft.kind)
                            {
                                Text("One day").tag(PlanningRoutineTemplate.Kind.day)
                                Text("A Week").tag(PlanningRoutineTemplate.Kind.week)
                            }.pickerStyle(.segmented)
                            Text("""
                            One day is a manageable place to begin. A Week gives each day its own \
                            list
                            """)
                                .font(.footnote).foregroundStyle(.secondary)
                            TextField("Name your routine", text: $draft.name)
                                .focused($nameFocused).textInputAutocapitalization(.sentences)
                            Text("For example: My workday, A study day, or A week that works for me")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Build my routine", action: begin)
                                .disabled(draft.name.trimmingCharacters(
                                    in: .whitespacesAndNewlines).isEmpty)
                                .accessibilityIdentifier("setup.routine.begin")
                        }
                    case .editing, .review:
                        if let template = draft.template
                        {
                            Section("Your reusable starting point")
                            {
                                LabeledContent("Name", value: template.name)
                                LabeledContent("Scope", value: template.kind.rawValue)
                                LabeledContent("Items", value: String(template.itemCount))
                                ForEach(template.collection.lists)
                                { list in
                                    if !list.cards.isEmpty
                                    {
                                        Text(list.title).font(.headline)
                                        ForEach(list.cards) { card in Text(card.word) }
                                    }
                                }
                                Button("Keep shaping my routine") { editing = template }
                                Text(
                                    """
                                    Saving adds this template to Library. It won't change your current \
                                    plans. Applying it later creates independent copies
                                    """
                                ).font(.footnote).foregroundStyle(.secondary)
                                if !GuidedRoutineDraft.canPublish(template)
                                {
                                    Text("""
                                    One item is enough. Add a title and check any Start and Finish \
                                    times
                                    """)
                                        .font(.footnote)
                                }
                            }
                        }
                    case .saved:
                        if let template = draft.publishedTemplate
                        {
                            Section
                            {
                                Label("You made \(template.name)", systemImage: "checkmark.circle.fill")
                                    .font(.headline).foregroundStyle(.teal)
                                Text("""
                                It's saved in Library. Make it part of your plans whenever you're \
                                ready
                                """)
                                Button("Preview and apply now")
                                {
                                    saves.cancel()
                                    onApply(template)
                                }
                                .accessibilityIdentifier("setup.routine.apply")
                                Button("Keep for later")
                                {
                                    if retain() { dismiss() }
                                }
                                Button("Edit this template")
                                {
                                    draft.stage = .editing
                                    editing = template
                                }
                            }
                        }
                    }
                    Section("A little inspiration")
                    {
                        Text("""
                        Try one regular commitment, something you want to make room for, or a moment \
                        to recharge
                        """)
                        Button("Look at examples", systemImage: "book") { showsExamples = true }
                        Text("Looking at an example won't replace your draft or add it to your plans")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let message { Section { Text(message).foregroundStyle(.red) } }
                if draft.stage != .saved
                {
                    Section
                    {
                        Button("Discard", role: .destructive) { confirmsDiscard = true }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("setup.routine.discard")
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .id(draft.shape?.page)
            .scrollContentBackground(.hidden)
            .background(PlanningFormPalette.canvas(for: scheme))
            .tint(PlanningFormPalette.accent(for: scheme))
            .navigationTitle(draft.shape == nil ? "Your routine" : "Shape my routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Keep draft") { if retain() { dismiss() } }
                }
                if draft.stage == .editing || draft.stage == .review,
                   let template = draft.template
                {
                    ToolbarItem(placement: .confirmationAction)
                    {
                        Button("Confirm", action: publish)
                            .disabled(!GuidedRoutineDraft.canPublish(template))
                            .accessibilityIdentifier("setup.routine.save")
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .sheet(item: $editing)
        { template in
            PlanningTemplateEditor(template: template, isGuided: true, examples: examples,
                onDraftChange: { value in
                    guard draft.stage != .saved else { return }
                    draft.template = value
                    draft.name = value.name
                    draft.stage = .editing
                }, onKeepDraft: { value in
                    draft.template = value
                    draft.name = value.name
                    return retain()
                }, onSave: { value in
                    guard GuidedRoutineDraft.canPublish(value) else { return false }
                    draft.template = value
                    draft.name = value.name
                    draft.stage = .review
                    return retain()
                })
        }
        .sheet(isPresented: $showsExamples)
        { RoutineExampleReferenceView(templates: examples) }
        .confirmationDialog("Discard this unfinished routine?", isPresented: $confirmsDiscard)
        {
            Button("Discard draft", role: .destructive)
            {
                saves.cancel()
                if onDiscard() { dismiss() }
                else { message = "The draft could not be discarded. Please retry" }
            }
            Button("Keep editing", role: .cancel) {}
        }
        .onChange(of: draft)
        { _, _ in
            if draft.stage != .saved
            {
                saves.schedule {
                    let accepted = onDraft(draft)
                    if !accepted
                    {
                        message = """
                        Your draft hasn't saved yet. Please retry before closing
                        """
                    }
                    return accepted
                }
            }
        }
        .onChange(of: scenePhase)
        { _, phase in if phase != .active { _ = saves.flush() } }
        .onDisappear { if saves.flush() { saves.cancel() } }
        .modifier(CreationTitleAutofocus(focused: $nameFocused, enabled: draft.stage == .beginning))
    }
}


///
/// Routine example reference view
///
/// @section    Purpose
///     Offer read-only reference examples while retaining the creator's own draft underneath
///
struct RoutineExampleReferenceView: View
{
    let templates: [PlanningRoutineTemplate]
    @Environment(\.dismiss) private var dismiss
    @State private var selected: LibraryExamplePreview?

    ///
    /// @fcn        RoutineExampleReferenceView.body
    /// @brief      Build the routine example reference view interface
    /// @details    Includes “Ideas to build on”, “Close” and “Close ideas and return to my routine”
    ///             in the rendered content
    ///
    /// @return     (some View) routine example reference view content
    ///
    var body: some View
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    Text("""
                    Borrow an idea, then make it yours. These examples won't change your \
                    routine
                    """)
                }
                ForEach(templates)
                { template in
                    Button(template.name)
                    {
                        selected = LibraryExamplePreview(title: template.name,
                            summary: "Read-only inspiration. Your own draft stays as you left it",
                            lists: template.collection.lists)
                    }
                }
            }
            .navigationTitle("Ideas to build on")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .topBarTrailing)
                {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel("Close ideas and return to my routine")
                        .accessibilityIdentifier("routine.examples.close")
                }
            }
        }
        .sheet(item: $selected) { LibraryExamplePreviewView(preview: $0) }
    }
}
