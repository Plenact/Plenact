// -------------------------------------------------------------------------------------------------
// @file       TodayPlan.swift
// @brief      Daily intentions, owner-qualified priorities, check-ins, and history
// @details    Defines compatible daily planning documents and checked baseline saves. Presents
//             intention setting, live priority selection or creation, morning guidance, contextual
//             check-ins, retained history, and Today summaries without duplicating canonical Cards
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Links a daily priority to its original workspace item
///
/// @section    Purpose
///     Retains owner-qualified identity and creation time with a display snapshot so local numeric
///     IDs cannot resolve to another owner's Card
///
struct DailyPlanPriority: Codable, Hashable, Identifiable
{
    let ownerID:         UUID           /* Record owner identifier     */
    let cardID:          Int            /* Owner-local Card identifier */
    let title:           String         /* User-facing title           */
    let location:        String         /* Resolved place metadata     */
    let sourceCreatedAt: Date?          /* Source created at           */

    ///
    /// @fcn        DailyPlanPriority.id
    /// @brief      Identify DailyPlanPriority values
    /// @details    Combines the source owner and Card identifiers for a stable priority reference
    ///
    /// @return     (String) id
    ///
    var id:              String         /* Record or view identity */
    {
            "\(ownerID):\(cardID)"
    }


    ///
    /// @fcn        DailyPlanPriority.init(_:)
    /// @brief      Capture a workspace item's owner-qualified priority reference
    /// @details    Stores the source identity and snapshot fields needed to display and later
    ///             resolve the priority
    ///
    /// @param[in]  source  Live source item with its calendar or Library location
    ///
    /// @return     (DailyPlanPriority) initialized instance
    ///
    init(_ source: PlanningSearchResult)
    {
        ownerID = source.collectionID
        cardID = source.card.id
        sourceCreatedAt = source.card.createdAt
        title = source.card.word
        location =
        source.collectionTitle == source.listTitle
        ? source.listTitle : source.collectionTitle + " · " + source.listTitle
    }


    ///
    /// @fcn        DailyPlanPriority.resolve(in:)
    /// @brief      Resolve a retained daily priority against live workspace sources
    /// @details    Matches its owner-qualified identity and returns nil when the original item is
    ///             no longer available
    ///
    /// @param[in]  sources  Live owner-qualified workspace items used to resolve retained
    ///                      references
    ///
    /// @return     (PlanningSearchResult?) live item matching owner UUID, card ID, and creation
    ///             timestamp, or nil if unavailable
    ///
    func resolve(in sources: [PlanningSearchResult]) -> PlanningSearchResult?
    {
        sources.first
        {
            $0.collectionID == ownerID && $0.card.id == cardID && $0.card.createdAt == sourceCreatedAt
        }
    }
}


///
/// Retains intentions, priorities, and review history for one day
///
/// @section    Purpose
///     Uses a local date key and time-zone identity while keeping linked workspace items distinct
///     from copied planning snapshots
///
struct DailyPlan: Codable, Equatable, Identifiable
{
    let id:         String                                      /* Record or view identity     */
    let timeZoneID: String                                      /* Time zone ID                */
    var intention                               = ""            /* Saved daily intention       */
    var constraints                             = ""            /* Available time or capacity  */
    var concerns                                = ""            /* Saved planning concerns     */
    var priorities:        [DailyPlanPriority]  = []            /* Ordered planning priorities */
    var updatedAt:         Date?                = nil           /* Updated at                  */
    var checkIn:           DailyCheckIn?        = nil           /* Check in                    */
    var checkIns:          [DailyCheckInEntry]? = nil           /* Check ins                   */
    var eveningReview:     DailyEveningReview?  = nil           /* Evening review              */
    var visionStep:        Int?                 = nil           /* Vision step                 */
    var visionCompletedAt: Date?                = nil           /* Vision completed at         */


    ///
    /// @fcn        DailyPlan.init(date:calendar:)
    /// @brief      Create an empty plan for a represented calendar day
    /// @details    Stores the local day key and calendar context used by daily planning and
    ///             subsequent check-in history
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (DailyPlan) initialized instance
    ///
    init(date: Date, calendar: Calendar = .current)
    {
        id = PlanningDate.key(date, calendar: calendar)
        timeZoneID = calendar.timeZone.identifier
    }
}


///
/// Persists validated daily planning documents
///
/// @section    Purpose
///     Loads versioned plans and saves against baselines, reporting corruption, unsupported
///     formats, conflicts, and write failures explicitly
///
@MainActor
enum DailyPlanStore
{
    static let key = "Plenact.DailyPlans.v1"    /* Persistence lookup key */


    ///
    /// Wraps daily plans in a versioned document
    ///
    /// @section    Purpose
    ///     Keys retained plans by represented local day and preserves a schema version for
    ///     compatibility checks
    ///
    struct Document: Codable
    {
        var version                    = 1      /* Serialized format version    */
        var plans: [String: DailyPlan] = [:]    /* Saved daily planning records */
    }


    ///
    /// Defines recoverable daily-plan storage failures
    ///
    /// @section    Purpose
    ///     Distinguishes unsupported, corrupt, conflicting, and unwritable data and supplies
    ///     actionable localized messages
    ///
    enum Failure: LocalizedError
    {
        case unsupported, corrupt, conflict, write

        ///
        /// @fcn        DailyPlanStore.Failure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `unsupported`, `corrupt`
        ///             and `conflict`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String?                   /* Readable failure explanation */
        {
            switch self
            {
            case .unsupported:
                            """
                            This saved plan format needs a newer version of Plenact. Your saved \
                            data has been kept
                            """
            case .corrupt:
                            "Your saved plans could not be read. They have been kept unchanged"
            case .conflict:
                                    """
                                    This plan changed while it was open. Close and reopen it \
                                    before saving so the other changes are kept
                                    """
            case .write:
                            """
                            The plan could not be saved. Your changes are still open; please try \
                            again
                            """
            }
        }
    }


    ///
    /// @fcn        DailyPlanStore.load(from:)
    /// @brief      Load and validate the retained daily-plan document
    /// @details    Returns an empty document for absent storage and surfaces unsupported or invalid
    ///             saved data rather than resetting it silently
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Document) validated daily-plan document, or an empty document for absent
    ///             storage
    ///
    /// @throws     Explicit failures include `Failure.corrupt`, `Failure.unsupported`. Errors from
    ///             throwing dependencies propagate unless handled within this operation
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> Document
    {
        guard defaults.object(forKey: key) != nil else
        {
            return Document()
        }

        guard let data = defaults.data(forKey: key) else
        {
            throw Failure.corrupt
        }

        let document: Document          /* Source document snapshot */

        do
        {
            document = try JSONDecoder().decode(Document.self, from: data)
        }
        catch
        {
            throw Failure.corrupt
        }

        guard document.version == 1 else
        {
            throw Failure.unsupported
        }

        for (key, plan) in document.plans
        {
            guard key == plan.id, key.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
            TimeZone(identifier: plan.timeZoneID) != nil,
            Set(plan.priorities.map(\.id)).count == plan.priorities.count,
            Set((plan.checkIns ?? []).map(\.id)).count == (plan.checkIns ?? []).count,
            (plan.visionStep.map(
                {
                    (0 ... 2).contains($0)
                }) ?? true),
            (plan.eveningReview.map(
                {
                    (0 ... 2).contains($0.step) && Set($0.decisions.map(\.id)).count == $0.decisions.count
                }) ?? true)
            else
            {
                throw Failure.corrupt
            }
        }

        return document
    }


    ///
    /// @fcn        DailyPlanStore.relocatingSection(_:in:)
    /// @brief      Follow moved section members in retained daily priorities
    /// @details    Uses the transfer receipt's owner and card identity mapping to update affected
    ///             references while preserving unrelated plans
    ///
    /// @param[in]  receipt   Checked section-transfer receipt containing before/after owners and ID
    ///                       mapping
    /// @param[in]  document  Retained document containing the operation's current workspace records
    ///
    /// @return     (Document) document with affected priorities redirected and unrelated plans
    ///             preserved
    ///
    /// @note       Keep explicit priorities linked to content when its whole section changes owner
    ///             or list
    ///
    static func relocatingSection(_ receipt: SectionTransferReceipt, in document: Document) -> Document
    {
        guard let owner = receipt.after.first(where:
            {
                $0.id == receipt.destination.ownerID
            }),
        let list = owner.lists.first(where:
            {
                $0.id == receipt.destination.listID
            })
        else
        {
            return document
        }

        var result = document           /* Accumulated output value */

        for key in result.plans.keys
        {
            result.plans[key]?.priorities = (document.plans[key]?.priorities ?? []).map
            {
                priority in
                guard priority.ownerID == receipt.source.ownerID, let newID = receipt.mapping[priority.cardID],
                let card = list.cards.first(where:
                    {
                        $0.id == newID && $0.createdAt == priority.sourceCreatedAt
                    })
                else
                {
                    return priority
                }

                return DailyPlanPriority(
                    PlanningSearchResult(
                        weekKey: nil, collectionID: owner.id, collectionTitle: owner.title,
                        listID: list.id, listTitle: list.title, card: card))
            }
        }

        return result
    }


    ///
    /// @fcn        DailyPlanStore.save(_:replacing:to:)
    /// @brief      Save a daily plan against its expected retained value
    /// @details    Checks the supplied baseline to avoid overwriting concurrent changes, then
    ///             encodes and returns the accepted saved plan
    ///
    /// @param[in]  plan      Daily plan supplying the retained priorities and review state
    /// @param[in]  expected  Expected retained plan; nil requires that no plan already exists
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (DailyPlan) saved plan with an updated timestamp after baseline and write
    ///             verification
    ///
    /// @throws     Explicit failures include `Failure.conflict`, `Failure.corrupt`,
    ///             `Failure.write`. Errors from throwing dependencies propagate unless handled
    ///             within this operation
    ///
    /// @note       Merge one day into the latest document, preserving every other day's plan
    ///
    @discardableResult
    static func save(_ plan: DailyPlan, replacing expected: DailyPlan?, to defaults: UserDefaults = .standard) throws
    -> DailyPlan
    {
        var document = try load(from: defaults)         /* Source document snapshot */

        guard document.plans[plan.id] == expected else
        {
            throw Failure.conflict
        }

        guard Set(plan.priorities.map(\.id)).count == plan.priorities.count,
        Set((plan.checkIns ?? []).map(\.id)).count == (plan.checkIns ?? []).count
        else
        {
            throw Failure.corrupt
        }

        var saved = plan        /* Saved state under review */

        saved.updatedAt = .now
        document.plans[saved.id] = saved

        let data = try JSONEncoder().encode(document)
        guard VerifiedPreferenceWrite.save(data, forKey: key, to: defaults) else
        {
            throw Failure.write
        }

        return saved
    }
}


///
/// Presents the shared daily planning workspace
///
/// @section    Purpose
///     Loads a baseline-backed plan, coordinates priorities and review destinations, and keeps
///     unsaved writing available when persistence fails
///
struct TodayPlanView: View
{
    @Environment(\.workspaceBottomBarHeight) private var toolbarHeight
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @State private var date:     Date                                   /* Date used by this operation    */
    private let defaults:        UserDefaults                           /* Preference storage domain      */
    @State private var draft:    DailyPlan                              /* Local editing draft            */
    @State private var loaded              = false                      /* Initial load completed         */
    @State private var showsPicker         = false                      /* Picker visibility              */
    @State private var showsNewPriority    = false                      /* New Priority visibility        */
    @State private var showsVision         = false                      /* Vision visibility              */
    @Environment(\.dynamicTypeSize) private var strikeReadingSize
    @Environment(\.controlSize) private var strikeControlSize
    @AppStorage(StrikeSettings.key) private var strikeData = Data()
    @State private var showsStrikePlan = false
    @State private var showsRoutine = false
    @State private var inspirationEntry: InspirationEntry?
    @State private var showsNext = false
    @State private var showsReview         = false                      /* Review visibility              */
    @State private var showsCheckIn        = false                      /* Check In visibility            */
    @State private var showsDailyReview    = false                      /* Daily Review visibility        */
    @State private var showsWeeklyReview   = false                      /* Weekly Review visibility       */
    @State private var showsPeriodicReview = false                      /* Periodic Review visibility     */
    @State private var confirmsDiscard     = false                      /* Confirms discard               */
    private let centerContent: AnyView?
    private let workspaceSelection: Binding<TodaySpace>?
    private let representedDate: Date
    private let opensEveningReview: Bool                                /* Opens evening review           */

    @State private var baseline: DailyPlan?                     /* Original state for comparison */
    @State private var loadError: String?                       /* Load error                    */
    @State private var savedFeedbackID: UUID?
    @State private var savedFeedbackSpace: TodaySpace?
    @State private var saveError: String?                       /* Save error                    */
    @State private var openedItem:  PlanningSearchResult?       /* Opened item                   */


    ///
    /// @fcn        TodayPlanView.init(date:calendar:defaults:opensEveningReview:workspaceSelection:centerContent:)
    /// @brief      Seed daily planning and its optional evening-review entry
    /// @details    Retains preferences and entry mode and creates the represented day's initial
    ///             draft without persisting during initialization
    ///
    /// @param[in]  date                Represented date for the operation
    /// @param[in]  calendar            Calendar supplying local-day, time-zone, and week-boundary
    ///                                 rules
    /// @param[in]  defaults            Preferences store used for this operation
    /// @param[in]  opensEveningReview  Whether daily planning should enter its evening-review flow
    /// @param[in]  workspaceSelection  Optional shared selection for embedded Pre/Today/Post spaces
    /// @param[in]  centerContent       Existing Today screen retained between preparation and
    ///                                 reflection
    ///
    /// @return     (TodayPlanView) initialized instance
    ///
    init(
        date:               Date         = .now,
        calendar:           Calendar     = .current,
        defaults:           UserDefaults = .standard,
        opensEveningReview: Bool         = false,
        workspaceSelection: Binding<TodaySpace>? = nil,
        centerContent: AnyView? = nil
    )
    {
        self.centerContent = centerContent
        self.workspaceSelection = workspaceSelection
        self.representedDate = date
        self.opensEveningReview = opensEveningReview
        _date = State(initialValue: date)
        self.defaults = defaults
        _draft = State(initialValue: DailyPlan(date: date, calendar: calendar))
    }


    ///
    /// @fcn        TodayPlanView.sources
    /// @brief      Resolve sources for TodayPlanView
    /// @details    Returns `access?.searchableItems ?? []`
    ///
    /// @return     ([PlanningSearchResult]) sources
    ///
    private var sources: [PlanningSearchResult]         /* Source records or files */
    {
        access?.searchableItems ?? []
    }

    ///
    /// @fcn        TodayPlanView.hasChanges
    /// @brief      Check whether TodayPlanView has changes
    /// @details    Requires `loaded, loadError == nil` before continuing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var hasChanges: Bool        /* Changes availability */
    {
        guard loaded, loadError == nil else
        {
            return false
        }

        return draft != (baseline ?? DailyPlan(date: date, calendar: planCalendar))
    }

    ///
    /// @fcn        TodayPlanView.planCalendar
    /// @brief      Resolve plan calendar for TodayPlanView
    /// @details    Sets `value` and `value.timeZone` before returning
    ///
    /// @return     (Calendar) plan calendar
    ///
    private var planCalendar: Calendar          /* Plan calendar */
    {
        var value = Calendar.current    /* Calendar for date calculations */

        value.timeZone = TimeZone(identifier: draft.timeZoneID) ?? .current

        return value
    }


    ///
    /// @fcn        TodayPlanView.load
    /// @brief      Load the represented day's editable plan
    /// @details    Restores the current draft and persistence baseline and reports retained-data
    ///             failures through the view's error state
    ///
    /// @return     (Void) no return value
    ///
    private func load()
    {
        do
        {
            let saved =                                                 /* Saved state under review */
                try DailyPlanStore.load(from: defaults).plans[draft.id]

            baseline = saved
            draft = saved ?? draft
            loadError = nil
            loaded = true
        }
        catch
        {
            loadError = error.localizedDescription;
            loaded = true
        }
    }


    ///
    /// @fcn        TodayPlanView.save
    /// @brief      Save the edited daily plan, retaining an embedded workspace
    /// @details    Uses baseline-aware persistence, replaces the draft with the saved value, and
    ///             dismisses on standalone success; embedded pages stay open and failures retain
    ///             the editor
    ///
    /// @return     (Void) no return value
    ///
    private func save()
    {
        savedFeedbackID = nil
        do
        {
            baseline = try DailyPlanStore.save(draft, replacing: baseline, to: defaults)
            draft = baseline!

            if centerContent == nil { dismiss() }
            else
            {
                refreshWorkspaceDay()
                if let space = workspaceSelection?.wrappedValue, space != .today
                {
                    savedFeedbackSpace = space
                    savedFeedbackID = UUID()
                }
            }
        }
        catch
        {
            saveError = error.localizedDescription
        }
    }


    ///
    /// @fcn        TodayPlanView.refreshWorkspaceDay
    /// @brief      Advance an unedited workspace to the current day, preserving unsaved older
    ///             drafts
    /// @details    Uses `PlanningDate.key`
    ///
    /// @return     (Void) No return value
    ///
    private func refreshWorkspaceDay()
    {
        guard centerContent != nil, !hasChanges,
              !showsVision, !showsReview, !showsNext, !showsCheckIn,
              PlanningDate.key(representedDate, calendar: planCalendar) != draft.id else { return }
        date = representedDate
        draft = DailyPlan(date: date, calendar: planCalendar)
        loaded = false
        load()
    }


    ///
    /// @fcn        TodayPlanView.close
    /// @brief      Request dismissal of daily planning
    /// @details    Prompts to discard unsaved changes when the draft differs from its baseline;
    ///             otherwise dismisses immediately without writing
    ///
    /// @return     (Void) no return value
    ///
    private func close()
    {
        if hasChanges
        {
            confirmsDiscard = true
        }
        else
        {
            dismiss()
        }
    }


    ///
    /// @fcn        TodayPlanView.saveVisionProgress
    /// @brief      Save daily vision progress without dismissing
    /// @details    Updates the draft and baseline from the accepted saved plan and returns false if
    ///             the checked store rejects it
    ///
    /// @return     (Bool) true after updating the draft and baseline from storage; false on save
    ///             failure
    ///
    private func saveVisionProgress() -> Bool
    {
        do
        {
            let saved =                                                                 /* Saved state under review */
                try DailyPlanStore.save(draft, replacing: baseline, to: defaults)

            baseline = saved
            draft = saved

            return true
        }
        catch
        {
            return false
        }
    }


    ///
    /// @fcn        TodayPlanView.priorityRow(_:)
    /// @brief      Build a daily priority row with its live workspace context
    /// @details    Resolves the stored priority to available source content and presents the
    ///             corresponding navigation and planning controls
    ///
    /// @param[in]  priority  Owner-qualified daily priority to render or resolve
    ///
    /// @return     (some View) a daily priority row with its live workspace context
    ///
    private func priorityRow(_ priority: DailyPlanPriority) -> some View
    {
        let source = priority.resolve(in: sources)      /* Source value for this operation */

        return Button
        {
            openedItem = source
        }
        label:
        {
            HStack(alignment: .top, spacing: 12)
            {
                Image(
                    systemName: source == nil
                    ? "link.badge.plus"
                    : (source?.card.presentation == .note
                        ? "note.text" : (source?.card.isTitleChecked == true ?
                            "checkmark.circle.fill" :
                            "circle"
                        ))
                )
                .foregroundStyle(source?.card.isTitleChecked == true ? Color.green : Color.secondary)
                .font(.title3)
                VStack(alignment: .leading, spacing: 5)
                {
                    Text(source?.card.word ?? priority.title).completedItemTitle(source?.card.isTitleChecked == true, font: .headline, color: .primary)
                    if DailyCheckInProgress.focus(plan: draft, sources: sources)?.id == priority.id
                    {
                        Label("Next focus", systemImage: "scope").font(.caption).foregroundStyle(.blue)
                    }

                    Text(
                        source.map
                        {
                            $0.collectionTitle == $0.listTitle
                            ? $0.listTitle : $0.collectionTitle + " · " + $0.listTitle
                        }
                        ?? priority.location
                    )
                    .font(.caption).foregroundStyle(.secondary)
                    if let source
                    {
                        Text(
                            source.card.closedWithoutCompletion ? source.card.outcome.title : source.card.presentation == .note
                            ? "Note" : (source.card.isTitleChecked ? "Complete" : "Not complete")
                        )
                        .font(.caption).foregroundStyle(source.card.isTitleChecked ? .green : .secondary)
                    }
                    else
                    {
                        Text(
                            """
                            Unavailable: archived, removed, or moved to another Board. Remove this \
                            link and choose the item again if needed
                            """
                        )
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)
                if source != nil
                {
                    Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                }
            } .padding(.vertical, 6).frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(source == nil)
        .accessibilityHint(
            source == nil
            ? "The saved priority remains in your plan" :
                "Opens the original item; Back returns to this plan"
            )
    }


    ///
    /// @fcn        TodayPlanView.planForm(space:)
    /// @brief      Present preparation or reflection from the same baseline-backed daily draft
    /// @details    Includes “Check in now”, “What belongs next?” and “Daily review” in the rendered
    ///             content
    ///
    /// @param[in]  space  Space (TodaySpace?)
    ///
    /// @return     (some View) plan form view
    ///
    private func planForm(space: TodaySpace?) -> some View
    {
        Form
        {
            if space == nil
            {
                Section
                {
                    TodayPlanWelcome(date: date, space: nil, selection: workspaceSelection)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }
            }

            Section
            {
                if space != .post
                {
                    Button
                    {
                        showsVision = true
                    }
                    label:
                    {
                        Label
                        {
                            Text(draft.visionStep != nil
                            ? "Resume today's vision"
                            : (draft.visionCompletedAt == nil ? "Start today's vision" :
                                "Revisit today's vision"
                            ))
                        }
                        icon:
                        {
                            TodayVisionSunrise()
                        }
                        .font(.headline).frame(minHeight: 44)
                    }
                    .disabled(access == nil)
                    .listRowBackground(PlanningFormPalette.panel(for: colorScheme).opacity(0.48))
                }
                if space != .pre
                {
                    Button
                    {
                        showsCheckIn = true
                    }
                    label:
                    {
                        Label("Check in now", systemImage: "sun.max")
                        .font(.headline).frame(minHeight: 44)
                    } .disabled(access == nil)
                    Button
                    {
                        showsReview = true
                    }
                    label:
                    {
                        Label(
                            draft.eveningReview?.completedAt != nil
                            ? "Revisit today's review"
                            : (draft.eveningReview == nil ? "Start today's review" :
                                "Resume today's review"
                            ),
                            systemImage: "moon.stars"
                        )
                        .font(.headline).frame(minHeight: 44)
                    } .disabled(access == nil)
                    Button { showsNext = true } label:
                    {
                        Label("What belongs next?", systemImage: "arrow.triangle.branch")
                            .font(.headline).frame(minHeight: 44)
                    }.disabled(access == nil)
                }
            }
            header:
            {
                // Grouped rows clip their corners even when transparent. Keep the welcome area outside the row.
                if let space
                {
                    TodayPlanWelcome(date: date, space: space, selection: workspaceSelection)
                        .textCase(nil)
                        .foregroundColor(.primary)
                        .padding(.bottom, 40) // Preserve the former gap between form sections.
                        .listRowInsets(EdgeInsets())
                }
            }
            footer:
            {
                Text(
                    """
                    Plan your morning, adjust during the day, and reflect in the evening. Save \
                    within each flow to keep your progress
                    """
                )
            }
            .listRowBackground(PlanningFormPalette.panel(for: colorScheme))

            if let space {
                InspirationInvitation(place: space == .post ? .post : .pre, date: date, calendar: planCalendar) {
                    inspirationEntry = space == .post ? .post : .pre
                }
            }

            if space != .pre
            {
                Section
                {
                    Button
                    {
                        showsDailyReview = true
                    }
                    label:
                    {
                        Label("Daily review", systemImage: "list.bullet.clipboard")
                        .font(.headline).frame(minHeight: 44)
                    }

                    Button
                    {
                        showsWeeklyReview = true
                    }
                    label:
                    {
                        Label("Weekly review", systemImage: "calendar.badge.clock")
                        .font(.headline).frame(minHeight: 44)
                    } .disabled(access == nil)
                    Button
                    {
                        showsPeriodicReview = true
                    }
                    label:
                    {
                        Label("Periodic review", systemImage: "flag.checkered")
                        .font(.headline).frame(minHeight: 44)
                    } .disabled(access == nil)
                }
                .listRowBackground(PlanningFormPalette.panel(for: colorScheme))

            }

            if space != .post
            {
                Section
                {
                    if draft.priorities.isEmpty
                    {
                        Text("Start with a Card or Note you would like to give attention to today")
                        .foregroundStyle(.secondary)
                    }

                    ForEach(draft.priorities)
                    {
                        priority in
                        priorityRow(priority)
                    }
                    .onDelete
                    {
                        draft.priorities.remove(atOffsets: $0)
                    }
                    .onMove
                    {
                        draft.priorities.move(fromOffsets: $0, toOffset: $1)
                    }

                    Button
                    {
                        showsPicker = true
                    }
                    label:
                    {
                        Label("Choose priorities", systemImage: "plus.circle").frame(minHeight: 44)
                    } .disabled(access == nil)
                    Button
                    {
                        showsNewPriority = true
                    }
                    label:
                    {
                        Label("Add priority", systemImage: "square.and.pencil").frame(minHeight: 44)
                    } .disabled(access == nil)
                }
                header:
                {
                    Text("What matters today")
                }
                footer:
                {
                    Text(
                        """
                        Priorities link to existing items. Choosing, reordering, or removing a \
                        priority does not move or delete the original. Swipe to remove a link; use \
                        Edit to reorder
                        """
                    )
                }
                .listRowBackground(PlanningFormPalette.panel(for: colorScheme))

                Section("Your intention")
                {
                    TextField(
                        "What would make today meaningful? (optional)",
                        text: $draft.intention, axis: .vertical)
                    .textInputAutocapitalization(.sentences).lineLimit(2 ... 6)
                }
                .listRowBackground(PlanningFormPalette.panel(for: colorScheme))

                Section("Make room for")
                {
                    TextField(
                        "Time, energy, or other constraints (optional)",
                        text: $draft.constraints, axis: .vertical)
                    .textInputAutocapitalization(.sentences).lineLimit(2 ... 6)
                }
                .listRowBackground(PlanningFormPalette.panel(for: colorScheme))

                Section("Risks or concerns")
                {
                    TextField(
                        "Anything that could get in the way? (optional)",
                        text: $draft.concerns, axis: .vertical)
                    .textInputAutocapitalization(.sentences).lineLimit(2 ... 6)
                }
                .listRowBackground(PlanningFormPalette.panel(for: colorScheme))

            }

            Section
            {
                if let saved = baseline?.updatedAt
                {
                    Text("Last saved " + saved.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                    .foregroundStyle(.secondary)
                }

                Text(
                    hasChanges
                    ? "You have unsaved changes. Tap Save to keep your plan on this device"
                    : "Your plan stays on this device. Item status updates as your work changes"
                )
                .font(.footnote).foregroundStyle(.secondary)
                if centerContent != nil && hasChanges
                {
                    Button("Discard unsaved plan changes", role: .destructive)
                    { confirmsDiscard = true }
                }
            }
            .listRowBackground(PlanningFormPalette.panel(for: colorScheme))
            }
        .contentMargins(.top, space == nil ? nil : 8, for: .scrollContent)
        .contentMargins(.bottom, space != nil && toolbarHeight > 0 ? toolbarHeight + 12 : nil, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(PlanningFormPalette.canvas(for: colorScheme))
        .tint(PlanningFormPalette.accent(for: colorScheme))
    }


    ///
    /// @fcn        TodayPlanView.planPage(space:)
    /// @brief      Keep each side independently scrollable while sharing draft and save controls
    /// @details    Includes “Your plan couldn't be opened”, “Try again” and “Today” in the rendered
    ///             content
    ///
    /// @param[in]  space  Space (TodaySpace?)
    ///
    /// @return     (some View) plan page view
    ///
    private func planPage(space: TodaySpace?) -> some View
    {
        NavigationStack
        {
            Group
            {
                if let loadError
                {
                    VStack(spacing: 16)
                    {
                        Text("Your plan couldn't be opened").font(.headline)
                        Text(loadError).foregroundStyle(.secondary)
                        Button("Try again", action: load)
                    } .padding()
                }
                else
                {
                    planForm(space: space).disabled(!loaded)
                }
            }
            .background { PlanningFormPalette.canvas(for: colorScheme).ignoresSafeArea() }
            .tint(PlanningFormPalette.accent(for: colorScheme))
            .toolbarBackground(PlanningFormPalette.canvas(for: colorScheme), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle(space == .pre ? "Pre" : space == .post ? "Post" : "Today's Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                if let workspaceSelection
                {
                    ToolbarItem(placement: .topBarLeading)
                    {
                        Menu
                        {
                            if loadError == nil && space != .post { EditButton() }
                            Button { workspaceSelection.wrappedValue = .today } label:
                            {
                                Label("Today", systemImage: "sun.max")
                            }
                            Button { showsRoutine = true } label:
                            {
                                Label("Your routine", systemImage: "calendar.badge.clock")
                            }
                            let strike = StrikeSettings.load(strikeData)
                            if strike.enabled && (space != .post || strike.post) {
                                Button("Strike Plan", systemImage: "pencil.and.list.clipboard") { showsStrikePlan = true }
                            }
                            let entry: InspirationEntry = space == .post ? .post : .pre
                            Button { inspirationEntry = entry } label: {
                                Label(entry.rawValue, systemImage: "sparkles")
                            }
                            .accessibilityIdentifier(space == .post ? "post.inspirations" : "pre.inspiration")
                            if loadError == nil
                            {
                                Section
                                {
                                    ControlGroup
                                    {
                                        Button(action: save)
                                        {
                                            Label("Save", systemImage: "square.and.arrow.down")
                                        }
                                        .disabled(!loaded || (!hasChanges && baseline != nil))
                                    }
                                    .controlGroupStyle(.compactMenu)
                                }
                            }
                        }
                        label:
                        {
                            Image(systemName: "line.3.horizontal")
                                .scaleEffect(0.75)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .menuOrder(.fixed)
                        .buttonStyle(.plain)
                        .accessibilityLabel(space == .pre ? "Pre actions" : "Post actions")
                        .accessibilityIdentifier(space == .pre ? "today.pre.menu" : "today.post.menu")
                    }
                    .transparentPlanMenuBackground()
                }
                else
                {
                    ToolbarItem(placement: .cancellationAction)
                    {
                        Button(hasChanges ? "Cancel" : "Done", action: close)
                    }
                    ToolbarItemGroup(placement: .confirmationAction)
                    {
                        if loadError == nil
                        {
                            if space != .post { EditButton() }
                            Button("Save", action: save).disabled(!loaded || (!hasChanges && baseline != nil))
                        }
                    }
                }
            }
            .overlay(alignment: .topTrailing)
            {
                if savedFeedbackID != nil, space == savedFeedbackSpace,
                   workspaceSelection?.wrappedValue == space
                {
                    Label("Saved", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(PlanningFormPalette.accent(for: colorScheme))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.trailing, 20).padding(.top, 8)
                        .accessibilityIdentifier("today.plan.saved")
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.18), value: savedFeedbackID)
        }
        .tint(PlanningFormPalette.accent(for: colorScheme))
    }


    ///
    /// @fcn        TodayPlanView.body
    /// @brief      Build the today plan view interface
    /// @details    Includes “Back to plan”, “Discard changes” and “Keep editing” in the rendered
    ///             content
    ///
    /// @return     (some View) today plan view content
    ///
    var body: some View
    {
        Group
        {
            if let centerContent, let workspaceSelection
            {
                TodaySpacesView(
                    selection: workspaceSelection,
                    pre: AnyView(planPage(space: .pre)), center: centerContent,
                    post: AnyView(planPage(space: .post)),
                    planBusy: hasChanges || loadError != nil || saveError != nil || openedItem != nil
                        || showsPicker || showsNewPriority || showsVision || showsRoutine || showsStrikePlan || inspirationEntry != nil || showsNext
                        || showsReview || showsCheckIn || showsDailyReview || showsWeeklyReview
                        || showsPeriodicReview || confirmsDiscard)
            }
            else
            {
                planPage(space: nil)
            }
        }
        .task(id: savedFeedbackID)
        {
            guard let feedback = savedFeedbackID else { return }
            UIAccessibility.post(notification: .announcement, argument: "Saved")
            do { try await Task.sleep(for: .seconds(2)) }
            catch { return }
            if savedFeedbackID == feedback { savedFeedbackID = nil }
        }
        .onDisappear { savedFeedbackID = nil }
        .onChange(of: hasChanges) { _, changed in if changed { savedFeedbackID = nil } }
        .onChange(of: PlanningDate.key(representedDate, calendar: planCalendar))
        { _, _ in savedFeedbackID = nil; refreshWorkspaceDay() }
        .onChange(of: workspaceSelection?.wrappedValue)
        { _, _ in savedFeedbackID = nil; refreshWorkspaceDay() }
        .task
        {
            InspirationStore.shared.load()
            if !loaded
            {
                load()
                if opensEveningReview && loadError == nil
                {
                    showsReview = true
                }
            }
        }
        .sheet(item: $inspirationEntry) { entry in
            InspirationHome(entry: entry, date: date, calendar: planCalendar)
        }
        .sheet(isPresented: $showsStrikePlan) {
            StrikeBoard(settings: StrikeSettings.load(strikeData))
                .environment(\.dynamicTypeSize, strikeReadingSize)
                .environment(\.controlSize, strikeControlSize)
        }
        .sheet(isPresented: $showsRoutine) { YourRoutineView(defaults: defaults) }
        .sheet(isPresented: $showsPeriodicReview)
        {
            PeriodicReviewView(calendar: access?.document.calendar ?? planCalendar)
        }
        .sheet(isPresented: $showsWeeklyReview)
        {
            WeeklyReviewView(calendar: access?.document.calendar ?? planCalendar)
        }
        .sheet(isPresented: $showsDailyReview)
        {
            DailyHistoryReviewView(date: date, calendar: planCalendar, defaults: defaults)
        }
        .sheet(isPresented: $showsCheckIn)
        {
            TodayCheckInView(plan: $draft, date: date, onSave: saveVisionProgress)
        }
        .sheet(isPresented: $showsVision)
        {
            TodayVisionView(plan: $draft, date: date, onRestored: { baseline = $0 }, onSave: saveVisionProgress)
        }
        .sheet(isPresented: $showsNext)
        {
            TodayReviewView(plan: $draft, date: date, baseline: baseline, onSave: saveVisionProgress,
                nextOnly: true, onCommitted: { saved in baseline = saved; draft = saved })
        }
        .sheet(isPresented: $showsReview)
        {
            TodayReviewView(
                plan: $draft, date: date, baseline: baseline, onSave: saveVisionProgress,
                onCommitted:
                {
                    saved in

                    baseline = saved;
                    draft = saved
                })
        }
        .sheet(isPresented: $showsPicker)
        {
            DailyPriorityPicker(sources: sources, priorities: $draft.priorities, target: .day(draft.id))
        }
        .sheet(isPresented: $showsNewPriority)
        {
            NewDailyPriorityView
            {
                source in

                let priority = DailyPlanPriority(source)    /* Selected planning priority */

                if !draft.priorities.contains(where:
                    {
                        $0.id == priority.id
                    })
                {
                    draft.priorities.append(priority)
                }
            }
        }
        .fullScreenCover(item: $openedItem)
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
                        openedItem = nil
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
                        openedItem = nil
                    })
            }
            else
            {
                VStack(spacing: 16)
                {
                    ContentUnavailableView("Item unavailable", systemImage: "link.badge.plus")
                    Button("Back to plan")
                    {
                        openedItem = nil
                    } .padding()
                }
            }
        }
        .interactiveDismissDisabled(centerContent == nil && hasChanges)
        .confirmationDialog("Discard changes to this plan?", isPresented: $confirmsDiscard, titleVisibility: .visible)
        {
            Button("Discard changes", role: .destructive)
            {
                if centerContent == nil { dismiss() }
                else
                {
                    draft = DailyPlan(date: date, calendar: planCalendar)
                    load()
                }
            }

            Button("Keep editing", role: .cancel)
            {
            }
        }
        .alert("Plan not saved", isPresented: Binding(get:
                {
                    saveError != nil
                }, set:
                {
                    if !$0
                    {
                        saveError = nil
                    }
                }))
        {
            Button("OK")
            {
                saveError = nil
            }
        }
        message:
        {
            Text(saveError ?? "")
        }
        .presentationBackground(Color(.systemGroupedBackground))
        .presentationDetents([.fraction(0.7), .large])
        .presentationDragIndicator(.visible)
    }
}


///
/// Presentation only. Every option still refers to exactly one live Card or Note.
///
/// @section    Purpose
///     Group routine occurrences while keeping individual Cards and Notes selectable
///
struct PriorityChoices
{
    ///
    /// Target for PriorityChoices
    ///
    /// @section    Purpose
    ///     Identify the source item to link as a priority
    ///
    enum Target
    {
        case day(String)
        case after(String)

        ///
        /// @fcn        PriorityChoices.Target.includes(_:)
        /// @brief      Check the includes condition for Target
        /// @details    Maps each case to its includes, including `day` and `after`
        ///
        /// @param[in]  day  Planning day to use
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func includes(_ day: String) -> Bool
        {
            switch self
            {
            case .day(let start): day >= start
            case .after(let end): day > end
            }
        }
    }

    // Week templates assign different activity IDs to the same habit on different days.

    ///
    /// Key for PriorityChoices
    ///
    /// @section    Purpose
    ///     Group occurrences of the same routine activity
    ///
    struct Key: Hashable
    {
        let template: UUID
        let originalTitle: String
        let title: String
        let isNote: Bool
    }

    ///
    /// Occurrence for PriorityChoices
    ///
    /// @section    Purpose
    ///     Retain the day and source information for one occurrence
    ///
    struct Occurrence: Identifiable
    {
        let source: PlanningSearchResult
        let day: String

        ///
        /// @fcn        PriorityChoices.Occurrence.id
        /// @brief      Identify Occurrence values
        /// @details    Returns `source.id`
        ///
        /// @return     (String) id
        ///
        var id: String { source.id }

        ///
        /// @fcn        PriorityChoices.Occurrence.available
        /// @brief      Check the available condition for Occurrence
        /// @details    Evaluates `!source.card.isOutsideActivePlan && !source.card.isTitleChecked`
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        var available: Bool { !source.card.isOutsideActivePlan && !source.card.isTitleChecked }
    }

    ///
    /// Group for PriorityChoices
    ///
    /// @section    Purpose
    ///     Collect related occurrences for the priority picker
    ///
    struct Group: Identifiable
    {
        let id: Key
        let primary: Occurrence
        let others: [Occurrence]
        let selectedCount: Int
    }

    var routines: [Group] = []
    var other: [PlanningSearchResult] = []

    ///
    /// @fcn        PriorityChoices.init(sources:weeks:target:priorities:query:expanded:)
    /// @brief      Initialize PriorityChoices
    /// @details    Uses `week.dayListIDs`, `card.word.localizedStandardContains` and
    ///             `source.collectionTitle.localizedStandardContains`
    ///
    /// @param[in]  sources     Sources ([PlanningSearchResult])
    /// @param[in]  weeks       Weeks ([DatedPlanningWeek])
    /// @param[in]  target      Target (Target)
    /// @param[in]  priorities  Priorities ([DailyPlanPriority])
    /// @param[in]  query       Search text to match
    /// @param[in]  expanded    Expanded ([Key: String])
    ///
    /// @return     (PriorityChoices) Initialized instance
    ///
    init(sources: [PlanningSearchResult], weeks: [DatedPlanningWeek], target: Target,
         priorities: [DailyPlanPriority], query: String, expanded: [Key: String] = [:])
    {
        var days: [UUID: [Int: String]] = [:]
        for week in weeks
        {
            for (day, list) in week.dayListIDs { days[week.id, default: [:]][list] = day }
        }
        var grouped: [Key: [Occurrence]] = [:]
        var order: [Key] = []
        for source in sources
        {
            let card = source.card
            guard query.isEmpty || card.word.localizedStandardContains(query)
                || source.collectionTitle.localizedStandardContains(query)
                || source.listTitle.localizedStandardContains(query) else { continue }
            guard let origin = card.routineOrigin, let day = days[source.collectionID]?[source.listID] else
            {
                other.append(source)
                continue
            }
            let key = Key(template: origin.templateID, originalTitle: origin.activityName,
                          title: card.word, isNote: card.presentation == .note)
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(Occurrence(source: source, day: day))
        }

        let selected = Set(priorities.map(\.id))
        for key in order
        {
            guard let items = grouped[key] else { continue }
            let sorted = items.sorted { lhs, rhs in
                let upcoming = target.includes(lhs.day)
                if upcoming != target.includes(rhs.day) { return upcoming }
                if lhs.available != rhs.available { return lhs.available }
                return upcoming ? lhs.day < rhs.day : lhs.day > rhs.day
            }
            let chosen = sorted.filter { selected.contains($0.id) }
            // Keep dates stationary while the user checks or unchecks individual rows.
            let pinned = expanded[key].flatMap { id in sorted.first { $0.id == id } }
            guard let primary = pinned ?? chosen.first ?? sorted.first else { continue }
            routines.append(Group(id: key, primary: primary,
                others: sorted.filter { $0.id != primary.id }, selectedCount: chosen.count))
        }
    }
}

///
/// Selects live workspace items as daily priorities
///
/// @section    Purpose
///     Searches supplied owner-qualified sources and updates linked priority references without
///     duplicating their Cards
///
struct DailyPriorityPicker: View
{
    let sources:             [PlanningSearchResult]     /* Source records or files        */
    @Binding var priorities: [DailyPlanPriority]        /* Ordered planning priorities    */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */
    @State private var query = ""                       /* Search text                    */

    let target: PriorityChoices.Target
    @Environment(\.planningCalendarAccess) private var access
    @AppStorage("Plenact.PriorityPicker.RoutineExpanded") private var showsRoutine = true
    @State private var expanded: [PriorityChoices.Key: String] = [:]

    ///
    /// @fcn        DailyPriorityPicker.choice(_:day:)
    /// @brief      Present choice in DailyPriorityPicker
    /// @details    Composes `DailyPlanPriority`, `Button` and `HStack` for DailyPriorityPicker
    ///
    /// @param[in]  source  Source (PlanningSearchResult)
    /// @param[in]  day     Planning day to use
    ///
    /// @return     (some View) choice view
    ///
    private func choice(_ source: PlanningSearchResult, day: String? = nil) -> some View
    {
        let priority = DailyPlanPriority(source)
        let selected = priorities.contains { $0.id == priority.id }
        return Button
        {
            if selected { priorities.removeAll { $0.id == priority.id } }
            else { priorities.append(priority) }
        }
        label:
        {
            HStack(spacing: 12)
            {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 4)
                {
                    Text(source.card.word).completedItemTitle(source.card.isTitleChecked, font: .headline, color: .primary)
                    if let day, let date = PlanningDate.date(day)
                    {
                        let time = source.card.startDateKind.includesTime ? source.card.startDate : nil
                        let suffix = time.map { " · " + $0.formatted(date: .omitted, time: .shortened) } ?? ""
                        Text(date.formatted(.dateTime.weekday().month().day().year()) + suffix)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    else
                    {
                        Text(priority.location).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: source.card.presentation == .note ? "note.text" : "rectangle")
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }


    ///
    /// @fcn        DailyPriorityPicker.routine(_:)
    /// @brief      Present routine in DailyPriorityPicker
    /// @details    Composes `HStack`, `Button` and `Text` for DailyPriorityPicker
    ///
    /// @param[in]  group  Group (PriorityChoices.Group)
    ///
    /// @return     (some View) routine view
    ///
    private func routine(_ group: PriorityChoices.Group) -> some View
    {
        let open = expanded[group.id] != nil
        return HStack(spacing: 4)
        {
            choice(group.primary.source, day: group.primary.day)
            if !group.others.isEmpty
            {
                Button
                {
                    expanded[group.id] = open ? nil : group.primary.id
                }
                label:
                {
                    HStack(spacing: 4)
                    {
                        if !open && group.selectedCount > 1 { Text("\(group.selectedCount) selected").font(.caption) }
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.bold())
                    }
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(open ? "Hide other dates for \(group.id.title)" : "Show other dates for \(group.id.title)")
            }
        }
    }


    ///
    /// @fcn        DailyPriorityPicker.body
    /// @brief      Build the daily priority picker interface
    /// @details    Includes “No active Cards or Notes match”, “Other Cards & Notes” and “Choose
    ///             priorities” in the rendered content
    ///
    /// @return     (some View) daily priority picker content
    ///
    var body: some View
    {
        let choices = PriorityChoices(sources: sources, weeks: access?.document.weeks ?? [],
                                      target: target, priorities: priorities, query: query, expanded: expanded)
        NavigationStack
        {
            List
            {
                Section
                {
                    Text("Choose existing Cards and Notes. Their locations and contents stay unchanged")
                        .font(.subheadline).foregroundStyle(.secondary)
                }

                if choices.routines.isEmpty && choices.other.isEmpty
                {
                    Text("No active Cards or Notes match").foregroundStyle(.secondary)
                }
                if !choices.routines.isEmpty
                {
                    Section
                    {
                        DisclosureGroup("Your routine", isExpanded: query.isEmpty ? $showsRoutine : .constant(true))
                        {
                            ForEach(choices.routines)
                            { group in
                                routine(group)
                                if expanded[group.id] != nil
                                {
                                    ForEach(group.others)
                                    { item in
                                        choice(item.source, day: item.day).padding(.leading, 16)
                                    }
                                }
                            }
                        }
                    }
                }
                Section
                {
                    ForEach(choices.other) { source in choice(source) }
                }
                header:
                {
                    if !choices.routines.isEmpty && !choices.other.isEmpty { Text("Other Cards & Notes") }
                }
            }
            .navigationTitle("Choose priorities")
            .navigationBarTitleDisplayMode(.inline)
            .searchHelp(query)
            .onChange(of: query) { expanded.removeAll() }
            .searchable(text: $query, prompt: "Find a Card, Note, List, or Board")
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
        }
    }
}


///
/// Creates a new item for inclusion as a daily priority
///
/// @section    Purpose
///     Uses the selected calendar or personal owner and returns its searchable reference only after
///     content and attachments are accepted
///
@MainActor
enum DailyPriorityCreation
{
    ///
    /// @fcn        DailyPriorityCreation.create(title:body:presentation:destination:access:attachments:)
    /// @brief      Create a new card or note in the chosen priority destination
    /// @details    Uses calendar or personal-owner access to save full content and attachments,
    ///             returning the resulting searchable item only after accepted persistence
    ///
    /// @param[in]  title         Display title or proposed title text
    /// @param[in]  body          Body text for the new item
    /// @param[in]  presentation  Card, note, or board presentation selected by the caller
    /// @param[in]  destination   Owner-qualified destination list reference
    /// @param[in]  access        Checked calendar and personal-owner access callbacks
    /// @param[in]  attachments   Attachment records already available for the new item
    ///
    /// @return     (PlanningSearchResult?) saved item and its owner context, or nil when creation
    ///             is rejected
    ///
    static func create(
        title:        String,
        body:         String,
        presentation: ItemPresentation,
        destination:  WorkspaceListReference,
        access:       PlanningCalendarAccess,
        attachments:  [KanbanAttachment] = []
    ) -> PlanningSearchResult?
    {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)       /* User-facing title */

        guard !title.isEmpty else
        {
            return nil
        }

        let week = access.document.weeks.first          /* Dated Week under consideration */
        {
            $0.id == destination.ownerID
        }

        guard
        var owner = week?.collection
        ?? access.library.first(where:
            {
                $0.id == destination.ownerID && $0.isActive
            }),
        let index = owner.lists.firstIndex(where:
            {
                $0.id == destination.listID && !$0.isArchived
            })
        else
        {
            return nil
        }

        let id   =                                                      /* Record or view identity  */
            KanbanList.reservedCardMaximum(owner.lists) + 1
        var card = KanbanCard(                                          /* Card under consideration */
            id: id, word: title, listTitle: owner.lists[index].title,
            checklists: [], comments: [], members: [], labelIDs: [], attachments: attachments,
            coverAttachmentID: attachments.first(where:
                {
                    $0.kind == .photo
                })?.id,
            descriptionOverride: body, subtitleOverride: "", presentation: presentation, createdAt: .now)

        NewCardAppearanceDefaults.apply(to: &card)
        owner.lists[index].cards.append(card)
        // Return the canonical value after the List applies its creation display defaults
        card = owner.lists[index].cards.last ?? card


        let saved: Bool         /* Saved state under review */

        if var week
        {
            week.collection = owner;
            saved = access.saveWeek(week)
        }
        else
        {
            saved = access.saveLibrary(owner)
        }

        guard saved else
        {
            return nil
        }

        ActivityRecentStore.rememberCreated([card], ownerID: destination.ownerID)
        return PlanningSearchResult(
            weekKey: week?.startKey, collectionID: owner.id,
            collectionTitle: week?.rangeTitle ?? owner.title, listID: destination.listID,
            listTitle: card.listTitle, card: card)
    }
}


///
/// Edits a new daily priority item before creation
///
/// @section    Purpose
///     Retains writing, destination, and attachment drafts and reports the created owner-qualified
///     result through the caller's callback
///
struct NewDailyPriorityView: View
{
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    let onCreate: (PlanningSearchResult) -> Void                        /* Create callback                */
    @StateObject private var attachmentDraft          =                 /* Attachment draft               */
        CreationAttachmentDraft()
    @State private var keyboardContextID              = UUID()          /* Keyboard context ID            */
    @FocusState private var titleFocused: Bool
    @State private var title                          = ""              /* User-facing title              */
    @State private var bodyText                       = ""              /* Body text                      */
    @State private var presentation: ItemPresentation = .card           /* Current presentation style     */
    @State private var initialized                    = false           /* Initialized state flag         */
    @State private var confirmsDiscard                = false           /* Confirms discard               */

    @State private var destination:  WorkspaceListReference?    /* Destination for the operation */
    @State private var error: String?                           /* Reported operation failure    */

    ///
    /// @fcn        NewDailyPriorityView.destinations
    /// @brief      Resolve destinations for NewDailyPriorityView
    /// @details    Uses `WorkspaceBrowseIndex.lists` and `WorkspaceBrowseIndex.owners`
    ///
    /// @return     ([WorkspaceListDestination]) destinations
    ///
    private var destinations: [WorkspaceListDestination]        /* Available operation destinations */
    {
        WorkspaceBrowseIndex.lists(
            in: WorkspaceBrowseIndex.owners(document: access?.document, library: access?.library ?? []))
    }


    ///
    /// @fcn        NewDailyPriorityView.saveDraft
    /// @brief      Save the new priority draft and its imported media
    /// @details    Uses the checked capture and creation paths and retains the composer with
    ///             feedback when the destination cannot be saved
    ///
    /// @return     (Void) no return value
    ///
    private func saveDraft()
    {
        guard let access, let destination else
        {
            return
        }

        do
        {
            guard
            try attachmentDraft.save(commit:
                {
                    attachments in
                    guard
                    let created = DailyPriorityCreation.create(
                        title: title, body: bodyText, presentation: presentation,
                        destination: destination, access: access, attachments: attachments)
                    else
                    {
                        return false
                    }

                    onCreate(created)
                    return true
                })
            else
            {
                error = "The item could not be saved. Your draft and attachments are still here"

                return
            }
        }
        catch
        {
            self.error =
                "Attachments couldn't be saved. Your draft is still here; please try again"
            ;

            return
        }

        dismiss()
    }


    ///
    /// @fcn        NewDailyPriorityView.initializeDestination
    /// @brief      Choose On the Table as the initial priority destination
    /// @details    Runs once and selects the first available standalone On the Table owner; leaves
    ///             the destination unset when that choice is unavailable
    ///
    /// @return     (Void) no return value
    ///
    private func initializeDestination()
    {
        guard !initialized else
        {
            return
        }

        initialized = true

        for target in destinations where target.owner.kind == .list && target.owner.title ==
            "On the Table"
        {
            destination = target.reference

            break
        }
    }


    ///
    /// @fcn        NewDailyPriorityView.body
    /// @brief      Build the new daily priority view interface
    /// @details    Includes “Create”, “Card” and “Note” in the rendered content
    ///
    /// @return     (some View) new daily priority view content
    ///
    var body: some View         /* New Daily Priority layout */
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Picker("Create", selection: $presentation)
                    {
                        Text("Card").tag(ItemPresentation.card)
                        Text("Note").tag(ItemPresentation.note)
                    } .pickerStyle(.segmented)
                    TextField("Title", text: $title, axis: .vertical).textInputAutocapitalization(.sentences)
                        .focused($titleFocused)
                    TextField(
                        presentation == .note ? "Start writing…" : "Details (optional)", text: $bodyText,
                        axis: .vertical
                    ).textInputAutocapitalization(.sentences).lineLimit(4 ... 10)
                }

                Section("Attachments")
                {
                    CreationAttachmentList(draft: attachmentDraft)
                }

                Section("Save in")
                {
                    Picker("List", selection: $destination)
                    {
                        Text("Choose a List").tag(Optional<WorkspaceListReference>.none)
                        ForEach(destinations)
                        {
                            target in
                            Text(
                                target.owner.kind == .list
                                ? target.owner.title : target.owner.title + " · " + target.list.title
                            )
                            .tag(Optional(target.reference))
                        }
                    } .pickerStyle(.navigationLink)
                    if destinations.isEmpty
                    {
                        Text("Create a List in Plans first, then return here").foregroundStyle(.secondary)
                    }
                }

                Section
                {
                    Text(
                        """
                        Add saves the original item in this List and selects it in your plan. Tap \
                        Save on Today's Plan to keep the priority link. Canceling this composer \
                        creates nothing
                        """
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add priority")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        if title.isEmpty && bodyText.isEmpty && attachmentDraft.entries.isEmpty
                        {
                            dismiss()
                        }
                        else
                        {
                            confirmsDiscard = true
                        }
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Add")
                    {
                        saveDraft()
                    } .disabled(
                        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || destination == nil
                        || access == nil || attachmentDraft.isImporting)
                }
            }
            .onAppear(perform: initializeDestination)
        }
        .modifier(CreationAttachmentPresentation(draft: attachmentDraft))
        .modifier(CreationTitleAutofocus(focused: $titleFocused))
        .onAppear
        {
            PlenactKeyboard.shared.setContext(
                keyboardContextID,
                actions: KeyboardCardActions(
                    exit:
                    {
                        confirmsDiscard = true
                    }, attachment: attachmentDraft.openSources, showsUpperBorder: true))
        }
        .onDisappear
        {
            PlenactKeyboard.shared.removeContext(keyboardContextID)
        }
        .interactiveDismissDisabled(!title.isEmpty || !bodyText.isEmpty || !attachmentDraft.entries.isEmpty)
        .confirmationDialog("Discard this priority draft?", isPresented: $confirmsDiscard, titleVisibility: .visible)
        {
            Button("Discard draft", role: .destructive)
            {
                dismiss()
            }

            Button("Keep editing", role: .cancel)
            {
            }
        }
        .alert("Priority not added", isPresented: Binding(get:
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
            Button("OK")
            {
                error = nil
            }
        }
        message:
        {
            Text(error ?? "")
        }
    }
}


///
/// A compact, welcoming introduction using the same visual language as New Card
///
/// @section    Purpose
///     Introduce the daily planning flow
///
private struct TodayPlanWelcome: View
{
    let date: Date
    let space: TodaySpace?
    let selection: Binding<TodaySpace>?

    ///
    /// @fcn        TodayPlanWelcome.body
    /// @brief      Build the today plan welcome interface
    /// @details    Composes `VStack`, `Text` and `TodaySpaceNavigation` for TodayPlanWelcome
    ///
    /// @return     (some View) today plan welcome content
    ///
    var body: some View
    {
        VStack(alignment: .leading, spacing: 16)
        {
            Text(date.formatted(date: .complete, time: .omitted))
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
            if let selection
            {
                TodaySpaceNavigation(selection: selection)
            }
            PlanningWelcomeHeading(
                caption: space == .post ? "A moment to notice" : "Before your next step",
                title: space == .post ? "A little room to reflect" : "A clear plan for today",
                subtitle: space == .post
                    ? "Pause at your pace. Notice what happened and choose what comes next"
                    : "Choose what matters, leave room for real life, and take one useful step"
            ) {
                Image(systemName: space == .post ? "moon.stars.fill" : "sun.horizon.fill")
            }
        }
        .padding(.top, space == nil ? 8 : 6)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

///
/// Shared introduction for Pre, Post and the guided morning plan.
///
/// @section    Purpose
///     Present the title and guidance for the current planning step
///
struct PlanningWelcomeHeading<Icon: View>: View
{
    let caption: String
    let title: String
    let subtitle: String
    @ViewBuilder let icon: () -> Icon
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var textSize

    ///
    /// @fcn        PlanningWelcomeHeading.body
    /// @brief      Build the planning welcome heading interface
    /// @details    Composes `AnyLayout`, `VStackLayout` and `HStackLayout` for
    ///             PlanningWelcomeHeading
    ///
    /// @return     (some View) planning welcome heading content
    ///
    var body: some View
    {
        let accent = PlanningFormPalette.accent(for: colorScheme)
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout
        {
            icon()
                .font(.title2)
                .foregroundStyle(accent)
                .frame(width: 48, height: 48)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8)
            {
                Text(caption).font(.caption.weight(.medium)).foregroundStyle(accent)
                Text(title)
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension ToolbarContent
{
    ///
    /// @fcn        ToolbarContent.transparentPlanMenuBackground
    /// @brief      Resolve transparent plan menu background for ToolbarContent
    /// @details    Uses `available` and `sharedBackgroundVisibility`
    ///
    /// @return     (some ToolbarContent) transparent plan menu background
    ///
    @ToolbarContentBuilder
    func transparentPlanMenuBackground() -> some ToolbarContent
    {
        if #available(iOS 26.0, *)
        {
            self.sharedBackgroundVisibility(.hidden)
        }
        else
        {
            self
        }
    }
}

///
/// A quiet sunrise accent that remains still when motion is reduced.
///
/// @section    Purpose
///     Draw the sunrise associated with the daily vision
///
struct TodayVisionSunrise: View
{
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    ///
    /// @fcn        TodayVisionSunrise.body
    /// @brief      Build the today vision sunrise interface
    /// @details    Composes `Image` and `Color` for TodayVisionSunrise
    ///
    /// @return     (some View) today vision sunrise content
    ///
    var body: some View
    {
        Image(systemName: "sunrise.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(Color(red: 0.91, green: 0.57, blue: 0.16), Color.teal)
            .phaseAnimator(reduceMotion ? [false] : [false, true]) { icon, risen in
                icon
                    .offset(y: risen ? -2 : 1)
                    .shadow(color: .orange.opacity(risen ? 0.25 : 0.08), radius: risen ? 4 : 1)
            } animation: { _ in
                .easeInOut(duration: 3)
            }
            .accessibilityHidden(true)
    }
}
