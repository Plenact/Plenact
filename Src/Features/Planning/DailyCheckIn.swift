// -------------------------------------------------------------------------------------------------
// @file       DailyCheckIn.swift
// @brief      Morning guidance, submitted check-ins, and retained history
// @details    Keeps live priority context separate from historical plan and progress snapshots and
//             saves deliberate submissions through checked callbacks
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Derives morning priority suggestions
///
/// @section    Purpose
///     Projects canonical dated content and existing priorities without moving items automatically
///
enum TodayVisionSelection
{
    ///
    /// @fcn        TodayVisionSelection.candidates(date:access:referenceLabelIDs:calendar:)
    /// @brief      Select live candidates for the day's planning vision
    /// @details    Uses calendar access and reference-label exclusions to offer suitable workspace
    ///             content for explicit priority selection
    ///
    /// @param[in]  date               Represented date for the operation
    /// @param[in]  access             Checked calendar and personal-owner access callbacks
    /// @param[in]  referenceLabelIDs  Label IDs marking reference content that should be excluded
    ///                                from action selection
    /// @param[in]  calendar           Calendar supplying local-day, time-zone, and week-boundary
    ///                                rules
    ///
    /// @return     ([PlanningSearchResult]) unfinished day-related candidates excluding
    ///             reference-labeled material
    ///
    static func candidates(
        date:              Date,
        access:            PlanningCalendarAccess,
        referenceLabelIDs: Set<String>,
        calendar:          Calendar
    ) -> [PlanningSearchResult]
    {
        let key       = PlanningDate.key(date, calendar: calendar)                      /* Local calendar-day key */
        let datedList = access.document.week(for: date, calendar: calendar).flatMap     /* Dated list             */
        {
            week in
            week.dayListIDs[key].map
            {
                (week.id, $0)
            }
        }

        return access.searchableItems.filter
        {
            item in
            guard !item.card.isTitleChecked, Set(item.card.labelIDs).isDisjoint(with: referenceLabelIDs) else
            {
                return false
            }

            let onDay = datedList.map           /* Day callback */
            {
                $0.0 == item.collectionID && $0.1 == item.listID
            }
            ?? false
            let dated =                                                 /* Calendar-backed owner */
                [item.card.startDate, item.card.dueDate].compactMap
            {
                $0
            } .contains
            {
                calendar.isDate($0, inSameDayAs: date)
            }

            let spanning: Bool          /* Spanning state flag */

            if let start = item.card.startDate, let end = item.card.dueDate
            {
                spanning =
                calendar.startOfDay(for: start) <= calendar.startOfDay(for: date)
                && calendar.startOfDay(for: end) >= calendar.startOfDay(for: date)
            }
            else
            {
                spanning = false
            }

            return onDay || dated || spanning
        }
    }
}


///
/// Guides morning intention and priority selection
///
/// @section    Purpose
///     Edits the shared Daily plan, offers live workspace candidates, and routes deliberate
///     movement and saving through checked callbacks
///
struct TodayVisionView: View
{
    @Environment(\.colorScheme) private var colorScheme

    ///
    /// @fcn        TodayVisionView.accent
    /// @brief      Resolve accent for TodayVisionView
    /// @details    Returns `PlanningFormPalette.accent(for: colorScheme)`
    ///
    /// @return     (Color) accent
    ///
    private var accent: Color { PlanningFormPalette.accent(for: colorScheme) }

    ///
    /// @fcn        TodayVisionView.canvas
    /// @brief      Resolve canvas for TodayVisionView
    /// @details    Returns `PlanningFormPalette.canvas(for: colorScheme)`
    ///
    /// @return     (Color) canvas
    ///
    private var canvas: Color { PlanningFormPalette.canvas(for: colorScheme) }

    ///
    /// @fcn        TodayVisionView.panel
    /// @brief      Resolve panel for TodayVisionView
    /// @details    Returns `PlanningFormPalette.panel(for: colorScheme)`
    ///
    /// @return     (Color) panel
    ///
    private var panel: Color { PlanningFormPalette.panel(for: colorScheme) }

    @Binding var plan: DailyPlan                                        /* Daily planning record          */
    let date:          Date                                             /* Date used by this operation    */
    var onRestored: ((DailyPlan) -> Void)? = nil
    let onSave:        () -> Bool                                       /* Persist the edited value       */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var step           = 0                               /* Current review step            */
    @State private var showsPicker    = false                           /* Picker visibility              */
    @State private var showsNew       = false                           /* New visibility                 */
    @State private var transferError  = false                           /* Transfer error                 */
    @State private var planSaveFailed = false                           /* Plan save failed               */
    @State private var saving         = false                           /* Save operation in progress     */

    @State private var transfer: PlanningSearchResult?          /* Prepared owner-qualified move  */

    ///
    /// Vision field for TodayVisionView
    ///
    /// @section    Purpose
    ///     Identify the next field when the user presses Return
    ///
    private enum VisionField: String { case intention, constraints, concerns }
    @State private var focusedField: VisionField?

    ///
    /// @fcn        TodayVisionView.visionField(_:_:_:next:)
    /// @brief      Present vision field in TodayVisionView
    /// @details    Composes `AdvancingTextField` for TodayVisionView
    ///
    /// @param[in]  field   Field (VisionField)
    /// @param[in]  text    Text to process
    /// @param[in]  prompt  Prompt (String)
    /// @param[in]  next    Next (VisionField?)
    ///
    /// @return     (some View) vision field view
    ///
    private func visionField(_ field: VisionField, _ text: Binding<String>, _ prompt: String,
                             next: VisionField? = nil) -> some View
    {
        let focus = Binding<Bool>(
            get: { focusedField == field },
            set: { active in
                if active { focusedField = field }
                else if focusedField == field { focusedField = nil }
            })
        return AdvancingTextField(text: text, focused: focus, placeholder: prompt, isTitle: false,
            identifier: "vision." + field.rawValue, fieldLabel: prompt,
            returnKey: next == nil ? .done : .next, lines: 2...5)
        {
            focusedField = next
        }
        .id(field)
    }


    ///
    /// @fcn        TodayVisionView.calendar
    /// @brief      Resolve calendar for TodayVisionView
    /// @details    Sets `result` and `result.timeZone` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    private var calendar: Calendar      /* Date calculation calendar */
    {
        var result = access?.document.calendar ?? .current      /* Accumulated output value */

        result.timeZone = TimeZone(identifier: plan.timeZoneID) ?? .current

        return result
    }

    ///
    /// @fcn        TodayVisionView.sources
    /// @brief      Resolve sources for TodayVisionView
    /// @details    Returns `access?.searchableItems ?? []`
    ///
    /// @return     ([PlanningSearchResult]) sources
    ///
    private var sources: [PlanningSearchResult]         /* Source records or files */
    {
        access?.searchableItems ?? []
    }

    ///
    /// @fcn        TodayVisionView.candidates
    /// @brief      Resolve candidates for TodayVisionView
    /// @details    Uses `LabelLibraryStore.load`, `TodayVisionSelection.candidates` and
    ///             `labels.map`
    ///
    /// @return     ([PlanningSearchResult]) candidates
    ///
    private var candidates: [PlanningSearchResult]      /* Eligible operation targets */
    {
        guard let access else
        {
            return []
        }

        let labels = LabelLibraryStore.load().labels.filter     /* Available label definitions */
        {
            $0.name.caseInsensitiveCompare("Reference") == .orderedSame || $0.id == LabelLibrary.referenceLabel.id
        }

        return TodayVisionSelection.candidates(
            date: date, access: access, referenceLabelIDs: Set(labels.map(\.id)), calendar: calendar)
    }

    ///
    /// @fcn        TodayVisionView.table
    /// @brief      Resolve table for TodayVisionView
    /// @details    Uses `WorkspaceBrowseIndex.lists`
    ///
    /// @return     (WorkspaceListDestination?) table when available
    ///
    private var table: WorkspaceListDestination?        /* Table content under review */
    {
        WorkspaceBrowseIndex.lists(in: access?.library ?? []).first
        {
            $0.owner.kind == .list && $0.owner.title == "On the Table"
        }
    }


    ///
    /// @fcn        TodayVisionView.isScheduled(_:)
    /// @brief      Check whether a vision candidate belongs to the Scheduled list
    /// @details    Matches its owner UUID against active calendar access library collections whose
    ///             kind is list and title is Scheduled
    ///
    /// @param[in]  source  Live source item with its calendar or Library location
    ///
    /// @return     (Bool) true when the source belongs to the standalone Scheduled list owner
    ///
    private func isScheduled(_ source: PlanningSearchResult) -> Bool
    {
        access?.library.contains
        {
            $0.id == source.collectionID && $0.kind == .list && $0.title == "Scheduled"
        }
        == true
    }


    ///
    /// @fcn        TodayVisionView.select(_:)
    /// @brief      Apply the user's vision candidate selection
    /// @details    Updates the working plan's priorities using the source's owner-qualified
    ///             identity
    ///
    /// @param[in]  source  Live source item with its calendar or Library location
    ///
    /// @return     (Void) no return value
    ///
    private func select(_ source: PlanningSearchResult)
    {
        let priority = DailyPlanPriority(source)        /* Selected planning priority */

        if !plan.priorities.contains(where:
            {
                $0.id == priority.id
            })
        {
            plan.priorities.append(priority)
        }
    }


    ///
    /// @fcn        TodayVisionView.advance
    /// @brief      Save vision progress and move to its next step
    /// @details    Uses the accepted plan-save callback before advancing the guided planning flow
    ///
    /// @return     (Void) no return value
    ///
    private func advance()
    {
        guard !saving else
        {
            return
        }
        ;

        saving = true

        let previousStep       = plan.visionStep                /* Previous step       */
        let previousCompletion = plan.visionCompletedAt         /* Previous completion */

        plan.visionStep = step == 2 ? nil : step + 1

        if step == 2
        {
            plan.visionCompletedAt = .now
        }

        if onSave()
        {
            if step == 2
            {
                dismiss()
            }
            else
            {
                step += 1
            }
        }
        else
        {
            plan.visionStep = previousStep
            plan.visionCompletedAt = previousCompletion
            planSaveFailed = true
        }

        saving = false
    }


    ///
    /// @fcn        TodayVisionView.stepHeading
    /// @brief      Present step heading in TodayVisionView
    /// @details    Composes `VStack`, `Text` and `PlanningWelcomeHeading` for TodayVisionView
    ///
    /// @return     (some View) step heading view
    ///
    private var stepHeading: some View
    {
        let titles = ["What’s already ahead?", "What matters most?", "What’s realistic?"]
        let prompts = [
            "Look over today’s list and anything starting or due today. Nothing moves without your confirmation",
            "Choose what deserves your attention and put it in order",
            "Make room for the time and energy you have. These reflections are optional"
        ]
        return VStack(alignment: .leading, spacing: 16)
        {
            Text(date.formatted(date: .complete, time: .omitted))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            PlanningWelcomeHeading(caption: "Step \(step + 1) of 3", title: titles[step], subtitle: prompts[step])
            {
                if step == 0 { TodayVisionSunrise() }
                else { Image(systemName: step == 1 ? "star.fill" : "leaf.fill") }
            }
            ProgressView(value: Double(step + 1), total: 3)
                .tint(accent).accessibilityHidden(true)
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    ///
    /// @fcn        TodayVisionView.stepActions
    /// @brief      Present step actions in TodayVisionView
    /// @details    Includes “Previous step” in the rendered content
    ///
    /// @return     (some View) step actions view
    ///
    private var stepActions: some View
    {
        VStack(spacing: 12)
        {
            Button(action: advance)
            {
                Label(step == 2 ? "Save today’s vision" : "Save and continue",
                      systemImage: step == 2 ? "checkmark" : "arrow.right")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(canvas)
                    .background(accent, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain).disabled(saving)
            if step > 0
            {
                Button("Previous step", systemImage: "chevron.left") { step -= 1 }
                    .buttonStyle(.borderless).frame(minHeight: 44)
            }
            Text("Each step saves your progress. Confirmed moves stay in place even if you leave")
                .padding(.horizontal, 12)
                .padding(.bottom, 18)
                .font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    ///
    /// @fcn        TodayVisionView.body
    /// @brief      Build the today vision view interface
    /// @details    Composes `NavigationStack` for TodayVisionView
    ///
    /// @return     (some View) today vision view content
    ///
    var body: some View
    {
        NavigationStack { visionForm }
    }

    ///
    /// @fcn        TodayVisionView.visionForm
    /// @brief      Present vision form in TodayVisionView
    /// @details    Includes “Move to On the Table”, “Ahead today” and “One priority is enough to
    ///             begin” in the rendered content
    ///
    /// @return     (some View) vision form view
    ///
    private var visionForm: some View
    {
        ScrollViewReader
        { proxy in
            Form
            {
                Section
                {
                    stepHeading
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                if step == 0
                {
                    Section
                    {
                        let items = candidates
                        if items.isEmpty
                        {
                            Text(
                                """
                                Nothing dated for today needs attention. You can choose any \
                                priorities in the next step
                                """
                            )
                        }

                        ForEach(items)
                        {
                            source in
                            VStack(alignment: .leading, spacing: 8)
                            {
                                Text(source.card.word).completedItemTitle(source.card.isTitleChecked, font: .headline, color: .primary)
                                Text(source.collectionTitle + " · " + source.listTitle).font(.caption).foregroundStyle(
                                    .secondary)
                                Button(
                                    plan.priorities.contains(where:
                                        {
                                            $0.id == source.id
                                        })
                                    ? "Selected for today" : "Make a priority"
                                )
                                {
                                    select(source)
                                }
                                .disabled(plan.priorities.contains(where:
                                        {
                                            $0.id == source.id
                                        }))
                                if isScheduled(source), table != nil, access?.moveForDailyPlan != nil
                                {
                                    Button("Move to On the Table", systemImage: "arrow.right.circle")
                                    {
                                        transfer = source
                                    }
                                }
                            }
                            .buttonStyle(.borderless)
                            .padding(.vertical, 6)
                        }
                    }
                    header:
                    {
                        Text("Ahead today")
                    }
                    .listRowBackground(panel)

                    if table == nil
                    {
                        Text(
                            """
                            On the Table isn't available. You can still plan using items in their \
                            current locations
                            """
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                    }
                }
                else if step == 1
                {
                    Section
                    {
                        if plan.priorities.isEmpty
                        {
                            Text("One priority is enough to begin").foregroundStyle(
                                .secondary)
                        }

                        ForEach(plan.priorities)
                        {
                            priority in
                            HStack
                            {
                                Text(priority.resolve(in: sources)?.card.word ?? priority.title).completedItemTitle(priority.resolve(in: sources)?.card.isTitleChecked == true, font: .body, color: .primary)
                                Spacer()
                                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(
                                    true)
                            }
                        }
                        .onDelete
                        {
                            plan.priorities.remove(atOffsets: $0)
                        }
                        .onMove
                        {
                            plan.priorities.move(fromOffsets: $0, toOffset: $1)
                        }

                        Button("Choose priorities", systemImage: "plus.circle")
                        {
                            showsPicker = true
                        }

                        Button("Add priority", systemImage: "square.and.pencil")
                        {
                            showsNew = true
                        }
                    }
                    header:
                    {
                        Text("Your priorities")
                    }
                    footer:
                    {
                        Text(
                            """
                            Use Edit to reorder or remove links. The original items stay where \
                            they are
                            """
                        )
                    }
                    .listRowBackground(panel)
                }
                else
                {
                    Section("Your intention")
                    {
                        visionField(.intention, $plan.intention, "What would make today meaningful?", next: .constraints)
                    }
                    .listRowBackground(panel)

                    Section("Make room for")
                    {
                        visionField(.constraints, $plan.constraints, "Available time, energy, or other constraints", next: .concerns)
                    }
                    .listRowBackground(panel)

                    Section("Risks or concerns")
                    {
                        visionField(.concerns, $plan.concerns, "Anything that might get in the way?")
                    }
                    .listRowBackground(panel)
                }

                Section
                {
                    stepActions
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            .onChange(of: focusedField)
            { _, field in
                guard let field else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(field, anchor: .center) }
            }
            .onChange(of: step) { focusedField = nil }
            .contentMargins(.top, 8, for: .scrollContent)
            .listSectionSpacing(18)
            .scrollContentBackground(.hidden)
            .background(canvas)
            .tint(accent)
            .toolbarBackground(canvas, for: .navigationBar)
            .navigationTitle("Today's Vision").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Plan", systemImage: "chevron.left")
                    {
                        dismiss()
                    } .accessibilityLabel("Back to Today’s Plan")
                }

                ToolbarItemGroup(placement: .topBarTrailing)
                {
                    if step == 1
                    {
                        EditButton().tint(accent)
                    }
                }
            }
            .onAppear
            {
                step = min(2, max(0, plan.visionStep ?? 0))
            }
            .sheet(isPresented: $showsPicker)
            {
                DailyPriorityPicker(sources: sources, priorities: $plan.priorities, target: .day(plan.id))
            }
            .sheet(isPresented: $showsNew)
            {
                NewDailyPriorityView
                {
                    select($0)
                }
            }
            .confirmationDialog(
                "Move to On the Table?",
                isPresented: Binding(get:
                    {
                        transfer != nil
                    }, set:
                    {
                        if !$0
                        {
                            transfer = nil
                        }
                    }),
                titleVisibility: .visible
            )
            {
                Button("Move original item")
                {
                    let previous = plan
                    let finishUndo = access?.prepareMoveUndo?()
                    guard let source = transfer, let table,
                    let moved = access?.moveForDailyPlan?(source, table.reference)
                    else
                    {
                        transferError = true;
                        transfer = nil;

                        return
                    }

                    let reference = DailyPlanPriority(moved)    /* Qualified record reference */

                    if let index = plan.priorities.firstIndex(where:
                        {
                            $0.id == source.id
                        })
                    {
                        plan.priorities[index] = reference
                    }
                    else
                    {
                        select(moved)
                    }

                    transfer = nil

                    // The move is already committed; retain the link and report any plan-save failure
                    let persisted = onSave()
                    planSaveFailed = !persisted
                    let saved = plan
                    let undo = finishUndo?()
                    TransferConfirmationPresenter.shared.show(
                        TransferConfirmation(title: moved.card.word, destination: table.owner.title),
                        target: MovedItemTarget(ownerID: table.owner.id, listID: table.reference.listID, card: moved.card),
                        undo: undo.map { receipt in
                            {
                                var restored = previous
                                guard plan == saved, receipt.restore({
                                    if persisted { restored = try DailyPlanStore.save(previous, replacing: saved) }
                                }) else { return false }
                                plan = restored
                                if persisted { onRestored?(restored) }
                                return true
                            }
                        })
                }

                Button("Cancel", role: .cancel)
                {
                    transfer = nil
                }
            }
            message:
            {
                Text(
                    """
                    Moves ‘\(transfer?.card.word ?? "")’ from Scheduled to On the Table and \
                    selects it for today. Dates, times, and details are retained. This does not \
                    create a second item
                    """
                )
            }
            .alert("Plan not saved", isPresented: $planSaveFailed)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    """
                    Your draft is still open. The saved plan may have changed, or saving failed. \
                    Return to your plan to review it and retry. Any confirmed item moves remain \
                    saved
                    """
                )
            }
            .alert("Item wasn't moved", isPresented: $transferError)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    """
                    The source or destination may have changed, or saving failed. Your original \
                    item has been retained. Please try again
                    """
                )
            }
        }
    }
}


///
/// Retains the current daily check-in state
///
/// @section    Purpose
///     Stores the chosen focus, changed-context writing, and optional submission time independently
///     of historical check-in entries
///
struct DailyCheckIn: Codable, Equatable
{
    var focus: DailyPlanPriority? = nil         /* Today Focus selection      */
    var changed                   = ""          /* Value with requested edits */
    var savedAt: Date?            = nil         /* Saved at                   */
}


///
/// Retains a submitted feeling as values
///
/// @section    Purpose
///     Preserves the original emoji and label even when presets change or the user chooses a custom
///     feeling
///
struct CheckInMood: Codable, Equatable
{
    let emoji:   String         /* Chosen emoji symbol    */
    let label:   String         /* Resolved display label */

    ///
    /// @fcn        CheckInMood.display
    /// @brief      Resolve display for CheckInMood
    /// @details    Separates the emoji and mood label with one space
    ///
    /// @return     (String) display
    ///
    var display: String         /* Display display text */
    {
        emoji + " " + label
    }


    ///
    /// @fcn        CheckInMood.custom(emoji:label:)
    /// @brief      Validate a custom emoji-and-label check-in mood
    /// @details    Requires usable mood text and a valid emoji selection and returns nil when the
    ///             input cannot form a supported mood
    ///
    /// @param[in]  emoji  Emoji text proposed for a reaction or check-in mood
    /// @param[in]  label  User-visible description accompanying the custom mood
    ///
    /// @return     (CheckInMood?) trimmed supported emoji and nonempty label of at most forty
    ///             characters, or nil for invalid input
    ///
    static func custom(emoji: String, label: String) -> CheckInMood?
    {
        let emoji   =                                                   /* Chosen emoji symbol    */
            emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let label   =                                                   /* Resolved display label */
            label.trimmingCharacters(in: .whitespacesAndNewlines)
        let scalars = emoji.unicodeScalars                              /* Unicode scalar values  */
        let isEmoji =                                                   /* Emoji state            */
        scalars.contains
        {
            $0.properties.isEmojiPresentation
        }

        || (scalars.contains
            {
                $0.value == 0xFE0F
            }
            && scalars.contains
            {
                $0.properties.isEmoji
            })

        guard emoji.count == 1, isEmoji, !label.isEmpty, label.count <= 40 else
        {
            return nil
        }

        return CheckInMood(emoji: emoji, label: label)
    }
}


///
/// Defines preset and custom check-in mood choices
///
/// @section    Purpose
///     Maps named choices to retained emoji and label values while leaving none and custom choices
///     unresolved for user input
///
enum CheckInMoodChoice: String, CaseIterable, Identifiable
{
    case none, great, good, okay, low, struggling, custom

    ///
    /// @fcn        CheckInMoodChoice.id
    /// @brief      Identify CheckInMoodChoice values
    /// @details    Returns `self`
    ///
    /// @return     (Self) id
    ///
    var id: Self                                                /* Record or view identity */
    {
        self
    }

    ///
    /// @fcn        CheckInMoodChoice.mood
    /// @brief      Resolve mood for CheckInMoodChoice
    /// @details    Maps each case to its mood, including `none`, `great` and `good`
    ///
    /// @return     (CheckInMood?) mood when available
    ///
    var mood: CheckInMood?      /* Saved check-in mood */
    {
        switch self
        {
        case .none, .custom:
            nil
        case .great:
            CheckInMood(emoji: "😊", label: "Great")
        case .good:
            CheckInMood(emoji: "🙂", label: "Good")
        case .okay:
            CheckInMood(emoji: "😐", label: "Okay")
        case .low:
            CheckInMood(emoji: "😔", label: "Low")
        case .struggling:
            CheckInMood(emoji: "😣", label: "Struggling")
        }
    }

    ///
    /// @fcn        CheckInMoodChoice.title
    /// @brief      Resolve title for CheckInMoodChoice
    /// @details    Maps each case to its title, including `none` and `custom`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        switch self
        {
        case .none:
                    "Not selected"
        case .custom:
                    "Custom…"
        default:
            mood?.display ?? ""
        }
    }
}


///
/// Retains one submitted check-in moment
///
/// @section    Purpose
///     Stores its writing, focus, plan context, and available progress snapshot so subsequent plan
///     edits do not rewrite history
///
struct DailyCheckInEntry: Codable, Equatable, Identifiable
{
    let id:             String                  /* Record or view identity     */
    let savedAt:        Date                    /* Saved at                    */
    let changed:        String                  /* Value with requested edits  */
    let focus:          DailyPlanPriority?      /* Today Focus selection       */
    let intention:      String                  /* Saved daily intention       */
    let constraints:    String                  /* Available time or capacity  */
    let concerns:       String                  /* Saved planning concerns     */
    let priorities:     [DailyPlanPriority]     /* Ordered planning priorities */
    let completedTasks: Int?                    /* Completed tasks             */
    let totalTasks:     Int?                    /* Total tasks                 */
    let notes:          Int?                    /* Note content records        */
    let unavailable:    Int?                    /* Unresolved reference state  */
    let legacy:         Bool                    /* Earlier-format input        */
    var mood:           CheckInMood? = nil      /* Saved check-in mood         */
}


///
/// Provides compatible check-in history projections
///
/// @section    Purpose
///     Exposes retained entries and converts a legacy submitted check-in without inventing
///     unavailable plan or progress snapshots
///
extension DailyPlan
{
    ///
    /// @fcn        DailyPlan.checkInHistory
    /// @brief      Legacy records have no historical plan/progress snapshot. Do not invent one
    /// @details    Sets `saved` and `timestamp` before returning
    ///
    /// @return     ([DailyCheckInEntry]) check in history
    ///
    var checkInHistory: [DailyCheckInEntry]     /* Check in history */
    {
        if let checkIns
        {
            return checkIns
        }

        guard let saved = checkIn, let timestamp = saved.savedAt else
        {
            return []
        }

        return [
            .init(
                id: "legacy:" + id, savedAt: timestamp, changed: saved.changed,
                focus: saved.focus, intention: "", constraints: "", concerns: "", priorities: [],
                completedTasks: nil, totalTasks: nil, notes: nil, unavailable: nil, legacy: true)
        ]
    }


    ///
    /// @fcn        DailyPlan.recordCheckIn(changed:sources:at:mood:)
    /// @brief      Append a snapshot of the current daily check-in
    /// @details    Captures the user's reflection, mood, priorities, and their live completion
    ///             context at the supplied timestamp
    ///
    /// @param[in]  changed    User-authored reflection describing what changed
    /// @param[in]  sources    Live owner-qualified workspace items used to resolve retained
    ///                        references
    /// @param[in]  timestamp  Explicit timestamp to store or format
    /// @param[in]  mood       Optional mood captured with the check-in
    ///
    /// @return     (Void) no return value
    ///
    mutating func recordCheckIn(
        changed:      String,
        sources:      [PlanningSearchResult],
        at timestamp: Date         = .now,
        mood:         CheckInMood? = nil
    )
    {
        var entries  = checkInHistory                                   /* Entries being processed  */
        let focus    =                                                  /* Today Focus selection    */
            DailyCheckInProgress.focus(plan: self, sources: sources)
        let progress =                                                  /* Operation progress state */
            DailyCheckInProgress.counts(plan: self, sources: sources)

        entries.append(
            .init(
                id: UUID().uuidString, savedAt: timestamp, changed: changed, focus: focus,
                intention: intention, constraints: constraints, concerns: concerns, priorities: priorities,
                completedTasks: progress.completed, totalTasks: progress.tasks,
                notes: progress.notes, unavailable: progress.unavailable, legacy: false, mood: mood))

        checkIns = entries
        checkIn = DailyCheckIn(focus: focus, changed: changed, savedAt: timestamp)
    }
}


///
/// Browses retained daily planning history
///
/// @section    Purpose
///     Reads saved intentions, check-ins, and reviews without writing a plan merely because history
///     is opened
///
struct DailyHistoryReviewView: View
{
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.scenePhase) private var scenePhase                   /* Scene phase                    */
    @State private var date: Date                                       /* Date used by this operation    */
    @State private var document = DailyPlanStore.Document()             /* Daily-plan store snapshot      */
    @AppStorage private var storedData: Data                            /* Stored data                    */
    private let calendar:               Calendar                        /* Date calculation calendar      */
    private let defaults:               UserDefaults                    /* Preference storage domain      */

    @State private var loadError:       String?         /* Load error                     */


    ///
    /// @fcn        DailyHistoryReviewView.init(date:calendar:defaults:)
    /// @brief      Configure history observation for a represented day
    /// @details    Retains calendar and preferences and binds stored daily-plan bytes so later
    ///             saves can refresh the displayed history
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (DailyHistoryReviewView) initialized instance
    ///
    init(date: Date, calendar: Calendar, defaults: UserDefaults = .standard)
    {
        _date = State(initialValue: date)
        self.calendar = calendar;
        self.defaults = defaults
        _storedData = AppStorage(wrappedValue: Data(), DailyPlanStore.key, store: defaults)
    }


    ///
    /// @fcn        DailyHistoryReviewView.plan
    /// @brief      Resolve plan for DailyHistoryReviewView
    /// @details    Returns `document.plans[PlanningDate.key(date, calendar: calendar)]`
    ///
    /// @return     (DailyPlan?) plan when available
    ///
    private var plan: DailyPlan?        /* Daily planning record */
    {
        document.plans[PlanningDate.key(date, calendar: calendar)]
    }

    ///
    /// @fcn        DailyHistoryReviewView.isToday
    /// @brief      Check whether DailyHistoryReviewView is today
    /// @details    Evaluates `calendar.isDateInToday(date)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isToday: Bool           /* Today state */
    {
        calendar.isDateInToday(date)
    }


    ///
    /// @fcn        DailyHistoryReviewView.reload
    /// @brief      Reload retained planning and check-in history
    /// @details    Reads the represented day's saved plan and updates the view's history or
    ///             retained-data error state
    ///
    /// @return     (Void) no return value
    ///
    private func reload()
    {
        do
        {
            document = try DailyPlanStore.load(from: defaults);
            loadError = nil
        }
        catch
        {
            loadError = error.localizedDescription
        }
    }


    ///
    /// @fcn        DailyHistoryReviewView.checkInTime(_:timeZoneID:)
    /// @brief      Format a check-in timestamp in its recorded time zone
    /// @details    Uses the saved time-zone identifier with a fallback when that identifier is no
    ///             longer available
    ///
    /// @param[in]  timestamp   Explicit timestamp to store or format
    /// @param[in]  timeZoneID  Recorded time-zone identifier used to format the check-in timestamp
    ///
    /// @return     (String) localized time label using the saved time zone or the view calendar's
    ///             fallback zone
    ///
    private func checkInTime(_ timestamp: Date, timeZoneID: String) -> String
    {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)          /* Selected display style */

        style.timeZone = TimeZone(identifier: timeZoneID) ?? calendar.timeZone

        return timestamp.formatted(style)
    }


    ///
    /// @fcn        DailyHistoryReviewView.text(_:_:)
    /// @brief      Build a labeled history-text section
    /// @details    Presents the recorded value using the history view's shared heading and body
    ///             styling
    ///
    /// @param[in]  title  Display title or proposed title text
    /// @param[in]  value  Stored or user-entered text to decode, inspect, or display
    ///
    /// @return     (some View) a labeled history-text section
    ///
    private func text(_ title: String, _ value: String) -> some View
    {
        Group
        {
            if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            {
                VStack(alignment: .leading, spacing: 4)
                {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(value)
                }
            }
        }
    }


    ///
    /// @fcn        DailyHistoryReviewView.body
    /// @brief      Build the daily history review view interface
    /// @details    Includes “Your records couldn't be opened”, “Try again” and “Progress reflects
    ///             your linked items now” in the rendered content
    ///
    /// @return     (some View) daily history review view content
    ///
    var body: some View         /* Daily History Review layout */
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    PlenactCalendarDateField(title: "Review day", selection: $date)
                    Text(
                        """
                        Saved records only. Save an open Check-in or plan before reviewing its \
                        changes here
                        """
                    ).font(
                        .caption
                    ).foregroundStyle(.secondary)
                    Menu("Saved days")
                    {
                        ForEach(document.plans.keys.sorted(by: >), id: \.self)
                        {
                            key in
                            if let day = PlanningDate.date(key, calendar: calendar)
                            {
                                Button(day.formatted(date: .abbreviated, time: .omitted))
                                {
                                    date = day
                                }
                            }
                        }
                    } .disabled(document.plans.isEmpty)
                }

                if let loadError
                {
                    Section("Your records couldn't be opened")
                    {
                        Text(loadError)
                        Button("Try again", action: reload)
                    }
                }
                else if let plan
                {
                    Section(isToday ? "Your day so far" : "Saved daily plan")
                    {
                        text("Intention", plan.intention)
                        if isToday
                        {
                            let counts =        /* Aggregate record counts */
                                DailyCheckInProgress.counts(plan: plan, sources: access?.searchableItems ?? [])

                            Text("\(counts.completed) of \(counts.tasks) priority tasks complete").font(.headline)
                            if counts.tasks > 0
                            {
                                ProgressView(value: Double(counts.completed), total: Double(counts.tasks))
                            }

                            Text("\(counts.notes) Notes · \(counts.unavailable) unavailable links").font(.caption)
                            .foregroundStyle(.secondary)
                            Text("Progress reflects your linked items now").font(.caption).foregroundStyle(.secondary)
                        }

                        Text("\(plan.checkInHistory.count) saved Check-ins")
                        if isToday,
                        let focus = DailyCheckInProgress.focus(plan: plan, sources: access?.searchableItems ?? [])
                        {
                            text(
                                "Your next focus",
                                focus.resolve(in: access?.searchableItems ?? [])?.card.word ?? focus.title)
                        }

                        text("Make room for", plan.constraints)
                        text("Risks or concerns", plan.concerns)
                        ForEach(plan.priorities)
                        {
                            priority in
                            Text(priority.title)
                        }

                        if !isToday
                        {
                            Text(
                                """
                                Saved priorities are context; completion at each Check-in is \
                                recorded below
                                """
                            ).font(
                                .caption
                            ).foregroundStyle(.secondary)
                        }
                    }

                    Section("Check-ins · " + plan.timeZoneID)
                    {
                        if plan.checkInHistory.isEmpty
                        {
                            Text("No saved Check-ins for this day").foregroundStyle(.secondary)
                        }

                        ForEach(plan.checkInHistory.sorted
                            {
                                $0.savedAt < $1.savedAt
                            })
                        {
                            entry in
                            VStack(alignment: .leading, spacing: 10)
                            {
                                HStack(alignment: .firstTextBaseline)
                                {
                                    Text(checkInTime(entry.savedAt, timeZoneID: plan.timeZoneID)).font(.headline)
                                    if let mood = entry.mood
                                    {
                                        Text(mood.display).font(.subheadline)
                                    }
                                } .accessibilityElement(children: .combine)
                                if entry.changed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                {
                                    Text("Checked in without a note").foregroundStyle(.secondary)
                                }
                                else
                                {
                                    Text(entry.changed)
                                }

                                if let completed = entry.completedTasks, let total = entry.totalTasks
                                {
                                    Text(
                                        """
                                        \(completed) of \(total) priority tasks complete at this \
                                        Check-in
                                        """
                                    ).font(
                                        .subheadline)
                                    Text(
                                        """
                                        \(entry.notes ?? 0) Notes · \(entry.unavailable ?? 0) \
                                        unavailable links
                                        """
                                    )
                                    .font(.caption).foregroundStyle(.secondary)
                                }

                                if let focus = entry.focus
                                {
                                    text("Next focus", focus.title)
                                }

                                if entry.legacy
                                {
                                    Text(
                                        """
                                        Retained from the original Check-in. A plan and progress \
                                        snapshot was not recorded at that time
                                        """
                                    ).font(.caption).foregroundStyle(.secondary)
                                }
                                else
                                {
                                    DisclosureGroup("Plan at this Check-in")
                                    {
                                        text("Intention", entry.intention)
                                        text("Make room for", entry.constraints)
                                        text("Risks or concerns", entry.concerns)
                                        ForEach(entry.priorities)
                                        {
                                            priority in
                                            Text(priority.title)
                                        }
                                    }
                                }
                            } .padding(.vertical, 6)
                        }
                    }

                    if let review = plan.eveningReview
                    {
                        Section("Evening review")
                        {
                            Text(review.completedAt == nil ? "In progress" : "Completed")
                            text("What helped", review.helped)
                            text("What was difficult", review.difficult)
                            text("Carry into tomorrow", review.tomorrow)
                            ForEach(review.achievements)
                            {
                                item in
                                Text(item.title)
                            }
                        }
                    }
                }
                else
                {
                    Section
                    {
                        Text("No saved plan or Check-ins for this day").foregroundStyle(.secondary)
                    }
                }
            }
            .textSelection(.enabled)
            .navigationTitle("Daily review").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done")
                    {
                        dismiss()
                    }
                }
            }
            .task
            {
                reload()
            }
            .onChange(of: storedData)
            {
                _, _ in
                reload()
            }
            .onChange(of: scenePhase)
            {
                _, phase in
                if phase == .active
                {
                    reload()
                }
            }
        }
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
    }
}


///
/// Summarizes live progress for linked daily priorities
///
/// @section    Purpose
///     Counts task completion while retaining Notes and unavailable links as separate context
///     rather than treating them as unfinished tasks
///
enum DailyCheckInProgress
{
    ///
    /// @fcn        DailyCheckInProgress.counts(plan:sources:)
    /// @brief      Count task, note, and unresolved daily priorities
    /// @details    Counts all resolved tasks in tasks and their completed subset separately; notes
    ///             and missing live source references have their own counts
    ///
    /// @param[in]  plan     Daily plan supplying the retained priorities and review state
    /// @param[in]  sources  Live owner-qualified workspace items used to resolve retained
    ///                      references
    ///
    /// @return     (( completed: Int, tasks: Int, notes: Int, unavailable: Int )) completed-task
    ///             count, total task count, note count, and unresolved-priority count
    ///
    static func counts(plan: DailyPlan, sources: [PlanningSearchResult]) -> (
        completed: Int, tasks: Int, notes: Int, unavailable: Int
    )
    {
        var result =                                            /* Accumulated output value */
            (completed: 0, tasks: 0, notes: 0, unavailable: 0)

        for priority in plan.priorities
        {
            guard let source = priority.resolve(in: sources) else
            {
                result.unavailable += 1;

                continue
            }

            if source.card.presentation == .note
            {
                result.notes += 1
            }
            else
            {
                result.tasks += 1;

                if source.card.isTitleChecked
                {
                    result.completed += 1
                }
            }
        }

        return result
    }


    ///
    /// @fcn        DailyCheckInProgress.focus(plan:sources:)
    /// @brief      Resolve the daily plan's still-eligible check-in focus
    /// @details    Requires the recorded focus to remain among the priorities and resolve to a live
    ///             note or incomplete task; otherwise returns nil
    ///
    /// @param[in]  plan     Daily plan supplying the retained priorities and review state
    /// @param[in]  sources  Live owner-qualified workspace items used to resolve retained
    ///                      references
    ///
    /// @return     (DailyPlanPriority?) still-selected live note or incomplete task priority, or
    ///             nil when no eligible focus remains
    ///
    static func focus(plan: DailyPlan, sources: [PlanningSearchResult]) -> DailyPlanPriority?
    {
        guard let focus = plan.checkIn?.focus,
        plan.priorities.contains(where:
            {
                $0 == focus
            }),
        let source = focus.resolve(in: sources),
        source.card.presentation == .note || !source.card.isTitleChecked
        else
        {
            return nil
        }

        return focus
    }
}


///
/// Presents a new check-in against the shared Daily plan
///
/// @section    Purpose
///     Resolves live priorities, records current context and progress on submission, and leaves the
///     draft available when saving fails
///
struct TodayCheckInView: View
{
    @Binding var plan: DailyPlan                                        /* Daily planning record          */
    let date:          Date                                             /* Date used by this operation    */
    let onSave:        () -> Bool                                       /* Persist the edited value       */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var showsPicker = false                              /* Picker visibility              */
    @State private var showsNew    = false                              /* New visibility                 */
    @State private var saveFailed  = false                              /* Save failed                    */

    ///
    /// @fcn        TodayCheckInView.sources
    /// @brief      Resolve sources for TodayCheckInView
    /// @details    Returns `access?.searchableItems ?? []`
    ///
    /// @return     ([PlanningSearchResult]) sources
    ///
    private var sources: [PlanningSearchResult]         /* Source records or files */
    {
        access?.searchableItems ?? []
    }

    ///
    /// @fcn        TodayCheckInView.checkIn
    /// @brief      Check in for TodayCheckInView
    /// @details    Returns `plan.checkIn ?? DailyCheckIn()`
    ///
    /// @return     (DailyCheckIn) check in
    ///
    private var checkIn: DailyCheckIn           /* Check in */
    {
        plan.checkIn ?? DailyCheckIn()
    }

    @State private var changed                       = ""       /* Value with requested edits */
    @State private var moodChoice: CheckInMoodChoice = .none    /* Mood choice                */
    @State private var customEmoji                   = ""       /* Custom emoji               */
    @State private var customFeeling                 = ""       /* Custom feeling             */

    ///
    /// @fcn        TodayCheckInView.selectedMood
    /// @brief      Resolve selected mood for TodayCheckInView
    /// @details    Uses `CheckInMood.custom`
    ///
    /// @return     (CheckInMood?) selected mood when available
    ///
    private var selectedMood: CheckInMood?      /* Selected mood */
    {
        moodChoice == .custom ? CheckInMood.custom(emoji: customEmoji, label: customFeeling) : moodChoice.mood
    }

    ///
    /// @fcn        TodayCheckInView.hasUnsavedCheckIn
    /// @brief      Check whether TodayCheckInView has unsaved check in
    /// @details    Evaluates `!changed.isEmpty || moodChoice != .none || !customEmoji.isEmpty ||
    ///             !customFeeling.isEmpty`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var hasUnsavedCheckIn: Bool         /* Unsaved Check In availability */
    {
        !changed.isEmpty || moodChoice != .none || !customEmoji.isEmpty || !customFeeling.isEmpty
    }

    @State private var didSave = false                          /* Save completion flag */
    @State private var selectedFocus: DailyPlanPriority?        /* Selected focus       */


    ///
    /// @fcn        TodayCheckInView.init(plan:date:onSave:)
    /// @brief      Seed check-in editing from the shared daily plan
    /// @details    Retains the plan binding, represented date, and checked save callback and
    ///             restores the currently recorded focus selection
    ///
    /// @param[in]  plan    Daily plan supplying the retained priorities and review state
    /// @param[in]  date    Represented date for the operation
    /// @param[in]  onSave  Save callback returning true only when the owner accepts the edited
    ///                     value
    ///
    /// @return     (TodayCheckInView) initialized instance
    ///
    init(plan: Binding<DailyPlan>, date: Date, onSave: @escaping () -> Bool)
    {
        _plan = plan;
        self.date = date;
        self.onSave = onSave
        _selectedFocus = State(initialValue: plan.wrappedValue.checkIn?.focus)
    }


    ///
    /// @fcn        TodayCheckInView.focusPlan
    /// @brief      Resolve focus plan for TodayCheckInView
    /// @details    Sets `result`, `latest` and `latest.focus` before returning
    ///
    /// @return     (DailyPlan) focus plan
    ///
    private var focusPlan: DailyPlan    /* Focus plan */
    {
        var result = plan               /* Accumulated output value   */
        var latest = checkIn;           /* Most recent retained value */

        latest.focus = selectedFocus;
        result.checkIn = latest

        return result
    }

    @State private var confirmsLeaving = false          /* Confirms leaving */


    ///
    /// @fcn        TodayCheckInView.selectFocus(_:)
    /// @brief      Stage the check-in focus selection
    /// @details    Assigns the optional priority to local selection state; the shared plan is
    ///             updated only by the later save action
    ///
    /// @param[in]  priority  Owner-qualified daily priority, or nil when clearing an optional
    ///                       selection
    ///
    /// @return     (Void) no return value
    ///
    private func selectFocus(_ priority: DailyPlanPriority?)
    {
        selectedFocus = priority
    }


    ///
    /// @fcn        TodayCheckInView.save
    /// @brief      Save a single check-in snapshot with optional mood
    /// @details    Rejects duplicate saves and invalid custom moods, retains the previous plan
    ///             before mutation, and restores it if the checked save callback fails
    ///
    /// @return     (Void) no return value
    ///
    private func save()
    {
        guard !didSave, moodChoice != .custom || selectedMood != nil else
        {
            return
        }

        let previous = plan     /* Previous value for comparison */

        plan.checkIns = plan.checkInHistory
        plan.checkIn = focusPlan.checkIn

        plan.recordCheckIn(changed: changed, sources: sources, mood: selectedMood)
        if onSave()
        {
            didSave = true;

            dismiss()
        }
        else
        {
            plan = previous;
            saveFailed = true
        }
    }


    ///
    /// @fcn        TodayCheckInView.body
    /// @brief      Build the today check in view interface
    /// @details    Includes “A moment to reset”, “Where am I?” and “Choose priorities” in the
    ///             rendered content
    ///
    /// @return     (some View) today check in view content
    ///
    var body: some View         /* Today Check In layout */
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Text("A moment to reset").font(.title2.bold())
                    Text(date.formatted(date: .complete, time: .omitted)).foregroundStyle(.secondary)
                    Text("Notice where you are, adjust your plan, and choose one useful next step").foregroundStyle(
                        .secondary)
                }

                Section("Where am I?")
                {
                    let progress =                                                      /* Operation progress state */
                        DailyCheckInProgress.counts(plan: plan, sources: sources)

                    Text("\(progress.completed) of \(progress.tasks) priority tasks complete").font(.headline)
                    if progress.tasks > 0
                    {
                        ProgressView(value: Double(progress.completed), total: Double(progress.tasks))
                    }

                    if progress.notes > 0
                    {
                        Text("\(progress.notes) linked Notes for context").foregroundStyle(.secondary)
                    }

                    if progress.unavailable > 0
                    {
                        Text("\(progress.unavailable) unavailable links · saved context retained").foregroundStyle(
                            .secondary)
                    }

                    if plan.priorities.isEmpty
                    {
                        Text("You can start a plan now, even without a morning review").foregroundStyle(.secondary)
                    }
                }

                Section
                {
                    ForEach(plan.priorities)
                    {
                        priority in

                        let source =                            /* Source value for this operation */
                            priority.resolve(in: sources)

                        HStack(alignment: .top, spacing: 12)
                        {
                            Image(
                                systemName: source == nil
                                ? "link.badge.plus"
                                : (source?.card.presentation == .note
                                    ? "note.text"
                                    : (source?.card.isTitleChecked == true ? "checkmark.circle.fill" :
                                        "circle"
                                    ))
                            )
                            .foregroundStyle(source?.card.isTitleChecked == true ? Color.green : Color.secondary)
                            VStack(alignment: .leading, spacing: 5)
                            {
                                Text(source?.card.word ?? priority.title).completedItemTitle(source?.card.isTitleChecked == true, font: .headline, color: .primary)
                                Text(
                                    source == nil
                                    ?
                                        """
                                        Unavailable · remove this link and choose the item again \
                                        if needed
                                        """
                                    : (source?.card.presentation == .note
                                        ? "Note"
                                        : (source?.card.isTitleChecked == true ? "Complete" :
                                            "Not complete"
                                        ))
                                ).font(.caption).foregroundStyle(.secondary)
                                if let source, source.card.presentation == .note || !source.card.isTitleChecked
                                {
                                    let focused =       /* Current focus selection */
                                    DailyCheckInProgress.focus(plan: focusPlan, sources: sources)?.id == priority.id

                                    Button(focused ? "Next focus ✓" : "Focus on this next")
                                    {
                                        selectFocus(focused ? nil : priority)
                                    }
                                    .accessibilityValue(focused ? "Selected" : "Not selected")
                                }
                            }
                        } .padding(.vertical, 4)
                    }
                    .onDelete
                    {
                        plan.priorities.remove(atOffsets: $0)
                    }
                    .onMove
                    {
                        plan.priorities.move(fromOffsets: $0, toOffset: $1)
                    }

                    Button("Choose priorities", systemImage: "plus.circle")
                    {
                        showsPicker = true
                    }

                    Button("Add priority", systemImage: "square.and.pencil")
                    {
                        showsNew = true
                    }
                }
                header:
                {
                    Text("What matters next?")
                }
                footer:
                {
                    Text(
                        """
                        Use Edit to reorder or set a priority aside. Removing a link keeps the \
                        original item in place. Your next focus is optional
                        """
                    )
                }

                Section
                {
                    Picker("Mood", selection: $moodChoice)
                    {
                        ForEach(CheckInMoodChoice.allCases)
                        {
                            choice in
                            Text(choice.title).tag(choice)
                        }
                    } .pickerStyle(.menu)
                    if moodChoice == .custom
                    {
                        TextField("Emoji", text: $customEmoji)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .accessibilityHint("Enter one emoji using the emoji keyboard")
                        TextField("Feeling, such as quietly hopeful", text: $customFeeling).textInputAutocapitalization(
                            .sentences
                        )
                        .onChange(of: customFeeling)
                        {
                            _, value in

                            customFeeling = String(value.prefix(40))
                        }

                        if selectedMood == nil
                        {
                            Text("Enter one emoji and a feeling of up to 40 characters").font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        else if let selectedMood
                        {
                            Text(selectedMood.display).accessibilityLabel("Your mood: " + selectedMood.display)
                        }
                    }
                }
                header:
                {
                    Text("How are you feeling?")
                }
                footer:
                {
                    Text("Optional. Choose what fits this moment; each new Check-in starts fresh")
                }

                Section("What changed?")
                {
                    TextField(
                        "New information, a small win, or a change of plan (optional)", text: $changed, axis: .vertical
                    ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                }

                Section("Is this still realistic?")
                {
                    TextField("Your intention", text: $plan.intention, axis: .vertical).textInputAutocapitalization(
                        .sentences
                    ).lineLimit(2 ... 5)
                    TextField("Available time, energy, or other constraints", text: $plan.constraints, axis: .vertical)
                    .textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    TextField("Risks or concerns", text: $plan.concerns, axis: .vertical).textInputAutocapitalization(
                        .sentences
                    ).lineLimit(2 ... 5)
                }

                Section
                {
                    Button("Save check-in", action: save).disabled(moodChoice == .custom && selectedMood == nil).font(
                        .headline
                    ).frame(maxWidth: .infinity, minHeight: 44)
                    if let saved = checkIn.savedAt
                    {
                        Text("Last check-in " + saved.formatted(date: .omitted, time: .shortened)).font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Text(
                        """
                        Each Save adds a timestamped entry to Daily review and updates your shared \
                        daily plan. Plan adjustments stay open when returning to Plan; an unsaved \
                        Check-in note or mood must be saved here
                        """
                    ).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Today's Check-in").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Plan", systemImage: "chevron.left")
                    {
                        if hasUnsavedCheckIn
                        {
                            confirmsLeaving = true
                        }
                        else
                        {
                            dismiss()
                        }
                    } .accessibilityLabel("Back to Today's Plan")
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    EditButton()
                }
            }
            .sheet(isPresented: $showsPicker)
            {
                DailyPriorityPicker(sources: sources, priorities: $plan.priorities, target: .day(plan.id))
            }
            .sheet(isPresented: $showsNew)
            {
                NewDailyPriorityView
                {
                    source in

                    let priority = DailyPlanPriority(source)    /* Selected planning priority */

                    if !plan.priorities.contains(where:
                        {
                            $0.id == priority.id
                        })
                    {
                        plan.priorities.append(priority)
                    }
                }
            }
            .interactiveDismissDisabled(hasUnsavedCheckIn)
            .confirmationDialog(
                "Leave without saving this Check-in?", isPresented: $confirmsLeaving, titleVisibility: .visible
            )
            {
                Button("Discard Check-in and return to Plan", role: .destructive)
                {
                    dismiss()
                }

                Button("Keep editing", role: .cancel)
                {
                }
            }
            .alert("Check-in not saved", isPresented: $saveFailed)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    """
                    Your edits are still open. The saved plan may have changed, or saving failed. \
                    Return to Plan to save or reopen it before retrying
                    """
                )
            }
        }
    }
}


///
/// Presents the saved Daily plan summary in Today
///
/// @section    Purpose
///     Uses the same retained plan as the review workflows and delegates opening without modifying
///     history
///
struct TodayPlanSummaryPanel: View
{
    @ScaledMetric(relativeTo: .title2) private var headingSize:    CGFloat = 26                 /* Heading size                  */
    @ScaledMetric(relativeTo: .headline) private var subtitleSize: CGFloat = 20                 /* Subtitle size                 */
    @ScaledMetric(relativeTo: .body) private var bodySize:         CGFloat = 19                 /* Body size                     */
    let date:                                                      Date                         /* Date used by this operation   */
    let calendar:                                                  Calendar                     /* Date calculation calendar     */
    let sources:                                                   [PlanningSearchResult]       /* Source records or files       */
    let onOpen:                                                    () -> Void                   /* Open the selected destination */
    let welcomesPlan:                                              Bool                         /* Welcomes plan                 */
    private let defaults:                                          UserDefaults                 /* Preference storage domain     */
    @AppStorage private var storedData:                            Data                         /* Stored data                   */
    @Environment(\.scenePhase) private var scenePhase                                           /* Scene phase                   */
    @State private var readFailed = false                                                       /* Read failed                   */

    @State private var plan: DailyPlan?         /* Daily planning record */


    ///
    /// @fcn        TodayPlanSummaryPanel.init(date:calendar:sources:defaults:welcomesPlan:onOpen:)
    /// @brief      Configure a live daily-plan summary and open action
    /// @details    Retains its represented date, source context, welcome choice, and callback and
    ///             observes daily-plan storage without writing a plan
    ///
    /// @param[in]  date          Represented date for the operation
    /// @param[in]  calendar      Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  sources       Live owner-qualified workspace items used to resolve retained
    ///                           references
    /// @param[in]  defaults      Preferences store used for this operation
    /// @param[in]  welcomesPlan  Whether the daily-plan summary participates in the welcome cue
    /// @param[in]  onOpen        Action invoked when the summary is opened
    ///
    /// @return     (TodayPlanSummaryPanel) initialized instance
    ///
    init(
        date:         Date,
        calendar:     Calendar,
        sources:      [PlanningSearchResult],
        defaults:     UserDefaults = .standard,
        welcomesPlan: Bool         = false,
        onOpen:       @escaping () -> Void
    )
    {
        self.welcomesPlan = welcomesPlan
        self.date = date;
        self.calendar = calendar;
        self.sources = sources;
        self.defaults = defaults;

        self.onOpen = onOpen
        _storedData = AppStorage(wrappedValue: Data(), DailyPlanStore.key, store: defaults)
    }


    ///
    /// @fcn        TodayPlanSummaryPanel.reload
    /// @brief      Refresh the represented day's quiet plan summary
    /// @details    Loads the retained plan for display and exposes storage failures without
    ///             inventing replacement history
    ///
    /// @return     (Void) no return value
    ///
    private func reload()
    {
        do
        {
            plan = try DailyPlanStore.load(from: defaults).plans[PlanningDate.key(date, calendar: calendar)]
            readFailed = false
        }
        catch
        {
            plan = nil;
            readFailed = true
        }
    }


    ///
    /// @fcn        TodayPlanSummaryPanel.body
    /// @brief      Build the today plan summary panel interface
    /// @details    Includes “☀️”, “Today's Plan” and “Next focus · ” in the rendered content
    ///
    /// @return     (some View) today plan summary panel content
    ///
    var body: some View         /* Today Plan Summary Panel layout */
    {
        VStack(alignment: .leading, spacing: 14)
        {
            HStack(spacing: 8)
            {
                Text("☀️").accessibilityHidden(true)
                Text("Today's Plan")
            }
            .font(.system(size: headingSize, weight: .semibold))
            .modifier(TodayWelcomeGlow(highlighted: welcomesPlan))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if readFailed
            {
                Text(
                    """
                    Your saved plan couldn't be read. Open Today's Plan to review the issue. Your \
                    records have been kept unchanged
                    """
                ).foregroundStyle(.secondary)
            }
            else if let plan
            {
                if !plan.intention.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    Text(plan.intention).font(.system(size: subtitleSize, weight: .semibold)).fixedSize(
                        horizontal: false, vertical: true)
                }

                if let focus = DailyCheckInProgress.focus(plan: plan, sources: sources),
                let source = focus.resolve(in: sources)
                {
                    Label("Next focus · " + source.card.word, systemImage: "scope").font(.system(size: bodySize))
                    .foregroundStyle(.blue)
                }

                if plan.priorities.isEmpty
                {
                    Text(
                        """
                        What deserves your attention today? Choose a Card or Note, or add a new \
                        priority in your plan
                        """
                    ).foregroundStyle(.secondary)
                }
                else
                {
                    Text("Your chosen priorities").font(.system(size: bodySize)).foregroundStyle(.secondary)
                    ForEach(Array(plan.priorities.prefix(3)))
                    {
                        priority in

                        let source =                            /* Source value for this operation */
                            priority.resolve(in: sources)

                        HStack(alignment: .top, spacing: 12)
                        {
                            Image(
                                systemName: source == nil
                                ? "link.badge.plus"
                                : (source?.card.presentation == .note
                                    ? "note.text"
                                    : (source?.card.isTitleChecked == true ? "checkmark.circle.fill" :
                                        "circle"
                                    ))
                            )
                            .foregroundStyle(source?.card.isTitleChecked == true ? Color.green : Color.secondary)
                            VStack(alignment: .leading, spacing: 4)
                            {
                                Text(source?.card.word ?? priority.title).completedItemTitle(source?.card.isTitleChecked == true, font: .system(size: bodySize, weight: .semibold), color: .primary)
                                Text(
                                    source == nil
                                    ? "Unavailable · saved context retained"
                                    : (source?.card.presentation == .note
                                        ? "Note"
                                        : (source?.card.isTitleChecked == true ? "Complete" :
                                            "Not complete"
                                        ))
                                )
                                .font(.caption).foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 0)
                        } .accessibilityElement(children: .combine)
                    }

                    if plan.priorities.count > 3
                    {
                        Text("\(plan.priorities.count - 3) more priorities in your plan").font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            else
            {
                Text("What would make today meaningful?").font(.system(size: subtitleSize, weight: .semibold))
                Text(
                    """
                    Choose a few priorities, leave room for real life, and take one useful step. \
                    Your morning vision, check-in, and evening review all connect here
                    """
                ).foregroundStyle(.secondary)
            }

            Button(action: onOpen)
            {
                Label(plan == nil && !readFailed ? "Plan today" : "Open today's plan", systemImage:
                    "arrow.up.right"
                )
                .frame(minHeight: 44, alignment: .leading)
            } .buttonStyle(.plain).foregroundStyle(.blue)
            .accessibilityHint("Opens Today's Plan and the Planning Rhythm reviews")
        }
        .font(.system(size: bodySize))
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: PlanningDate.key(date, calendar: calendar))
        {
            reload()
        }
        .onChange(of: storedData)
        {
            _, _ in
            reload()
        }
        .onChange(of: scenePhase)
        {
            _, phase in
            if phase == .active
            {
                reload()
            }
        }
    }
}
