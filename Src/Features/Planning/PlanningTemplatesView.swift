// -------------------------------------------------------------------------------------------------
// @file       PlanningTemplatesView.swift
// @brief      Reusable routine browsing, draft editing, and checked application
// @details    Shares template discovery between the standalone library and Plans filters. Provides
//             nested List, Card, and checklist draft editors, previews additive or replacement
//             application to dated owners, and captures quick-start content as templates while
//             preserving the live Week
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Presents template settings and the Library entry point
///
/// @section    Purpose
///     Retains default-Week and capture controls while directing browsing and application to
///     Library
///
struct PlanningTemplatesView: View
{
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */
    var onOpenLibrary: (() -> Void)? = nil              /* Open library callback          */

    ///
    /// @fcn        PlanningTemplatesView.body
    /// @brief      Build the planning templates view interface
    /// @details    Includes “Planning Templates” and “Done” in the rendered content
    ///
    /// @return     (some View) planning templates view content
    ///
    var body: some View         /* Planning Templates layout */
    {
        NavigationStack
        {
            List
            {
                PlanningTemplateLibraryRows(showsTemplateListings: false, onOpenLibrary: onOpenLibrary)
            }
            .navigationTitle("Planning Templates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Done")
                    {
                        dismiss()
                    }
                }
            }
        } .presentationDetents([.large])
    }
}


///
/// Presents reusable routines within the Library
///
/// @section    Purpose
///     Coordinates searching, editing, applying, and deleting templates while keeping routine
///     storage separate from live calendar content
///
struct PlanningTemplateLibraryRows: View
{
    var query                        = ""                               /* Search text                  */
    var showsTemplateListings        = true                             /* Template Listings visibility */
    var onOpenLibrary: (() -> Void)? = nil                              /* Open library callback        */
    var defaults: UserDefaults       = .standard                        /* Preference storage domain    */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations  */
    @State private var sourceDate = Date.now                            /* Source date                  */
    @State var editing:  PlanningRoutineTemplate?                       /* Current editing destination  */
    @State private var historyTemplate: PlanningRoutineTemplate?
    @State var deleting: PlanningRoutineTemplate?                       /* Item awaiting deletion       */

    @State private var library: PlanningRoutineLibrary?         /* Retained library contents     */
    @State private var applying: PlanningRoutineTemplate?       /* Template awaiting application */
    @State private var completedWeek: ManualWeekOpening?        /* Completed week                */
    @State private var message:  String?                        /* User-facing status message    */


    ///
    /// @fcn        PlanningTemplateLibraryRows.reload
    /// @brief      Reload the retained routine-template library
    /// @details    Refreshes visible library state from the checked store and reports load failures
    ///             through the view's error state
    ///
    /// @return     (Void) no return value
    ///
    private func reload()
    {
        do
        {
            library = try PlanningRoutineStore.load(from: defaults)
        }
        catch
        {
            library = nil;
            message = "Templates couldn't be read. Your saved data has been retained. Please retry"
        }
    }


    ///
    /// @fcn        PlanningTemplateLibraryRows.update(_:)
    /// @brief      Apply and save a library edit against its baseline
    /// @details    Mutates a working copy through the supplied closure and publishes it only after
    ///             the checked routine-library save succeeds
    ///
    /// @param[in]  change  Mutation to apply to a working library copy before checked saving
    ///
    /// @return     (Bool) true after the edited library saves successfully; false when loading or
    ///             saving fails
    ///
    @discardableResult private func update(_ change: (inout PlanningRoutineLibrary) -> Void) -> Bool
    {
        guard let baseline = library else
        {
            return false
        }

        var next = baseline;    /* Candidate next state */

        change(&next)
        do
        {
            library = try PlanningRoutineStore.save(next, baseline: baseline, to: defaults)

            return true
        }
        catch
        {
            message =
                """
                Templates couldn't be saved, or changed elsewhere. Close this draft and retry \
                after reloading
                """
            ;

            return false
        }
    }


    ///
    /// @fcn        PlanningTemplateLibraryRows.capture(_:)
    /// @brief      Capture the requested day or week as a routine
    /// @details    Builds a reusable template from the current planning context and adds it through
    ///             the checked library-update path
    ///
    /// @param[in]  kind  Date, review, or collection kind selecting this operation's behavior
    ///
    /// @return     (Void) no return value
    ///
    private func capture(_ kind: PlanningRoutineTemplate.Kind)
    {
        guard let access, let week = access.document.week(for: sourceDate) else
        {
            message = "There is no saved plan for that date yet. Open and plan its week first";

            return
        }

        do
        {
            editing = try PlanningRoutineTemplate.capture(
                name: kind == .day ? "My Day" : "My Week", week: week,
                day: kind == .day ? sourceDate : nil, calendar: access.document.calendar)
        }
        catch
        {
            message = "That day has no active list to save as a template"
        }
    }


    ///
    /// @fcn        PlanningTemplateLibraryRows.body
    /// @brief      Build the planning template library rows interface
    /// @details    Includes “Empty week”, “Default Week” and “No matching Day or Week templates” in
    ///             the rendered content
    ///
    /// @return     (some View) planning template library rows content
    ///
    var body: some View         /* Template Library controls */
    {
        Group
        {
            if let library
            {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    Section
                    {
                        YourRoutineButton(defaults: defaults, onClose: reload)
                        Picker(
                            "New weeks use",
                            selection: Binding(
                                get:
                                {
                                    self.library?.defaultWeekID
                                },
                                set:
                                {
                                    value in

                                    _ = update
                                    {
                                        $0.defaultWeekID = value
                                    }
                                })
                        )
                        {
                            Text("Empty week").tag(nil as UUID?)
                            ForEach(library.templates.filter
                                {
                                    $0.kind == .week
                                })
                            {
                                template in
                                Text(template.name).tag(Optional(template.id))
                            }
                        }
                    }
                    header:
                    {
                        Text("Default Week")
                    }
                    footer:
                    {
                        Text(
                            """
                            Applied once when a new week is created. Existing weeks keep their \
                            plans. Editing a template affects future applications only
                            """
                        )
                    }
                }

                Section
                {
                    if showsTemplateListings
                    {
                        let matches = library.templates.filter          /* Matching source entries */
                        {
                            LibraryStarterSearch.matches(
                                query,
                                texts: [$0.name, $0.kind.rawValue, $0.exampleSubtitle ?? ""]
                                + $0.collection.lists.flatMap
                                {
                                    [$0.title] + $0.cards.map(\.word)
                                })
                        }

                        if matches.isEmpty
                        {
                            Text("No matching Day or Week templates").foregroundStyle(.secondary)
                        }

                        ForEach(matches)
                        {
                            template in
                            VStack(alignment: .leading, spacing: 10)
                            {
                                HStack
                                {
                                    Label(template.name, systemImage: template.kind == .week ?
                                        "calendar" :
                                        "sun.max"
                                    )
                                    .font(.headline)
                                    Spacer()
                                    if template.id == library.defaultWeekID
                                    {
                                        Text("Default").font(.caption).foregroundStyle(.secondary)
                                    }

                                    Menu
                                    {
                                        Button("Edit template", systemImage: "pencil")
                                        {
                                            editing = template
                                        }

                                        Button("Version history", systemImage: "clock.arrow.circlepath")
                                        {
                                            historyTemplate = template
                                        }

                                        Button("Duplicate", systemImage: "plus.square.on.square")
                                        {
                                            var copy = template;        /* Independent working copy */

                                            copy.id = UUID();
                                            copy.name += " Copy";
                                            editing = copy
                                        }

                                        Button("Delete template", systemImage: "trash", role: .destructive)
                                        {
                                            deleting = template
                                        }
                                    }
                                    label:
                                    {
                                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                                    }
                                    .accessibilityLabel(template.name + " actions")
                                }

                                if let subtitle = template.exampleSubtitle {
                                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Text("\(template.kind.rawValue) · \(template.itemCount) items").font(.caption)
                                .foregroundStyle(.secondary)
                                Button("Preview & apply", systemImage: "calendar.badge.plus")
                                {
                                    applying = template
                                }
                                .frame(minHeight: 44)
                            } .padding(.vertical, 4)
                            .confirmationDialog(
                                "Delete this template?", isPresented: Binding(get:
                                                {
                                                    deleting?.id == template.id
                                                }, set:
                                                {
                                                    if !$0
                                                    {
                                                        deleting = nil
                                                    }
                                                }),
                                titleVisibility: .visible
                            )
                            {
                                if let deleting
                                {
                                    Button("Delete " + deleting.name, role: .destructive)
                                    {
                                        _ = update
                                        {
                                            library in
                                            library.templates.removeAll
                                            {
                                                $0.id == deleting.id
                                            }

                                            if library.defaultWeekID == deleting.id
                                            {
                                                library.defaultWeekID = nil
                                            }
                                        }

                                        self.deleting = nil
                                    }
                                }

                                Button("Cancel", role: .cancel)
                                {
                                    deleting = nil
                                }
                            }
                            message:
                            {
                                Text(
                                    """
                                    Applied days and weeks remain. Deleting the default switches \
                                    new weeks to Empty week
                                    """
                                )
                            }
                        }
                    }
                    else
                    {
                        Button("Open Templates in Library", systemImage: "square.stack.3d.up")
                        {
                            onOpenLibrary?()
                        }
                        .disabled(onOpenLibrary == nil)
                        .accessibilityIdentifier("settings.templates.openLibrary")
                    }
                }
                header:
                {
                    if showsTemplateListings
                    {
                        Text("Day & Week templates")
                    }
                }

                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    Section
                    {
                        PlenactCalendarDateField(title: "Source day / week", selection: $sourceDate)
                        Button("Save day as template", systemImage: "sun.max")
                        {
                            capture(.day)
                        }

                        Button("Save week as template", systemImage: "calendar")
                        {
                            capture(.week)
                        }
                    }
                    header:
                    {
                        Text("Save your layout")
                    }
                    footer:
                    {
                        Text(
                            """
                            Includes active lists, Cards, Notes, checklists and media. New copies \
                            start unchecked, with dates shifted to their destination. Archives and \
                            activity history are excluded
                            """
                        )
                    }

                    if showsTemplateListings
                    {
                        Section
                        {
                            Button("Reload saved templates", systemImage: "arrow.clockwise", action: reload)
                        }
                    }
                }
            }
            else
            {
                ContentUnavailableView("Templates unavailable", systemImage: "square.stack.3d.up")
                Button("Retry", action: reload)
            }

            presentationAnchor
        }
    }


    ///
    /// @fcn        PlanningTemplateLibraryRows.presentationAnchor
    /// @brief      Give editor/apply sheets and load/save errors one stable presentation owner
    /// @details    A Group distributes modifiers across its List sections. This persistent
    ///             zero-height row avoids duplicate sheet presentations and survives the initial
    ///             library-load replacement. Destructive confirmation stays on its visible template
    ///             row rather than this offscreen anchor
    ///
    /// @return     (some View) Invisible presentation anchor without changing template content or
    ///             persistence
    ///
    private var presentationAnchor: some View           /* Presentation anchor */
    {
        Color.clear
        .frame(height: 0)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .environment(\.defaultMinListRowHeight, 0)
        .id("planning-template-presentations")
        .task
        {
            reload()
        }
        .sheet(item: $historyTemplate, onDismiss: reload)
        {
            template in
            PlanningTemplateHistoryView(templateID: template.id, defaults: defaults)
        }
        .sheet(item: $editing)
        {
            template in
            PlanningTemplateEditor(template: template)
            {
                updated in
                update
                {
                    library in
                    if let index = library.templates.firstIndex(where:
                        {
                            $0.id == updated.id
                        })
                    {
                        library.templates[index] = updated
                    }
                    else
                    {
                        library.templates.append(updated)
                    }
                }
            }
        }
        .sheet(item: $applying, onDismiss:
            {
                guard let completion = completedWeek else
                {
                    return
                }

                completedWeek = nil

                access?.completeManualWeek?(completion)
            })
        {
            template in
            PlanningTemplateApplyView(template: template, onWeekCompleted:
                {
                    completedWeek = $0
                })
        }
        .alert("Templates", isPresented: Binding(get:
                {
                    message != nil
                }, set:
                {
                    if !$0
                    {
                        message = nil
                    }
                }))
        {
            Button("OK", role: .cancel)
            {
                message = nil
            }
        }
        message:
        {
            Text(message ?? "")
        }
    }
}


///
/// Edits a reusable routine template as a local draft
///
/// @section    Purpose
///     Retains the original snapshot for comparison and publishes accepted changes only through the
///     checked save callback
///
struct PlanningTemplateEditor: View
{
    @State var template:  PlanningRoutineTemplate               /* Reusable planning template */
    let isGuided: Bool
    let examples: [PlanningRoutineTemplate]
    let onDraftChange: ((PlanningRoutineTemplate) -> Void)?
    let onKeepDraft: ((PlanningRoutineTemplate) -> Bool)?
    @State private var showsExamples = false
    let onSave:           (PlanningRoutineTemplate) -> Bool     /* Persist the edited value   */
    private let original: PlanningRoutineTemplate               /* Baseline before changes    */


    ///
    /// @fcn        PlanningTemplateEditor.init(template:isGuided:examples:onDraftChange:onKeepDraft:onSave:)
    /// @brief      Create an editable copy of a routine template
    /// @details    Retains the original template for comparison and the checked save callback while
    ///             seeding local draft state
    ///
    /// @param[in]  template       Authored routine or capture template to preview, apply, or edit
    /// @param[in]  isGuided       Is guided (Bool)
    /// @param[in]  examples       Examples ([PlanningRoutineTemplate])
    /// @param[in]  onDraftChange  Callback for on draft change
    /// @param[in]  onKeepDraft    Callback for on keep draft
    /// @param[in]  onSave         Save callback returning true only when the owner accepts the
    ///                            edited value
    ///
    /// @return     (PlanningTemplateEditor) initialized instance
    ///
    init(template: PlanningRoutineTemplate, isGuided: Bool = false,
         examples: [PlanningRoutineTemplate] = [],
         onDraftChange: ((PlanningRoutineTemplate) -> Void)? = nil,
         onKeepDraft: ((PlanningRoutineTemplate) -> Bool)? = nil,
         onSave: @escaping (PlanningRoutineTemplate) -> Bool)
    {
        _template = State(initialValue: template)
        self.isGuided = isGuided
        self.examples = examples
        self.onDraftChange = onDraftChange
        self.onKeepDraft = onKeepDraft
        self.original = template
        self.onSave = onSave
    }


    @State private var failed = false                   /* Rejected operation result      */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */

    ///
    /// @fcn        PlanningTemplateEditor.body
    /// @brief      Build the planning template editor interface
    /// @details    Includes “Make it work for you”, “Look at examples” and “Name” in the rendered
    ///             content
    ///
    /// @return     (some View) planning template editor content
    ///
    var body: some View         /* Planning Template Editor layout */
    {
        NavigationStack
        {
            Form
            {
                if isGuided
                {
                    Section("Make it work for you")
                    {
                        Text(
                            """
                            Add just one useful item to begin. Choose Add item under a day, then \
                            tap it to edit
                            """
                        )
                        Text("Times, subtitles, locations, and checklists are optional")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Look at examples", systemImage: "book") { showsExamples = true }
                    }
                }
                Section(isGuided ? "Your routine" : "Template")
                {
                    TextField("Name", text: $template.name).textInputAutocapitalization(.sentences)
                    LabeledContent("Kind", value: template.kind.rawValue)
                    Text(
                        """
                        These are reusable items. Completion and activity history reset when \
                        applied
                        """
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }

                ForEach(template.collection.lists.indices, id: \.self)
                {
                    index in
                    PlanningTemplateListEditor(
                        list: $template.collection.lists[index], allLists: template.collection.lists,
                        anchor: isGuided
                            ? GuidedRoutineDraft.anchor(
                                for: template.collection.lists[index].id, in: template)
                            : (PlanningDate.date(
                                template.anchorKey, calendar: template.calendar) ?? .now),
                        isGuided: isGuided)
                }
            }
            .navigationTitle(isGuided ? "Edit routine" : "Edit template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button(isGuided ? "Keep draft" : "Cancel")
                    {
                        if let onKeepDraft
                        {
                            if onKeepDraft(template) { dismiss() }
                            else { failed = true }
                        }
                        else { dismiss() }
                    }
                }

                ToolbarItem(placement: isGuided ? .bottomBar : .primaryAction)
                {
                    EditButton()
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button(isGuided ? "Review" : "Save")
                    {
                        template.name = template.name.trimmingCharacters(in: .whitespacesAndNewlines)

                        if onSave(template)
                        {
                            dismiss()
                        }
                        else
                        {
                            failed = true
                        }
                    } .disabled(template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert(isGuided ? "Draft not ready" : "Template not saved", isPresented: $failed)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                if isGuided
                {
                    Text(
                        """
                        Add at least one titled item and check its times. Your draft remains open
                        """
                    )
                }
                else { Text(
                    """
                    Your draft is still open. Check the template name and retry, or close it and \
                    reload Templates if another window made changes
                    """
                ) }
            }
        }
        .onChange(of: template) { _, updated in onDraftChange?(updated) }
        .sheet(isPresented: $showsExamples) { RoutineExampleReferenceView(templates: examples) }
        .interactiveDismissDisabled(isGuided || template != original)
        .presentationDetents([.large])
    }
}


///
/// Edits the items within a template List
///
/// @section    Purpose
///     Binds to the template snapshot and passes its anchor date to nested Card and checklist
///     editors
///
struct PlanningTemplateListEditor: View
{
    @Binding var list: KanbanList                       /* List under consideration */
    let allLists:      [KanbanList]                     /* All lists                */
    let anchor:        Date                             /* Layout anchor position   */
    var isGuided = false
    @State private var creationFailed = false           /* Creation failed          */

    ///
    /// @fcn        PlanningTemplateListEditor.body
    /// @brief      Build the planning template list editor interface
    /// @details    Includes “Card”, “Note” and “OK” in the rendered content
    ///
    /// @return     (some View) planning template list editor content
    ///
    var body:          some View        /* Planning Template List Editor layout */
    {
        Section(list.title)
        {
            ForEach($list.cards)
            {
                $card in
                NavigationLink
                {
                    PlanningTemplateCardEditor(card: $card, anchor: anchor, isGuided: isGuided)
                }
                label:
                {
                    Label(
                        card.word,
                        systemImage: card.isSectionDivider
                        ? "minus" : (card.presentation == .note ? "note.text" : "square"))
                }
            }
            .onDelete
            {
                list.cards.remove(atOffsets: $0)
            }
            .onMove
            {
                list.cards.move(fromOffsets: $0, toOffset: $1)
            }

            Menu("Add item", systemImage: "plus")
            {
                Button("Card")
                {
                    add(.card)
                }

                Button("Note")
                {
                    add(.note)
                }
            }
            .alert("Item couldn't be added", isPresented: $creationFailed)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    """
                    The new item's identity could not be reserved. Your template draft is \
                    unchanged. Please retry
                    """
                )
            }
        }
    }


    ///
    /// @fcn        PlanningTemplateListEditor.add(_:)
    /// @brief      Append a template item with the chosen presentation
    /// @details    Reserves a durable identity and authored creation instant before extending the
    ///             draft. Reservation failures show an error and leave the draft unchanged
    ///
    /// @param[in]  presentation  Card, note, or board presentation selected by the caller
    ///
    /// @return     (Void) no return value
    ///
    private func add(_ presentation: ItemPresentation)
    {
        do
        {
            try PlanningTemplateItemCreation.append(presentation, to: &list, allLists: allLists)
        }
        catch
        {
            creationFailed = true
        }
    }
}


///
/// Creates template draft items using the same durable identity boundary as Board creation
///
/// @section    Purpose
///     Prevent alias reuse across imported owners while leaving the library unsaved until Save
///
@MainActor
enum PlanningTemplateItemCreation
{
    ///
    /// @fcn        PlanningTemplateItemCreation.append(_:to:allLists:root:createdAt:title:start:)
    /// @brief      Reserve a new identity and append one authored Card or Note to the draft
    /// @details    Unused reservations remain consumed when a draft is cancelled. Reservation
    ///             failure leaves the draft unchanged; ordinary nonportable libraries keep local
    ///             numbering
    ///
    /// @param[in]     presentation  New Card or Note presentation
    /// @param[in,out] list          Draft List receiving the new item
    /// @param[in]     allLists      Other Lists in the template, including archived identities
    /// @param[in]     root          App container or isolated synthetic container
    /// @param[in]     createdAt     Authored creation instant, independent of the template's anchor
    ///                              date
    /// @param[in]     title         Initial activity name for a guided Week
    /// @param[in]     start         Optional initial local start for a guided Week
    ///
    /// @return     (Void) Void after successful reservation and draft append
    ///
    /// @throws     Invalid runtime evidence or exhausted identity space
    ///
    static func append(
        _ presentation: ItemPresentation,
        to list:        inout KanbanList,
        allLists:       [KanbanList],
        root:           URL  = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        createdAt:      Date = .now,
        title:          String? = nil,
        start:          Date? = nil) throws
    {
        let maximum =                                                                   /* Upper supported bound */
            KanbanList.reservedCardMaximum(allLists + [list])

        guard maximum < Int.max, createdAt.timeIntervalSince1970.isFinite else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }

        let next =                                                                      /* Candidate next state     */
            try PortableCreationIdentity.reserve(proposed: maximum + 1, root: root)
        var card =                                                                      /* Card under consideration */
            KanbanCard(id: next, word: title ?? (presentation == .note ? "New note" : "New card"),
                listTitle: list.title, checklists: [], descriptionOverride: "", subtitleOverride: "",
                presentation: presentation, createdAt: createdAt)
        if let start
        {
            card.startDate = start
            card.startDateKind = .dateAndTime
        }
        list.cards.append(card)
    }
}


///
/// Edits one template Card or Note
///
/// @section    Purpose
///     Updates writing, presentation, relative dates, and checklists in the reusable draft rather
///     than a scheduled live item
///
struct PlanningTemplateCardEditor: View
{
    @Binding var card: KanbanCard       /* Card under consideration */
    let anchor:        Date             /* Layout anchor position   */

    var isRoutine = false
    var isGuided = false
    @State private var showsLocations = false

    ///
    /// @fcn        PlanningTemplateCardEditor.body
    /// @brief      Build the planning template card editor interface
    /// @details    Includes “Item”, “Title” and “Subtitle (optional)” in the rendered content
    ///
    /// @return     (some View) planning template card editor content
    ///
    var body:          some View        /* Planning Template Card Editor layout */
    {
        Form
        {
            Section("Item")
            {
                TextField("Title", text: $card.word, axis: .vertical).textInputAutocapitalization(.sentences)
                TextField("Subtitle (optional)", text: Binding(
                    get: { card.subtitleOverride ?? "" }, set: { card.subtitleOverride = $0 }))
                if isGuided
                {
                    Picker("Type", selection: $card.presentation)
                    {
                        Text("Card").tag(ItemPresentation.card)
                        Text("Note").tag(ItemPresentation.note)
                    }
                }
                else { ContentCreationKindPicker(presentation: $card.presentation) }
                RichTextEditor(
                    placeholder: "Details",
                    text: Binding(get:
                        {
                            card.descriptionOverride ?? ""
                        }, set:
                        {
                            card.descriptionOverride = $0
                        }))
            }

            Section(isGuided ? "Optional times" : "Relative dates")
            {
                if !isGuided {
                    TemplateScheduleField(title: isRoutine ? "Start" : "Source start", value: $card.startSchedule, anchor: anchor)
                    TemplateScheduleField(title: isRoutine ? "Finish" : "Source due", value: $card.finishSchedule, anchor: anchor)
                } else {
                    Toggle("Start", isOn: Binding(get: { card.startDate != nil }, set: { enabled in
                        card.startSchedule = PlenactSchedule(date: enabled ? anchor : nil, kind: .dateAndTime)
                    }))
                    if card.startDate != nil {
                        PlenactScheduleValueField(title: "Start time",
                            date: Binding(get: { card.startDate ?? anchor }, set: { card.startDate = $0 }),
                            kind: .constant(.time), allowsPrecisionSelection: false)
                    }
                    Toggle("Finish", isOn: Binding(get: { card.dueDate != nil }, set: { enabled in
                        let finish = (card.startDate ?? anchor).addingTimeInterval(3600)
                        card.finishSchedule = PlenactSchedule(date: enabled ? finish : nil, kind: .dateAndTime)
                    }))
                    if card.dueDate != nil {
                        PlenactScheduleValueField(title: "Finish time",
                            date: Binding(get: { card.dueDate ?? anchor }, set: { card.dueDate = $0 }),
                            kind: .constant(.time), allowsPrecisionSelection: false)
                    }
                }
                if !CardScheduleRules.isValid(card)
                {
                    Text("Finish must be after Start when both include a time")
                        .font(.footnote).foregroundStyle(.red)
                }

                Text(isGuided
                    ? "Times follow the day you choose when applying this routine"
                    : "Dates shift from the template's original day to the day you apply it")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            if isGuided || isRoutine
            {
                Section("Optional locations")
                {
                    Button(card.location.map(CardLocation.display) ?? "Add location options") { showsLocations = true }
                }
            }
            ForEach($card.checklists)
            {
                $checklist in
                PlanningTemplateChecklistEditor(checklist: $checklist)
            }

            Section
            {
                Button("Add checklist", systemImage: "checklist")
                {
                    card.checklists.append(KanbanChecklist(title: "Checklist", items: []))
                }
            }
        }
        .navigationTitle(isGuided ? "Your routine item" : "Template item")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsLocations)
        {
            CardLocationOptionsSheet(location: card.location, options: card.locationOptions ?? [])
            { active, options in
                card.location = active
                card.locationOptions = options.count > 1 ? options : nil
                return true
            }
        }
    }
}


///
/// Edits a template checklist while preserving its identity
///
/// @section    Purpose
///     Reconstructs the checklist from bound title and item edits so the surrounding template
///     remains the sole draft owner
///
struct PlanningTemplateChecklistEditor: View
{
    @Binding var checklist: KanbanChecklist     /* Checklist group and items */

    ///
    /// @fcn        PlanningTemplateChecklistEditor.items
    /// @brief      Resolve items for PlanningTemplateChecklistEditor
    /// @details    Sets `checklist` before returning
    ///
    /// @return     (Binding<[KanbanChecklistItem]>) items
    ///
    private var items:      Binding<[KanbanChecklistItem]>      /* Items being processed */
    {
        Binding(
            get:
            {
                checklist.items
            },
            set:
            {
                values in

                checklist = KanbanChecklist(
                    id: checklist.id, title: checklist.title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount, items: values, completedItemIndices: [])
            })
    }

    ///
    /// @fcn        PlanningTemplateChecklistEditor.body
    /// @brief      Build the planning template checklist editor interface
    /// @details    Includes “Subtitle (optional)”, “Action” and “Add action” in the rendered
    ///             content
    ///
    /// @return     (some View) planning template checklist editor content
    ///
    var body: some View         /* Planning Template Checklist Editor */
    {
        Section
        {
            TextField(
                "Checklist name",
                text: Binding(
                    get:
                    {
                        checklist.title
                    },
                    set:
                    {
                        title in

                        checklist = KanbanChecklist(
                            id: checklist.id, title: title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount, items: checklist.items, completedItemIndices: [])
                    })
            ).textInputAutocapitalization(.sentences)
            TextField("Subtitle (optional)", text: Binding(
                get: { checklist.subtitle ?? "" },
                set: { subtitle in
                    checklist = KanbanChecklist(id: checklist.id, title: checklist.title,
                                                subtitle: subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount, items: checklist.items, completedItemIndices: [])
                }))
                .textInputAutocapitalization(.sentences)
            ForEach(items)
            {
                $item in
                TextField("Action", text: $item.title).textInputAutocapitalization(.sentences)
            }
            .onDelete
            {
                offsets in

                var values = items.wrappedValue;        /* Values being processed */

                values.remove(atOffsets: offsets);

                items.wrappedValue = values
            }

            Button("Add action", systemImage: "plus")
            {
                items.wrappedValue = items.wrappedValue + [KanbanChecklistItem(title: "")]
            }
        }
    }
}


///
/// Previews and applies a routine to a selected date
///
/// @section    Purpose
///     Keeps the destination baseline and generated preview separate, supports additive or
///     replacement modes, and requires checked persistence
///
struct PlanningTemplateApplyView: View
{
    var routineOnly = false
    @State private var confirmAddition = false
    let template: PlanningRoutineTemplate                                               /* Reusable planning template     */
    var onWeekCompleted: ((ManualWeekOpening) -> Void)? = nil                           /* Week completed callback        */
    var onApplied: ((DatedPlanningWeek) -> Void)? = nil
    @Environment(\.planningCalendarAccess) private var access                           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                                         /* Close the current presentation */
    @State private var date                                                  =          /* Date used by this operation    */
        Date.now
    @State private var mode:                PlanningTemplateApplication.Mode =          /* Requested operation mode       */
        .add
    @State private var exampleImportantIDs: Set<Int> = []                               /* Example important i ds         */
    @State private var confirmsReplace               = false                            /* Confirms replace               */

    @State private var baseline:            DatedPlanningWeek?          /* Original state for comparison */
    @State private var preview:             DatedPlanningWeek?          /* Prepared template preview     */
    @State private var message:             String?                     /* User-facing status message    */


    ///
    /// @fcn        PlanningTemplateApplyView.prepare
    /// @brief      Build a preview of applying the selected routine
    /// @details    Computes the target week and example importance mapping without writing the
    ///             preview into the calendar
    ///
    /// @return     (Void) no return value
    ///
    private func prepare()
    {
        guard let access else
        {
            preview = nil;

            return
        }

        baseline = access.document.week(for: date)

        let target =                                                                            /* Target under consideration */
            baseline ?? DatedPlanningWeek.make(for: date, calendar: access.document.calendar)

        do
        {
            let source = DevelopmentSavedPlaces.applyingLocations(to: template, profile: LocalProfileStore.load())
            let latest = (try? PlanningRoutineStore.load())?.history(for: template.id).first
            preview = try PlanningTemplateApplication.apply(
                source, to: target, date: date, calendar: access.document.calendar, mode: mode,
                revisionID: latest?.template == template ? latest?.id : nil)
            exampleImportantIDs = PlanningTemplateApplication.exampleImportantIDs(template, in: target)
        }
        catch
        {
            preview = nil;
            message = "This template couldn't be prepared. Your plans have not changed"
        }
    }


    ///
    /// @fcn        PlanningTemplateApplyView.apply
    /// @brief      Commit the prepared template through checked calendar access
    /// @details    Confirms the source baseline still matches and uses the example-aware save
    ///             callback when importance markers must accompany the applied week
    ///
    /// @return     (Void) no return value
    ///
    private func apply()
    {
        guard let access, let preview else
        {
            return
        }

        let persisted: PlanningCalendarDocument?        /* Previously saved state */

        do
        {
            persisted = try PlanningCalendarStore.load()
        }
        catch
        {
            message = "Your saved calendar couldn't be read. Please retry after reopening the app";

            return
        }

        guard access.document.week(for: date) == baseline, persisted?.week(for: date) == baseline else
        {
            message =
                """
                This week changed while you were previewing it. Refresh the preview before \
                applying
                """
            ;

            return
        }

        let committed: (week: DatedPlanningWeek, importantIDs: Set<Int>)        /* Saved operation result */

        do
        {
            committed = try PortableTemplateApplication.reserve(preview, original: baseline,
                importantIDs: exampleImportantIDs)
        }
        catch
        {
            message =
                """
                The applied items' identities could not be reserved. Your plans have not changed. \
                Your preview is still open
                """

            return
        }

        let saved =                     /* Saved state under review */
        committed.importantIDs.isEmpty
        ? access.saveWeek(committed.week)
        : (access.saveExampleWeek?(committed.week, committed.importantIDs) ?? access.saveWeek(committed.week))

        if saved
        {
            ActivityRecentStore.rememberCreated(in: committed.week.collection,
                replacing: baseline?.collection, ownerID: committed.week.id)
            onApplied?(committed.week)
            if let completion = ManualWeekOpening.completion(week: committed.week,
                kind: template.kind, mode: mode, hadBaseline: baseline != nil)
            {
                onWeekCompleted?(completion)
            }

            dismiss()
        }
        else
        {
            message =
                "The template couldn't be applied. Your preview is still open; refresh and retry"
        }
    }


    ///
    /// @fcn        PlanningTemplateApplyView.body
    /// @brief      Build the planning template apply view interface
    /// @details    Includes “Apply as”, “Refresh preview” and “No items” in the rendered content
    ///
    /// @return     (some View) planning template apply view content
    ///
    var body: some View         /* Template preview and actions */
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    Text(template.name).font(.headline)
                    if template.exampleFocus != nil
                    {
                        Text(
                            """
                            Includes Important and Bookmarked examples for Today’s Focus. Untimed \
                            examples include an all-day item for Up Next. Only content applied to \
                            today appears in Today’s Focus
                            """
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }

                    PlenactCalendarDateField(
                        title: template.kind == .week ? "Destination week" : "Destination day", selection: $date,
                        opensWeek: template.kind == .week)
                    if routineOnly {
                        Text("This adds a full copy of the routine. Activities already in this week may appear twice.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Apply as", selection: $mode) {
                            ForEach(PlanningTemplateApplication.Mode.allCases, id: \.self) {
                                Text($0.rawValue).tag($0)
                            }
                        }
                    }
                    Button("Refresh preview", systemImage: "arrow.clockwise", action: prepare)
                }
                footer:
                {
                    Text(
                        mode == .add
                        ? "Adds independent, unchecked copies. Existing items are kept"
                        :
                            """
                            Replaces active items in the selected day or dated week lists. \
                            Archives and undated lists are retained
                            """
                    )
                }

                if let preview, let access
                {
                    ForEach(
                        preview.collection.lists.filter
                        {
                            list in
                            template.kind == .week
                            || preview.dayListIDs[PlanningDate.key(date, calendar: access.document.calendar)]
                            == list.id
                        }
                    )
                    {
                        list in
                        Section(list.title)
                        {
                            if list.cards.isEmpty
                            {
                                Text("No items").foregroundStyle(.secondary)
                            }

                            ForEach(list.cards)
                            {
                                card in
                                Label(
                                    card.word,
                                    systemImage: card.isSectionDivider
                                    ? "minus" : (card.presentation == .note ? "note.text" : "square"))
                            }
                        }
                    }
                }
            }
            .navigationTitle("Preview template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Apply")
                    {
                        if routineOnly { confirmAddition = true }
                        else if mode == .replace && baseline?.hasContent == true
                        {
                            confirmsReplace = true
                        }
                        else
                        {
                            apply()
                        }
                    }
                    .disabled(preview == nil)
                }
            }
            .task
            {
                prepare()
            }
            .onChange(of: date)
            {
                _, _ in
                prepare()
            }
            .onChange(of: mode)
            {
                _, _ in
                prepare()
            }
            .confirmationDialog("Add a copy of this routine?", isPresented: $confirmAddition, titleVisibility: .visible) {
                Button("Add routine to week", action: apply)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("All existing items stay in place. Matching items will be duplicated.")
            }
            .confirmationDialog("Replace the selected plan?", isPresented: $confirmsReplace, titleVisibility: .visible)
            {
                Button("Replace with " + template.name, role: .destructive, action: apply)
                Button("Cancel", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    template.kind == .week
                    ?
                        """
                        Active items in this week's dated lists will be replaced by the preview. \
                        Archives and undated lists are kept
                        """
                    :
                        """
                        Active items in this day will be replaced by the preview. Other days, \
                        archives and undated lists are kept
                        """
                )
            }
            .alert("Apply template", isPresented: Binding(get:
                    {
                        message != nil
                    }, set:
                    {
                        if !$0
                        {
                            message = nil
                        }
                    }))
            {
                Button("OK", role: .cancel)
                {
                    message = nil
                }
            }
            message:
            {
                Text(message ?? "")
            }
        } .presentationDetents([.large])
    }
}


///
/// Matches authored and saved Library starters
///
/// @section    Purpose
///     Shares token-based search across routine templates and bundled starting points
///
enum LibraryStarterSearch
{
    ///
    /// @fcn        LibraryStarterSearch.matches(_:texts:)
    /// @brief      Match a starter against a normalized query
    /// @details    Searches the supplied descriptive strings and treats an empty query as an
    ///             unfiltered match
    ///
    /// @param[in]  query  User-entered search text
    /// @param[in]  texts  Searchable starter descriptions to match against the query
    ///
    /// @return     (Bool) true for an empty query or matching supplied descriptive text
    ///
    static func matches(_ query: String, texts: [String]) -> Bool
    {
        let content = texts.joined(separator: " ")      /* Content being processed */

        return query.split(whereSeparator: \.isWhitespace).allSatisfy
        {
            content.localizedStandardContains(String($0))
        }
    }
}


///
/// Builds a reusable template from capture content
///
/// @section    Purpose
///     Reuses item creation policy, reserves archived identities, and retains the live Week while
///     constructing the saved routine snapshot
///
enum LibraryTemplateCapture
{
    ///
    /// @fcn        LibraryTemplateCapture.adding(_:to:)
    /// @brief      Build a week containing a new reusable capture
    /// @details    Uses the full capture content to extend a copy of the source week for subsequent
    ///             template creation
    ///
    /// @param[in]  capture  Full capture submission including presentation, text, schedule, and
    ///                      attachments
    /// @param[in]  source   Original dated week to extend without mutating it
    ///
    /// @return     (DatedPlanningWeek) copied source week containing the full captured content for
    ///             reusable-template creation
    ///
    /// @throws     Explicit failures include `CocoaError(.validationMissingMandatoryProperty)`.
    ///             Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func adding(_ capture: QuickCaptureSubmission, to source: DatedPlanningWeek) throws -> DatedPlanningWeek
    {
        guard let index = source.collection.lists.firstIndex(where:
            {
                $0.id == capture.listID && !$0.isArchived
            }),
        capture.schedule?.isValid() != false
        else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }

        var next    = source                                                            /* Candidate next state */
        let nextID  =                                                                   /* Next ID              */
            KanbanList.reservedCardMaximum(source.collection.lists) + 1
        var created = source.collection.lists[index].makeItems(                         /* Newly created value  */
            startingAt: nextID, titles: capture.title,
            description: capture.body, subtitle: capture.subtitle, presentation: capture.presentation,
            actions: capture.actions, origin: capture.origin)

        guard !created.isEmpty else
        {
            throw CocoaError(.validationMissingMandatoryProperty)
        }

        for index in created.indices
        {
            capture.schedule?.apply(to: &created[index])
            CardLocationChoices.apply(active: capture.location,
                alternatives: capture.locationOptions, to: &created[index])
            CreationIconSelection.apply(capture.iconAppearance, to: &created[index])
            created[index].metadata = capture.metadata?.forCapture()
        }

        if !capture.attachments.isEmpty
        {
            created[0].attachments = capture.attachments
            created[0].coverAttachmentID = capture.attachments.first
            {
                $0.kind == .photo
            }?.id
        }

        next.collection.lists[index].cards.append(contentsOf: created)
        if let first = created.first
        {
            DaySections.reveal(first.id, in: &next.collection.lists[index].cards)
        }

        return next
    }
}


///
/// Captures a quick-start item as a reusable template
///
/// @section    Purpose
///     Reuses full creation and attachment handling but saves into the routine library rather than
///     directly into the active Week
///
struct LibraryQuickTemplateComposer: View
{
    let template: QuickCaptureTemplate                                  /* Reusable planning template     */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var originalWeek: DatedPlanningWeek?                 /* Original week                  */


    ///
    /// @fcn        LibraryQuickTemplateComposer.save(_:)
    /// @brief      Save a captured card or note as a routine template
    /// @details    Builds and persists the reusable template through the checked library store and
    ///             returns false with feedback on failure
    ///
    /// @param[in]  capture  Full capture submission including presentation, text, schedule, and
    ///                      attachments
    ///
    /// @return     (Bool) true after the captured reusable template is saved; false on rejection or
    ///             failure
    ///
    private func save(_ capture: QuickCaptureSubmission) -> Bool
    {
        guard let access, let originalWeek,
        let current = access.document.weeks.first(where:
            {
                $0.id == originalWeek.id
            })
        else
        {
            return false
        }

        do
        {
            let updated =                                               /* Edited value to publish */
                try LibraryTemplateCapture.adding(capture, to: current)

            guard access.saveWeek(updated) else
            {
                return false
            }

            ActivityRecentStore.rememberCreated(in: updated.collection,
                replacing: current.collection, ownerID: updated.id)
            let previousIDs =                                                   /* Previous i ds */
                Set(current.collection.lists.flatMap(\.cards).map(\.id))

            if let list = updated.collection.lists.first(where:
                {
                    $0.id == capture.listID
                }),
            let card = list.cards.first(where:
                {
                    !previousIDs.contains($0.id)
                })
            {
                CreatedContentReveal.shared.request(listID: list.id, card: card)
                access.openWeek(updated)
            }

            return true
        }
        catch
        {
            return false
        }
    }


    ///
    /// @fcn        LibraryQuickTemplateComposer.body
    /// @brief      Build the library quick template composer interface
    /// @details    Includes “Done” in the rendered content
    ///
    /// @return     (some View) library quick template composer content
    ///
    var body: some View         /* Library Quick Template Composer */
    {
        Group
        {
            if let originalWeek
            {
                QuickNoteComposer(
                    lists: .constant(originalWeek.collection.lists.filter
                        {
                            !$0.isArchived
                        }),
                    initialListID: originalWeek.dayListIDs[
                    PlanningDate.key(.now, calendar: access?.document.calendar ?? .current)],
                    template: template, onSaveCapture: save
                )
                {
                    _, _, _, _, _, _ in
                }
            }
            else
            {
                NavigationStack
                {
                    ContentUnavailableView(
                        "No Week destination", systemImage: "calendar",
                        description: Text(
                            "Open your current Week, then try this starting point again"
                        )
                    )
                    .toolbar
                    {
                        ToolbarItem(placement: .cancellationAction)
                        {
                            Button("Done")
                            {
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
        .task
        {
            guard originalWeek == nil, let access else
            {
                return
            }

            originalWeek = access.document.weeks.first
            {
                $0.startKey == access.document.currentWeekKey
            }
        }
        .presentationDetents([.large])
    }
}


///
/// Provides the Example Week to template entry point
///
/// @section    Purpose
///     Keeps the bundled example available as an editable reusable routine within the Examples
///     catalog
///
struct LibraryExampleWeekTemplateButton: View
{
    @State private var editing:  PlanningRoutineTemplate?       /* Current editing destination   */
    @State private var baseline: PlanningRoutineLibrary?        /* Original state for comparison */
    @State private var message:  String?                        /* User-facing status message    */

    ///
    /// @fcn        LibraryExampleWeekTemplateButton.body
    /// @brief      Build the library example week template button interface
    /// @details    Includes “Save as a Week template” and “OK” in the rendered content
    ///
    /// @return     (some View) library example week template button content
    ///
    var body:                    some View      /* Library Example Week Template Button */
    {
        Button("Save as a Week template", systemImage: "square.stack.3d.up")
        {
            do
            {
                baseline = try PlanningRoutineStore.load()

                var example =                                   /* Seeded example content */
                    PlanningRoutineLibrary.seeded.templates[0]

                example.id = UUID();
                example.name = "Example Week"
                editing = example
            }
            catch
            {
                message =
                    "Saved templates couldn't be read. Your data has been retained; please retry"
            }
        }
        .sheet(item: $editing)
        {
            template in
            PlanningTemplateEditor(template: template)
            {
                updated in
                guard let baseline else
                {
                    return false
                }

                var next = baseline     /* Candidate next state */

                next.templates.append(updated)
                do
                {
                    try PlanningRoutineStore.save(next, baseline: baseline);
                    return true
                }
                catch
                {
                    return false
                }
            }
        }
        .alert("Templates", isPresented: Binding(get:
                {
                    message != nil
                }, set:
                {
                    if !$0
                    {
                        message = nil
                    }
                }))
        {
            Button("OK", role: .cancel)
            {
                message = nil
            }
        }
        message:
        {
            Text(message ?? "")
        }
    }
}

///
/// Template schedule field
///
/// @section    Purpose
///     Edit the schedule attached to a template activity
///
private struct TemplateScheduleField: View {
    let title: String
    @Binding var value: PlenactSchedule
    let anchor: Date
    @State private var editing = false

    ///
    /// @fcn        TemplateScheduleField.body
    /// @brief      Build the template schedule field interface
    /// @details    Composes `Button`, `LabeledContent` and `CardDateEditorSheet` for
    ///             TemplateScheduleField
    ///
    /// @return     (some View) template schedule field content
    ///
    var body: some View {
        Button { editing = true } label: {
            LabeledContent(title, value: value.intent.label(value.date.map { value.kind.label(for: $0) }) ?? "Add")
        }
        .sheet(isPresented: $editing) {
            CardDateEditorSheet(title: title, date: value.date ?? (value.isSet ? nil : anchor),
                kind: value.kind, allowsRemoval: value.isSet,
                intent: value.intent, templateAnchor: anchor,
                onSchedule: { edited, _ in
                    value = edited
                    return true
                })
        }
    }
}
