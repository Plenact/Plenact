// -------------------------------------------------------------------------------------------------
// @file       CalendarNavigation.swift
// @brief      Dated owner access and caller-specific return routes
// @details    Supplies checked owner callbacks, resolves targeted Lists or Cards, and preserves
//             direct-detail return context
//
// -------------------------------------------------------------------------------------------------
import CryptoKit
import SwiftUI


///
/// Exposes calendar and Library operations to descendants
///
/// @section    Purpose
///     Supplies current owner snapshots and checked save, navigation, review, and movement
///     callbacks from the workspace root
///
struct PlanningCalendarAccess
{
    ///
    /// @fcn        PlanningCalendarAccess.document
    /// @brief      Resolve document for PlanningCalendarAccess
    /// @details    Sets `stepCache` before returning
    ///
    /// @return     (PlanningCalendarDocument) document
    ///
    var document:        PlanningCalendarDocument { didSet { stepCache = StepWorkspaceCache() } }               /* Working calendar document    */

    ///
    /// @fcn        PlanningCalendarAccess.library
    /// @brief      Resolve library for PlanningCalendarAccess
    /// @details    Sets `stepCache` before returning
    ///
    /// @return     ([PersonalCollection]) library
    ///
    var library:         [PersonalCollection] { didSet { stepCache = StepWorkspaceCache() } }                   /* Retained library contents    */
    var saveWeek:        (DatedPlanningWeek)       -> Bool      /* Save week callback           */
    var openCurrentWeek: ()                        -> Void      /* Open current week callback   */
    var openToday:       ()                        -> Void      /* Open today callback          */
    var openLibraryCard: (PersonalSavedCardTarget) -> Void      /* Open library card callback   */
    var saveLibrary:     (PersonalCollection)      -> Bool      /* Save library callback        */
    /// Resolve current root state when a presented editor outlives its environment snapshot
    var resolveStepLibrary: ((UUID) -> PersonalCollection?)? = nil
    var resolveWeek: ((UUID) -> DatedPlanningWeek?)? = nil

    var applyWeeklyReview:                                      /* Apply weekly review callback */
    ((PlanningSearchResult, DailyReviewAction, WeeklyReviewRecord, WeeklyReviewRecord?) -> WeeklyReviewRecord?)? =
    nil
    var applyDailyReview: ((PlanningSearchResult, DailyReviewAction, DailyPlan, DailyPlan?) -> DailyPlan?)? =           /* Apply daily review callback       */
        nil
    var changeKeyword: ((String, String?, Int) -> Bool)? = nil
    var prepareMoveUndo: (() -> () -> MoveUndo)? = nil
    var moveForDailyPlan: ((PlanningSearchResult, WorkspaceListReference) -> PlanningSearchResult?)?        =           /* Move for daily plan callback      */
        nil
    var setFirstWeekday:  (Int) -> Bool                                                                     =           /* Change the calendar week boundary */
    {
        _ in
        false
    }

    var openWeek: (DatedPlanningWeek) -> Void =         /* Open week callback */
    {
        _ in
    }

    var moveList:         ((Int, UUID, UUID?)        -> Bool)?            = nil         /* Move list callback         */
    var openWeekOnDay:    ((DatedPlanningWeek, Date) -> Void)?     =                    /* Open week on day callback  */
        nil
    var saveExampleWeek:  ((DatedPlanningWeek, Set<Int>) -> Bool)? =                    /* Save example week callback */
        nil

    var cleanDeletedMedia: (Set<String>) -> Void = { _ in }

    var restoreRemoval: ((ListSwipeUndo.Deletion) -> Bool)? = nil
    var completeManualWeek: ((ManualWeekOpening) -> Void)? = nil        /* Complete manual week callback */

    ///
    /// @fcn        PlanningCalendarAccess.navigateToWeek(on:)
    /// @brief      Route a selected date to its owning Week without changing Today or saving on
    ///             cancel
    /// @details    The root navigation callback prepares an unavailable Week and its selected Day
    ///
    /// @param[in]  date  Date used for the operation
    ///
    /// @return     (Bool) True when the request was dispatched to an exact-day Week navigation
    ///             callback
    ///
    func navigateToWeek(on date: Date) -> Bool
    {
        guard let openWeekOnDay else { return false }
        let week = document.week(for: date)
            ?? DatedPlanningWeek.make(for: date, calendar: document.calendar)
        openWeekOnDay(week, date)
        return true
    }


    ///
    /// @fcn        PlanningCalendarAccess.allRetainedLists
    /// @brief      Resolve all retained lists for PlanningCalendarAccess
    /// @details    Uses `document.weeks.flatMap` and `library.flatMap`
    ///
    /// @return     ([KanbanList]) all retained lists
    ///
    var allRetainedLists: [KanbanList]          /* All retained lists */
    {
        document.weeks.flatMap
        {
            $0.collection.lists
        }
        + library.flatMap(\.lists)
    }

    // Copies share only immutable input. A write to either snapshot detaches its cache.
    private(set) var stepCache = StepWorkspaceCache()

    ///
    /// @fcn        PlanningCalendarAccess.stepGraph(owner:cardID:)
    /// @brief      Resolve step graph for PlanningCalendarAccess
    /// @details    Uses `stepCache.graph`
    ///
    /// @param[in]  owner   Owner (UUID)
    /// @param[in]  cardID  Card ID (Int)
    ///
    /// @return     (StepWorkspace) step graph
    ///
    @MainActor
    func stepGraph(owner: UUID, cardID: Int) -> StepWorkspace {
        stepCache.graph(owner: owner, cardID: cardID, sources: searchableItems,
                        overrides: document.checklistLinkWeeks ?? [:])
    }


    ///
    /// @fcn        PlanningCalendarAccess.searchableItems
    /// @brief      Resolve searchable items for PlanningCalendarAccess
    /// @details    Uses `document.weeks.flatMap`, `week.collection.lists.filter` and
    ///             `list.cards.filter`
    ///
    /// @return     ([PlanningSearchResult]) searchable items
    ///
    var searchableItems: [PlanningSearchResult]         /* Searchable items */
    {
        document.weeks.flatMap
        {
            week in
            week.collection.lists.filter
            {
                !$0.isArchived
            } .flatMap
            {
                list in
                list.cards.filter
                {
                    !$0.isSectionDivider
                } .map
                {
                    PlanningSearchResult(
                        weekKey: week.startKey, collectionID: week.id, collectionTitle: week.rangeTitle,
                        listID: list.id, listTitle: list.title, card: $0)
                }
            }
        }

        + library.filter(\.isActive).flatMap
        {
            collection in
            collection.lists.filter
            {
                !$0.isArchived
            } .flatMap
            {
                list in
                list.cards.filter
                {
                    !$0.isSectionDivider
                } .map
                {
                    PlanningSearchResult(
                        weekKey: nil, collectionID: collection.id, collectionTitle: collection.title,
                        listID: list.id, listTitle: list.title, card: $0)
                }
            }
        }
    }
}


///
/// Defines optional workspace access in the environment
///
/// @section    Purpose
///     Uses nil by default so detached views cannot assume a writable calendar owner
///
struct PlanningCalendarAccessKey: EnvironmentKey
{
    static let defaultValue: PlanningCalendarAccess? = nil      /* Fallback environment value */
}


///
/// Defines the currently displayed Week environment value
///
/// @section    Purpose
///     Defaults to no Week key so consumers distinguish general workspace contexts from a dated
///     Board
///
struct PlanningDisplayedWeekKey: EnvironmentKey
{
    static let defaultValue: String? = nil      /* Fallback environment value */
}


///
/// Provides shared calendar access and displayed Week context
///
/// @section    Purpose
///     Stores injected owner callbacks separately from the currently browsed Week key
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.planningDisplayedWeekKey
    /// @brief      Resolve planning displayed week key for EnvironmentValues
    /// @details    Uses `PlanningDisplayedWeekKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (String?) planning displayed week key when available
    ///
    var planningDisplayedWeekKey: String?       /* Planning displayed week key */
    {
        get
        {
            self[PlanningDisplayedWeekKey.self]
        }

        set
        {
            self[PlanningDisplayedWeekKey.self] = newValue
        }
    }

    ///
    /// @fcn        EnvironmentValues.planningCalendarAccess
    /// @brief      Resolve planning calendar access for EnvironmentValues
    /// @details    Uses `PlanningCalendarAccessKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (PlanningCalendarAccess?) planning calendar access when available
    ///
    var planningCalendarAccess: PlanningCalendarAccess?         /* Planning calendar access */
    {
        get
        {
            self[PlanningCalendarAccessKey.self]
        }

        set
        {
            self[PlanningCalendarAccessKey.self] = newValue
        }
    }
}


///
/// Carries a selected Week and optional item destination
///
/// @section    Purpose
///     Keeps Week, Day, and Card targeting together for one identifiable presentation route
///
struct PlanningWeekRoute: Identifiable
{
    var week:   DatedPlanningWeek       /* Dated Week under consideration */
    var dayID:  Int? = nil              /* Day ID                         */
    var cardID: Int? = nil              /* Owner-local Card identifier    */

    ///
    /// @fcn        PlanningWeekRoute.id
    /// @brief      Identify PlanningWeekRoute values
    /// @details    Returns `week.id`
    ///
    /// @return     (UUID) id
    ///
    var id:     UUID    /* Record UUID */
    {
        week.id
    }
}


///
/// Hosts a dated Week with checked owner-level saving
///
/// @section    Purpose
///     Supports optional Day and Card targeting while coordinating shared navigation and the
///     caller's home exit
///
struct PlanningCalendarWeekView: View
{
    @Environment(\.weekToolbarListViewed) private var reportToolbarList
    @State var week:    DatedPlanningWeek                               /* Dated Week under consideration */
    let initialDayID:   Int?                                            /* Initial day ID                 */
    let initialCardID:  Int?                                            /* Initial card ID                */
    let onLeaveForHome: () -> Void                                      /* Leave for home callback        */
    var isWeekTab                = false                                /* Week Tab state                 */
    var initialBoardListID: Int? = nil                                  /* Initial board list ID          */
    @Environment(\.workspaceItemToolbarVisibility) private var reportWorkspaceItemToolbar
    @State private var itemToolbars = WorkspaceItemToolbars()
    @Environment(\.workspaceBottomBarTopInset) private var workspaceBottomBarTopInset
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */

    ///
    /// Day exit for PlanningCalendarWeekView
    ///
    /// @section    Purpose
    ///     Remember whether Day navigation should return to Calendar or a particular Week selection
    ///
    private enum DayExit
    {
        case calendar
        case week(PlanningDaySelection)
    }

    @State private var dayExit: DayExit?                                        /* Route applied after the Day cover closes */
    @State private var didOpenInitialTarget = false                             /* Open Initial Target completion flag      */
    @State private var showsDay             = false                             /* Day visibility                           */
    @State private var isRevertingEdit      = false                             /* Guard against recursive saves            */
    @State private var labels               = LabelLibraryStore.load()          /* Available label definitions              */

    @State private var targetListID: Int?       /* Target list ID */
    @State private var targetCardID: Int?       /* Target card ID */
    @State private var dayID: Int?              /* Day ID         */

    ///
    /// @fcn        PlanningCalendarWeekView.isStored
    /// @brief      Check whether PlanningCalendarWeekView is stored
    /// @details    Uses `access?.document.weeks.contains`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isStored: Bool          /* Stored state */
    {
        access?.document.weeks.contains
        {
            $0.startKey == week.startKey
        }
        == true
    }

    ///
    /// @fcn        PlanningCalendarWeekView.isCurrent
    /// @brief      Check whether PlanningCalendarWeekView is current
    /// @details    Evaluates `week.startKey == access?.document.currentWeekKey`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isCurrent: Bool         /* Current state */
    {
        week.startKey == access?.document.currentWeekKey
    }

    ///
    /// @fcn        PlanningCalendarWeekView.body
    /// @brief      Build the planning calendar week view interface
    /// @details    Includes “Save empty week” and “This week” in the rendered content
    ///
    /// @return     (some View) planning calendar week view content
    ///
    var body: some View         /* Dated Week workspace */
    {
        ContentView(
            lists: $week.collection.lists.activeLists, archivedLists: $week.collection.lists.archivedLists,
            boardTargetListID: $targetListID, boardTargetCardID: $targetCardID,
            savedCardIDs: $week.collection.savedCardIDs,
            onListViewed: { if isWeekTab { reportToolbarList(week.id, $0) } },
            boardTitle: isWeekTab ? "Plenact" : (isCurrent ? "This Week" : "Week"),
            boardSubtitle: (isWeekTab ? "Week • " : "") + week.compactRangeTitle,
            allowsAddingLists: false, onClose: isWeekTab ? nil :
            {
                dismiss()
            },
            onCommitDeletion:
            {
                lists, saved in

                var next = week;        /* Candidate next state */

                next.collection.lists = lists;
                next.collection.savedCardIDs = saved

                guard access?.saveWeek(next) == true else
                {
                    throw CocoaError(.fileWriteUnknown)
                }

                week = next
            },
            onListsChanged:
            {
                _ in
            },
            retainedAttachmentLists:
            {
                access?.allRetainedLists ?? []
            },
            personalCollectionID: week.id,
            displayedDayListIDs: week.dayListIDs,
            boardAppearance: $week.collection.boardAppearance
        )
        .id(week.id)
        .safeAreaInset(edge: .bottom, spacing: 0)
        {
            if !isWeekTab, itemToolbars.active == nil
                || (itemToolbars.active?.presentation == .card && itemToolbars.active?.toolbar.isHidden == false)
            {
                HStack
                {
                    if !isStored
                    {
                        Button("Save empty week", systemImage: "square.and.arrow.down")
                        {
                            var next = week;    /* Candidate next state */

                            next.explicitlySaved = true

                            if access?.saveWeek(next) == true
                            {
                                week = next
                            }
                        }
                    }
                    else
                    {
                        Text(week.rangeTitle).font(.caption).foregroundStyle(.secondary)
                    }

                    Spacer()
                    Button("This week", systemImage: "arrow.uturn.backward")
                    {
                        access?.openCurrentWeek();
                        dismiss();
                        onLeaveForHome()
                    }
                }
                .padding(12)
                .background(.regularMaterial)
                .keepItemToolbarVisibleOnTouch(itemToolbars.active?.toolbar)
                .transition(.move(edge: .bottom))
            }
        }
        .overlay(alignment: .bottom)
        {
            if !isWeekTab, let active = itemToolbars.active, active.presentation == .card, active.toolbar.isHidden
            {
                ItemToolbarRevealButton(toolbar: active.toolbar)
                .transition(.opacity)
            }
        }
        .environment(\.workspaceItemToolbarVisibility)
        {
            toolbar, presentation in
            if isWeekTab
            {
                reportWorkspaceItemToolbar(toolbar, presentation)
            }
            else
            {
                itemToolbars.update(toolbar, presentation: presentation)
            }
        }
        .environment(\.workspaceBottomBarTopInset, isWeekTab ? workspaceBottomBarTopInset : 0)
        .environment(\.planningDirectItemReturn, initialCardID == nil ? nil :
            {
                dismiss()
            })
        .environment(\.planningDisplayedWeekKey, week.startKey)
        .environment(\.cardMovementSource, week.id)
        .modifier(OwnerImportanceControls(ownerID: week.id))
        .environment(
            \.planningHomeExit,
            {
                dismiss();
                onLeaveForHome()
            }
        )
        .task
        {
            guard !didOpenInitialTarget else
            {
                return
            }

            didOpenInitialTarget = true

            if !isStored, let access
            {
                do
                {
                    let date     =                                                              /* Date used by this operation */
                        PlanningDate.date(week.startKey, calendar: access.document.calendar)!
                    let prepared =                                                              /* Prepared operation input    */
                        try PlanningRoutineStore.newWeek(for: date, calendar: access.document.calendar)

                    guard access.saveWeek(prepared) else
                    {
                        dismiss();
                        return
                    }

                    isRevertingEdit = true
                    week = prepared
                }
                catch
                {
                    DatabaseActivity.shared.report(
                        """
                        Could not create this week from its template. Your saved plans were \
                        retained
                        """
                        )
                    dismiss();
                    return
                }
            }

            if let initialBoardListID
            {
                targetListID = initialBoardListID
            }

            if let initialDayID
            {
                if let initialCardID
                {
                    targetListID = initialDayID;
                    targetCardID = initialCardID
                }
                else
                {
                    dayID = initialDayID;
                    showsDay = true
                }
            }
        }
        .onChange(of: initialBoardListID)
        {
            _, id in
            if let id
            {
                targetListID = id;
                targetCardID = nil
            }
        }
        .onChange(of: week)
        {
            old, updated in
            guard old != updated else
            {
                return
            }

            // Merely opening a draft never writes; an actual edit saves the week
            if isRevertingEdit
            {
                isRevertingEdit = false;

                return
            }

            if access?.saveWeek(updated) != true
            {
                isRevertingEdit = true;
                week = old
            }
        }
        .onChange(of: access?.document)
        {
            _, document in
            if let updated = document?.weeks.first(where:
                {
                    $0.startKey == week.startKey
                }), updated != week
            {
                week = updated
            }
        }
        .fullScreenCover(isPresented: $showsDay, onDismiss: finishDayExit)
        {
            if let dayID
            {
                TodayListDetailView(
                    onOpenSelectedWeek:
                    {
                        selection in
                        dayExit = .week(selection)
                        showsDay = false
                    },
                    lists: $week.collection.lists.activeLists,
                    reservedLists: week.collection.lists.filter(\.isArchived), labelLibrary: $labels,
                    savedCardIDs: $week.collection.savedCardIDs, listID: dayID, currentUserName:
                        "You",
                    onClose:
                    {
                        if initialDayID != nil && initialCardID == nil
                        {
                            dayExit = .calendar
                        }

                        showsDay = false
                    },
                    onOpenWeek:
                    {
                        targetListID = dayID
                        targetCardID = nil
                        showsDay = false
                    },
                    onPermanentDelete:
                    {
                        cardID in

                        var next = week         /* Candidate next state */

                        next.collection.permanentlyDeleteCard(cardID)
                        guard access?.saveWeek(next) == true else
                        {
                            return false
                        }

                        week = next;

                        return true
                    },
                    onArchiveCard:
                    {
                        cardID in
                        guard let snapshot = BoardContentArchiving.card(cardID, in: week.collection.lists) else
                        { return false }
                        var next = week
                        next.collection.lists = snapshot
                        guard access?.saveWeek(next) == true else { return false }
                        week = next
                        return true
                    },
                    onRestoreDeletedCard:
                    {
                        lists, bookmarks in
                        var next = week
                        next.collection.lists = lists
                        next.collection.savedCardIDs = bookmarks
                        guard access?.saveWeek(next) == true else { return false }
                        week = next
                        return true
                    }, boardAppearance: week.collection.boardAppearance,
                    returnDestinationTitle: "Calendar", boardViewActionTitle:
                        "Switch to this week's view",
                    representedDate: week.dayListIDs.first(where:
                        {
                            $0.value == dayID
                        }).flatMap
                    {
                        PlanningDate.date($0.key)
                    }
                )
                .environment(\.cardMovementSource, week.id)
                .modifier(OwnerImportanceControls(ownerID: week.id))
            }
        }
    }


    ///
    /// @fcn        PlanningCalendarWeekView.finishDayExit
    /// @brief      Apply the requested Calendar or Week destination after Day dismissal
    /// @details    Complete navigation only after the inner Day presentation finishes dismissing
    ///             Consumes the pending exit and selects the requested Week and List or closes the
    ///             Calendar
    ///
    /// @return     (Void) no return value
    ///
    private func finishDayExit()
    {
        let exit = dayExit      /* Pending destination */

        dayExit = nil

        switch exit
        {
        case .calendar:
            dismiss()
        case let .week(selection):
            if week != selection.week
            {
                isRevertingEdit = true
                week = selection.week
            }

            targetListID = selection.listID
            targetCardID = nil
        case nil:
            break
        }
    }
}


///
/// Defines an optional direct-item return action
///
/// @section    Purpose
///     Allows a detail opened from Activity or another direct destination to return to its caller
///     instead of opening the source List
///
struct PlanningDirectItemReturnKey: EnvironmentKey
{
    static let defaultValue: (() -> Void)? = nil        /* Fallback environment callback */
}


///
/// Exposes direct-detail return navigation through the environment
///
/// @section    Purpose
///     Keeps the caller's return action available to nested Card presentation without changing
///     source ownership
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.planningDirectItemReturn
    /// @brief      Resolve planning direct item return for EnvironmentValues
    /// @details    Uses `PlanningDirectItemReturnKey` as the environment key for reading and
    ///             writing this value
    ///
    /// @return     ((() -> Void)?) planning direct item return when available
    ///
    var planningDirectItemReturn: (() -> Void)?         /* Planning direct item return callback */
    {
        get
        {
            self[PlanningDirectItemReturnKey.self]
        }

        set
        {
            self[PlanningDirectItemReturnKey.self] = newValue
        }
    }
}


///
/// Defines an optional return-to-home navigation action
///
/// @section    Purpose
///     Uses an absent default so nested calendar screens leave their outer navigation unchanged
///     unless an owner supplies an exit
///
struct PlanningHomeExitKey: EnvironmentKey
{
    static let defaultValue: (() -> Void)? = nil        /* Fallback environment callback */
}


///
/// Exposes the workspace home-exit callback
///
/// @section    Purpose
///     Allows nested destinations to request the caller's established home route without owning tab
///     state
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.planningHomeExit
    /// @brief      Resolve planning home exit for EnvironmentValues
    /// @details    Uses `PlanningHomeExitKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     ((() -> Void)?) planning home exit when available
    ///
    var planningHomeExit: (() -> Void)?         /* Planning home exit callback */
    {
        get
        {
            self[PlanningHomeExitKey.self]
        }

        set
        {
            self[PlanningHomeExitKey.self] = newValue
        }
    }
}


///
/// Identifies one shared-search navigation request
///
/// @section    Purpose
///     Retains the selected result and its composite identity for destination presentation
///
struct PlanningSearchRoute: Identifiable
{
    let result: TodaySearchResult       /* Result being assembled */

    ///
    /// @fcn        PlanningSearchRoute.id
    /// @brief      Identify PlanningSearchRoute values
    /// @details    Returns `result.id`
    ///
    /// @return     (String) id
    ///
    var id:     String          /* Record or view identity */
    {
        result.id
    }
}


///
/// Opens a shared-search result in its personal collection
///
/// @section    Purpose
///     Targets the resolved List and Card and sends checked edits back through injected workspace
///     access, reverting rejected changes
///
struct PlanningSearchLibraryView: View
{
    @State var collection: PersonalCollection                           /* Personal collection record          */
    let initialListID:     Int                                          /* Initial list ID                     */
    let initialCardID:     Int?                                         /* Initial card ID                     */
    let onLeaveForHome:    () -> Void                                   /* Leave for home callback             */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations         */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation      */
    @State private var isRevertingEdit      = false                     /* Guard against recursive saves       */
    @State private var didOpenInitialTarget = false                     /* Open Initial Target completion flag */

    @State private var targetListID: Int?       /* Target list ID */
    @State private var targetCardID: Int?       /* Target card ID */

    ///
    /// @fcn        PlanningSearchLibraryView.body
    /// @brief      Build the planning search library view interface
    /// @details    Composes `ContentView` and `CocoaError` for PlanningSearchLibraryView
    ///
    /// @return     (some View) planning search library view content
    ///
    var body: some View         /* Planning Search Library layout */
    {
        ContentView(
            lists: $collection.lists.activeLists, archivedLists: $collection.lists.archivedLists,
            boardTargetListID: $targetListID, boardTargetCardID: $targetCardID, savedCardIDs: $collection.savedCardIDs,
            boardTitle: collection.title, boardSubtitle: "Plans", allowsAddingLists: collection.kind == .board,
            fillsAvailableListWidth: collection.kind == .list, onClose:
            {
                dismiss()
            },
            onCommitDeletion:
            {
                lists, saved in

                var updated = collection;       /* Edited value to publish */

                updated.lists = lists;
                updated.savedCardIDs = saved

                guard access?.saveLibrary(updated) == true else
                {
                    throw CocoaError(.fileWriteUnknown)
                }

                collection = updated
            }, onListsChanged:
            {
                _ in
            }, retainedAttachmentLists:
            {
                access?.allRetainedLists ?? []
            },
            personalCollectionID: collection.id, boardAppearance: $collection.boardAppearance
        )
        .environment(\.planningDisplayedWeekKey, nil)
        .environment(\.planningDirectItemReturn, initialCardID == nil ? nil :
            {
                dismiss()
            })
        .environment(
            \.planningHomeExit,
            {
                dismiss();
                onLeaveForHome()
            }
        )
        .task
        {
            guard !didOpenInitialTarget else
            {
                return
            }

            didOpenInitialTarget = true
            targetListID = initialListID;
            targetCardID = initialCardID
        }
        .onChange(of: collection)
        {
            old, next in
            if isRevertingEdit
            {
                isRevertingEdit = false;

                return
            }

            if old != next, access?.saveLibrary(next) != true
            {
                isRevertingEdit = true;
                collection = old
            }
        }
        .onChange(of: access?.library)
        {
            _, library in
            if let next = library?.first(where:
                {
                    $0.id == collection.id
                }), next != collection
            {
                collection = next
            }
        }
    }
}


///
/// Resolves checklist Card links across dated Week ownership
///
/// @section    Purpose
///     Preserves date-qualified references when calendar migration separates Lists that previously
///     shared an owner
///
struct PlanningChecklistLink: View
{
    let itemID:  UUID                                                   /* Item ID                     */
    let cardID:  Int                                                    /* Owner-local Card identifier */
    let title:   String                                                 /* User-facing title           */
    var ownerID: UUID? = nil                                            /* Record owner identifier     */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations */
    @State private var showsCard = false                                /* Card visibility             */

    ///
    /// @fcn        PlanningChecklistLink.destination
    /// @brief      Resolve destination for PlanningChecklistLink
    /// @details    Uses `access?.document.weeks.first` and `week.collection.lists.first`
    ///
    /// @return     ((DatedPlanningWeek, Int)?) destination when available
    ///
    private var destination: (DatedPlanningWeek, Int)?          /* Destination for the operation */
    {
        guard let owner = access?.document.checklistLinkWeeks? [itemID] ?? ownerID,
        let week = access?.document.weeks.first(where:
            {
                $0.id == owner
            }),
        let list = week.collection.lists.first(where:
            {
                !$0.isArchived && $0.cards.contains
                {
                    $0.id == cardID
                }
            })
        else
        {
            return nil
        }

        return (week, list.id)
    }

    ///
    /// @fcn        PlanningChecklistLink.body
    /// @brief      Build the planning checklist link interface
    /// @details    Composes `Button`, `Image` and `Rectangle` for PlanningChecklistLink
    ///
    /// @return     (some View) planning checklist link content
    ///
    var body: some View         /* Planning Checklist Link layout */
    {
        Button
        {
            showsCard = true
        }
        label:
        {
            Image(systemName: "link").frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(destination == nil)
        .accessibilityLabel("Open linked card: \(title)")
        .fullScreenCover(isPresented: $showsCard)
        {
            if let (week, listID) = destination
            {
                PlanningCalendarWeekView(
                    week: week, initialDayID: listID, initialCardID: cardID, onLeaveForHome:
                    {
                        showsCard = false
                    })
            }
        }
    }
}


///
/// Resolves a date to an active Day List
///
/// @section    Purpose
///     Combines the normalized date, owning Week, and List ID so retained and unsaved Weeks follow
///     the same navigation rules
///
struct PlanningDaySelection
{
    let date:   Date                    /* Date used by this operation    */
    let week:   DatedPlanningWeek       /* Dated Week under consideration */
    let listID: Int                     /* Owner-local List identifier    */


    ///
    /// @fcn        PlanningDaySelection.resolve(_:document:)
    /// @brief      Resolve an active day-list navigation target
    /// @details    Normalizes the day and uses a retained or unsaved week; returns nil if the day
    ///             mapping does not identify an active list
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  document  Retained document containing the operation's current workspace records
    ///
    /// @return     (Self?) normalized date, containing week, and active day-list ID, or nil if
    ///             mapping fails
    ///
    static func resolve(_ date: Date, document: PlanningCalendarDocument) -> Self?
    {
        let date = document.calendar.startOfDay(for: date)      /* Date used by this operation    */
        let week =                                              /* Dated Week under consideration */
            document.week(for: date) ?? DatedPlanningWeek.make(for: date, calendar: document.calendar)

        return resolve(date, in: week, calendar: document.calendar)
    }


    ///
    /// @fcn        PlanningDaySelection.resolve(_:in:calendar:)
    /// @brief      Resolve the selected date to a List in its owning Week
    /// @details    Looks up the represented day key and resolves its retained List identity
    ///
    /// @param[in]  date      Date represented by this operation
    /// @param[in]  week      Week supplied to this operation
    /// @param[in]  calendar  Calendar used for local dates and Week boundaries
    ///
    /// @return     (Self?) result produced from the current inputs and state
    ///
    static func resolve(_ date: Date, in week: DatedPlanningWeek, calendar: Calendar) -> Self?
    {
        guard let id = week.dayListIDs[PlanningDate.key(date, calendar: calendar)],
        week.collection.lists.contains(where:
            {
                $0.id == id && !$0.isArchived
            })
        else
        {
            return nil
        }

        return Self(date: calendar.startOfDay(for: date), week: week, listID: id)
    }
}


///
/// Hosts a selected date in one focused Day surface
///
/// @section    Purpose
///     Resolves the correct dated owner and sends checked edits back to that Week while preserving
///     date navigation
///
struct PlanningSelectedDayView: View
{
    let selection:              PlanningDaySelection                    /* Current selection state        */
    let currentUserName:        String                                  /* Current user name              */
    let returnDestinationTitle: String                                  /* Return destination title       */
    let onClose:                ()                  -> Void             /* Close the current surface      */
    let onSelectDay:            (Date)              -> Void             /* Select day callback            */
    let onOpenSelectedWeek: ((PlanningDaySelection) -> Void)?           /* Enclosing Calendar Week route  */
    @State private var week:    DatedPlanningWeek                       /* Dated Week under consideration */
    @State private var labels          = LabelLibraryStore.load()       /* Available label definitions    */
    @State private var isRevertingEdit = false                          /* Guard against recursive saves  */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */


    ///
    /// @fcn        PlanningSelectedDayView.init(selection:currentUserName:returnDestinationTitle:onClose:onSelectDay:onOpenSelectedWeek:)
    /// @brief      Initialize navigation and editing for a selected calendar day
    /// @details    Retains the resolved selection and return callbacks and seeds the working week
    ///             from the selection snapshot
    ///
    /// @param[in]  selection               Text selection or resolved navigation selection to
    ///                                     retain
    /// @param[in]  currentUserName         Display name used in the selected-day interface
    /// @param[in]  returnDestinationTitle  Accessible title describing the destination reached by
    ///                                     Back
    /// @param[in]  onClose                 Action used to leave the selected-day presentation
    /// @param[in]  onSelectDay             Callback for changing the represented calendar day
    /// @param[in]  onOpenSelectedWeek      Callback for on open selected week
    ///
    /// @return     (PlanningSelectedDayView) initialized instance
    ///
    init(
        selection:              PlanningDaySelection,
        currentUserName:        String,
        returnDestinationTitle: String,
        onClose:                @escaping ()            -> Void,
        onSelectDay:            @escaping (Date)        -> Void,
        onOpenSelectedWeek:     ((PlanningDaySelection) -> Void)? = nil
    )
    {
        self.selection = selection
        self.currentUserName = currentUserName
        self.returnDestinationTitle = returnDestinationTitle
        self.onClose = onClose
        self.onSelectDay = onSelectDay
        self.onOpenSelectedWeek = onOpenSelectedWeek
        _week = State(initialValue: selection.week)
    }


    ///
    /// @fcn        PlanningSelectedDayView.body
    /// @brief      Build the planning selected day view interface
    /// @details    Composes `TodayListDetailView` and `OwnerImportanceControls` for
    ///             PlanningSelectedDayView
    ///
    /// @return     (some View) planning selected day view content
    ///
    var body: some View         /* Planning Selected Day layout */
    {
        TodayListDetailView(
            onSelectDay: onSelectDay,
            lists: $week.collection.lists.activeLists,
            reservedLists: week.collection.lists.filter(\.isArchived), labelLibrary: $labels,
            savedCardIDs: $week.collection.savedCardIDs, listID: selection.listID,
            currentUserName: currentUserName, onClose: onClose,
            onOpenWeek:
            {
                if let onOpenSelectedWeek
                {
                    if let target = PlanningDaySelection.resolve(selection.date, in: week,
                        calendar: access?.document.calendar ?? .current)
                    {
                        onOpenSelectedWeek(target)
                    }
                }
                else if let open = access?.openWeekOnDay
                {
                    open(week, selection.date)
                    onClose()
                }
                else
                {
                    access?.openWeek(week)
                    onClose()
                }
            },
            onPermanentDelete:
            {
                cardID in

                var next = week         /* Candidate next state */

                next.collection.permanentlyDeleteCard(cardID)
                guard access?.saveWeek(next) == true else
                {
                    return false
                }

                week = next

                return true
            },
            onArchiveCard:
            {
                cardID in
                guard let snapshot = BoardContentArchiving.card(cardID, in: week.collection.lists) else
                { return false }
                var next = week
                next.collection.lists = snapshot
                guard access?.saveWeek(next) == true else { return false }
                week = next
                return true
            },
            onRestoreDeletedCard:
            {
                lists, bookmarks in
                var next = week
                next.collection.lists = lists
                next.collection.savedCardIDs = bookmarks
                guard access?.saveWeek(next) == true else { return false }
                week = next
                return true
            }, boardAppearance: week.collection.boardAppearance,
            returnDestinationTitle: returnDestinationTitle,
            representedDate: selection.date
        )
        .environment(\.cardMovementSource, week.id)
        .modifier(OwnerImportanceControls(ownerID: week.id))
        .environment(\.planningDisplayedWeekKey, week.startKey)
        .task
        {
            guard let access, access.document.week(for: selection.date) == nil else
            {
                return
            }

            do
            {
                let prepared =          /* Prepared operation input */
                    try PlanningRoutineStore.newWeek(for: selection.date, calendar: access.document.calendar)

                guard access.saveWeek(prepared) else
                {
                    onClose();
                    return
                }

                isRevertingEdit = true
                week = prepared
            }
            catch
            {
                DatabaseActivity.shared.report(
                    """
                    Could not create this day from its week template. Your saved plans were \
                    retained
                    """
                    )
                onClose()
            }
        }
        .onChange(of: week)
        {
            old, updated in
            if isRevertingEdit
            {
                isRevertingEdit = false;

                return
            }

            if access?.saveWeek(updated) != true
            {
                isRevertingEdit = true;
                week = old
            }
        }
        .onChange(of: access?.document)
        {
            _, document in
            if let updated = document?.weeks.first(where:
                {
                    $0.startKey == week.startKey
                }), updated != week
            {
                week = updated
            }
        }
    }
}
