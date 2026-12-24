// -------------------------------------------------------------------------------------------------
// @file       ListDetailView.swift
// @brief      Focused Day and personal List presentation
// @details    Renders one canonical List, resolves its dated or personal owner, and saves accepted
//             content through injected workspace access
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers

#if DEBUG
/// @section Purpose
///     Open a pinned Card in hosted navigation tests without a touch event
extension EnvironmentValues
{
    @Entry var testPinnedCardID: Int?
}
#endif


///
/// Presents one Today list vertically while sharing its cards with the Week Board
///
/// @section    Purpose
///     Provide focused-list capture and card actions against the shared Board snapshot
///
struct TodayListDetailView: View
{
    @State var swipeNavigation = ListSwipeNavigation()
    @AppStorage(DayAddButtonStyle.key) private var addButtonStyle = DayAddButtonStyle.raised.rawValue

    @State private var completing = Set<Int>()
    @Environment(\.accessibilityReduceMotion) private var reduceSummaryMotion
    @State private var timeOrderNoticeID: UUID?
    @State private var pendingDayReschedule: DayDropReschedule?
    @State private var showsDayPlan = false
    @State private var daySummaryScrollID = 0
    @State private var canDismissPartiallyVisibleSummary = false
    @State private var daySummaryHeight: CGFloat = 0
    @State private var isDaySummaryDismissalPending: Bool?

    ///
    /// @fcn        TodayListDetailView.shouldDismissDaySummary
    /// @brief      Check whether TodayListDetailView should dismiss day summary
    /// @details    Evaluates `isDaySummaryDismissalPending ?? autoDismissesDaySummary`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var shouldDismissDaySummary: Bool
    {
        isDaySummaryDismissalPending ?? autoDismissesDaySummary
    }
    @State private var isDayVisible = false
    @State private var showsDayHistory = false
    @State private var isDayKeyboardVisible = false
    var autoDismissesDaySummary = false

    @State private var keyboardDetailPath: [KanbanCard] = []            /* Keyboard detail path     */

    #if DEBUG
    @Environment(\.testPinnedCardID) private var testPinnedCardID

    ///
    /// @fcn        TodayListDetailView.seedDetailForTesting(_:)
    /// @brief      Seed the real List destination before hosting, without synthesizing a touch
    /// @details    Uses `State`
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Void) No return value
    ///
    mutating func seedDetailForTesting(_ card: KanbanCard)
    {
        _keyboardDetailPath = State(initialValue: [card])
    }
    #endif

    @State private var confirmsCheckmarkReset           = false         /* Confirms checkmark reset */

    @State private var checkmarkReset:     ListCheckmarkReset?                          /* Checkmark reset          */
    @Environment(\.cardMovementSource) private var dayMovementSource                    /* Day movement source      */
    @Environment(\.planningCalendarAccess) private var planningCalendarAccess           /* Planning calendar access */
    @Environment(\.planningHomeExit) private var planningHomeExit                       /* Planning home exit       */
    @State private var openedCornerList: WorkspaceListReference?
    var onQuickNavigate: ((WorkspaceListReference) -> Void)? = nil
    @State private var showsQuickNavigationHelp = false
    @StateObject private var brewFilters = LibrarySavedFilterState()
    @State private var brewCategoryID: String?

    ///
    /// @fcn        TodayListDetailView.isBrewList
    /// @brief      Check whether TodayListDetailView is brew list
    /// @details    Uses `planningCalendarAccess?.library.contains`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isBrewList: Bool
    {
        representedDate == nil && focusedList?.title == BrewSpace.title
            && planningCalendarAccess?.library.contains { $0.id == dayMovementSource && $0.isBrew } == true
    }

    ///
    /// @fcn        TodayListDetailView.brewFilterName
    /// @brief      Resolve brew filter name for TodayListDetailView
    /// @details    Requires `isBrewList` before continuing
    ///
    /// @return     (String?) brew filter name when available
    ///
    private var brewFilterName: String?
    {
        guard isBrewList else { return nil }
        return brewFilters.selected?.name ?? labelLibrary.brewCategories.first { $0.id == brewCategoryID }?.name
    }

    ///
    /// @fcn        TodayListDetailView.clearBrewFilter
    /// @brief      Clear brew filter
    /// @details    Sets `brewFilters.selectedID` and `brewCategoryID` before returning
    ///
    /// @return     (Void) No return value
    ///
    private func clearBrewFilter()
    {
        brewFilters.selectedID = nil
        brewCategoryID = nil
    }


    ///
    /// @fcn        TodayListDetailView.canQuickNavigate
    /// @brief      Avoid navigating away from an inline draft, detail editor, or active reorder
    ///             gesture
    /// @details    Uses `inlineCaptureDraft.title.trimmingCharacters`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var canQuickNavigate: Bool
    {
        editMode != .active && keyboardDetailPath.isEmpty
            && inlineCaptureDraft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    ///
    /// @fcn        TodayListDetailView.quickDestination(forward:)
    /// @brief      Resolve quick navigation against the current canonical owner snapshot
    /// @details    Uses `dayMovementSource.map` and `QuickListNavigation.neighbor`
    ///
    /// @param[in]  forward  Forward (Bool)
    ///
    /// @return     (WorkspaceListReference?) quick destination when available
    ///
    private func quickDestination(forward: Bool) -> WorkspaceListReference?
    {
        guard canQuickNavigate, let access = planningCalendarAccess else { return nil }
        let reference = dayMovementSource.map {
            WorkspaceListReference(ownerID: $0, listID: listID)
        }
        return QuickListNavigation.neighbor(from: reference, isDay: representedDate != nil,
            forward: forward, access: access)
    }


    ///
    /// @fcn        TodayListDetailView.openQuickDestination(_:)
    /// @brief      Navigate within a shared session, or begin one from a standalone Day/List
    /// @details    Uses `swipeNavigation.perform`
    ///
    /// @param[in]  reference  Reference (WorkspaceListReference)
    ///
    /// @return     (Void) No return value
    ///
    private func openQuickDestination(_ reference: WorkspaceListReference)
    {
        swipeNavigation.perform { presentQuickDestination(reference) }
    }


    ///
    /// @fcn        TodayListDetailView.presentQuickDestination(_:)
    /// @brief      Present quick destination
    /// @details    Sets `openedCornerList` before returning
    ///
    /// @param[in]  reference  Reference (WorkspaceListReference)
    ///
    /// @return     (Void) No return value
    ///
    private func presentQuickDestination(_ reference: WorkspaceListReference)
    {
        if let onQuickNavigate { onQuickNavigate(reference) }
        else { openedCornerList = reference }
    }


    ///
    /// @fcn        TodayListDetailView.quickLeadingAction
    /// @brief      Keep Back on Days and ordinary Lists; the three linked Lists use their previous
    ///             stop
    /// @details    Requires a value from `quickDestination(forward: false)` before continuing
    ///
    /// @return     ((() -> Void)?) quick leading action when available
    ///
    private var quickLeadingAction: (() -> Void)?
    {
        let reference = dayMovementSource.map {
            WorkspaceListReference(ownerID: $0, listID: listID)
        }
        guard representedDate == nil,
              QuickListNavigation.index(of: reference,
                in: planningCalendarAccess?.library ?? []) != nil
        else { return onClose }
        guard let destination = quickDestination(forward: false) else { return nil }
        return { openQuickDestination(destination) }
    }

    ///
    /// @fcn        TodayListDetailView.quickLabel(forward:)
    /// @brief      Describe the actual destination for VoiceOver
    /// @details    Uses `planningCalendarAccess?.library.first`
    ///
    /// @param[in]  forward  Forward (Bool)
    ///
    /// @return     (String) quick label
    ///
    private func quickLabel(forward: Bool) -> String
    {
        guard let destination = quickDestination(forward: forward) else { return "Back" }
        let title = planningCalendarAccess?.library.first { $0.id == destination.ownerID }?.title
            ?? "today's Day view"
        return "Open " + title
    }


    @State private var showsDaySearch                 = false                           /* Day Search visibility    */
    @State private var guidanceInteractionRequest = 0
    @State private var guidanceToggleRequest          = 0                               /* Guidance toggle request  */
    @State private var showsDaySelector               = false                           /* Day Selector visibility  */
    @State private var showsWeekSelector = false
    var onSelectDay:                ((Date) -> Void)? = nil                             /* Select day callback      */

    var onOpenSelectedWeek: ((PlanningDaySelection) -> Void)? = nil     /* Switch to the selected date’s Week */

    @State private var focusedViewportMemory: BoardViewportMemory?      /* Focused viewport memory */
    @State private var isGuidanceVisible = false                       /* Actual guide visibility */
    @State private var guidanceFooterVisible: Bool?                     /* Guidance footer visible */
    @State private var selectedDay: PlanningDaySelection?               /* Selected day            */


    @Binding var lists: [KanbanList]    /* Shared local Board snapshot */
    /// Archived lists and cards retained to reserve identities during creation
    let reservedLists:         [KanbanList]     /* Retained lists whose card identities remain unavailable for reuse */
    @Binding var labelLibrary: LabelLibrary     /* Shared reusable label library                                     */
    @Binding var savedCardIDs: Set<Int>         /* Device-local saved cards                                          */

    let listID:            Int                  /* Focused list identity                    */
    let currentUserName:   String               /* Current activity author                  */
    let onClose:           ()    -> Void        /* Return to Today                          */
    let onOpenWeek:        ()    -> Void        /* Open this list in the Week workspace     */
    let onPermanentDelete: (Int) -> Bool        /* Parent's save-first Week deletion result */

    /// Checked archive operation supplied by the canonical Week or personal owner
    var onArchiveCard: ((Int) -> Bool)? = nil

    var onRestoreDeletedCard: (([KanbanList], Set<Int>) -> Bool)? = nil

    @Environment(\.layoutDirection) private var headerLayoutDirection                   /* Header layout direction             */
    @AppStorage(BoardAppearance.weekStorageKey) private var weekAppearanceData =        /* Week appearance data                */
        Data()
    var boardAppearance:        BoardAppearance?                               =        /* Board appearance                    */
        nil
    var returnDestinationTitle: String                                         =        /* Return destination title            */
        "Today"
    var boardViewActionTitle:   String                                         =        /* Board view action title             */
        "Switch to Week View"
    var focusesFirstUncheckedTask                                              =        /* Focuses first unchecked task        */
        false
    var representedDate: Date?                                                 =        /* Represented date                    */
        nil
    @State private var didApplyInitialTaskFocus                                =        /* Apply Initial Task Focus completion */
        false


    ///
    /// @fcn        TodayListDetailView.effectiveBoardAppearance
    /// @brief      Resolve effective board appearance for TodayListDetailView
    /// @details    Uses `planningCalendarAccess?.document.weeks.first`,
    ///             `planningCalendarAccess?.library.first` and `BoardAppearance.decodeWeek`
    ///
    /// @return     (BoardAppearance) effective board appearance
    ///
    private var effectiveBoardAppearance: BoardAppearance       /* Resolved Board appearance */
    {
        if let boardAppearance
        {
            return boardAppearance
        }

        if let dayMovementSource
        {
            let owner =                                         /* Owning collection or Week */
            planningCalendarAccess?.document.weeks.first
            {
                $0.id == dayMovementSource
            }?.collection
            ?? planningCalendarAccess?.library.first
            {
                $0.id == dayMovementSource
            }

            return owner?.boardAppearance ?? BoardAppearance()
        }

        return (try? BoardAppearance.decodeWeek(weekAppearanceData)) ?? BoardAppearance()
    }

    @State private var isEditingList                   = false                          /* Editing List state                                */
    @State private var isEditingAppearance             = false                          /* Editing Appearance state                          */
    @State private var newItemPresentation: ItemPresentation?
    @State private var showsNewCard                    = false                          /* New Card visibility                               */
    @State private var inlineCaptureDraft              = InlineListCaptureDraft()       /* Inline capture draft                              */
    @State private var editMode:     EditMode          = .inactive                      /* Whether Today rows expose native reorder controls */
    @State private var cardDragToken                   = UUID().uuidString              /* Card drag token                                   */
    @State private var cardFrames:       [Int: CGRect] = [:]                            /* Card frames                                       */
    @State private var dayBottomSafeInset: CGFloat = 0
    @State private var cardViewport:     CGRect        = .zero                          /* Card viewport                                     */

    @State private var completionSuggestion: CompletionReflectionRequest?
    @State private var pastDayCompletion: PastDayCompletionRequest?
    @State private var rowSwipeTapGuard = FocusSwipeTapGuard()
    @State private var swipeUndo = ListSwipeUndo()
    @GestureState private var swipeOffset: (id: Int, x: CGFloat)?
    @State private var slidingOutCardID: Int?

    @State private var draggedCardID:    Int?                   /* Dragged card ID    */
    @State private var cardDragLocation: CGPoint?               /* Card drag location */
    @Environment(\.scenePhase) private var scenePhase           /* Scene phase        */

    ///
    /// @fcn        TodayListDetailView.cardDropTarget
    /// @brief      Resolve card drop target for TodayListDetailView
    /// @details    Uses `BoardCardMovement.target`
    ///
    /// @return     (BoardCardDropTarget?) card drop target when available
    ///
    private var cardDropTarget: BoardCardDropTarget?    /* Card drop target */
    {
        guard let cardID = draggedCardID, let point = cardDragLocation, let focusedList else
        {
            return nil
        }

        return BoardCardMovement.target(
            for: cardID, at: point, viewport: cardViewport,
            lists: [focusedList], listFrames: [listID: cardViewport], cardFrames: cardFrames
        )
    }


    ///
    /// @fcn        TodayListDetailView.cardDropSurface
    /// @brief      Present card drop surface in TodayListDetailView
    /// @details    Composes `BoardCardDropSurface` for TodayListDetailView
    ///
    /// @return     (some View) card drop surface view
    ///
    private var cardDropSurface: some View      /* Card drop surface */
    {
        BoardCardDropSurface(
            token: cardDragToken, isEnabled: editMode != .active,
            onChanged:
            {
                cardDragLocation = $0
            },
            onDrop:
            {
                point in
                finishCardDrag(at: point)
            }
        )
    }


    ///
    /// @fcn        TodayListDetailView.insertionMarker(before:)
    /// @brief      Render the current drag insertion position
    /// @details    Shows a decorative accent line only for the matching before-card target and
    ///             excludes it from interaction and accessibility
    ///
    /// @param[in]  cardID  Numeric card identity within its owner
    ///
    /// @return     (some View) the current drag insertion position
    ///
    private func insertionMarker(before cardID: Int?) -> some View
    {
        Group
        {
            if let target = cardDropTarget, target.beforeCardID == cardID
            {
                RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor)
                .frame(height: 4)
                .padding(.horizontal, 8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }


    ///
    /// @fcn        TodayListDetailView.clearCardDrag
    /// @brief      Clear the active card drag identity and location
    /// @details    Resets both drag fields so subsequent gestures begin without a stale source or
    ///             pointer position
    ///
    /// @return     (Void) no return value
    ///
    private func clearCardDrag()
    {
        draggedCardID = nil
        cardDragLocation = nil
    }


    ///
    /// @fcn        TodayListDetailView.cardDragSource(for:)
    /// @brief      Attach normal press-and-hold dragging to a card
    /// @details    Installs the drag source outside Edit mode and scopes begin, move, and end
    ///             callbacks to the active card identity
    ///
    /// @param[in]  cardID  Numeric card identity within its owner
    ///
    /// @return     (some View) attach normal press-and-hold dragging to a card
    ///
    private func cardDragSource(for cardID: Int) -> some View
    {
        Group
        {
            if editMode != .active
            {
                BoardCardDragSource(
                    token: cardDragToken,
                    onBegan:
                    {
                        point in
                        guard draggedCardID == nil else
                        {
                            return
                        }

                        rowSwipeTapGuard.recordSwipe()
                        draggedCardID = cardID
                        cardDragLocation = point
                    },
                    onChanged:
                    {
                        point in
                        if draggedCardID == cardID
                        {
                            cardDragLocation = point
                        }
                    },
                    onEnded:
                    {
                        if draggedCardID == cardID
                        {
                            rowSwipeTapGuard.recordSwipe()
                            clearCardDrag()
                        }
                    }
                )
            }
        }
    }


    ///
    /// @fcn        TodayListDetailView.finishCardDrag(at:)
    /// @brief      Resolve and apply the final card-drop location
    /// @details    Always clears drag state, rejects missing sources or targets, and reports
    ///             movement errors instead of claiming success
    ///
    /// @param[in]  point  Touch or drop location in the operation's coordinate space
    ///
    /// @return     (Bool) true when the resolved card drop changes the canonical list order; false
    ///             otherwise
    ///
    private func finishCardDrag(at point: CGPoint) -> Bool
    {
        defer
        {
            clearCardDrag()
        }

        guard let cardID = draggedCardID, let focusedList else
        {
            return false
        }

        guard
        let target = BoardCardMovement.target(
            for: cardID, at: point, viewport: cardViewport,
            lists: [focusedList], listFrames: [listID: cardViewport], cardFrames: cardFrames
        )
        else
        {
            return false
        }

        do
        {
            var proposedLists = lists
            let moved = try BoardCardMovement.move(cardID, to: listID, before: target.beforeCardID, in: &proposedLists)
            guard moved, let index = proposedLists.firstIndex(where: { $0.id == listID }) else { return false }
            guard let resolved = resolveDayDrop(proposedLists[index].cards, movedCardID: cardID)
            else { return false }
            proposedLists[index].cards = resolved
            lists = proposedLists
            return true
        }
        catch
        {
            DatabaseActivity.shared.report(
                """
                Could not move this card: \(error.localizedDescription) Its content has been \
                retained
                """
                )
            return false
        }
    }


    @Environment(\.movedItemReveal) private var movedItem
    @State private var highlightedMove: Int?

    ///
    /// @fcn        TodayListDetailView.movedRow(in:)
    /// @brief      Resolve moved row for TodayListDetailView
    /// @details    Uses `list.cards.contains`
    ///
    /// @param[in]  list  List containing the affected items
    ///
    /// @return     (Int?) moved row when available
    ///
    private func movedRow(in list: KanbanList) -> Int?
    {
        guard let movedItem, movedItem.ownerID == dayMovementSource,
              movedItem.listID == nil || movedItem.listID == list.id,
              list.cards.contains(where: movedItem.matches) else { return nil }
        return movedItem.cardID
    }


    ///
    /// @fcn        TodayListDetailView.displayRows(_:hidingCompleted:reveal:)
    /// @brief      Resolve display rows for TodayListDetailView
    /// @details    Uses `DaySections.reveal`, `retained.insert` and `DaySections.visible`
    ///
    /// @param[in]  cards            Cards ([KanbanCard])
    /// @param[in]  hidingCompleted  Hiding completed (Bool)
    /// @param[in]  reveal           Reveal (Int?)
    ///
    /// @return     ([KanbanCard]) display rows
    ///
    private func displayRows(_ cards: [KanbanCard], hidingCompleted: Bool, reveal: Int?) -> [KanbanCard]
    {
        var visible = cards
        var retained = completing
        if let reveal
        {
            // Reveal locally without changing saved section or completion preferences.
            DaySections.reveal(reveal, in: &visible)
            retained.insert(reveal)
        }
        return DaySections.visible(visible, hidingCompleted: hidingCompleted, retaining: retained)
    }


    ///
    /// @fcn        TodayListDetailView.focusedList
    /// @brief      Resolve the focused Today list in the shared active snapshot
    /// @details    Finds the first list matching listID without selecting a fallback
    ///
    /// @return     (KanbanList?) current list value, or nil after removal/archive
    ///
    /// @post       Selection and shared Board data remain unchanged
    ///
    private var focusedList: KanbanList?        /* Focused list                                        */
    {                                           /* Current list resolved for the focused Board surface */
        lists.first
        {
            $0.id == listID
        }
    }

    ///
    /// @fcn        TodayListDetailView.openDetail(_:)
    /// @brief      Open detail for TodayListDetailView
    /// @details    Requires `rowSwipeTapGuard.allowsTap(), draggedCardID == nil, slidingOutCardID
    ///             == nil` before continuing
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Void) No return value
    ///
    private func openDetail(_ card: KanbanCard)
    {
        guard rowSwipeTapGuard.allowsTap(), draggedCardID == nil, slidingOutCardID == nil else { return }
        swipeNavigation.perform { keyboardDetailPath.append(card) }
    }


    ///
    /// @fcn        TodayListDetailView.usesCompactCards(_:)
    /// @brief      Resolve whether a card uses a compact preview
    /// @details    Combines board, list, and card appearance through the shared detail-resolution
    ///             rules
    ///
    /// @param[in]  card  Card or note being inspected or changed
    ///
    /// @return     (Bool) true when effective card, list, and board appearance resolves to compact
    ///             detail
    ///
    private func usesCompactCards(_ card: KanbanCard) -> Bool
    {
        effectiveBoardAppearance.resolvedCardDetail(card: card.appearance, list: focusedList?.appearance) == .compact
    }


    ///
    /// @fcn        TodayListDetailView.cardPreviewHeight(_:)
    /// @brief      Choose the compact or standard preview height
    /// @details    Returns the compact row height when inherited appearance selects compact detail;
    ///             otherwise uses the standard minimum
    ///
    /// @param[in]  card  Card or note being inspected or changed
    ///
    /// @return     (CGFloat) sixty-four points for a compact card or the standard minimum height
    ///             otherwise
    ///
    private func cardPreviewHeight(_ card: KanbanCard) -> CGFloat
    {
        usesCompactCards(card) ? 64 : BoardPresentation.standard.minimumCardHeight - (representedDate != nil ? 8 : 0)
    }


    ///
    /// @fcn        TodayListDetailView.cardPreview(_:hidingCompleted:)
    /// @brief      Build a preview appropriate to the list's display mode
    /// @details    Uses a note row for note-list mode or a styled card preview with the existing
    ///             edit, completion, archive, and delete callbacks
    ///
    /// @param[in]  card             Card or note being inspected or changed
    /// @param[in]  hidingCompleted  Hiding completed (Bool)
    ///
    /// @return     (some View) a preview appropriate to the list's display mode
    ///
    @ViewBuilder
    private func cardPreview(_ card: KanbanCard, hidingCompleted: Bool) -> some View
    {
        if focusedList?.singleListViewMode == .noteList
        {
            SingleListNoteRow(
                card: card, onToggle:
                {
                    if hidingCompleted && !card.isTitleChecked {
                        holdCompletionRow(card.id, in: $completing, reduceMotion: reduceSummaryMotion)
                    }
                    toggleCard(card.id)
                },
                onArchive:
                {
                    archiveCard(card.id)
                }, onDelete:
                {
                    _ = deleteCard(card.id)
                }, onUpdateCard: updateCard)
        }
        else
        {
            KanbanCardView(
                card: card,
                height: cardPreviewHeight(card),
                displaySettings: BoardDisplaySettings(),
                cardBackground: effectiveBoardAppearance.cardBackground,
                compactCards: usesCompactCards(card),
                titleColor: effectiveBoardAppearance.resolvedTitleColor(
                    card: card.appearance, list: focusedList?.appearance),
                supportingTextColor: effectiveBoardAppearance.resolvedTextColor(
                    card: card.appearance, list: focusedList?.appearance),
                labelsInFooter: representedDate != nil,
                listedOnDate: representedDate,
                labelLibrary: labelLibrary,
                onUpdateCard: updateCard,
                onDeleteCard:
                {
                    deleteCard(card.id)
                },
                onArchiveCard:
                {
                    archiveCard(card.id)
                }
            )
            {
                if hidingCompleted && !card.isTitleChecked {
                    holdCompletionRow(card.id, in: $completing, reduceMotion: reduceSummaryMotion)
                }
                toggleCard(card.id)
            }
        }
    }


    ///
    /// @fcn        TodayListDetailView.personalListBackground
    /// @brief      Resolve personal list background for TodayListDetailView
    /// @details    Uses `CollectionBackground.isAllowed`,
    ///             `planningCalendarAccess?.document.weeks.map` and
    ///             `CollectionBackground.defaultListBackground`
    ///
    /// @return     (CollectionBackground?) personal list background when available
    ///
    private var personalListBackground: CollectionBackground?           /* Personal list background */
    {
        guard representedDate == nil,
        CollectionBackground.isAllowed(
            collectionID: dayMovementSource,
            datedWeekIDs: Set(planningCalendarAccess?.document.weeks.map(\.id) ?? []), isDatedView: false)
        else
        {
            return nil
        }

        return CollectionBackground.defaultListBackground(
            for: focusedList?.title ?? "", overriding: effectiveBoardAppearance.collectionBackground)
    }


    ///
    /// @fcn        TodayListDetailView.headerColor
    /// @brief      Resolve header color for TodayListDetailView
    /// @details    Uses `effectiveBoardAppearance.resolved` and `DefaultListTutorial.defaultBanner`
    ///
    /// @return     (Color) header color
    ///
    private var headerColor: Color      /* Header color */
    {
        let chosen   =                                                                  /* Explicit user selection            */
            effectiveBoardAppearance.resolved(focusedList?.appearance).background
        let fallback =                                                                  /* Value used when no override exists */
            representedDate == nil ? DefaultListTutorial.defaultBanner(for: focusedList?.title ?? "") : nil

        return (chosen ?? fallback)?.darkHeaderColor
        ?? Color(red: 109.0 / 255, green: 139.0 / 255, blue: 152.0 / 255)       // Muted blue (#6D8B98)
    }




    ///
    /// @fcn        TodayListDetailView.sessionGuidance(for:)
    /// @brief      Build the visit-scoped information card
    /// @details    Shares guidance state and header toggles across empty and populated list layouts
    ///
    /// @param[in]  focusedList  Current list supplying content and appearance
    ///
    /// @return     (some View) session-scoped list content
    ///
    private func sessionGuidance(for focusedList: KanbanList) -> some View
    {
        SessionListGuidance(
            list: focusedList, labels: labelLibrary, toggleRequest: guidanceToggleRequest,
            onPresentationChange:
            {
                guidanceFooterVisible = $0
            },
            onVisibilityChange:
            {
                isGuidanceVisible = $0
            }, interactionRequest: guidanceInteractionRequest
        )
    }


    ///
    /// @fcn        TodayListDetailView.inlineCapture(for:)
    /// @brief      Build the list capture controls
    /// @details    Reveals capture with the guide on an empty List and keeps it available on
    ///             retraction
    ///
    /// @param[in]  focusedList  Current list supplying content and appearance
    ///
    /// @return     (some View) session-scoped list content
    ///
    private func inlineCapture(for focusedList: KanbanList) -> some View
    {
        InlineListCapture(
            list: focusedList, draft: $inlineCaptureDraft,
            textColor: effectiveBoardAppearance.resolvedAddItemTextColor(
                list: focusedList.appearance, title: focusedList.title)?.color ?? .primary,
            isPresented: guidanceFooterVisible
            ?? (!focusedList.cards.isEmpty
                || DefaultListTutorial.guidance(for: focusedList.title) == nil),
            onCreate: addCard,
            onOpenComposer:
            {
                newItemPresentation = nil
                showsNewCard = true
            },
            docksAddButton: representedDate != nil,
            keepsFocusAfterSubmit: representedDate == nil,
            onChoosePresentation:
            {
                presentation in
                newItemPresentation = presentation
                showsNewCard = true
            }
        )

        .padding(12)
        .background
        {
            cardDropSurface
        }
        .overlay(alignment: .top)
        {
            insertionMarker(before: nil)
        }
    }


    ///
    /// @fcn        TodayListDetailView.body
    /// @brief      Present today's selected list vertically with shared Week card actions
    /// @details    Reuses compact card rows and detail navigation, displays dividers without detail
    ///             links, and offers inline card capture. Missing lists show an unavailable state
    ///
    /// @return     (some View) focused-list navigation stack with activity feedback
    ///
    /// @pre        lists is the writable active Week partition; reservedLists retains archived ID
    ///             reservations
    /// @post       Card edits mutate the shared binding for caller-owned persistence; label changes
    ///             save locally. Toolbar actions delegate Today/Week routing to supplied callbacks
    ///
    var body: some View         /* Today List Detail layout */
    {
        Group
        {
            if let selectedDay
            {
                PlanningSelectedDayView(
                    selection: selectedDay, currentUserName: currentUserName,
                    returnDestinationTitle: returnDestinationTitle, onClose: onClose,
                    onSelectDay: selectDay, onOpenSelectedWeek: onOpenSelectedWeek
                )
                .id(selectedDay.date)
            }
            else
            {
                let key = CompletedCardDisplay.workspaceKey(owner: dayMovementSource, listID: listID,
                    day: representedDate.map { PlanningDate.key($0, calendar: planningCalendarAccess?.document.calendar ?? .current) })
                CompletionFilterScope(key: key, lists: { focusedList.map { [$0] } ?? [] })
                { hidden in
                    dayContent(hidesCompletedCards: hidden)
                }
            }
        }
        .completionReflectionSuggestion(request: $completionSuggestion, lists: $lists)
        .modifier(DayDropPresentation(pending: $pendingDayReschedule, lists: $lists,
            representedDay: representedDate, displayedListID: listID))
        .sheet(isPresented: $showsDayPlan)
        {
            if let day = representedDate
            {
                TodayPlanView(date: day, calendar: planningCalendarAccess?.document.calendar ?? .current)
            }
        }
        .sheet(isPresented: $showsDayHistory)
        {
            if let owner = representedDate.flatMap({ planningCalendarAccess?.document.week(for: $0)?.id })
                ?? dayMovementSource
            {
                DayListHistorySheet(
                    ownerID: owner,
                    dayKey: representedDate.map { PlanningDate.key($0) },
                    title: focusedList?.title ?? "List", listID: listID,
                    onRestore: representedDate == nil ? nil : restoreDayHistory)
            }
            else
            {
                ContentUnavailableView("History unavailable", systemImage: "clock.arrow.circlepath")
            }
        }
        .sheet(isPresented: $showsWeekSelector)
        {
            if let date = representedDate, let access = planningCalendarAccess
            {
                PlanningWeekSelector(
                    initialDate: date,
                    document: access.document,
                    selectedWeekKey: PlanningDate.weekKey(date, calendar: access.document.calendar),
                    sources: access.searchableItems,
                    opensDay: true
                )
                {
                    _, date in

                    showsWeekSelector = false
                    selectDay(date)
                }
            }
        }
        .sheet(isPresented: $showsDaySelector)
        {
            PlanningDaySelector(initialDate: representedDate ?? .now)
            {
                date in

                showsDaySelector = false

                selectDay(date)
            }
            .environment(\.calendar, planningCalendarAccess?.document.calendar ?? .current)
        }
    }


    ///
    /// @fcn        TodayListDetailView.selectDay(_:)
    /// @brief      Open the requested day through the available navigation path
    /// @details    Prefers the injected day-selection callback; otherwise resolves a
    ///             calendar-backed selection and leaves state unchanged if unavailable
    ///
    /// @param[in]  date  Represented date for the operation
    ///
    /// @return     (Void) no return value
    ///
    private func selectDay(_ date: Date)
    {
        if let onSelectDay
        {
            onSelectDay(date);
            return
        }

        guard let access = planningCalendarAccess,
        let selection = PlanningDaySelection.resolve(date, document: access.document)
        else
        {
            return
        }

        selectedDay = selection
    }


    ///
    /// @fcn        TodayListDetailView.keyboardNavigation(for:)
    /// @brief      Build previous and next card navigation actions
    /// @details    Enables actions only for existing neighbors and resolves each neighbor again
    ///             when invoked to avoid using a stale ordering
    ///
    /// @param[in]  card  Card or note being inspected or changed
    ///
    /// @return     (CardKeyboardNavigation) previous and next actions that resolve current
    ///             neighboring cards when invoked
    ///
    private func keyboardNavigation(for card: KanbanCard) -> CardKeyboardNavigation
    {
        let neighbors = CardKeyboardNeighbors.resolve(card, in: lists)          /* Adjacent items or Lists */

        return CardKeyboardNavigation(
            back:
            {
                if !keyboardDetailPath.isEmpty
                {
                    keyboardDetailPath.removeLast()
                }
            },
            previous: neighbors.previous == nil
            ? nil
            :
            {
                if let target = CardKeyboardNeighbors.resolve(card, in: lists).previous
                {
                    keyboardDetailPath = [target]
                }
            },
            next: neighbors.next == nil
            ? nil
            :
            {
                if let target = CardKeyboardNeighbors.resolve(card, in: lists).next
                {
                    keyboardDetailPath = [target]
                }
            })
    }


    ///
    /// @fcn        TodayListDetailView.dismissDaySummary(allowingPartialVisibility:)
    /// @brief      Request the shared slide-out animation for the Day summary
    /// @details    Cancels idle dismissal and advances the scroll request with the requested
    ///             visibility policy
    ///
    /// @param[in]  allowingPartialVisibility  Allowing partial visibility supplied to this
    ///                                        operation
    ///
    /// @return     (Void) no return value
    ///
    private func dismissDaySummary(allowingPartialVisibility: Bool = false)
    {
        isDaySummaryDismissalPending = false
        canDismissPartiallyVisibleSummary = allowingPartialVisibility
        daySummaryScrollID += 1
    }


    ///
    /// Day footer bounds for TodayListDetailView
    ///
    /// @section    Purpose
    ///     Propagate the Day footer anchor for positioning the floating creation control
    ///
    private struct DayFooterBounds: PreferenceKey
    {
        ///
        /// @fcn        TodayListDetailView.DayFooterBounds.defaultValue
        /// @brief      Resolve default value for DayFooterBounds
        /// @details    Returns `nil`
        ///
        /// @return     (Anchor<CGRect>?) default value when available
        ///
        static var defaultValue: Anchor<CGRect>? { nil }

        ///
        /// @fcn        TodayListDetailView.DayFooterBounds.reduce(value:nextValue:)
        /// @brief      Keep the latest available Day footer anchor
        /// @details    Retains the next non-nil anchor or preserves the current preference value
        ///
        /// @param[in,out] value      Value inspected, merged, or formatted
        /// @param[in]     nextValue  Next value supplied to this operation
        ///
        /// @return     (Void) no return value
        ///
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?)
        {
            value = nextValue() ?? value
        }
    }

    ///
    /// @fcn        TodayListDetailView.dayFooterHeight
    /// @brief      Resolve day footer height for TodayListDetailView
    /// @details    Returns `4 + dayBottomSafeInset`
    ///
    /// @return     (CGFloat) day footer height
    ///
    private var dayFooterHeight: CGFloat { 4 + dayBottomSafeInset }


    ///
    /// @fcn        TodayListDetailView.dayBackdrop
    /// @brief      Present day backdrop in TodayListDetailView
    /// @details    Composes `ZStack`, `CollectionBackgroundSurface` and `Color` for
    ///             TodayListDetailView
    ///
    /// @return     (some View) day backdrop view
    ///
    private var dayBackdrop: some View
    {
    // Keep decorative scheduling-list chrome at the screen bottom while the
    // foreground List continues to avoid the keyboard for inline capture
    ZStack
    {
        if let personalListBackground
        {
            CollectionBackgroundSurface(background: personalListBackground).ignoresSafeArea()
        }
        else
        {
            Color(.systemGray6).ignoresSafeArea()
        }
        if let surface = focusedList?.appearance?.studioSurface ?? effectiveBoardAppearance.studioSurface
        {
            StudioSurfaceView(surface: surface).ignoresSafeArea()
        }


        if representedDate == nil
        {
            Rectangle()
                .fill(Color(red: 0.82, green: 0.68, blue: 0.40))
                .frame(height: 4)
                .background
                {
                    headerColor.ignoresSafeArea(edges: .bottom)
                }
                .shadow(color: Color(red: 0.72, green: 0.56, blue: 0.30).opacity(0.4), radius: 5, y: 3)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
    .ignoresSafeArea(
        .keyboard,
        edges: representedDate == nil
            && DefaultListTutorial.guidance(for: focusedList?.title ?? "") != nil
            ? .bottom : [])
    }


    ///
    /// @fcn        TodayListDetailView.dayAddButtonOverlay(anchor:focusedList:)
    /// @brief      Keep Day creation within reach while respecting the footer, keyboard, and edit
    ///             mode
    /// @details    Includes “New Card” and “New Note” in the rendered content
    ///
    /// @param[in]  anchor       Optional inline Add-button anchor
    /// @param[in]  focusedList  List receiving the new Day item
    ///
    /// @return     (some View) View containing the requested workspace controls
    ///
    private func dayAddButtonOverlay(anchor: Anchor<CGRect>?, focusedList: KanbanList) -> some View
    {
        GeometryReader
        {
            viewport in
            if representedDate != nil, !isDayKeyboardVisible, editMode != .active
            {
                let rowButton = anchor.map { viewport[$0] }
                let dockY = max(24, viewport.size.height - dayFooterHeight - 24)
                let buttonY = min(rowButton?.midY ?? dockY, dockY)
                let isDocked = rowButton == nil || (rowButton?.midY ?? 0) > dockY
                Button
                {
                    newItemPresentation = nil
                    showsNewCard = true
                }
                label:
                {
                    DayAddButtonArtwork(style: DayAddButtonStyle.resolved(addButtonStyle),
                        isFloating: isDocked, itemTitle: focusedList.newItemPresentation.title)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    """
                    Add \(focusedList.newItemPresentation.title.lowercased()) to \
                    \(focusedList.title)
                    """
                )
                .accessibilityHint("Opens the full editor with your entered title")
                .accessibilityIdentifier("list.inlineCapture.add")
                .contextMenu
                {
                    Button("New Card", systemImage: "rectangle")
                    {
                        newItemPresentation = .card
                        showsNewCard = true
                    }
                    Button("New Note", systemImage: "note.text")
                    {
                        newItemPresentation = .note
                        showsNewCard = true
                    }
                }
                .animation(.easeInOut(duration: reduceSummaryMotion ? 0 : 0.2), value: isDocked)
                .position(x: {
                    let style = DayAddButtonStyle.resolved(addButtonStyle)
                    let half = style.width(floating: isDocked) / 2
                    if isDocked && style == .makeRoom { return viewport.size.width - half }
                    return min(max(half + 12, rowButton?.midX ?? viewport.size.width - half - 12),
                        viewport.size.width - half - 12)
                }(), y: buttonY)
            }
        }
    }


    ///
    /// @fcn        TodayListDetailView.dayContent(hidesCompletedCards:)
    /// @brief      Present day content in TodayListDetailView
    /// @details    Includes “Show all in Up for Brew”, “Scheduled cards stay in time order” and
    ///             “Past day” in the rendered content
    ///
    /// @param[in]  hidesCompletedCards  Hides completed cards (Bool)
    ///
    /// @return     (some View) day content view
    ///
    private func dayContent(hidesCompletedCards: Bool) -> some View                   /* Day content                                           */
    {                                                   /* Focused-list Board surface and card-detail navigation */
        // Native navigation must see its path update synchronously. Row actions finish
        // swipe cleanup before requesting the push, rather than delaying this binding
        NavigationStack(path: $keyboardDetailPath)
        {
            ZStack
            {
                if let focusedList
                {                       /* Selected list available for rendering */
                    ScrollViewReader
                    {
                        scrollProxy in
                        let filterName = brewFilterName
                        let matches = filterName == nil ? focusedList.cards : labelLibrary.brewMatches(
                            focusedList.cards, categoryID: brewCategoryID, saved: brewFilters.selected)
                        let reveal = movedRow(in: focusedList)
                        let rows = displayRows(matches, hidingCompleted: hidesCompletedCards, reveal: reveal)
                        let cards = List        /* Scrollable rows beneath the guidance */
                        {
                            if let day = representedDate
                            {
                                DayScheduleOverview(
                                    cards: focusedList.cards, labels: labelLibrary, day: day,
                                    calendar: planningCalendarAccess?.document.calendar ?? .current,
                                    onDismissSummary: { dismissDaySummary(allowingPartialVisibility: true) },
                                    onOpenPlan: { showsDayPlan = true }
                                )
                                .padding(EdgeInsets(top: 8, leading: 12, bottom: 12, trailing: 12))
                                .onGeometryChange(for: CGFloat.self)
                                {
                                    $0.size.height
                                }
                                action:
                                {
                                    daySummaryHeight = $0
                                }
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .id("day.scheduleOverview")
                            }


                            if let filterName, matches.isEmpty
                            {
                                VStack(spacing: 8)
                                {
                                    Text("No items match “\(filterName)” yet.").font(.subheadline)
                                    Button("Show all in Up for Brew", action: clearBrewFilter)
                                        .buttonStyle(.borderless).frame(minHeight: 44)
                                }
                                .frame(maxWidth: .infinity).padding(12)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                            }
                            else if hidesCompletedCards && rows.isEmpty && CompletedCardDisplay.allComplete(matches)
                            {
                                CompletedListMessage()
                            }
                            ForEach(rows)
                            {
                                card in

                                if card.isSectionDivider
                                {
                                    // Include the vertical gutters in the plain divider's tap target.
                                    DaySectionRow(card: card, cards: focusedList.cards, onUpdate: updateCard,
                                                  onOpen: { openDetail(card) }, minimumHeadingHeight: 44)
                                    .id(card.id)
                                    .accessibilityLabel(
                                        card.visibleSectionHeading.map
                                        {

                                                "Edit section heading: "
                                             + $0
                                        }

                                        ?? (card.isSectionHeader ? "Edit section header" : "Edit section divider")
                                    )
                                    .contextMenu
                                    {
                                        if representedDate == nil
                                        {
                                            ItemDisplayFormatMenu(card: card, onUpdate: updateCard)
                                        }
                                    }
                                    .modifier(
                                        ContentLifecycleActions(
                                            title: "Divider", kind: "Card", onArchive: nil,
                                            onDelete:
                                            {
                                                deleteCard(card.id)
                                            },
                                            showsContextMenu: representedDate == nil
                                        )
                                    )
                                    .background
                                    {
                                        if representedDate != nil || !card.isSectionHeader
                                        {
                                            cardDragSource(for: card.id)
                                        }
                                    }
                                    .opacity(draggedCardID == card.id ? 0.45 : 1)
                                    .listRowInsets(
                                        focusedList.singleListViewMode == .noteList
                                        ? EdgeInsets() : EdgeInsets(top: card.isSectionHeader ? 4 : 0, leading: 8,
                                                                   bottom: card.isSectionHeader ? 4 : 0, trailing: 8)
                                    )
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                                    .background
                                    {
                                        GeometryReader
                                        {
                                            geometry in
                                            Color.clear.preference(
                                                key: BoardCardFramePreferenceKey.self,
                                                value: [card.id: geometry.frame(in: .global)])
                                        }
                                    }
                                    .background
                                    {
                                        cardDropSurface
                                    }
                                    .overlay(alignment: .top)
                                    {
                                        insertionMarker(before: card.id)
                                    }
                                }
                                else
                                {
                                    Button
                                    {
                                        openDetail(card)
                                    }
                                    label:
                                    {
                                        cardPreview(card, hidingCompleted: hidesCompletedCards)
                                            .overlay {
                                                if highlightedMove == card.id {
                                                    RoundedRectangle(cornerRadius: 12).stroke(.green, lineWidth: 2)
                                                        .allowsHitTesting(false)
                                                }
                                            }
                                        .modifier(DaySectionRail(cardID: card.id, cards: focusedList.cards))
                                    }

                                    .buttonStyle(.plain)
                                    .modifier(HideNavigationLinkIndicator())
                                    .id(card.id)
                                    .background
                                    {
                                        cardDragSource(for: card.id)
                                    }
                                    .opacity(draggedCardID == card.id ? 0.45 : 1)
                                    .background
                                    {
                                        GeometryReader
                                        {
                                            geometry in
                                            Color.clear.preference(
                                                key: BoardCardFramePreferenceKey.self,
                                                value: [card.id: geometry.frame(in: .global)])
                                        }
                                    }
                                    .background
                                    {
                                        cardDropSurface
                                    }
                                    .overlay(alignment: .top)
                                    {
                                        insertionMarker(before: card.id)
                                    }
                                    .listRowInsets(
                                        focusedList.singleListViewMode == .noteList
                                        ? EdgeInsets() : EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
                                    )
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                                    .offset(x: slidingOutCardID == card.id
                                        ? -max(cardViewport.width, cardFrames[card.id]?.width ?? 0) - 24
                                        : (swipeOffset?.id == card.id ? swipeOffset?.x ?? 0 : 0))
                                    .simultaneousGesture(
                                        DragGesture(minimumDistance: 24, coordinateSpace: .global)
                                            .updating($swipeOffset)
                                            {
                                                drag, offset, _ in
                                                if !reduceSummaryMotion, canSwipeDelete(drag)
                                                {
                                                    offset = (card.id, drag.translation.width)
                                                }
                                            }
                                            .onChanged
                                            { drag in if canSwipeDelete(drag) { rowSwipeTapGuard.recordSwipe() } }
                                            .onEnded
                                            {
                                                drag in
                                                if canSwipeDelete(drag) { rowSwipeTapGuard.recordSwipe() }
                                                guard canSwipeDelete(drag), drag.translation.width <= -80 else { return }
                                                slideOutCard(card)
                                            },
                                        including: editMode == .active ? .none : .all
                                    )
                                    .accessibilityAction(named: "Delete")
                                    {
                                        guard editMode != .active else { return }
                                        swipeDelete(card)
                                    }
                                }
                            }

                            .onMove
                            {
                                sourceOffsets, destinationOffset in
                                guard editMode == .active,
                                let move = DaySections.visibleMove(
                                    focusedList.cards, sourceOffsets: sourceOffsets,
                                    destinationOffset: destinationOffset, visibleRows: rows)
                                else
                                {
                                    return
                                }

                                moveCard(move.id, toIndex: move.index)
                            }
                            .moveDisabled(editMode != .active)


                            inlineCapture(for: focusedList)
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 16, trailing: 8))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)

                            if representedDate != nil
                            {
                                Color.clear
                                .frame(height: dayFooterHeight)
                                .anchorPreference(key: DayFooterBounds.self, value: .bounds) { $0 }
                                .accessibilityHidden(true)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            }
                        }

                        .overlayPreferenceValue(InlineCaptureAddButtonBounds.self)
                        {
                            anchor in
                            dayAddButtonOverlay(anchor: anchor, focusedList: focusedList)
                        }
                        .overlayPreferenceValue(DayFooterBounds.self)
                        {
                            anchor in
                            GeometryReader
                            {
                                viewport in
                                if let anchor
                                {
                                    let bottom = viewport.size.height
                                    let top = max(bottom - dayFooterHeight, viewport[anchor].minY)
                                    if top < bottom
                                    {
                                        headerColor
                                            .overlay(alignment: .top)
                                            {
                                                Color(red: 0.82, green: 0.68, blue: 0.40)
                                                    .frame(height: 4)
                                            }
                                            .frame(height: bottom - top)
                                            .offset(y: top)
                                    }
                                }
                            }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                        .simultaneousGesture(TapGesture().onEnded { guidanceInteractionRequest += 1 })
                        .listStyle(.plain)
                        .environment(\.defaultMinListRowHeight, 0)
                        .environment(\.editMode, $editMode)
                        .scrollContentBackground(.hidden)
                        .contentMargins(.top, 14, for: .scrollContent)
                        .background(
                            focusedList.singleListViewMode == .noteList
                            && focusedList.appearance?.studioSurface == nil && effectiveBoardAppearance.studioSurface == nil
                            ? Color(.systemBackground).opacity(
                                focusedList.appearance?.resolvedListBackgroundOpacity ?? 1) : .clear
                        )
                        // Explicit task focus takes priority over restoring an old viewport
                        .background(
                            BoardViewportScrollProbe(
                                memory: focusesFirstUncheckedTask ? nil : focusedViewportMemory, key:
                                    "vertical", showsBottomBoundary: true,
                                initialScroll: daySummaryScrollID > 0
                                ? .init(id: daySummaryScrollID, distance: daySummaryHeight,
                                        duration: reduceSummaryMotion ? 0 : 1,
                                        requiresTop: !canDismissPartiallyVisibleSummary)
                                : nil,
                                returnToTopDistance: daySummaryHeight,
                                onReturnToTop: representedDate != nil ?
                                {
                                    isDaySummaryDismissalPending = $0
                                } : nil,
                                onScrollMotion: { moving in if moving { guidanceInteractionRequest += 1 } }
                            )
                        )
                        .task(id: reveal)
                        {
                            guard let reveal else { return }
                            do
                            {
                                try await Task.sleep(for: .milliseconds(350))
                                scrollProxy.scrollTo(reveal, anchor: .center)
                                highlightedMove = reveal
                                try await Task.sleep(for: .milliseconds(1600))
                            }
                            catch { }
                            withAnimation(reduceSummaryMotion ? nil : .easeOut(duration: 0.3)) { highlightedMove = nil }
                        }
                        .modifier(RevealCreatedContent(lists: [focusedList], existingProxy: scrollProxy))
                        .onAppear
                        {
                            #if DEBUG
                            if let testPinnedCardID, keyboardDetailPath.isEmpty,
                               let item = focusedList.cards.first(where: { $0.id == testPinnedCardID }) {
                                keyboardDetailPath = [item]
                            }
                            #endif
                            if focusedViewportMemory == nil
                            {
                                let currentWeekID =                                     /* Current week ID */
                                    planningCalendarAccess?.document.weeks.first
                                {
                                    $0.startKey == planningCalendarAccess?.document.currentWeekKey
                                }?.id
                                let owner    =                          /* Normalized owner identifier */
                                    (dayMovementSource ?? currentWeekID)?.uuidString ??
                                        "week.current"
                                let location = representedDate.map      /* Resolved place metadata     */
                                {
                                    PlanningDate.key($0)
                                }
                                ?? String(listID)

                                focusedViewportMemory = BoardViewportMemory(owner: owner +
                                    ".focused."
                                 + location)
                            }
                        }
                        .onDisappear
                        {
                            focusedViewportMemory?.flush()
                        }

                        .background
                        {
                            GeometryReader
                            {
                                geometry in
                                Color.clear.preference(
                                    key: BoardListFramePreferenceKey.self,
                                    value: [listID: geometry.frame(in: .global)])
                            }
                        }
                        .onPreferenceChange(BoardListFramePreferenceKey.self)
                        {
                            frames in

                            cardViewport = frames[listID] ?? .zero
                        }
                        .onPreferenceChange(BoardCardFramePreferenceKey.self)
                        {
                            frames in

                            cardFrames = frames
                        }
                        .onDisappear
                        {
                            clearCardDrag()
                        }
                        .onChange(of: scenePhase)
                        {
                            _, phase in
                            if phase != .active
                            {
                                clearCardDrag()
                            }
                        }
                        .onChange(of: editMode)
                        {
                            _, _ in
                            clearCardDrag()
                        }
                        .overlay(alignment: .top)
                        {
                            SessionListGuidanceFade(
                                tint: headerColor,
                                progress: representedDate == nil
                                    && DefaultListTutorial.guidance(for: focusedList.title) != nil
                                    && isGuidanceVisible ? 1 : 0
                            )
                            .animation(
                                .easeInOut(duration: reduceSummaryMotion ? 0.2 : 1.9),
                                value: isGuidanceVisible)
                        }

                        .task(id: cardViewport.size)
                        {
                            guard focusesFirstUncheckedTask, !autoDismissesDaySummary, !didApplyInitialTaskFocus,
                            cardViewport.height > 0, cardViewport.width > 0,
                            let target = focusedList.firstUncheckedTaskID
                            else
                            {
                                return
                            }

                            // List registers its row IDs after its first layout pass
                            do
                            {
                                try await Task.sleep(for: .milliseconds(150))
                            }
                            catch
                            {
                                return
                            }

                            guard !Task.isCancelled else
                            {
                                return
                            }

                            scrollProxy.scrollTo(target, anchor: .top)

                            didApplyInitialTaskFocus = true
                        }

                        VStack(spacing: 0)
                        {
                            sessionGuidance(for: focusedList)
                                .padding(.horizontal, 8)

                            cards
                                .ignoresSafeArea(.container, edges: representedDate == nil ? [] : .bottom)
                        }
                    }
                }
                else
                {
                    ContentUnavailableView("List unavailable", systemImage: "list.bullet")
                }
            }

            .background { dayBackdrop }
            .onGeometryChange(for: CGFloat.self)
            {
                $0.safeAreaInsets.bottom
            }
            action:
            {
                dayBottomSafeInset = $0
            }
            .onChange(of: focusedList.map
                {
                    ListCheckmarkReset.values(in: $0)
                })
            {
                _, _ in
                if let focusedList, checkmarkReset?.canRestore(focusedList) == false
                {
                    checkmarkReset = nil
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification))
            {
                _ in isDayKeyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification))
            {
                _ in isDayKeyboardVisible = false
            }
            .onChange(of: listID)
            {
                _, _ in

                timeOrderNoticeID = nil
                pendingDayReschedule = nil
                checkmarkReset = nil
                slidingOutCardID = nil
                swipeUndo.expire()
            }
            .onDisappear
            {
                swipeNavigation.cancel()
                slidingOutCardID = nil
                timeOrderNoticeID = nil
                checkmarkReset = nil
                swipeUndo.expire()
            }
            .modifier(ListSwipeUndoBanner(history: $swipeUndo, accessibilityID:
                "day.item.delete.undo", restore: restoreSwipeDeletion))
            .overlay(alignment: .top)
            {
                if timeOrderNoticeID != nil
                {
                    HStack(alignment: .top, spacing: 10)
                    {
                        Image(systemName: "clock")
                        VStack(alignment: .leading, spacing: 4)
                        {
                            Text("Scheduled cards stay in time order").font(.subheadline.weight(.semibold))
                            Text("Change this card’s time or turn off time ordering to move it").font(.caption)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    .padding(12)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("day.item.timeOrder.notice")
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .task(id: timeOrderNoticeID)
            {
                guard timeOrderNoticeID != nil else { return }
                do
                {
                    try await Task.sleep(for: .seconds(4))
                    withAnimation(.easeInOut(duration: 0.25)) { timeOrderNoticeID = nil }
                }
                catch { }
            }
            .modifier(
                ListCheckmarkResetConfirmation(
                    list: focusedList, session: $checkmarkReset,
                    confirmsClear: $confirmsCheckmarkReset, onUpdateCard: updateCard)
            )
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0)
            {
                let brew = representedDate == nil ? QuickListNavigation.brewShortcut(
                    from: dayMovementSource.map { WorkspaceListReference(ownerID: $0, listID: listID) },
                    in: planningCalendarAccess?.library ?? []) : nil
                VStack(spacing: 0)
                {
                    AdaptiveWorkspaceHeaderLayout(regularSpacing: 12, layoutDirection: headerLayoutDirection)
                    {
                        Button(action: onClose)
                        {
                            Image(systemName: "chevron.left")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 44)
                            .contentShape(Rectangle())
                        }

                        .buttonStyle(.plain)
                        .accessibilityLabel("Back to \(returnDestinationTitle)")
                        if isBrewList
                        {
                            BrewFilterButton(saved: brewFilters, categoryID: $brewCategoryID, library: $labelLibrary)
                                .disabled(editMode == .active)
                        }
                        VStack(alignment: .leading, spacing: 2)
                        {
                            HStack(spacing: 8)
                            {
                                if !isBrewList
                                {
                                    ItemAppearanceMark(
                                        appearance: focusedList?.headerAppearance(
                                            collectionIcon: planningCalendarAccess?.library.first(where:
                                                {
                                                    $0.id == dayMovementSource
                                                })?.icon,
                                            collectionColor: planningCalendarAccess?.library.first(where:
                                                {
                                                    $0.id == dayMovementSource
                                                })?.color))
                                }
                                let title = SlideableHeaderText(
                                    text: focusedList?.title ?? representedDate.map
                                    {
                                        PlanningDate.weekdayTitle($0)
                                    }
                                    ?? "Today"
                                )
                                .font(.title2.weight(.bold))
                                .foregroundStyle(.white)

                                if representedDate != nil, planningCalendarAccess != nil
                                {
                                    Button
                                    {
                                        showsWeekSelector = true
                                    }
                                    label:
                                    {
                                        title.contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityHint("Choose the day displayed in this view")
                                    .accessibilityIdentifier("day.weekSelector")
                                }
                                else
                                {
                                    title
                                }
                            }


                            if let representedDate
                            {
                                Button
                                {
                                    showsDaySelector = true
                                }
                                label:
                                {
                                    Text(representedDate.formatted(.dateTime.month(.abbreviated).day().year()))
                                    .font(effectiveBoardAppearance.resolvedSubtitleItalic(list: focusedList?.appearance)
                                          ? .subheadline.italic() : .subheadline)
                                    .foregroundStyle(.white.opacity(0.75))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(planningCalendarAccess == nil && onSelectDay == nil)
                                .accessibilityHint("Choose the day displayed in this view")
                                .accessibilityIdentifier("day.dateSelector")
                                TimelineView(.everyMinute)
                                {
                                    context in
                                    if DayReviewLanguage(
                                        day: representedDate, now: context.date,
                                        calendar: planningCalendarAccess?.document.calendar ?? .current
                                    ).isPast
                                    {
                                        Label("Past day", systemImage: "clock.arrow.circlepath")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.white.opacity(0.85))
                                            .accessibilityIdentifier("day.pastDay")
                                    }
                                }
                            }
                            else if let name = brewFilterName
                            {
                                SlideableHeaderText(text: name).font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white)
                            }
                            else if let subtitle = focusedList?.subtitle, !subtitle.isEmpty
                            {
                                SlideableHeaderText(text: subtitle)
                                .font(effectiveBoardAppearance.resolvedSubtitleItalic(list: focusedList?.appearance)
                                      ? .subheadline.italic() : .subheadline)
                                .foregroundStyle(.white.opacity(0.75))
                            }
                        }

                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .contain)
                        .contentShape(Rectangle())
                        .onTapGesture
                        {
                            guard representedDate == nil,
                            DefaultListTutorial.guidance(for: focusedList?.title ?? "") != nil
                            else
                            {
                                return
                            }

                            guidanceToggleRequest += 1
                        }
                        .accessibilityAction(named: "Show or hide List guide")
                        {
                            guard representedDate == nil,
                            DefaultListTutorial.guidance(for: focusedList?.title ?? "") != nil
                            else
                            {
                                return
                            }

                            guidanceToggleRequest += 1
                        }
                        .layoutValue(key: WorkspaceHeaderTitleKey.self, value: true)
                        Button
                        {
                            showsDaySearch = true
                        }
                        label:
                        {
                            WorkspaceHeaderIcon(systemName: "magnifyingglass").foregroundStyle(.white)
                        }
                        .accessibilityLabel("Search Plenact")
                        if let brew
                        {
                            Button { openQuickDestination(brew) } label: {
                                PlenactTeapot(steaming: false, tint: .white)
                                    .frame(width: 24, height: 24)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!canQuickNavigate)
                            .accessibilityLabel("Open Up for Brew")
                            .accessibilityIdentifier("queue.openBrew")
                        }
                        else
                        {
                            CompletionFilterButton()
                        }
                        Button
                        {
                            if onOpenSelectedWeek == nil, onSelectDay == nil, let planningCalendarAccess,
                            (dayMovementSource != nil
                                && dayMovementSource != planningCalendarAccess.document.week(for: .now)?.id)
                            || (representedDate.map
                                {
                                    PlanningDate.weekKey($0, calendar: planningCalendarAccess.document.calendar)
                                    != planningCalendarAccess.document.currentWeekKey
                                }
                                ?? false)
                            {
                                planningCalendarAccess.openCurrentWeek();
                                onClose();
                                planningHomeExit?()
                            }
                            else
                            {
                                onOpenWeek()
                            }
                        }
                        label:
                        {
                            WorkspaceHeaderIcon(systemName: "rectangle.split.3x1").foregroundStyle(.white)
                        }
                        .accessibilityLabel("Open this week")
                        Menu
                        {
                            if brew != nil { CompletionFilterButton(inMenu: true) }
                            Button("Quick navigation", systemImage: "arrow.left.arrow.right")
                            {
                                showsQuickNavigationHelp = true
                            }
                            Button("History", systemImage: "clock.arrow.circlepath")
                            {
                                showsDayHistory = true
                            }
                            Divider()
                            Picker(
                                "View as",
                                selection: Binding(
                                    get:
                                    {
                                        focusedList?.singleListViewMode ?? .cards
                                    },
                                    set:
                                    {
                                        mode in
                                        guard let index = lists.firstIndex(where:
                                            {
                                                $0.id == listID
                                            }) else
                                        {
                                            return
                                        }

                                        lists[index].setSingleListViewMode(mode)
                                    }
                                )
                            )
                            {
                                ForEach(SingleListViewMode.allCases)
                                {
                                    Text($0.title).tag($0)
                                }
                            }

                            if let focusedList
                            {
                                ListCheckmarkResetControl(
                                    list: focusedList, session: $checkmarkReset, confirmsClear: $confirmsCheckmarkReset,
                                    onUpdateCard: updateCard)
                            }

                            Button("Appearance", systemImage: "paintpalette")
                            {
                                isEditingAppearance = true
                            }

                            Button("Edit list", systemImage: "pencil")
                            {
                                isEditingList = true
                            }

                            Button(
                                editMode == .active ? "Done reordering cards" : "Reorder cards",
                                systemImage: editMode == .active
                                ? "checkmark.circle.fill" : "arrow.up.arrow.down.circle"
                            )
                            {
                                withAnimation(.easeInOut(duration: 0.2))
                                {
                                    editMode = editMode == .active ? .inactive : .active
                                }
                            }


                            Button(boardViewActionTitle, systemImage: "rectangle.split.3x1", action: onOpenWeek)
                        }
                        label:
                        {
                            WorkspaceHeaderIcon(systemName: "ellipsis.circle.fill").foregroundStyle(.white)
                        }

                        .accessibilityLabel("Day options")
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)

                    Color.clear.frame(height: 12)
                }
                .background
                {
                    Rectangle()
                    .fill(headerColor.opacity(0.85))
                    .background(.ultraThinMaterial)
                    .ignoresSafeArea(edges: .top)
                }
                .overlay(alignment: .bottom)
                {
                    Rectangle()
                    .fill(Color(red: 0.82, green: 0.68, blue: 0.40))
                    .frame(height: 4)
                    .offset(y: 4)
                    .shadow(color: Color(red: 0.72, green: 0.56, blue: 0.30).opacity(0.4), radius: 5, y: 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }

            .modifier(LowerCornerBackShortcut(
                action: quickLeadingAction,
                trailingAction: quickDestination(forward: true).map { reference in
                    { openQuickDestination(reference) }
                },
                leadingLabel: representedDate != nil ? "Back" : quickLabel(forward: false),
                trailingLabel: quickLabel(forward: true), allowsEdgeSwipes: canQuickNavigate))
            .sheet(isPresented: $showsQuickNavigationHelp)
            {
                PlenactHelpArticleView(article: PlenactHelpCatalog.quickNavigation)
            }
            .fullScreenCover(item: $openedCornerList)
            {
                reference in
                WorkspacePinnedListView(reference: reference, onExit: onClose,
                    returnDestinationTitle: returnDestinationTitle)
                    .environment(\.workspaceBottomBarHeight, 0)
            }
            .background
            {
                if representedDate != nil
                {
                    DailyOverviewProbe(
                        armed: shouldDismissDaySummary,
                        onVisible: { isDayVisible = $0 },
                        onInteraction: { isDaySummaryDismissalPending = false }
                    )
                }
            }
            .task(id: isDayVisible && shouldDismissDaySummary && scenePhase == .active)
            {
                guard isDayVisible, shouldDismissDaySummary,
                      scenePhase == .active, representedDate != nil else { return }

                do
                {
                    try await Task.sleep(for: .seconds(2))
                }
                catch
                {
                    return
                }

                guard !Task.isCancelled, shouldDismissDaySummary else { return }
                dismissDaySummary()
            }
            .navigationDestination(for: KanbanCard.self)
            {
                card in
                CardDetailView(
                    card: card,
                    labelLibrary: $labelLibrary,
                    availableLists: lists.filter
                    {
                        $0.id != listID
                    },
                    currentUserName: currentUserName,
                    savedCardIDs: $savedCardIDs,
                    onTitleToggle: updateCard,
                    onMoveToList:
                    {
                        destinationListID in
                        moveCard(card.id, toListID: destinationListID)
                    },
                    onArchive:
                    {
                        archiveCard(card.id)
                    },
                    onDelete:
                    {
                        deleteCard(card.id)
                    },
                    listedOnDate: representedDate
                )
                .id(card.id)
                .environment(\.cardKeyboardNavigation, keyboardNavigation(for: card))
                .environment(\.detailUndoContext, DetailUndoContext(history: $swipeUndo, lists: $lists))
            }

            .environment(\.studioCardSurface,
                focusedList?.appearance?.studioCardSurface ?? effectiveBoardAppearance.studioCardSurface)
            .environment(\.inheritedSubtitleItalic,
                effectiveBoardAppearance.resolvedSubtitleItalic(list: focusedList?.appearance))
            .alert("Mark this past-day task complete?", isPresented: Binding(
                get: { pastDayCompletion != nil },
                set: { if !$0 { pastDayCompletion = nil } }), presenting: pastDayCompletion)
            {
                request in
                Button("Mark Complete") { confirmPastDayCompletion(request) }
                Button("Cancel", role: .cancel) { pastDayCompletion = nil }
            }
            message:
            {
                request in
                Text(PastDayCompletion.message(
                    day: request.day, calendar: planningCalendarAccess?.document.calendar ?? .current))
            }
            .onChange(of: labelLibrary)
            {
                _, updatedLibrary in
                LabelLibraryStore.save(updatedLibrary)
            }
        }

        .modifier(
            PlanningSharedSearchPresentation(
                isPresented: $showsDaySearch,
                onLeaveForHome:
                {
                    onClose();
                    planningHomeExit?()
                })
        )
        .environment(\.checklistLinkCandidates, lists.filter
            {
                !$0.isArchived
            } .flatMap(\.cards))
        .sheet(isPresented: $showsNewCard)
        {
            if let focusedList = lists.first(where:
                {
                    $0.id == listID
                })
            {
                ListItemComposer(
                    list: focusedList, draftKey: ListCreationDraft.key(collectionID: dayMovementSource, listID: listID),
                    initialTitle: inlineCaptureDraft.title,
                    initialPresentation: newItemPresentation,
                    onCreate:
                    {
                        capture in
                        guard addCard(capture) else
                        {
                            return false
                        }

                        inlineCaptureDraft.title = ""

                        return true
                    }
                )
                .databaseActivityOverlay()
            }
        }
        .sheet(isPresented: $isEditingList)
        {
            if let focusedList
            {
                ListInfoEditorSheet(list: focusedList)
                {
                    title, subtitle, defaultPresentation in
                    editBoardList(
                        listID, title: title, subtitle: subtitle, newItemPresentation: defaultPresentation, in: &lists)
                }
                .databaseActivityOverlay()
            }
        }
        .sheet(isPresented: $isEditingAppearance)
        {
            if let focusedList
            {
                ItemAppearanceSheet(
                    title: focusedList.title, appearance: focusedList.appearance, showsListBackground: true,
                    inheritedAddItemTextColor: effectiveBoardAppearance.resolvedAddItemTextColor(
                        list: nil, title: focusedList.title)?.color ?? .primary
                )
                {
                    appearance in
                    setListAppearance(listID, appearance: appearance, in: &lists)
                }
            }
        }
        .databaseActivityOverlay()
    }


    ///
    /// @fcn        TodayListDetailView.toggleCard(_:)
    /// @brief      Toggle one focused-list card's title completion
    /// @details    Resolves the focused list and active card by ID before flipping its completion
    ///             flag
    ///
    /// @param[in]  cardID  Card identity within the focused list
    ///
    /// @return     (Void) updates shared completion state
    ///
    /// @post       Missing list/card identities leave state unchanged; caller observation owns
    ///             persistence
    ///
    private func toggleCard(_ cardID: Int)
    {
        guard
        let listIndex = lists.firstIndex(where:
            {                                   /* Position of the focused list containing the requested card */
                $0.id == listID
            }),
        let cardIndex = lists[listIndex].cards.firstIndex(where:
            {
                $0.id == cardID
            })
        else
        {
            return
        }               /* Position of the requested card within the focused list */

        guard !lists[listIndex].cards[cardIndex].isEditingLocked else
        {
            return
        }

        if PastDayCompletion.needsConfirmation(
            day: representedDate, completed: lists[listIndex].cards[cardIndex].isTitleChecked,
            now: .now, calendar: planningCalendarAccess?.document.calendar ?? .current),
           let day = representedDate
        {
            pastDayCompletion = PastDayCompletionRequest(cardID: cardID, listID: listID, day: day)
            return
        }
        let before = lists[listIndex].cards[cardIndex]
        lists[listIndex].cards[cardIndex].isTitleChecked.toggle()
        completionSuggestion = CompletionReflectionRequest(
            before: before, after: lists[listIndex].cards[cardIndex], listID: listID)
    }


    ///
    /// @fcn        TodayListDetailView.confirmPastDayCompletion(_:)
    /// @brief      Confirm the original Day and item identity before marking an unfinished Card
    ///             complete
    /// @details    Uses `lists.firstIndex`
    ///
    /// @param[in]  request  Previously captured completion request
    ///
    /// @return     (Void) No return value
    ///
    private func confirmPastDayCompletion(_ request: PastDayCompletionRequest)
    {
        pastDayCompletion = nil
        guard request.listID == listID, request.day == representedDate,
              let owner = lists.firstIndex(where: { $0.id == listID }),
              let index = lists[owner].cards.firstIndex(where: { $0.id == request.cardID }),
              !lists[owner].cards[index].isEditingLocked,
              !lists[owner].cards[index].isSectionDivider,
              !lists[owner].cards[index].isTitleChecked
        else { return }
        // Set true rather than toggle: a concurrent completion must never be undone by confirmation
        let before = lists[owner].cards[index]
        lists[owner].cards[index].isTitleChecked = true
        completionSuggestion = CompletionReflectionRequest(
            before: before, after: lists[owner].cards[index], listID: listID)
    }


    ///
    /// @fcn        TodayListDetailView.moveCard(_:toIndex:)
    /// @brief      Reorder one focused-list record without changing its content
    /// @details    Moves individual Day rows, including named dividers, while retaining
    ///             whole-section movement for other focused lists. Time ordering preserves untimed
    ///             and divider slots
    ///
    /// @param[in]  cardID            Stable identity of the record being moved
    /// @param[in]  destinationIndex  Requested zero-based destination position
    ///
    /// @return     (Void) updates only the focused list's card order
    ///
    /// @post       Missing lists, IDs, or no-op destinations leave shared state unchanged
    ///
    private func moveCard(_ cardID: Int, toIndex destinationIndex: Int)
    {
        guard
        let listIndex = lists.firstIndex(where:
            {                                   /* Position of the focused list to reorder */
                $0.id == listID
            })
        else
        {
            return
        }


        var cards = lists[listIndex].cards      /* Mutable focused-list card order */

        var reordered = cards                                                   /* Items in the requested order */
        if representedDate != nil
        {
            BoardCardReordering.move(cardID, to: destinationIndex, in: &reordered)
        }
        else
        {
            reordered = DaySections.reordered(cards, itemID: cardID, to: destinationIndex)
        }

        guard reordered != cards else
        {
            return
        }

        guard let resolved = resolveDayDrop(reordered, movedCardID: cardID) else { return }
        cards = resolved

        DaySections.reveal(cardID, in: &cards)

        withAnimation(.easeInOut(duration: 0.2))
        {
            lists[listIndex].cards = cards
        }
    }


    ///
    /// @fcn        TodayListDetailView.resolveDayDrop(_:movedCardID:)
    /// @brief      Apply Day time ordering or offer rescheduling for a conflicting timed drop
    /// @details    Untimed items, manual ordering, and drops retaining their requested slot stay
    ///             quiet
    ///
    /// @param[in]  proposed     Requested card arrangement
    /// @param[in]  movedCardID  Identity of the card released by the user
    ///
    /// @return     ([KanbanCard]?) resolved arrangement, or nil while rescheduling awaits
    ///             confirmation
    ///
    private func resolveDayDrop(_ proposed: [KanbanCard], movedCardID: Int) -> [KanbanCard]?
    {
        guard representedDate != nil, PlanPreferencesStore.load().keepsDayListsInTimeOrder else { return proposed }
        let calendar = planningCalendarAccess?.document.calendar ?? .current
        let ordered = DayListTimeOrder.cards(proposed, calendar: calendar)
        if let source = focusedList?.cards, let day = representedDate,
           let owner = dayMovementSource ?? planningCalendarAccess?.document.week(for: day)?.id,
           let request = DayDropReschedule(
                source: source, proposed: proposed, movedCardID: movedCardID,
                ownerID: owner, listID: listID, day: day, calendar: calendar)
        {
            pendingDayReschedule = request
            return nil
        }
        if DayListTimeOrder.displacesTimedDrop(proposed, ordered: ordered, movedCardID: movedCardID)
        {
            withAnimation(.easeInOut(duration: 0.25)) { timeOrderNoticeID = UUID() }
            UIAccessibility.post(notification: .announcement, argument:
                """
                Scheduled cards stay in time order. Change this card’s time or turn off time \
                ordering to move it
                """
                )
        }
        return ordered
    }


    ///
    /// @fcn        TodayListDetailView.archiveCard(_:)
    /// @brief      Archive a task card in the shared Week snapshot
    /// @details    Delegates to the current owner so failure leaves the List and editor unchanged
    ///
    /// @param[in]  cardID  Board-unique active card identity
    ///
    /// @return     (Bool) true only when the owner accepts the saved archive
    ///
    /// @post       Missing IDs/dividers do nothing; full content and attachments are retained
    ///
    @discardableResult
    private func archiveCard(_ cardID: Int) -> Bool
    {
        guard let onArchiveCard else
        {
            DatabaseActivity.shared.report("Could not archive this item. Its owner is unavailable")
            return false
        }
        return onArchiveCard(cardID)
    }


    ///
    /// @fcn        TodayListDetailView.updateCard(_:)
    /// @brief      Replace a shared active card with its edited snapshot
    /// @details    Searches all supplied active lists by identity so edits can resolve after list
    ///             movement
    ///
    /// @param[in]  updatedCard  Complete edited card value with an existing Board identity
    ///
    /// @return     (Void) replaces the first matching active record
    ///
    /// @post       Unknown IDs do nothing; this helper does not prune attachment files
    ///
    private func updateCard(_ updatedCard: KanbanCard)
    {
        guard
        let listIndex = lists.firstIndex(where:
            {                                   /* Position of the focused list owning the edited card */
                $0.cards.contains(where:
                    {
                        $0.id == updatedCard.id
                    })
            }),
        let cardIndex = lists[listIndex].cards.firstIndex(where:
            {
                $0.id == updatedCard.id
            })
        else
        {
            return
        }               /* Existing position of the submitted card snapshot */

        guard lists[listIndex].cards[cardIndex].acceptsContentUpdate(updatedCard) else
        {
            return
        }

        lists[listIndex].cards[cardIndex] = updatedCard
    }


    ///
    /// @fcn        TodayListDetailView.canSwipeDelete(_:)
    /// @brief      Accept a deliberate left swipe outside active reorder and edit sessions
    /// @details    Requires leftward intent stronger than vertical movement and no active Card drag
    ///
    /// @param[in]  drag  Drag translation and starting location
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    private func canSwipeDelete(_ drag: DragGesture.Value) -> Bool
    {
        editMode != .active && draggedCardID == nil && slidingOutCardID == nil
            && -drag.translation.width > abs(drag.translation.height) * 2
    }


    ///
    /// @fcn        TodayListDetailView.slideOutCard(_:)
    /// @brief      Animate the row offscreen before committing its swipe deletion
    /// @details    Honors Reduce Motion and commits deletion after the row’s slide completes
    ///
    /// @param[in]  card  Complete Card or Note record
    ///
    /// @return     (Void) no return value
    ///
    private func slideOutCard(_ card: KanbanCard)
    {
        guard !reduceSummaryMotion else
        {
            swipeDelete(card)
            return
        }

        withAnimation(.easeOut(duration: 0.25), completionCriteria: .logicallyComplete)
        {
            slidingOutCardID = card.id
        }
        completion:
        {
            guard slidingOutCardID == card.id else { return }
            swipeDelete(card)
            withAnimation(.easeOut(duration: 0.2))
            {
                slidingOutCardID = nil
            }
        }
    }


    ///
    /// @fcn        TodayListDetailView.swipeDelete(_:)
    /// @brief      Delete the selected Card through the shared Undo history
    /// @details    Resolves the current source List and delegates checked deletion to the shared
    ///             recovery history
    ///
    /// @param[in]  card  Complete Card or Note record
    ///
    /// @return     (Void) no return value
    ///
    private func swipeDelete(_ card: KanbanCard)
    {
        guard let focusedList else { return }
        swipeUndo.delete(card, from: focusedList, bookmarks: savedCardIDs, reduceMotion: reduceSummaryMotion,
                         cleanMedia: planningCalendarAccess?.cleanDeletedMedia, save: deleteCard)
    }


    ///
    /// @fcn        TodayListDetailView.restoreDayHistory(_:)
    /// @brief      Validate owner, day, List, retention, and media before requesting recovery
    /// @details    Requires a value from `CardAttachmentStore.fileURL(for:
    ///             KanbanAttachment(fileName: name))` before continuing
    ///
    /// @param[in]  entry  History or recovery entry being processed
    ///
    /// @return     (Bool) True only when the recovery callback accepts the restored content
    ///
    private func restoreDayHistory(_ entry: DayListHistoryStore.Entry) -> Bool
    {
        guard let day = representedDate,
              let owner = planningCalendarAccess?.document.week(for: day)?.id ?? dayMovementSource,
              entry.ownerID == owner, entry.dayKey == PlanningDate.key(day), entry.listID == listID,
              Date.now.timeIntervalSince(entry.timestamp) < DayListHistoryStore.retention,
              let (snapshot, bookmarks) = entry.restoring(in: lists + reservedLists, bookmarks: savedCardIDs),
              let restore = onRestoreDeletedCard
        else { return false }
        let media = (entry.deletedCard?.attachments ?? []).flatMap(\.storedFileNames)
        guard media.allSatisfy({ name in
            guard let url = CardAttachmentStore.fileURL(for: KanbanAttachment(fileName: name)) else { return false }
            return FileManager.default.fileExists(atPath: url.path)
        }) else { return false }
        return restore(snapshot, bookmarks)
    }


    ///
    /// @fcn        TodayListDetailView.restoreSwipeDeletion(_:)
    /// @brief      Restore the deleted Card and bookmark through its owning save callback
    /// @details    Merges the retained record into current Lists and submits the restored bookmarks
    ///             to the owner
    ///
    /// @param[in]  deletion  Retained item deletion to restore
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    private func restoreSwipeDeletion(_ deletion: ListSwipeUndo.Deletion) -> Bool
    {
        if deletion.ownerID != nil { return planningCalendarAccess?.restoreRemoval?(deletion) == true }
        guard let (snapshot, bookmarks) = deletion.restoring(in: lists + reservedLists, bookmarks: savedCardIDs)
        else { return false }

        if let onRestoreDeletedCard
        {
            return onRestoreDeletedCard(snapshot, bookmarks)
        }

        lists = snapshot.filter { !$0.isArchived }
        savedCardIDs = bookmarks
        return true
    }


    ///
    /// @fcn        TodayListDetailView.deleteCard(_:)
    /// @brief      Remove a card from the focused list
    /// @details    Delegates complete active/archive record and bookmark removal to the Week owner
    ///
    /// @param[in]  cardID  Identity to remove from the focused list
    ///
    /// @return     (Bool) successful checked save and canonical removal
    ///
    /// @post       Failed persistence leaves content, bookmarks, and detail drafts retained
    ///
    @discardableResult
    private func deleteCard(_ cardID: Int) -> Bool
    {
        onPermanentDelete(cardID)
    }


    ///
    /// @fcn        TodayListDetailView.moveCard(_:toListID:)
    /// @brief      Move a focused-list card to another active Week list
    /// @details    Removes the source record, updates its containing-list title, and appends it to
    ///             the destination while preserving all remaining card state
    ///
    /// @param[in]  cardID             Card identity in the focused source list
    /// @param[in]  destinationListID  Different active list identity receiving the card
    ///
    /// @return     (Void) updates source and destination in the shared binding
    ///
    /// @post       Missing identities or a same-list destination leave state unchanged
    ///
    private func moveCard(_ cardID: Int, toListID destinationListID: Int)
    {
        guard
        let sourceListIndex = lists.firstIndex(where:
            {                                           /* Source list position for explicit card movement */
                $0.id == listID
            }),
        let destinationListIndex = lists.firstIndex(where:
            {
                $0.id == destinationListID
            }
        ),                                              /* Destination list position for explicit card movement */
        sourceListIndex != destinationListIndex,
        let cardIndex = lists[sourceListIndex].cards.firstIndex(where:
            {
                $0.id == cardID
            })
        else
        {
            return
        }               /* Source card position before removal */


        var movedCard = lists[sourceListIndex].cards.remove(    /* Moved card */
            at: cardIndex)                                      /* Record relocated with its destination list name */

        movedCard.listTitle = lists[destinationListIndex].title

        lists[destinationListIndex].cards.append(movedCard)
    }


    ///
    /// @fcn        TodayListDetailView.addCard(_:)
    /// @brief      Save a full capture into the focused Day or personal List
    /// @details    Validates the destination, allocates identities across retained Lists, and
    ///             constructs complete items through the shared factory. Saves the resolved
    ///             calendar or personal owner before updating local bindings and requesting a
    ///             reveal; rejected saves leave the draft available
    ///
    /// @param[in]  capture  Complete destination-scoped creation submission with writing, media,
    ///                      and scheduling
    ///
    /// @return     (Bool) true when the owning workspace accepted and saved the new content
    ///
    private func addCard(_ capture: QuickCaptureSubmission) -> Bool
    {
        guard capture.listID == listID, let listIndex = lists.firstIndex(where:
            {
                $0.id == listID
            }),
        let access = planningCalendarAccess
        else
        {
            return false
        }

        let nextCardID = KanbanList.reservedCardMaximum(lists + reservedLists) + 1

        guard
        let created = ListItemCreation.items(
            capture, in: lists[listIndex], startingAt: nextCardID,
            calendar: access.document.calendar)
        else
        {
            return false
        }

        var updated = lists[listIndex]          /* Edited value to publish */

        updated.cards.append(contentsOf: created)
        if let first = created.first
        {
            DaySections.reveal(first.id, in: &updated.cards)
        }

        let recentOwnerID: UUID
        if var week = access.document.weeks.first(where:
            {
                week in
                if let dayMovementSource
                {
                    return week.id == dayMovementSource
                }

                let key =               /* Lookup or persistence key */
                representedDate.flatMap
                {
                    access.document.week(for: $0)?.startKey
                }
                ?? access.document.currentWeekKey

                return week.startKey == key
            }), let index = week.collection.lists.firstIndex(where:
            {
                $0.id == listID
            })
        {
            week.collection.lists[index] = updated

            guard access.saveWeek(week) else { return false }
            recentOwnerID = week.id
        }
        else if var owner = access.library.first(where:
            {
                $0.id == dayMovementSource
            }),
        let index = owner.lists.firstIndex(where:
            {
                $0.id == listID
            })
        {
            owner.lists[index] = updated

            guard access.saveLibrary(owner) else { return false }
            recentOwnerID = owner.id
        }
        else
        {
            return false
        }

        lists[listIndex] = updated
        ActivityRecentStore.rememberCreated(created, ownerID: recentOwnerID)

        if let card = created.last
        {
            CreatedContentReveal.shared.request(listID: listID, card: card)
        }

        return true
    }
}


///
/// Day drop presentation
///
/// @section    Purpose
///     Present scheduling choices when an item is dropped onto another day
///
struct DayDropPresentation: ViewModifier
{
    @Binding var pending: DayDropReschedule?
    @Binding var lists: [KanbanList]
    var representedDay: Date? = nil
    var displayedListID: Int? = nil
    @Environment(\.planningCalendarAccess) private var planningCalendarAccess
    @State private var dayRescheduleFailure: String?

    ///
    /// @fcn        DayDropPresentation.body(content:)
    /// @brief      Apply the day drop presentation modifier
    /// @details    Composes `DayDropRescheduleSheet` for DayDropPresentation
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) day drop presentation content
    ///
    func body(content: Content) -> some View
    {
        content.sheet(item: $pending, onDismiss: { dayRescheduleFailure = nil }) { request in
            DayDropRescheduleSheet(request: request, failureMessage: $dayRescheduleFailure) { start, finish in
                var draft = request
                draft.removingTimes = start == nil && finish == nil
                return saveDayReschedule(draft, start: start, finish: finish)
            }
        }
    }


    ///
    /// @fcn        DayDropPresentation.saveDayReschedule(_:start:finish:)
    /// @brief      Save day reschedule
    /// @details    Requires `lists == expected, receipt.perform()` before continuing
    ///
    /// @param[in]  request  Request (DayDropReschedule)
    /// @param[in]  start    Start (Date?)
    /// @param[in]  finish   Finish (Date?)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func saveDayReschedule(
        _ request: DayDropReschedule, start: Date?, finish: Date?
    ) -> Bool
    {
        let listID = request.listID
        guard (displayedListID.map { request.matches(representedDay: representedDay, listID: $0) } ?? true),
              let access = planningCalendarAccess else
        {
            dayRescheduleFailure = DayDropReschedule.Failure.destination.localizedDescription
            return false
        }
        let week: DatedPlanningWeek?
        if let resolve = access.resolveWeek { week = resolve(request.ownerID) }
        else { week = access.document.weeks.first(where: { $0.id == request.ownerID }) }
        guard let snapshot = week, let week = request.stagingMove(in: snapshot) else
        {
            dayRescheduleFailure = DayDropReschedule.Failure.owner.localizedDescription
            return false
        }
        if let failure = request.validationFailure(in: week, start: start, finish: finish)
        {
            dayRescheduleFailure = failure.localizedDescription
            return false
        }
        let previous = lists
        let finishUndo = access.prepareMoveUndo?()
        guard let saved = request.saving(
                in: week, start: start, finish: finish, save: access.saveWeek),
              let updated = saved.collection.lists.first(where: { $0.id == listID }) else
        {
            dayRescheduleFailure = DayDropReschedule.Failure.rejectedSave.localizedDescription
            return false
        }
        var result = lists
        for index in result.indices where result[index].id == listID || result[index].id == request.originListID
        {
            if let replacement = saved.collection.lists.first(where: { $0.id == result[index].id })
            { result[index] = replacement }
        }
        if result != lists { lists = result }
        let moved = updated.cards.first { $0.id == request.original.id }
        let title = moved?.word ?? request.original.word
        let receipt: String
        if let time = start ?? finish
        {
            var style = Date.FormatStyle(date: .omitted, time: .shortened)
            style.timeZone = request.calendar.timeZone
            receipt = "‘\(title)’ moved to \(time.formatted(style))"
        }
        else { receipt = "‘\(title)’ moved without a scheduled time" }
        let expected = result
        let undo = finishUndo?()
        TransferConfirmationPresenter.shared.show(message: receipt, target: moved.map {
            MovedItemTarget(ownerID: saved.id, listID: listID, card: $0)
        }, undo: undo.map { receipt in
            {
                guard lists == expected, receipt.perform() else { return false }
                if lists != previous { lists = previous }
                return true
            }
        })
        Task { await PlanReminderNotifications.shared.refresh() }
        return true
    }
}

///
/// Day drop reschedule sheet
///
/// @section    Purpose
///     Edit a conflicting timed drop locally and commit only after explicit Reschedule
///
struct DayDropRescheduleSheet: View
{
    let request: DayDropReschedule
    let onSave: (Date?, Date?) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var start: Date
    @State private var finish: Date
    @State private var choosingTime = false
    @State private var usesStart: Bool
    @State private var usesFinish: Bool
    @Binding var failureMessage: String?

    ///
    /// @fcn        DayDropRescheduleSheet.init(request:failureMessage:onSave:)
    /// @brief      Seed local endpoint controls without changing the underlying Card or List
    /// @details    Sets `request` and `onSave` during construction
    ///
    /// @param[in]  request         Request (DayDropReschedule)
    /// @param[in]  failureMessage  Failure message (Binding<String?>)
    /// @param[in]  onSave          Callback for on save
    ///
    /// @return     (DayDropRescheduleSheet) Isolated rescheduling editor retaining its checked-save
    ///             callback
    ///
    init(request: DayDropReschedule, failureMessage: Binding<String?>,
         onSave: @escaping (Date?, Date?) -> Bool)
    {
        self.request = request
        _failureMessage = failureMessage
        self.onSave = onSave
        _start = State(initialValue: request.initialStart)
        _finish = State(initialValue: request.initialFinish)
        _usesStart = State(initialValue: request.original.startDate != nil
            && request.original.startDateKind.includesTime)
        _usesFinish = State(initialValue: request.original.dueDate != nil
            && request.original.dueDateKind.includesTime)
    }


    ///
    /// @fcn        DayDropRescheduleSheet.summaryLabel(for:kind:)
    /// @brief      Resolve summary label for DayDropRescheduleSheet
    /// @details    Uses `Date.FormatStyle` and `date.formatted`
    ///
    /// @param[in]  date  Date used for the operation
    /// @param[in]  kind  Kind (CardDateKind?)
    ///
    /// @return     (String) summary label
    ///
    func summaryLabel(for date: Date, kind: CardDateKind? = nil) -> String
    {
        var style = Date.FormatStyle(
            date: kind == nil ? .complete : (kind!.includesDate ? .abbreviated : .omitted),
            time: kind?.includesTime == true ? .shortened : .omitted)
        style.calendar = request.calendar
        style.timeZone = request.calendar.timeZone
        style.locale = request.calendar.locale ?? .current
        return date.formatted(style)
    }


    ///
    /// @fcn        DayDropRescheduleSheet.isValid
    /// @brief      Check whether DayDropRescheduleSheet is valid
    /// @details    Evaluates `request.updatedCard( start: usesStart ? start : nil, finish:
    ///             usesFinish ? finish : nil) != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isValid: Bool
    {
        request.updatedCard(
            start: usesStart ? start : nil, finish: usesFinish ? finish : nil) != nil
    }

    ///
    /// @fcn        DayDropRescheduleSheet.body
    /// @brief      Build the day drop reschedule sheet interface
    /// @details    Includes “There isn’t enough room here for a suggested time”, “Choose another
    ///             time” and “Remove scheduled time” in the rendered content
    ///
    /// @return     (some View) day drop reschedule sheet content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Text(request.original.word).font(.headline)
                    Text(summaryLabel(for: request.day))
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let start = request.original.startDate
                    {
                        LabeledContent("Current Start",
                            value: summaryLabel(for: start, kind: request.original.startDateKind))
                    }
                    if let finish = request.original.dueDate
                    {
                        LabeledContent("Current Finish",
                            value: summaryLabel(for: finish, kind: request.original.dueDateKind))
                    }
                    if request.original.isTitleChecked
                    {
                        Text("This item is complete. Changing its schedule keeps it complete.")
                    }
                }
                if !choosingTime
                {
                    Section {
                        if let time = request.suggestedTime, isValid
                        {
                            Button("Schedule for \(summaryLabel(for: time, kind: .time))", systemImage: "clock") {
                                if onSave(usesStart ? start : nil, usesFinish ? finish : nil) { dismiss() }
                            }
                        }
                        else
                        {
                            Text("There isn’t enough room here for a suggested time")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Button("Choose another time", systemImage: "clock.arrow.circlepath") { choosingTime = true }
                        Button("Remove scheduled time", systemImage: "clock.badge.xmark") {
                            if onSave(nil, nil) { dismiss() }
                        }
                        Button("Keep current schedule", systemImage: "arrow.uturn.backward") { dismiss() }
                    } header: {
                        Text("What would fit here?")
                    } footer: {
                        Text("Reminders follow the new time. Removing the time keeps the date and pauses timed alerts. Keeping the current schedule cancels the move.")
                    }
                }
                else
                {
                    Section("New schedule")
                    {
                        Toggle("Start time", isOn: $usesStart)
                        if usesStart
                        {
                            PlenactScheduleValueField(title: "Start", date: $start,
                                kind: .constant(.dateAndTime), allowsPrecisionSelection: false)
                                .accessibilityIdentifier("day.reschedule.start")
                        }
                        Toggle("Finish time", isOn: $usesFinish)
                        if usesFinish
                        {
                            PlenactScheduleValueField(title: "Finish", date: $finish,
                                kind: .constant(.dateAndTime), allowsPrecisionSelection: false)
                                .accessibilityIdentifier("day.reschedule.finish")
                        }
                        Text(
                            """
                            With both times enabled, changing Start moves Finish to preserve duration. \
                            Finish can be adjusted separately
                            """
                        )
                            .font(.footnote).foregroundStyle(.secondary)
                        if !isValid
                        {
                            Text(
                                """
                                Keep at least one time. Finish must be after Start when both are timed
                                """
                            )
                                .font(.footnote).foregroundStyle(.red)
                        }
                    }
                }
                if let failureMessage
                {
                    Text(failureMessage).font(.footnote).foregroundStyle(.red)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PlenactCalendarPalette.paper(colorScheme).ignoresSafeArea())
            .toolbarBackground(PlenactCalendarPalette.paper(colorScheme), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle(choosingTime ? "Choose another time" : "A change of plans?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button(choosingTime ? "Back" : "Cancel") {
                        if choosingTime {
                            start = request.initialStart
                            finish = request.initialFinish
                            usesStart = request.original.startDate != nil && request.original.startDateKind.includesTime
                            usesFinish = request.original.dueDate != nil && request.original.dueDateKind.includesTime
                            failureMessage = nil
                            choosingTime = false
                        } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction)
                {
                    if choosingTime {
                    Button("Reschedule")
                    {
                        if onSave(usesStart ? start : nil, usesFinish ? finish : nil) { dismiss() }
                    }
                    .disabled(!isValid)
                    .accessibilityIdentifier("day.reschedule.save")
                    }
                }
            }
            .onChange(of: start)
            { previous, next in
                guard choosingTime, usesStart, usesFinish, finish > previous else { return }
                finish = next.addingTimeInterval(finish.timeIntervalSince(previous))
            }
        }
        .tint(PlenactCalendarPalette.teal(colorScheme))
        .environment(\.calendar, request.calendar)
        .environment(\.timeZone, request.calendar.timeZone)
        .presentationDetents([.large])
        .interactiveDismissDisabled()
    }
}


extension TodayListDetailView
{
    ///
    /// @fcn        TodayListDetailView.quickNavigation(_:)
    /// @brief      Let a hosting navigation session replace destinations without nested modal
    ///             covers
    /// @details    Sets `copy` and `copy.onQuickNavigate` before returning
    ///
    /// @param[in]  action  Callback for action
    ///
    /// @return     (Self) quick navigation
    ///
    func quickNavigation(_ action: ((WorkspaceListReference) -> Void)?) -> Self
    {
        var copy = self
        copy.onQuickNavigate = action
        return copy
    }
}
