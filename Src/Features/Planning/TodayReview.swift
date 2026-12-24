// -------------------------------------------------------------------------------------------------
// @file       TodayReview.swift
// @brief      Daily and weekly reflections with checked content decisions
// @details    Defines review actions, retained decisions, evening reflection, and weekly records.
//             Protects multi-store mutations with recovery snapshots, derives live review
//             candidates, and saves review progress against baselines so failed or conflicting
//             operations retain the user's draft
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Defines deliberate actions available during review
///
/// @section    Purpose
///     Distinguishes leaving content in place, completion, archival, and movement to built-in Lists
///     or a specified date
///
enum DailyReviewAction: Codable, Equatable
{
    case keep, keepTomorrow, table, complete, archive, queue, brew, tomorrow, date(String)

    ///
    /// @fcn        DailyReviewAction.title
    /// @brief      Resolve title for DailyReviewAction
    /// @details    Maps each case to its title, including `keep`, `keepTomorrow` and `table`
    ///
    /// @return     (String) title
    ///
    var title: String                                                                   /* User-facing title */
    {
        switch self
        {
        case .keep:
                    "Leave in place"
        case .keepTomorrow:
                    "Keep on the Table for tomorrow"
        case .table:
                    "Bring onto the Table"
        case .complete:
                    "Mark complete"
        case .archive:
                    "Archive"
        case .brew:
                    "Let it brew"
        case .queue:
                    "Return to In the Queue"
        case .tomorrow:
                    "Carry into tomorrow"
        case .date(let key):
                    "Move to \(key)"
        }
    }
}


extension DailyReviewAction
{
    ///
    /// @fcn        DailyReviewAction.successMessage(item:)
    /// @brief      Resolve success message for DailyReviewAction
    /// @details    Maps each case to its success message, including `keep`, `keepTomorrow` and
    ///             `table`
    ///
    /// @param[in]  item  Item (String)
    ///
    /// @return     (String) success message
    ///
    func successMessage(item: String) -> String
    {
        switch self
        {
        case .keep: return "Left ‘\(item)’ in place · decision saved"
        case .keepTomorrow: return "Kept ‘\(item)’ on the Table for tomorrow"
        case .table: return "Moved ‘\(item)’ onto On the Table"
        case .brew: return "Moved ‘\(item)’ to Up for Brew"
        case .queue: return "Moved ‘\(item)’ into In the Queue"
        case .tomorrow: return "Moved ‘\(item)’ to tomorrow's Day list"
        case .date(let key): return "Moved ‘\(item)’ to the Day list for \(key)"
        case .complete: return "Marked ‘\(item)’ complete"
        case .archive: return "Archived ‘\(item)’ · available to restore"
        }
    }


    ///
    /// @fcn        DailyReviewAction.confirmationMessage(item:review:)
    /// @brief      Short, action-specific blocks retain the native confirmation dialog's
    ///             accessibility
    /// @details    Maps each case to its confirmation message, including `keep`, `keepTomorrow` and
    ///             `table`
    ///
    /// @param[in]  item    Item (String)
    /// @param[in]  review  Review (String)
    ///
    /// @return     (String) confirmation message
    ///
    func confirmationMessage(item: String, review: String) -> String
    {
        let effect: String
        let detail: String
        switch self
        {
        case .keep:
            effect = "Leave this item in its current list"
            detail = "Its dates and details stay the same"
        case .keepTomorrow:
            effect = "Keep this item on the Table for tomorrow"
            detail = "No copy is created and its dates stay the same"
        case .table:
            effect = "Move this item onto On the Table"
            detail = "Its existing dates and details are preserved"
        case .brew:
            effect = "Move this item to Up for Brew"
            detail = "Keep its dates and details. Pause reminders and alarms until it moves out. No review is required."
        case .queue:
            effect = "Move this item into In the Queue"
            detail = "Its existing dates and details are preserved"
        case .tomorrow:
            effect = "Move this item to tomorrow's Day list"
            detail = "Its existing dates and details are preserved; this does not change its deadline"
        case .date(let key):
            effect = "Move this item to the Day list for " + key
            detail = "Its existing dates and details are preserved; this does not change its deadline"
        case .complete:
            effect = "Mark this item complete"
            detail = "The item is retained"
        case .archive:
            effect = "Archive this item"
            detail = "It remains recoverable; nothing is permanently deleted"
        }
        return "ITEM\n" + item + "\n\nWHAT HAPPENS\n" + effect
            + "\n\nDETAILS\n" + detail + "\n\nRECORD\nThis decision is saved in " + review
    }
}


///
/// Records an accepted review decision
///
/// @section    Purpose
///     Retains before-and-after owner-qualified references, the selected action, and its recording
///     time for review history
///
struct DailyReviewDecision: Codable, Equatable, Identifiable
{
    var id = UUID()                     /* Record UUID                     */
    let source: DailyPlanPriority       /* Source value for this operation */
    let result: DailyPlanPriority       /* Result being assembled          */
    let action: DailyReviewAction       /* Requested user operation        */
    var recordedAt = Date()             /* Recorded at                     */
}


///
/// Retains evening reflection and review progress
///
/// @section    Purpose
///     Stores the current step, completion time, reflection writing, achievements, and accepted
///     decisions within a Daily plan
///
struct DailyEveningReview: Codable, Equatable
{
    var step = 0                                        /* Current review step       */
    var completedAt: Date?                              /* Completed at              */
    var helped                              = ""        /* Saved review successes    */
    var difficult                           = ""        /* Saved review difficulties */
    var tomorrow                            = ""        /* Following local day       */
    var decisions:    [DailyReviewDecision] = []        /* Saved review decisions    */
    var achievements: [DailyPlanPriority]   = []        /* Saved period highlights   */
}


///
/// Derives the unfinished content eligible for daily review
///
/// @section    Purpose
///     Resolves retained priorities and relevant workspace sources while excluding reference-only
///     material using the supplied labels
///
enum TodayReviewSelection
{
    ///
    /// @fcn        TodayReviewSelection.items(plan:date:access:referenceLabelIDs:calendar:includesQueue:)
    /// @brief      Select the day's unfinished review candidates
    /// @details    Resolves priorities and relevant workspace content through calendar access while
    ///             excluding reference-only material according to the supplied label IDs
    ///
    /// @param[in]  plan               Daily plan supplying the retained priorities and review state
    /// @param[in]  date               Represented date for the operation
    /// @param[in]  access             Checked calendar and personal-owner access callbacks
    /// @param[in]  referenceLabelIDs  Label IDs marking reference content that should be excluded
    ///                                from action selection
    /// @param[in]  calendar           Calendar supplying local-day, time-zone, and week-boundary
    ///                                rules
    /// @param[in]  includesQueue      Includes queue (Bool)
    ///
    /// @return     ([PlanningSearchResult]) owner-qualified unfinished items eligible for the
    ///             represented day's evening review
    ///
    static func items(
        plan:              DailyPlan,
        date:              Date,
        access:            PlanningCalendarAccess,
        referenceLabelIDs: Set<String>,
        calendar:          Calendar,
        includesQueue:     Bool = false
    ) -> [PlanningSearchResult]
    {
        let day    =                                                    /* Day under consideration     */
            access.document.week(for: date, calendar: calendar)
        let listID =                                                    /* Owner-local List identifier */
            day?.dayListIDs[PlanningDate.key(date, calendar: calendar)]
        let tables = Set(                                               /* Filtered tables entries     */
            access.library.filter
            {
                $0.isActive && $0.kind == .list && $0.title == "On the Table"
            } .map(\.id))

        let brewing = Set(access.library.filter(\.isBrew).map(\.id))
        return access.searchableItems.filter
        {
            item in
            guard !brewing.contains(item.collectionID), !item.card.isDivider, !item.card.isOutsideActivePlan,
                Set(item.card.labelIDs).isDisjoint(with: referenceLabelIDs) else
            {
                return false
            }

            let selected = plan.priorities.contains     /* Current selection */
            {
                $0.resolve(in: [item]) != nil
            }

            let inWorkingList =         /* In working list */
            (item.collectionID == day?.id && item.listID == listID) || tables.contains(item.collectionID)

            let scheduledToday = item.card.hasWindow(on: date, calendar: calendar) || [(item.card.startDate, item.card.startDateKind),
                                  (item.card.dueDate, item.card.dueDateKind)].contains
            { value, kind in kind.includesDate && value.map { calendar.isDate($0, inSameDayAs: date) } == true }
            let overdue = item.card.dueDateKind.includesDate && item.card.dueDate.map
            { calendar.startOfDay(for: $0) < calendar.startOfDay(for: date) } == true
            let inQueue = includesQueue && access.library.contains
            { $0.id == item.collectionID && $0.isActive && $0.title == "In the Queue" }
            return selected || inWorkingList || (!item.card.isTitleChecked && (scheduledToday || overdue || inQueue))
        }
    }


    ///
    /// @fcn        TodayReviewSelection.pending(_:review:)
    /// @brief      Find review items without a recorded decision
    /// @details    Compares candidate identities against the saved evening review so already
    ///             handled items are not offered again
    ///
    /// @param[in]  items   Candidate workspace items to inspect
    /// @param[in]  review  Optional recorded evening-review decisions
    ///
    /// @return     ([PlanningSearchResult]) candidate items without a matching persisted review
    ///             decision
    ///
    static func pending(_ items: [PlanningSearchResult], review: DailyEveningReview?) -> [PlanningSearchResult]
    {
        items.filter
        {
            item in
            guard !item.card.isTitleChecked else
            {
                return false
            }

            return !(review?.decisions.contains
                {
                    $0.source.resolve(in: [item]) != nil || $0.result.resolve(in: [item]) != nil
                }
                ?? false)
        }
    }
}


///
/// Guides the user through an evening review
///
/// @section    Purpose
///     Keeps pending decisions separate from committed progress and applies source changes through
///     checked workspace operations
///
struct TodayReviewView: View
{
    @Binding var plan: DailyPlan                                        /* Daily planning record          */
    let date:          Date                                             /* Date used by this operation    */
    let baseline:      DailyPlan?                                       /* Original state for comparison  */
    let onSave:        ()          -> Bool                              /* Persist the edited value       */
    var nextOnly = false
    let onCommitted:   (DailyPlan) -> Void                              /* Committed callback             */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var didInitializeReview = false
    @State private var openedReviewItem: PlanningSearchResult?
    @State private var reviewQuery = ""
    @State private var reviewGroup = "All"
    @State private var browseAll = false
    @State private var showsFullList = false
    @State private var batchIDs: [String] = []
    @State private var laterIDs = Set<String>()
    @State private var expandedIDs = Set<String>()
    @State private var includesQueue = false
    @State private var previousDecisions: [DailyReviewDecision] = []
    @AppStorage("Plenact.NextRecommendations") private var showsSuggestions = true
    @State private var step           = 0                               /* Current review step            */
    @State private var selectedDate   = Date()                          /* Selected date                  */
    @State private var operationError = false                           /* Operation error                */

    @State private var pendingSource: PlanningSearchResult?                     /* Pending source       */
    @State private var pendingAction: DailyReviewAction?                        /* Pending action       */
    @State private var dateSource:    PlanningSearchResult?                     /* Date source          */
    @State private var chosenDateDecision: (PlanningSearchResult, String)?      /* Chosen date decision */

    ///
    /// @fcn        TodayReviewView.calendar
    /// @brief      Resolve calendar for TodayReviewView
    /// @details    Sets `value` and `value.timeZone` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    private var calendar: Calendar      /* Date calculation calendar */
    {
        var value = access?.document.calendar ?? .current       /* Value being processed */

        value.timeZone = TimeZone(identifier: plan.timeZoneID) ?? .current

        return value
    }

    ///
    /// @fcn        TodayReviewView.review
    /// @brief      Resolve review for TodayReviewView
    /// @details    Returns `plan.eveningReview ?? DailyEveningReview()`
    ///
    /// @return     (DailyEveningReview) review
    ///
    private var review: DailyEveningReview      /* Review record being inspected */
    {
        plan.eveningReview ?? DailyEveningReview()
    }

    ///
    /// @fcn        TodayReviewView.items
    /// @brief      Resolve items for TodayReviewView
    /// @details    Uses `LabelLibraryStore.load`, `TodayReviewSelection.items` and `labels.map`
    ///
    /// @return     ([PlanningSearchResult]) items
    ///
    private var items: [PlanningSearchResult]           /* Items being processed */
    {
        guard let access else
        {
            return []
        }

        let labels = LabelLibraryStore.load().labels.filter     /* Available label definitions */
        {
            $0.name.caseInsensitiveCompare("Reference") == .orderedSame || $0.id == LabelLibrary.referenceLabel.id
        }

        return TodayReviewSelection.items(
            plan: plan, date: date, access: access, referenceLabelIDs: Set(labels.map(\.id)), calendar: calendar, includesQueue: includesQueue)
    }

    ///
    /// @fcn        TodayReviewView.pendingItems
    /// @brief      Resolve pending items for TodayReviewView
    /// @details    Returns `TodayReviewSelection.pending(items, review: plan.eveningReview)`
    ///
    /// @return     ([PlanningSearchResult]) pending items
    ///
    private var pendingItems: [PlanningSearchResult]
    { TodayReviewSelection.pending(items, review: plan.eveningReview) }

    ///
    /// @fcn        TodayReviewView.group(for:)
    /// @brief      Resolve group for TodayReviewView
    /// @details    Uses `access?.document.week`, `PlanningDate.key` and `item.card.hasWindow`
    ///
    /// @param[in]  item  Item (PlanningSearchResult)
    ///
    /// @return     (String) group
    ///
    private func group(for item: PlanningSearchResult) -> String
    {
        let day = access?.document.week(for: date, calendar: calendar)
        let list = day?.dayListIDs[PlanningDate.key(date, calendar: calendar)]
        let scheduled = item.card.hasWindow(on: date, calendar: calendar) || [(item.card.startDate, item.card.startDateKind), (item.card.dueDate, item.card.dueDateKind)]
            .contains { value, kind in kind.includesDate && value.map { calendar.isDate($0, inSameDayAs: date) } == true }
        if (item.collectionID == day?.id && item.listID == list) || scheduled
            || plan.priorities.contains(where: { $0.resolve(in: [item]) != nil }) { return "From today" }
        if item.card.dueDateKind.includesDate, let due = item.card.dueDate,
            calendar.startOfDay(for: due) < calendar.startOfDay(for: date) { return "Earlier overdue" }
        if access?.library.contains(where: { $0.id == item.collectionID && $0.title == "In the Queue" }) == true
        { return "In the Queue" }
        return "On the Table"
    }


    ///
    /// @fcn        TodayReviewView.filteredItems
    /// @brief      Resolve filtered items for TodayReviewView
    /// @details    Uses `pendingItems.filter` and `reviewQuery.trimmingCharacters`
    ///
    /// @return     ([PlanningSearchResult]) filtered items
    ///
    private var filteredItems: [PlanningSearchResult]
    {
        pendingItems.filter
        {
            (reviewGroup == "All" || group(for: $0) == reviewGroup)
            && (reviewQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || ($0.card.word + " " + $0.collectionTitle + " " + $0.listTitle)
                    .localizedCaseInsensitiveContains(reviewQuery.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
    }

    ///
    /// @fcn        TodayReviewView.visibleItems
    /// @brief      Resolve visible items for TodayReviewView
    /// @details    Uses `filteredItems.filter` and `batchIDs.contains`
    ///
    /// @return     ([PlanningSearchResult]) visible items
    ///
    private var visibleItems: [PlanningSearchResult]
    { browseAll ? filteredItems : filteredItems.filter { batchIDs.contains($0.id) } }

    ///
    /// @fcn        TodayReviewView.startBatch
    /// @brief      Start batch for TodayReviewView
    /// @details    Uses `NextReviewBatch.identities` and `expandedIDs.removeAll`
    ///
    /// @return     (Void) No return value
    ///
    private func startBatch()
    {
        batchIDs = NextReviewBatch.identities(filteredItems, excluding: laterIDs)
        expandedIDs.removeAll()
    }


    ///
    /// @fcn        TodayReviewView.reviewRow(_:allowsDeferral:prefix:)
    /// @brief      Present review row in TodayReviewView
    /// @details    Includes “Due · ”, “Today” and “Leave in place” in the rendered content
    ///
    /// @param[in]  source          Source (PlanningSearchResult)
    /// @param[in]  allowsDeferral  Allows deferral (Bool)
    /// @param[in]  prefix          Prefix (String)
    ///
    /// @return     (some View) review row view
    ///
    private func reviewRow(_ source: PlanningSearchResult, allowsDeferral: Bool = true, prefix: String = "") -> some View
    {
        let expansionKey = prefix + source.id
        return
                            VStack(alignment: .leading, spacing: 8)
                            {
                                DisclosureGroup(isExpanded: Binding(
                                    get: { expandedIDs.contains(expansionKey) },
                                    set: { if $0 { expandedIDs.insert(expansionKey) } else { expandedIDs.remove(expansionKey) } }))
                                {
                                if source.card.startSchedule.intent.isFlexible {
                                    Label(source.card.startDateLabel, systemImage: "calendar")
                                }
                                if source.card.finishSchedule.intent.isFlexible {
                                    Label(source.card.dueDateLabel, systemImage: "calendar")
                                }
                                if let due = source.card.dueDate
                                {
                                    Label("Due · " + source.card.dueDateKind.label(for: due), systemImage:
                                        "calendar"
                                    )
                                    .font(.caption).foregroundStyle(.secondary)
                                }

                                if showsSuggestions && (NextStepRecommendation.carryCount(for: source, decisions: previousDecisions) >= 3
                                    || (source.card.dueDateKind.includesDate && source.card.dueDate.map { calendar.startOfDay(for: $0) < calendar.startOfDay(for: date) } == true))
                                {
                                    Text(NextStepRecommendation.message(for: source.card, on: date, calendar: calendar, carryCount: NextStepRecommendation.carryCount(for: source, decisions: previousDecisions)))
                                        .font(.callout).foregroundStyle(.secondary)
                                }
                                Button(source.card.presentation == .note ? "Open Note" : "Open Card")
                                {
                                    openedReviewItem = source
                                }
                                .accessibilityHint("Open this item and return to your review")
                                Menu("Choose what comes next")
                                {
                                    Section("Today")
                                    {
                                        Button("Leave in place") { propose(.keep, source: source) }
                                        if source.card.presentation == .card
                                        {
                                            Button("Mark as complete") { propose(.complete, source: source) }
                                        }
                                    }
                                    Section("What comes next")
                                    {
                                        Button("Carry into tomorrow's Day list") { propose(.tomorrow, source: source) }
                                        if access?.library.contains(where:
                                            { $0.id == source.collectionID && $0.isActive && $0.title == "On the Table" }) == true
                                        {
                                            Button("Keep on the Table for tomorrow") { propose(.keepTomorrow, source: source) }
                                        }
                                        else
                                        {
                                            Button("Bring onto the Table") { propose(.table, source: source) }
                                        }
                                        Button("Return to In the Queue") { propose(.queue, source: source) }
                                            .disabled(!queueAvailable)
                                        Button("Choose a day") { dateSource = source }
                                    }
                                    Section("Set aside")
                                    {
                                        if BrewSpace.available(in: access?.library ?? []) != nil
                                        {
                                            Button("Let it brew", systemImage: "cup.and.saucer.fill")
                                            { propose(.brew, source: source) }
                                        }
                                        Button("Archive") { propose(.archive, source: source) }
                                    }
                                } .disabled(access?.applyDailyReview == nil)
                                if allowsDeferral && !browseAll
                                {
                                    Button("Review later in this session")
                                    { laterIDs.insert(source.id); batchIDs.removeAll { $0 == source.id } }
                                }
                                }
                                label:
                                {
                                    VStack(alignment: .leading, spacing: 3)
                                    {
                                        Text(source.card.word).font(.headline)
                                        Text(group(for: source) + " · " + source.listTitle)
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                            // Multiple controls in one Form row must handle touches independently.
                            .buttonStyle(.borderless)
                            .padding(.vertical, 4)
    }


    ///
    /// @fcn        TodayReviewView.achievements
    /// @brief      Resolve achievements for TodayReviewView
    /// @details    Uses `items.filter`
    ///
    /// @return     ([PlanningSearchResult]) achievements
    ///
    private var achievements: [PlanningSearchResult]    /* Saved period highlights */
    {
        items.filter
        {
            $0.card.isTitleChecked
        }
    }

    ///
    /// @fcn        TodayReviewView.queueAvailable
    /// @brief      Check the queue available condition for TodayReviewView
    /// @details    Uses `access?.library.contains`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var queueAvailable: Bool    /* Queue available */
    {
        access?.library.contains
        {
            $0.isActive && $0.kind == .list && $0.title == "In the Queue"
        }
        == true
    }


    ///
    /// @fcn        TodayReviewView.text(_:)
    /// @brief      Bind one evening-review text field
    /// @details    Reads and writes the specified key path in the editable review value
    ///
    /// @param[in]  key  Key path selecting the editable preference or optional contextual callback
    ///
    /// @return     (Binding<String>) read-write binding to the selected evening-review text
    ///             property
    ///
    private func text(_ key: WritableKeyPath<DailyEveningReview, String>) -> Binding<String>
    {
        Binding(
            get:
            {
                review[keyPath: key]
            },
            set:
            {
                value in

                var updated = review;           /* Edited value to publish */

                updated[keyPath: key] = value;
                plan.eveningReview = updated
            })
    }


    ///
    /// @fcn        TodayReviewView.propose(_:source:)
    /// @brief      Stage a review action for confirmation
    /// @details    Records the requested action and source item without immediately committing its
    ///             workspace change
    ///
    /// @param[in]  action  Explicit review, toolbar, or contextual action selected by the caller
    /// @param[in]  source  Live source item with its calendar or Library location
    ///
    /// @return     (Void) no return value
    ///
    private func propose(_ action: DailyReviewAction, source: PlanningSearchResult)
    {
        pendingSource = source;
        pendingAction = action
    }


    ///
    /// @fcn        TodayReviewView.advance
    /// @brief      Advance the evening review to its next stage
    /// @details    Uses the current review state to save progress and move through the guided
    ///             review flow
    ///
    /// @return     (Void) no return value
    ///
    private func advance()
    {
        let previous = plan.eveningReview       /* Previous value for comparison */
        var updated  = review                   /* Edited value to publish       */

        updated.step = min(2, step + 1)

        if step == 2
        {
            updated.completedAt = .now
            updated.achievements = achievements.map(DailyPlanPriority.init)
        }

        plan.eveningReview = updated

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
            plan.eveningReview = previous;
            operationError = true
        }
    }


    ///
    /// @fcn        TodayReviewView.perform
    /// @brief      Apply the staged evening-review decision
    /// @details    Uses the checked review callback and updates local progress only when the
    ///             workspace action succeeds
    ///
    /// @return     (Void) no return value
    ///
    private func perform()
    {
        let previous = plan
        let finishUndo = access?.prepareMoveUndo?()
        guard let source = pendingSource, let action = pendingAction,
        let saved = access?.applyDailyReview?(source, action, plan, baseline)
        else
        {
            operationError = true;
            pendingAction = nil;
            pendingSource = nil;

            return
        }

        onCommitted(saved)
        let target = MovedItemTarget(saved.eveningReview?.decisions.last)
        let undo = target == nil ? nil : finishUndo?()
        TransferConfirmationPresenter.shared.show(message: action.successMessage(item: source.card.word),
            target: target, undo: undo.map { receipt in
                {
                    var restored = previous
                    guard plan == saved, receipt.restore({
                        restored = try DailyPlanStore.save(previous, replacing: saved)
                    }) else { return false }
                    onCommitted(restored)
                    return true
                }
            })

        pendingAction = nil;
        pendingSource = nil
    }


    ///
    /// @fcn        TodayReviewView.body
    /// @brief      Build the today review view interface
    /// @details    Includes “What you accomplished”, “Your priorities” and “You can review today
    ///             even without a morning plan” in the rendered content
    ///
    /// @return     (some View) today review view content
    ///
    var body: some View         /* Today Review layout */
    {
        NavigationStack
        {
            Form
            {
                if !nextOnly
                {
                    Section
                    {
                        VStack(alignment: .leading, spacing: 12)
                        {
                            if !nextOnly
                            {
                                Text("\(step + 1) of 3 · "
                                    + ["Notice your progress", "What belongs next?", "Close the day"][step])
                                    .font(.headline)
                            }
                            Text(date.formatted(date: .complete, time: .omitted)).foregroundStyle(.secondary)
                            if !nextOnly { ProgressView(value: Double(step + 1), total: 3) }
                        } .padding(.vertical, 4)
                    }
                }

                if step == 0
                {
                    Section("What you accomplished")
                    {
                        if achievements.isEmpty
                        {
                            Text(
                                """
                                Progress isn't always a checked box. Take a moment to notice what \
                                you learned or made room for
                                """
                            ).foregroundStyle(.secondary)
                        }

                        ForEach(achievements)
                        {
                            source in
                            Label(source.card.word, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }

                    Section("Your priorities")
                    {
                        if plan.priorities.isEmpty
                        {
                            Text("You can review today even without a morning plan").foregroundStyle(.secondary)
                        }

                        ForEach(plan.priorities)
                        {
                            priority in

                            let source =                                                /* Source value for this operation */
                                priority.resolve(in: access?.searchableItems ?? [])

                            VStack(alignment: .leading, spacing: 4)
                            {
                                Text(source?.card.word ?? priority.title).completedItemTitle(source?.card.isTitleChecked == true, font: .body, color: .primary)
                                Text(
                                    source == nil
                                    ? "Unavailable · saved context retained"
                                    : source?.card.closedWithoutCompletion == true ? (source?.card.outcome.title ?? "")
                                    : (source?.card.presentation == .note
                                        ? "Note"
                                        : (source?.card.isTitleChecked == true ? "Complete" :
                                            "Not complete"
                                        ))
                                )
                                .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                else if step == 1
                {
                    Section
                    {
                        Text(
                            """
                            Give each item a decision, or leave it for later. Keeping work is a \
                            valid outcome; no List has to be empty
                            """
                        ).foregroundStyle(.secondary)

                        Text("A useful decision is enough—even leaving something where it is")
                            .font(.footnote).foregroundStyle(.secondary)

                        Picker("Review group", selection: $reviewGroup)
                        {
                            ForEach(["All", "From today", "Earlier overdue", "On the Table", "In the Queue"], id: \.self)
                            { name in
                                Text("\(name) · \(pendingItems.filter { name == "All" || group(for: $0) == name }.count)").tag(name)
                            }
                        }
                        Toggle("Browse all matching items", isOn: $browseAll)
                        Text("\(visibleItems.count) shown · \(filteredItems.count) matching · \(pendingItems.count) remaining overall")
                            .font(.caption).foregroundStyle(.secondary)
                        if !browseAll
                        {
                            if visibleItems.isEmpty
                            {
                                Text(filteredItems.isEmpty ? "No items match this view" : "This small review is complete. You can stop here or consider another five")
                            }
                            Button("Review another five")
                            {
                                laterIDs.formUnion(batchIDs)
                                startBatch()
                            }
                            .disabled(filteredItems.allSatisfy { laterIDs.contains($0.id) || batchIDs.contains($0.id) })
                            if !laterIDs.isEmpty
                            {
                                Button("Revisit items set aside (\(filteredItems.filter { laterIDs.contains($0.id) }.count))")
                                { laterIDs.removeAll(); startBatch() }
                            }
                        }

                        ForEach(visibleItems)
                        {
                            source in
                            reviewRow(source)
                        }
                    }
                    header:
                    {
                        Text("What would you like to consider tonight?")
                    }

                    Section("Find an item")
                    {
                        TextField("Find an item", text: $reviewQuery)
                            .accessibilityLabel("Search review items")
                            .searchHelp(reviewQuery, inline: true)
                    }

                    if !review.decisions.isEmpty
                    {
                        Section
                        {
                            DisclosureGroup("Decisions saved · \(review.decisions.count)")
                            {
                            ForEach(review.decisions)
                            {
                                decision in
                                VStack(alignment: .leading, spacing: 4)
                                {
                                    Text(decision.source.title)
                                    Text(decision.action.title).font(.caption).foregroundStyle(.secondary)
                                    Text(decision.recordedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            }
                        }
                    }
                }
                else
                {
                    Section("What helped?")
                    {
                        TextField(
                            "A useful step, a person, or a small win (optional)", text: text(\.helped), axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }

                    Section("What was difficult?")
                    {
                        TextField(
                            "Something to learn from, without judgment (optional)", text: text(\.difficult),
                            axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }

                    Section("One thought for tomorrow")
                    {
                        TextField(
                            "Leave yourself a gentle starting point (optional)", text: text(\.tomorrow), axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }

                    if let completed = review.completedAt
                    {
                        Text("Last reviewed " + completed.formatted(date: .abbreviated, time: .shortened)).font(
                            .caption
                        ).foregroundStyle(.secondary)
                    }
                }

                Section
                {
                    if !nextOnly && step > 0
                    {
                        Button("Previous step")
                        {
                            step -= 1
                        }
                    }

                    if nextOnly
                    {
                        Button("Enough for tonight") { dismiss() }.font(.headline)
                    }
                    else
                    {
                    Button(step == 2 ? "Save today's review" : "Save and continue", action: advance).font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    Text(
                        """
                        Steps save your progress. Confirmed item actions are immediate and are not \
                        undone by leaving the review
                        """
                    ).font(.footnote).foregroundStyle(.secondary)
                }
                if step == 1
                {
                    Section
                    {
                        DisclosureGroup("Show full list · \(pendingItems.count)", isExpanded: $showsFullList)
                        {
                            Text("All remaining items, including those set aside for this session. Search and group filters above do not limit this list")
                                .font(.caption).foregroundStyle(.secondary)
                            if pendingItems.isEmpty { Text("Nothing else needs a decision right now") }
                            ForEach(pendingItems)
                            { source in reviewRow(source, allowsDeferral: false, prefix: "full/") }
                        }
                    }
                }
                if step == 1
                {
                    Section("Settings")
                    {
                        Toggle("Show gentle suggestions", isOn: $showsSuggestions)
                        Toggle("Include In the Queue", isOn: $includesQueue).disabled(!queueAvailable)
                    }
                }
            }
            .navigationTitle(nextOnly ? "What belongs next?" : "Today's Review").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                if nextOnly
                {
                    ToolbarItem(placement: .principal)
                    {
                        VStack(spacing: 3)
                        {
                            Text("What belongs next?").font(.headline)
                            Text(date.formatted(date: .complete, time: .omitted))
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .multilineTextAlignment(.center)
                        .accessibilityElement(children: .combine)
                    }
                }
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Plan", systemImage: "chevron.left")
                    {
                        dismiss()
                    } .accessibilityLabel("Back to Today's Plan")
                }
            }
        .fullScreenCover(item: $openedReviewItem)
        {
            result in
            if let week = access?.document.weeks.first(where:
                {
                    $0.id == result.collectionID
                })
            {
                PlanningCalendarWeekView(
                    week: week, initialDayID: result.listID, initialCardID: result.card.id,
                    onLeaveForHome:
                    {
                        openedReviewItem = nil
                    })
            }
            else if let owner = access?.library.first(where:
                {
                    $0.id == result.collectionID && $0.isActive
                })
            {
                PlanningSearchLibraryView(
                    collection: owner, initialListID: result.listID, initialCardID: result.card.id,
                    onLeaveForHome:
                    {
                        openedReviewItem = nil
                    })
            }
            else
            {
                VStack(spacing: 16)
                {
                    ContentUnavailableView("Item unavailable", systemImage: "link.badge.plus")
                    Button("Back to review")
                    {
                        openedReviewItem = nil
                    } .padding()
                }
            }
        }
            .onChange(of: reviewQuery) { _, _ in startBatch() }
            .onChange(of: reviewGroup) { _, _ in startBatch() }
            .onChange(of: includesQueue) { _, _ in startBatch() }
            .onChange(of: step) { _, value in if value == 1 { startBatch() } }
            .onAppear
            {
                guard !didInitializeReview else { return }
                didInitializeReview = true
                previousDecisions = (try? DailyPlanStore.load().plans.values.flatMap { $0.eveningReview?.decisions ?? [] }) ?? []
                step = nextOnly ? 1 : min(2, max(0, review.completedAt == nil ? review.step : 0))
                reviewGroup = pendingItems.contains { group(for: $0) == "From today" } ? "From today" : "All"
                startBatch()
            }
            .confirmationDialog(
                pendingAction?.title ?? "Apply decision?",
                isPresented: Binding(
                    get:
                    {
                        pendingAction != nil
                    }, set:
                    {
                        if !$0
                        {
                            pendingAction = nil;
                            pendingSource = nil
                        }
                    }),
                titleVisibility: .visible
            )
            {
                Button("Confirm", action: perform)
                Button("Cancel", role: .cancel)
                {
                    pendingAction = nil;
                    pendingSource = nil
                }
            }
            message:
            {
                Text(pendingAction?.confirmationMessage(item: pendingSource?.card.word ?? "", review: "today's review") ?? "")
            }
            .sheet(
                item: $dateSource,
                onDismiss:
                {
                    if let (source, key) = chosenDateDecision
                    {
                        chosenDateDecision = nil;

                        propose(.date(key), source: source)
                    }
                }
            )
            {
                source in
                NavigationStack
                {
                    PlenactCalendarSelectionPanel(title: "Move to a day", selection: $selectedDate)
                    .navigationTitle("Move to a day").navigationBarTitleDisplayMode(.inline)
                    .toolbar
                    {
                        ToolbarItem(placement: .cancellationAction)
                        {
                            Button("Cancel")
                            {
                                dateSource = nil
                            }
                        }

                        ToolbarItem(placement: .confirmationAction)
                        {
                            Button("Choose")
                            {
                                chosenDateDecision = (source, PlanningDate.key(selectedDate, calendar: calendar))
                                dateSource = nil
                            }
                        }
                    }
                }
            }
            .alert("Review not updated", isPresented: $operationError)
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(
                    """
                    The item or saved plan may have changed, or saving failed. Your draft is still \
                    open. Return to your plan and retry. No successful review decision has been \
                    recorded for the failed action
                    """
                )
            }
        }
    }
}


///
/// Retains the reflection and decisions for a calendar Week
///
/// @section    Purpose
///     Stores calendar conventions, progress, writing, priorities, and completion state so daily
///     records resolve to the correct review period
///
struct WeeklyReviewRecord: Codable, Equatable, Identifiable
{
    let id:           String                            /* Record or view identity     */
    let startKey:     String                            /* Dated Week boundary key     */
    let timeZoneID:   String                            /* Time zone ID                */
    let firstWeekday: Int                               /* Calendar week boundary      */
    var step                               = 0          /* Current review step         */
    var highlights                         = ""         /* Saved weekly highlights     */
    var learned                            = ""         /* Saved review lessons        */
    var direction                          = ""         /* Requested move direction    */
    var constraints                        = ""         /* Available time or capacity  */
    var risks                              = ""         /* Saved planning concerns     */
    var priorities:  [DailyPlanPriority]   = []         /* Ordered planning priorities */
    var routineResponse: RoutineResponse?
    var decisions:   [DailyReviewDecision] = []         /* Saved review decisions      */
    var updatedAt:   Date?                              /* Updated at                  */
    var completedAt: Date?                              /* Completed at                */


    ///
    /// @fcn        WeeklyReviewRecord.init(date:calendar:)
    /// @brief      Initialize the review period for a calendar week
    /// @details    Derives the week's local start and end keys and retains its calendar context for
    ///             later review lookup
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (WeeklyReviewRecord) initialized instance
    ///
    init(date: Date, calendar: Calendar)
    {
        startKey = PlanningDate.weekKey(date, calendar: calendar)
        timeZoneID = calendar.timeZone.identifier
        firstWeekday = calendar.firstWeekday
        id = startKey + "|" + timeZoneID + "|" + String(firstWeekday)
    }


    ///
    /// @fcn        WeeklyReviewRecord.calendar
    /// @brief      Resolve calendar for WeeklyReviewRecord
    /// @details    Sets `value`, `value.timeZone` and `value.firstWeekday` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    var calendar: Calendar      /* Date calculation calendar */
    {
        var value = Calendar(identifier: .gregorian)    /* Calendar for date calculations */

        value.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        value.firstWeekday = firstWeekday

        return value
    }

    ///
    /// @fcn        WeeklyReviewRecord.dayKeys
    /// @brief      Resolve day keys for WeeklyReviewRecord
    /// @details    Uses `PlanningDate.days` and `PlanningDate.key`
    ///
    /// @return     (Set<String>) day keys
    ///
    var dayKeys: Set<String>    /* Day keys */
    {
        Set(PlanningDate.days(in: startKey, calendar: calendar).map
            {
                PlanningDate.key($0, calendar: calendar)
            })
    }


    ///
    /// @fcn        WeeklyReviewRecord.dailyPlans(in:)
    /// @brief      Find daily plans represented by this weekly review
    /// @details    Filters the stored daily-plan document using the review's inclusive date range
    ///
    /// @param[in]  document  Retained document containing the operation's current workspace records
    ///
    /// @return     ([DailyPlan]) retained daily plans falling within the weekly review's date range
    ///
    func dailyPlans(in document: DailyPlanStore.Document) -> [DailyPlan]
    {
        document.plans.values.filter
        {
            dayKeys.contains($0.id)
        } .sorted
        {
            $0.id < $1.id
        }
    }
}


///
/// Persists validated weekly review documents
///
/// @section    Purpose
///     Loads versioned records and saves against retained baselines so concurrent changes and
///     malformed data are surfaced
///
@MainActor
enum WeeklyReviewStore
{
    static let key = "Plenact.WeeklyReviews.v1"         /* Persistence lookup key */


    ///
    /// Wraps weekly review records in a versioned document
    ///
    /// @section    Purpose
    ///     Keys records by their calendar-qualified review identity and retains the schema version
    ///     for compatibility checks
    ///
    struct Document: Codable
    {
        var version                               = 1;          /* Serialized format version */
        var records: [String: WeeklyReviewRecord] = [:]         /* Records being processed   */
    }


    ///
    /// @fcn        WeeklyReviewStore.load(from:)
    /// @brief      Load and validate retained weekly review records
    /// @details    Returns an empty document when storage is absent and propagates unreadable or
    ///             unsupported stored data
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Document) validated weekly-review document, or an empty document for absent
    ///             storage
    ///
    /// @throws     Explicit failures include `DailyPlanStore.Failure.corrupt`,
    ///             `DailyPlanStore.Failure.unsupported`. Errors from throwing dependencies
    ///             propagate unless handled within this operation
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> Document
    {
        guard defaults.object(forKey: key) != nil else
        {
            return Document()
        }

        guard let data = defaults.data(forKey: key), let document = try? JSONDecoder().decode(Document.self, from: data)
        else
        {
            throw DailyPlanStore.Failure.corrupt
        }

        guard document.version == 1 else
        {
            throw DailyPlanStore.Failure.unsupported
        }

        for (id, value) in document.records
        {
            guard id == value.id, TimeZone(identifier: value.timeZoneID) != nil, (1 ... 7).contains(value.firstWeekday),
            (0 ... 2).contains(value.step),
            PlanningDate.date(value.startKey, calendar: value.calendar) != nil,
            Set(value.priorities.map(\.id)).count == value.priorities.count,
            Set(value.decisions.map(\.id)).count == value.decisions.count
            else
            {
                throw DailyPlanStore.Failure.corrupt
            }
        }

        return document
    }


    ///
    /// @fcn        WeeklyReviewStore.save(_:replacing:to:)
    /// @brief      Save a weekly review against its expected baseline
    /// @details    Validates the current retained value before replacing the draft so concurrent
    ///             changes are reported rather than overwritten
    ///
    /// @param[in]  draft     Editable value proposed for persistence
    /// @param[in]  baseline  Expected retained value used to detect a conflicting edit
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (WeeklyReviewRecord) saved weekly review including its updated persistence
    ///             metadata
    ///
    /// @throws     Explicit failures include `DailyPlanStore.Failure.conflict`,
    ///             `DailyPlanStore.Failure.write`. Errors from throwing dependencies propagate
    ///             unless handled within this operation
    ///
    static func save(
        _ draft:            WeeklyReviewRecord,
        replacing baseline: WeeklyReviewRecord?,
        to defaults:        UserDefaults = .standard
    ) throws -> WeeklyReviewRecord
    {
        var document = try load(from: defaults)         /* Source document snapshot */

        guard document.records[draft.id] == baseline else
        {
            throw DailyPlanStore.Failure.conflict
        }

        var saved = draft;      /* Saved state under review */

        saved.updatedAt = .now
        document.records[saved.id] = saved

        let data = try JSONEncoder().encode(document)
        guard VerifiedPreferenceWrite.save(data, forKey: key, to: defaults) else
        {
            throw DailyPlanStore.Failure.write
        }

        return saved
    }
}


///
/// Presents a weekly reflection and planning workflow
///
/// @section    Purpose
///     Loads daily context and existing records, edits a baseline-backed draft, and saves
///     deliberate decisions through checked owner access
///
struct WeeklyReviewView: View
{
    let calendar:         Calendar                                      /* Date calculation calendar      */
    private let defaults: UserDefaults                                  /* Preference storage domain      */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var selectedDate: Date                               /* Selected date                  */
    @State private var draft:        WeeklyReviewRecord                 /* Local editing draft            */
    @State private var baseline:     WeeklyReviewRecord?                /* Original state for comparison  */
    @State private var daily                         =                  /* Daily planning state           */
        DailyPlanStore.Document()
    @State private var records: [WeeklyReviewRecord] = []               /* Records being processed        */
    @State private var loaded                        = false            /* Initial load completed         */
    @State private var loadFailed                    = false            /* Load failed                    */
    @State private var showsPicker                   = false            /* Picker visibility              */
    @State private var confirmsDiscard               = false            /* Confirms discard               */
    @State private var targetDate                    = Date()           /* Target date                    */

    @State private var error: String?                                   /* Reported operation failure    */
    @State private var pending:    PlanningSearchResult?                /* Operation awaiting completion */
    @State private var action:     DailyReviewAction?                   /* Requested user operation      */
    @State private var dateSource: PlanningSearchResult?                /* Date source                   */
    @State private var chosenDate: (PlanningSearchResult, String)?      /* Chosen date                   */


    ///
    /// @fcn        WeeklyReviewView.init(date:calendar:defaults:)
    /// @brief      Seed weekly review editing for a represented date
    /// @details    Retains the calendar and preferences store and creates an initial weekly draft
    ///             without saving it during view construction
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (WeeklyReviewView) initialized instance
    ///
    init(date: Date = .now, calendar: Calendar, defaults: UserDefaults = .standard)
    {
        self.calendar = calendar;
        self.defaults = defaults
        _selectedDate = State(initialValue: date)
        _draft = State(initialValue: WeeklyReviewRecord(date: date, calendar: calendar))
    }


    ///
    /// @fcn        WeeklyReviewView.dirty
    /// @brief      Check the dirty condition for WeeklyReviewView
    /// @details    Uses `WeeklyReviewRecord`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var dirty: Bool     /* Unsaved-change flag */
    {
        loaded && !loadFailed && draft != (baseline ?? WeeklyReviewRecord(date: selectedDate, calendar: calendar))
    }

    ///
    /// @fcn        WeeklyReviewView.sources
    /// @brief      Resolve sources for WeeklyReviewView
    /// @details    Returns `access?.searchableItems ?? []`
    ///
    /// @return     ([PlanningSearchResult]) sources
    ///
    private var sources: [PlanningSearchResult]         /* Source records or files */
    {
        access?.searchableItems ?? []
    }

    // One optional invitation per review. Never cycle through a backlog after a decision.

    ///
    /// @fcn        WeeklyReviewView.brewing
    /// @brief      Resolve brewing for WeeklyReviewView
    /// @details    Uses `Self.brewSuggestion`
    ///
    /// @return     (PlanningSearchResult?) brewing when available
    ///
    private var brewing: PlanningSearchResult?
    {
        guard let access else { return nil }
        return Self.brewSuggestion(for: draft, access: access)
    }

    ///
    /// @fcn        WeeklyReviewView.brewSuggestion(for:access:)
    /// @brief      Resolve brew suggestion for WeeklyReviewView
    /// @details    Requires `!candidates.isEmpty` before continuing
    ///
    /// @param[in]  draft   Draft (WeeklyReviewRecord)
    /// @param[in]  access  Access (PlanningCalendarAccess)
    ///
    /// @return     (PlanningSearchResult?) brew suggestion when available
    ///
    static func brewSuggestion(for draft: WeeklyReviewRecord, access: PlanningCalendarAccess) -> PlanningSearchResult?
    {
        guard let owner = BrewSpace.available(in: access.library), owner.cardCount > 0,
              !draft.decisions.contains(where: { $0.source.ownerID == owner.id })
        else { return nil }
        let reference = LabelLibraryStore.load().referenceLabelID
        let candidates = owner.lists.filter { !$0.isArchived }.flatMap { list in
            list.cards.map { card in
                PlanningSearchResult(weekKey: nil, collectionID: owner.id, collectionTitle: owner.title,
                    listID: list.id, listTitle: list.title, card: card)
            }
        }.filter { item in
            !item.card.isTitleChecked && !item.card.isOutsideActivePlan && !item.card.isDivider
                && !item.card.labelIDs.contains(reference)
                && !draft.decisions.contains { $0.result.resolve(in: [item]) != nil }
        }
        guard !candidates.isEmpty else { return nil }
        let week = PlanningDate.date(draft.startKey, calendar: draft.calendar)
            .map { Int(($0.timeIntervalSinceReferenceDate / 604800).rounded()) } ?? 0
        return candidates[abs(week) % candidates.count]
    }


    ///
    /// @fcn        WeeklyReviewView.queue
    /// @brief      Resolve queue for WeeklyReviewView
    /// @details    Uses `access?.library.filter`, `LabelLibraryStore.load` and `sources.filter`
    ///
    /// @return     ([PlanningSearchResult]) queue
    ///
    private var queue: [PlanningSearchResult]           /* Queue lookup entries */
    {
        let owners = Set(                               /* Qualified record owners    */
            access?.library.filter
            {
                $0.isActive && $0.kind == .list && $0.title == "In the Queue"
            } .map(\.id) ?? [])
        let reference = Set(                            /* Qualified record reference */
            LabelLibraryStore.load().labels.filter
            {
                $0.name.caseInsensitiveCompare("Reference") == .orderedSame || $0.id == LabelLibrary.referenceLabel.id
            } .map(\.id))

        return sources.filter
        {
            item in
            owners.contains(item.collectionID) && item.card.presentation == .card && !item.card.isTitleChecked && !item.card.closedWithoutCompletion
            && Set(item.card.labelIDs).isDisjoint(with: reference)
            && !draft.decisions.contains(where:
                {
                    $0.source.resolve(in: [item]) != nil || $0.result.resolve(in: [item]) != nil
                })
        }
    }


    ///
    /// @fcn        WeeklyReviewView.load(_:)
    /// @brief      Load a weekly review into editable state
    /// @details    Copies the selected record into the view and establishes the baseline used for
    ///             checked saving
    ///
    /// @param[in]  record  Retained review record to inspect or load
    ///
    /// @return     (Void) no return value
    ///
    private func load(_ record: WeeklyReviewRecord)
    {
        do
        {
            let document = try WeeklyReviewStore.load(from: defaults)           /* Source document snapshot */

            daily = try DailyPlanStore.load(from: defaults)
            records = document.records.values.sorted
            {
                $0.startKey > $1.startKey
            }

            baseline = document.records[record.id];
            draft = baseline ?? record
            selectedDate = PlanningDate.date(draft.startKey, calendar: draft.calendar) ?? selectedDate
            loaded = true;
            loadFailed = false
        }
        catch
        {
            loaded = true;
            loadFailed = true;
            self.error = error.localizedDescription
        }
    }


    ///
    /// @fcn        WeeklyReviewView.binding(_:)
    /// @brief      Bind a weekly-review text property
    /// @details    Reads and writes the draft through the supplied writable key path
    ///
    /// @param[in]  path  Stable hierarchy path or writable field key path used by the operation
    ///
    /// @return     (Binding<String>) read-write binding to the selected weekly-review draft field
    ///
    private func binding(_ path: WritableKeyPath<WeeklyReviewRecord, String>) -> Binding<String>
    {
        Binding(get:
            {
                draft[keyPath: path]
            }, set:
            {
                draft[keyPath: path] = $0
            })
    }


    ///
    /// @fcn        WeeklyReviewView.save(advance:)
    /// @brief      Persist weekly review progress and optionally advance
    /// @details    Uses the stored baseline for conflict detection and retains the editing view
    ///             with feedback when saving fails
    ///
    /// @param[in]  advance  Whether an accepted save should advance the guided review flow
    ///
    /// @return     (Void) no return value
    ///
    private func save(advance: Bool)
    {
        let before = draft      /* State before the operation */

        if advance
        {
            if draft.step == 2
            {
                draft.completedAt = .now
            }
            else
            {
                draft.step += 1
            }
        }

        do
        {
            let saved =                                                                 /* Saved state under review */
                try WeeklyReviewStore.save(draft, replacing: baseline, to: defaults)

            baseline = saved;
            draft = saved

            records.removeAll
            {
                $0.id == saved.id
            }
            ;
            records.append(saved)
        }
        catch
        {
            draft = before;
            self.error = error.localizedDescription
        }
    }


    ///
    /// @fcn        WeeklyReviewView.propose(_:_:)
    /// @brief      Stage an unfinished weekly item and action
    /// @details    Records the candidate decision for the review's confirmation flow
    ///
    /// @param[in]  action  Explicit review, toolbar, or contextual action selected by the caller
    /// @param[in]  source  Live source item with its calendar or Library location
    ///
    /// @return     (Void) no return value
    ///
    private func propose(_ action: DailyReviewAction, _ source: PlanningSearchResult)
    {
        pending = source;
        self.action = action
    }


    ///
    /// @fcn        WeeklyReviewView.apply
    /// @brief      Commit the pending weekly-review action
    /// @details    Uses the shared checked workspace action before accepting the resulting review
    ///             state
    ///
    /// @return     (Void) no return value
    ///
    private func apply()
    {
        let previous = draft
        let finishUndo = access?.prepareMoveUndo?()
        guard let pending, let action, let saved = access?.applyWeeklyReview?(pending, action, draft, baseline) else
        {
            error = "The item or review changed, or saving failed. Your draft remains open";

            return
        }

        baseline = saved;
        draft = saved
        let target = MovedItemTarget(saved.decisions.last)
        let undo = target == nil ? nil : finishUndo?()
        TransferConfirmationPresenter.shared.show(message: action.successMessage(item: pending.card.word),
            target: target, undo: undo.map { receipt in
                {
                    var restored = previous
                    guard draft == saved, receipt.restore({
                        restored = try WeeklyReviewStore.save(previous, replacing: saved)
                    }) else { return false }
                    baseline = restored
                    draft = restored
                    return true
                }
            })
    }


    ///
    /// @fcn        WeeklyReviewView.body
    /// @brief      Build the weekly review view interface
    /// @details    Includes “Review a week”, “Try again” and “Look back” in the rendered content
    ///
    /// @return     (some View) weekly review view content
    ///
    var body: some View         /* Weekly Review layout */
    {
        NavigationStack
        {
            Form
            {
                Section("Review a week")
                {
                    PlenactCalendarDateField(
                        title: "Week containing",
                        selection: Binding(
                            get:
                            {
                                selectedDate
                            },
                            set:
                            {
                                date in

                                selectedDate = date;

                                load(WeeklyReviewRecord(date: date, calendar: calendar))
                            }), opensWeek: true
                    )
                    .disabled(dirty || loadFailed)
                    if !records.isEmpty
                    {
                        Menu("Open a saved week")
                        {
                            ForEach(records.sorted
                                {
                                    $0.startKey > $1.startKey
                                })
                            {
                                record in
                                Button(record.startKey + (record.completedAt == nil ?
                                    " · In progress" :
                                    " · Reviewed"
                                ))
                                {
                                    load(record)
                                }
                            }
                        } .disabled(dirty || loadFailed)
                    }

                    Text("Week starting \(draft.startKey) · \(draft.step + 1) of 3").font(.headline)
                    Text(
                        """
                        Save current edits before switching weeks. Reviews follow your calendar's \
                        week boundaries; saved weeks retain their original boundaries
                        """
                    ).font(.footnote).foregroundStyle(.secondary)
                }

                if loadFailed
                {
                    Section
                    {
                        Text("Saved records could not be opened. They have been kept unchanged");

                        Button("Try again")
                        {
                            load(draft)
                        }
                    }
                }
                else if draft.step == 0
                {
                    if let access {
                        RoutineReflection(document: access.document, week: draft.startKey, calendar: draft.calendar, defaults: defaults,
                                          response: $draft.routineResponse)
                    }
                    Section("Look back")
                    {
                        let days = draft.dailyPlans(in: daily)          /* Dates in the selected range */

                        Text(
                            """
                            \(days.count) of 7 days have saved plans. Missing days are welcome; no \
                            catching up is required.
                            """
                        ).foregroundStyle(.secondary)
                        ForEach(days)
                        {
                            day in
                            VStack(alignment: .leading, spacing: 6)
                            {
                                Text(day.id).font(.headline)
                                if !day.intention.isEmpty
                                {
                                    Text(day.intention)
                                }

                                if let review = day.eveningReview
                                {
                                    ForEach(review.achievements)
                                    {
                                        Text("✓ " + $0.title)
                                    }

                                    if !review.helped.isEmpty
                                    {
                                        Text("What helped: " + review.helped)
                                    }

                                    if !review.difficult.isEmpty
                                    {
                                        Text("What was difficult: " + review.difficult)
                                    }

                                    if !review.tomorrow.isEmpty
                                    {
                                        Text("Carried forward: " + review.tomorrow)
                                    }
                                }

                                ForEach(day.checkInHistory)
                                {
                                    entry in
                                    if !entry.changed.isEmpty
                                    {
                                        Text("Check-in: " + entry.changed)
                                    }
                                }
                            } .padding(.vertical, 4)
                        }
                    }

                    Section("Your highlights")
                    {
                        TextField(
                            "Wins, meaningful moments, or progress (optional)", text: binding(\.highlights),
                            axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }

                    Section("What did you learn?")
                    {
                        TextField(
                            "What worked, and what would you change? (optional)", text: binding(\.learned),
                            axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }
                }
                else if draft.step == 1
                {
                    if let item = brewing
                    {
                        Section
                        {
                            Label("What’s brewing?", systemImage: "cup.and.saucer.fill")
                                .font(.headline).foregroundStyle(BrewSpace.caramel.color)
                            Text(item.card.word).font(.body.weight(.medium))
                            Text("Does this feel right for this week? You can leave it here as long as you like.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Menu("Consider this idea")
                            {
                                Button("Keep brewing") { propose(.keep, item) }
                                Button("Bring onto the Table") { propose(.table, item) }
                                Button("Move to In the Queue") { propose(.queue, item) }
                                Button("Choose a day") { dateSource = item }
                            }
                            .disabled(access?.applyWeeklyReview == nil)
                        } footer: {
                            Text("Optional. Moving it out can resume reminders and alarms.")
                        }
                    }
                    Section("Review In the Queue")
                    {
                        Text(
                            """
                            Keep worthwhile work for later. The Queue does not have to be empty. \
                            These are today's live Queue items, even when reviewing a past week
                            """
                        ).foregroundStyle(.secondary)
                        if queue.isEmpty
                        {
                            Text(
                                """
                                No unfinished Queue Cards need a decision. Reference Cards and \
                                Notes are left in place
                                """
                            )
                        }

                        ForEach(queue)
                        {
                            source in
                            VStack(alignment: .leading, spacing: 8)
                            {
                                Text(source.card.word).completedItemTitle(source.card.isTitleChecked, font: .headline, color: .primary)
                                if source.card.startSchedule.intent.isFlexible {
                                    Label(source.card.startDateLabel, systemImage: "calendar")
                                }
                                if source.card.finishSchedule.intent.isFlexible {
                                    Label(source.card.dueDateLabel, systemImage: "calendar")
                                }
                                if let due = source.card.dueDate
                                {
                                    Label("Due · " + source.card.dueDateKind.label(for: due), systemImage:
                                        "calendar"
                                    )
                                    .font(.caption).foregroundStyle(.secondary)
                                }

                                Menu("Choose what comes next")
                                {
                                    Button("Bring onto the Table")
                                    {
                                        propose(.table, source)
                                    }
                                    .disabled(
                                        access?.library.contains(where:
                                            {
                                                $0.isActive && $0.kind == .list && $0.title ==
                                                    "On the Table"
                                                && $0.lists.contains(where:
                                                    {
                                                        !$0.isArchived
                                                    })
                                            }) != true)
                                    if BrewSpace.available(in: access?.library ?? []) != nil
                                    {
                                        Button("Let it brew", systemImage: "cup.and.saucer.fill")
                                        { propose(.brew, source) }
                                    }
                                    Button("Keep in the Queue")
                                    {
                                        propose(.keep, source)
                                    }

                                    Button("Choose a calendar day")
                                    {
                                        dateSource = source
                                    }

                                    Button("Mark complete")
                                    {
                                        propose(.complete, source)
                                    }

                                    Button("Archive")
                                    {
                                        propose(.archive, source)
                                    }
                                } .disabled(access?.applyWeeklyReview == nil)
                            }
                        }
                    }

                    Section("Decisions saved")
                    {
                        ForEach(draft.decisions)
                        {
                            decision in
                            VStack(alignment: .leading)
                            {
                                Text(decision.source.title);

                                Text(decision.action.title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                else
                {
                    Section("Your weekly rhythm") { YourRoutineButton(defaults: defaults) }
                    Section("Next week's direction")
                    {
                        TextField(
                            "What deserves your attention? (optional)", text: binding(\.direction), axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }

                    Section
                    {
                        ForEach(draft.priorities)
                        {
                            priority in
                            Text(priority.resolve(in: sources)?.card.word ?? priority.title).completedItemTitle(priority.resolve(in: sources)?.card.isTitleChecked == true, font: .body, color: .primary)
                        }
                        .onDelete
                        {
                            draft.priorities.remove(atOffsets: $0)
                        } .onMove
                        {
                            draft.priorities.move(fromOffsets: $0, toOffset: $1)
                        }

                        Button("Choose next week's priorities", systemImage: "plus.circle")
                        {
                            showsPicker = true
                        }
                    }
                    header:
                    {
                        Text("Priorities for next week")
                    }
                    footer:
                    {
                        Text(
                            """
                            These links guide next week; they do not automatically move items or \
                            replace daily plans. Use Edit to reorder or remove links
                            """
                        )
                    }

                    Section("Make room for")
                    {
                        TextField(
                            "Time, energy, or commitments (optional)", text: binding(\.constraints), axis: .vertical
                        ).textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }

                    Section("Risks to consider")
                    {
                        TextField("What might get in the way? (optional)", text: binding(\.risks), axis: .vertical)
                        .textInputAutocapitalization(.sentences).lineLimit(2 ... 5)
                    }
                }

                if !loadFailed
                {
                    Section
                    {
                        if draft.step > 0
                        {
                            Button("Previous step")
                            {
                                draft.step -= 1
                            }
                        }

                        Button(draft.step == 2 ? "Save weekly review" : "Save and continue")
                        {
                            save(advance: true)
                        }
                        .font(.headline)
                        Button("Save progress")
                        {
                            save(advance: false)
                        }

                        if let completed = draft.completedAt
                        {
                            Text("Reviewed " + completed.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                            .foregroundStyle(.secondary)
                        }

                        Text(
                            """
                            Confirmed item actions save immediately. Other edits save with Save \
                            progress or Save and continue
                            """
                        ).font(.footnote).foregroundStyle(.secondary)
                    } .disabled(!loaded)
                }
            }
            .navigationTitle("Weekly Review").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Done")
                    {
                        if dirty
                        {
                            confirmsDiscard = true
                        }
                        else
                        {
                            dismiss()
                        }
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    if draft.step == 2
                    {
                        EditButton()
                    }
                }
            }
            .task
            {
                if !loaded
                {
                    load(draft)
                }
            }
            .interactiveDismissDisabled(dirty)
            .confirmationDialog("Discard unsaved review edits?", isPresented: $confirmsDiscard)
            {
                Button("Discard edits", role: .destructive)
                {
                    dismiss()
                }
                ;
                Button("Keep editing", role: .cancel)
                {
                }
            }
            .confirmationDialog(
                action?.title ?? "Apply decision?",
                isPresented: Binding(get:
                    {
                        action != nil
                    }, set:
                    {
                        if !$0
                        {
                            action = nil;
                            pending = nil
                        }
                    }),
                titleVisibility: .visible
            )
            {
                Button("Confirm")
                {
                    apply();

                    action = nil;
                    pending = nil
                }

                Button("Cancel", role: .cancel)
                {
                    action = nil;
                    pending = nil
                }
            }
            message:
            {
                Text(action?.confirmationMessage(item: pending?.card.word ?? "", review: "this review") ?? "")
            }
            .sheet(
                item: $dateSource,
                onDismiss:
                {
                    if let (source, key) = chosenDate
                    {
                        chosenDate = nil;

                        propose(.date(key), source)
                    }
                }
            )
            {
                source in
                NavigationStack
                {
                    PlenactCalendarSelectionPanel(title: "Move to a day", selection: $targetDate)
                    .toolbar
                    {
                        ToolbarItem(placement: .cancellationAction)
                        {
                            Button("Cancel")
                            {
                                dateSource = nil
                            }
                        }

                        ToolbarItem(placement: .confirmationAction)
                        {
                            Button("Choose")
                            {
                                chosenDate = (source, PlanningDate.key(targetDate, calendar: calendar));

                                dateSource = nil
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showsPicker)
            {
                DailyPriorityPicker(sources: sources, priorities: $draft.priorities,
                                    target: .after(draft.dayKeys.max() ?? draft.startKey))
            }
            .alert("Review not updated", isPresented: Binding(get:
                    {
                        error != nil
                    }, set:
                    {
                        if !$0
                        {
                            error = nil
                        }
                    }))
            {
                Button("OK", role: .cancel)
                {
                }
            }
            message:
            {
                Text(error ?? "")
            }
        }
    }
}

///
/// Explain suggestions using observable dates; never infer motivation or move an item
/// automatically.
///
/// @section    Purpose
///     Identify an action to consider during planning
///
enum NextStepRecommendation
{
    ///
    /// @fcn        NextStepRecommendation.carryCount(for:decisions:)
    /// @brief      Resolve carry count for NextStepRecommendation
    /// @details    Uses `counted.contains`, `decision.action` and `identities.contains`
    ///
    /// @param[in]  item       Item (PlanningSearchResult)
    /// @param[in]  decisions  Decisions ([DailyReviewDecision])
    ///
    /// @return     (Int) carry count
    ///
    static func carryCount(for item: PlanningSearchResult, decisions: [DailyReviewDecision]) -> Int
    {
        // Follow retained move edges backwards, including moves between owners/Weeks.
        var identities = [DailyPlanPriority(item)]
        var counted = Set<UUID>()
        var changed = true
        while changed
        {
            changed = false
            for decision in decisions where !counted.contains(decision.id)
            {
                let isMove: Bool
                switch decision.action { case .tomorrow, .date(_), .table, .queue, .brew: isMove = true; default: isMove = false }
                guard isMove, identities.contains(where:
                {
                    ($0.id == decision.result.id && $0.sourceCreatedAt == decision.result.sourceCreatedAt)
                    || ($0.id == decision.source.id && $0.sourceCreatedAt == decision.source.sourceCreatedAt)
                }) else { continue }
                counted.insert(decision.id)
                identities.append(decision.source)
                changed = true
            }
        }
        return counted.count
    }


    ///
    /// @fcn        NextStepRecommendation.message(for:on:calendar:carryCount:)
    /// @brief      Resolve message for NextStepRecommendation
    /// @details    Uses `calendar.startOfDay`
    ///
    /// @param[in]  card        Card to process
    /// @param[in]  date        Date used for the operation
    /// @param[in]  calendar    Calendar used for local date calculations
    /// @param[in]  carryCount  Carry count (Int)
    ///
    /// @return     (String) message
    ///
    static func message(for card: KanbanCard, on date: Date, calendar: Calendar, carryCount: Int = 0) -> String
    {
        if carryCount >= 3
        { return "This has been carried forward several times. Would a smaller next step help, or would you like to set it aside?" }
        if card.dueDateKind.includesDate, let due = card.dueDate,
           calendar.startOfDay(for: due) < calendar.startOfDay(for: date)
        { return "This date has passed. Is the deadline still current?" }
        return "Does this belong on another day, or would you like to leave it where it is?"
    }
}

///
/// Stable session slices never mutate items or mark an unreviewed item decided.
///
/// @section    Purpose
///     Group the items available for the next review
///
enum NextReviewBatch
{
    ///
    /// @fcn        NextReviewBatch.identities(_:excluding:limit:)
    /// @brief      Resolve identities for NextReviewBatch
    /// @details    Uses `items.compactMap` and `seen.insert`
    ///
    /// @param[in]  items      Items ([PlanningSearchResult])
    /// @param[in]  excluding  Excluding (Set<String>)
    /// @param[in]  limit      Limit (Int)
    ///
    /// @return     ([String]) identities
    ///
    static func identities(_ items: [PlanningSearchResult], excluding: Set<String>, limit: Int = 5) -> [String]
    {
        var seen = excluding
        return items.compactMap { seen.insert($0.id).inserted ? $0.id : nil }.prefix(max(0, limit)).map { $0 }
    }
}
