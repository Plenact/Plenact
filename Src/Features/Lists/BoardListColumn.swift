// -------------------------------------------------------------------------------------------------
// @file       BoardListColumn.swift
// @brief      One Board List column and its canonical Card rows
// @details    Composes List headings, previews, creation controls, and row actions while retaining
//             native List identity and owner callbacks
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


// -------------------------------------- MARK: - Kanban List ----------------------------------- //


///
/// Displays one kanban list and its cards
///
/// @section    Purpose
///     Keep a list title, list metadata, add-card action, and vertically scrollable card collection
///     together
///
struct KanbanListView: View
{
    @Environment(\.workspaceCompletionFilter) private var completionFilter

    ///
    /// @fcn        KanbanListView.hidesCompletedCards
    /// @brief      Check whether KanbanListView hides completed cards
    /// @details    Evaluates `completionFilter?.hidden ?? false`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var hidesCompletedCards: Bool { completionFilter?.hidden ?? false }
    @Environment(\.accessibilityReduceMotion) private var reduceCompletionMotion
    @State private var completing = Set<Int>()

    ///
    /// @fcn        KanbanListView.visibleCards
    /// @brief      Resolve visible cards for KanbanListView
    /// @details    Returns `DaySections.visible(list.cards, hidingCompleted: hidesCompletedCards,
    ///             retaining: completing)`
    ///
    /// @return     ([KanbanCard]) visible cards
    ///
    private var visibleCards: [KanbanCard] {
        DaySections.visible(list.cards, hidingCompleted: hidesCompletedCards, retaining: completing)
    }

    ///
    /// @fcn        KanbanListView.showsAllComplete
    /// @brief      Check whether KanbanListView shows all complete
    /// @details    Evaluates `hidesCompletedCards && visibleCards.isEmpty &&
    ///             CompletedCardDisplay.allComplete(list.cards)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsAllComplete: Bool { hidesCompletedCards && visibleCards.isEmpty && CompletedCardDisplay.allComplete(list.cards) }

    ///
    /// @fcn        KanbanListView.toggleWithFeedback(_:)
    /// @brief      Toggle with feedback
    /// @details    Uses `card.isTitleChecked`
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Void) No return value
    ///
    private func toggleWithFeedback(_ card: KanbanCard) {
        if hidesCompletedCards && !card.isTitleChecked {
            holdCompletionRow(card.id, in: $completing, reduceMotion: reduceCompletionMotion)
        }
        toggleCardTitle(card.id)
    }


    @State private var confirmsCheckmarkReset = false           /* Confirms checkmark reset */

    @State private var checkmarkReset: ListCheckmarkReset?              /* Checkmark reset */
    @Environment(\.boardViewportMemory) private var viewportMemory      /* Viewport memory */

    @Environment(\.cardMovementSource) private var draftCollectionID    /* Draft collection ID */


    ///
    /// Identifies the modal sheet currently presented by a kanban list
    ///
    /// @section    Purpose
    ///     Distinguish list actions from new-card entry
    ///
    private enum ActiveSheet: String, Identifiable
    {
        case listActions
        case newCard

        ///
        /// @fcn        KanbanListView.ActiveSheet.id
        /// @brief      Identify the list's active modal presentation
        /// @details    Uses the enum raw value to distinguish actions from new-card entry
        ///
        /// @return     (String) stable sheet identity
        ///
        /// @post       Presentation state remains unchanged
        ///
        var id: String          /* Record or view identity */
        {
            rawValue
        }               /* Stable sheet identity */
    }


    let list: KanbanList        /* The kanban list data rendered by the view                      */
    /// Maximum vertical space available to the list's card collection
    let availableListHeight: CGFloat                    /* Vertical viewport space available to this list panel           */
    let displaySettings:     BoardDisplaySettings       /* The board's display settings affecting card and list rendering */
    /// Layout preset that controls the list's card dimensions
    let presentation:       BoardPresentation                                           /* Board layout controlling list density and dimensions           */
    let labelLibrary:       LabelLibrary                                                /* Shared categorized labels available to the cards               */
    let toggleCardTitle:    (Int) -> Void                                               /* The action invoked to toggle the title of a card               */
    let canMoveEarlier:     Bool                                                        /* Indicates whether the list can be moved earlier in the board   */
    let canMoveLater:       Bool                                                        /* Indicates whether the list can be moved later in the board     */
    let onAddCard:          (QuickCaptureSubmission) -> Bool                            /* The action invoked to add a new card to the list               */
    let onCopyList:         ()                       -> Void                            /* The action invoked to copy the list                            */
    var onMoveToBoard:      (()                      -> Void)? = nil                    /* Move to board callback                                         */
    let onMoveList:         (Int)                    -> Void                            /* The action invoked to move the list by a specified offset      */
    let onSortList:         (Bool)                   -> Void                            /* The action invoked to sort the list based on a specified order */
    let onArchiveCompleted: ()                       -> Void                            /* The action invoked to archive all completed cards in the list  */
    /// Archived cards retained by this list
    @Binding var archivedCards: [KanbanCard]    /* Retained records belonging to this list's archive */
    /// Requests restoration of an archived card by identity
    let onRestoreArchivedCard: (Int) -> Void    /* Restores a retained card to the active list              */
    let onDeleteArchivedCard:  (Int) -> Void    /* Confirmed removal of a retained card                     */
    var canRemoveList: Bool = true              /* Allows whole-list archive and deletion                   */
    let onArchiveList:         ()    -> Bool    /* The action invoked to archive the entire list            */
    let onDeleteList:          ()    -> Void    /* Confirmed removal of this list and its retained content  */
    let onDeleteCard:          (Int) -> Void    /* The action invoked to delete a card at a specified index */
    var onSwipeDelete: ((KanbanCard) -> Void)? = nil
    /// Requests archival of an active card by identity
    let onArchiveCard: (Int)        -> Bool     /* Archives an active card by identity                */
    let onUpdateCard:  (KanbanCard) -> Void     /* The action invoked to save edited card information */
    let onMoveCard:    (Int, Int)   -> Void     /* Move a card to a destination index in this list    */
    /// Reports list-reorder drag updates to the owning board
    let onListDragChanged: (DragGesture.Value?) -> Void         /* Reports list-reorder gesture samples to the Board */
    /// Reports completion or cancellation of a list-reorder drag
    let onListDragEnded:  () -> Void                    /* Ends the parent Board's list-reorder session            */
    var draggedCardID:    Int?            = nil         /* Active native-drag record identity                      */
    var dropBeforeCardID: Int?            = nil         /* Card identity marking the current insertion boundary    */
    var isCardDropTarget                  = false       /* Whether this list contains the current insertion target */
    var onCardDragBegan: (Int, CGPoint) -> Void =       /* Card drag began callback */
    {
        _, _ in
    }           /* Reports a card identity and initial global pointer           */

    var onCardDragChanged: (Int, CGPoint) -> Void =     /* Card drag changed callback */
    {
        _, _ in
    }           /* Reports a card identity and updated global pointer           */

    var onCardDragEnded: (Int, Bool, CGPoint?) -> Void =        /* Card drag ended callback */
    {
        _, _, _ in
    }                   /* Ends a card drag with commit intent and final pointer        */

    var cardDragToken                 = ""      /* Board-session token shared by drag sources and drop surfaces */
    var onCardDrop: (CGPoint) -> Bool =         /* Card drop callback                                           */
    {
        _ in
        false
    }           /* Commits a native drop at its global pointer position         */

    var cardMoveDestinations: [KanbanList]       = []           /* Lists offered by the explicit card movement menu */
    var onMoveCardToList:     (Int, Int) -> Void =              /* Move card to list callback                       */
    {
        _, _ in
    }           /* Moves a selected card to the requested list identity         */

    @State private var inlineCaptureDraft = InlineListCaptureDraft()                                    /* Inline capture draft    */
    @State private var guidanceInteractionRequest = 0
    @State private var guidanceVisible    = false                                                       /* Guidance visible        */
    @State private var guidanceFooterVisible: Bool?                                                     /* Guidance footer visible */
    var onEditList:                           ((String, String, ItemPresentation) -> Bool)? =           /* Edit list callback      */
        nil
    var isNamingNewList                                                                     =           /* Naming New List state   */
        false
    var onFinishNaming: () -> Void                                                          =           /* Finish naming callback  */
    {
    }

    var onOpenDayView: (() -> Void)?                  = nil                     /* Open day view callback        */
    @State private var opensDayAfterDismissal         = false                   /* Opens day after dismissal     */
    var boardAppearance: BoardAppearance              = BoardAppearance()       /* Board appearance              */
    var onAppearance:    ((ItemAppearance?) -> Bool)? = nil                     /* Publish appearance choices    */
    var showsListCounts = true
    var isWeekColumn = false
    var isPastDay = false
    @Environment(\.colorScheme) private var dayColorScheme
    var isCurrentDay                                  = false                   /* Current Day state             */
    var weekShortcuts: [WorkspaceListDestination] = []
    var isCenteredColumn = true
    @State var shortcutPull = WeekShortcutPull()

    ///
    /// @fcn        KanbanListView.allowsShortcutPull
    /// @brief      Check whether KanbanListView allows shortcut pull
    /// @details    Requires available shortcuts and excludes conflicting drag and drop interactions
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var allowsShortcutPull: Bool {
        !weekShortcuts.isEmpty && draggedCardID == nil && !isCardDropTarget && !isHoldingList && editMode != .active
    }
    @State private var openedWeekShortcut: WorkspaceListReference?
    var assignedDate: Date?                           = nil                     /* Assigned date                 */
    var datedTitle:   String?                         = nil                     /* Dated title                   */
    var allowsBottomBoundary = true
    var hidesPanelHeader                              = false                   /* Hides panel header            */
    var listActionsRequest                            = 0                       /* List actions request          */
    var onConsumeListActions: () -> Void              =                         /* Consume list actions callback */
    {
    }


    ///
    /// @fcn        KanbanListView.styledListTitle
    /// @brief      Resolve styled list title for KanbanListView
    /// @details    Uses `datedTitle.dropFirst` and `title.append`
    ///
    /// @return     (AttributedString) styled list title
    ///
    private var styledListTitle: AttributedString       /* Styled list title */
    {
        var title = AttributedString(list.title)        /* User-facing title */

        title.font = .title3.weight(.bold)

        if let datedTitle
        {
            var date =                                                                  /* Date used by this operation */
                AttributedString(String(datedTitle.dropFirst(list.title.count)))

            date.font = .title3.weight(.regular).italic()
            date.foregroundColor = .secondary

            title.append(date)
        }

        return title
    }


    /// Explicit footer-menu format; nil preserves the List's normal creation default
    @State private var newItemPresentation: ItemPresentation?
    /// Opens card creation after the active list-actions sheet has dismissed
    @State private var opensNewCardAfterDismissal = false       /* Deferred creation request after another sheet closes */
    @State private var isWatching                 = false       /* Indicates whether the user is watching the list      */

    @State private var activeSheet: ActiveSheet?        /* The currently active sheet presented modally        */

    ///
    /// @fcn        KanbanListView.effectiveAppearance
    /// @brief      Resolve effective appearance for KanbanListView
    /// @details    Returns `boardAppearance.resolved(list.appearance)`
    ///
    /// @return     (ItemAppearance) effective appearance
    ///
    private var effectiveAppearance: ItemAppearance     /* Effective appearance */
    {
        boardAppearance.resolved(list.appearance)
    }

    ///
    /// @fcn        KanbanListView.usesNoteList
    /// @brief      Check whether KanbanListView uses note list
    /// @details    Evaluates `hidesPanelHeader && list.singleListViewMode == .noteList`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var usesNoteList: Bool      /* Uses note list */
    {
        hidesPanelHeader && list.singleListViewMode == .noteList
    }

    ///
    /// @fcn        KanbanListView.listTint
    /// @brief      Resolve list tint for KanbanListView
    /// @details    Returns `effectiveAppearance.listBackground ?? .neutral`
    ///
    /// @return     (KanbanListTint) list tint
    ///
    private var listTint: KanbanListTint        /* List tint */
    {
        effectiveAppearance.listBackground ?? .neutral
    }

    @State private var editMode:     EditMode = .inactive       /* Indicates whether the list is in edit mode */
    /// Measured height of the list header used to size its card collection
    @State private var headerHeight: CGFloat = 72       /* Measured list-header height with an initial estimate */
    /// Measured card heights keyed by stable card identity
    @State private var measuredCaptureHeight: CGFloat = 44
    @State private var measuredCardHeights: [Int: CGFloat] = [:]        /* Actual card-row heights keyed by identity */

    @State private var deletingCard: KanbanCard?        /* Swipe deletion awaiting confirmation       */
    /// Dynamic Type scaling factor applied to card content
    @ScaledMetric(relativeTo: .body) private var cardScale =    /* Card scale                                         */
    1.0                                                         /* Text-size scale applied to minimum card dimensions */
    /// Transient state indicating a list title is being held for reordering
    @GestureState private var isHoldingList = false     /* Long-press state enabling the list-reorder gesture */


    ///
    /// @fcn        KanbanListView.canOpenFocusedList
    /// @brief      Check whether the focused list can open in Day
    /// @details    Requires the parent to supply the Day presentation callback
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var canOpenFocusedList: Bool { onOpenDayView != nil }

    ///
    /// @fcn        KanbanListView.canOpenDatedDay
    /// @brief      Check whether KanbanListView can open dated day
    /// @details    Evaluates `assignedDate != nil && onOpenDayView != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var canOpenDatedDay: Bool           /* Open Dated Day availability */
    {
        assignedDate != nil && onOpenDayView != nil
    }

    ///
    /// @fcn        KanbanListView.dayOpeningLabel
    /// @brief      Resolve day opening label for KanbanListView
    /// @details    Uses `assignedDate.map`
    ///
    /// @return     (String) day opening label
    ///
    private var dayOpeningLabel: String         /* Day opening label */
    {
        assignedDate.map
        {
            (isCurrentDay ? "Today. Open " : "Open ") + $0.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
        }
        ?? "Open \(list.title)"
    }

    ///
    /// @fcn        KanbanListView.listSubtitle
    /// @brief      Present list subtitle in KanbanListView
    /// @details    Composes `Button`, `Text` and `Rectangle` for KanbanListView
    ///
    /// @return     (some View) list subtitle view
    ///
    @ViewBuilder private var listSubtitle: some View    /* List subtitle */
    {
        if canOpenDatedDay
        {
            Button
            {
                onOpenDayView?()
            }
            label:
            {
                Text(list.subtitle)
                .font(boardAppearance.resolvedSubtitleItalic(list: list.appearance) ? .caption.italic() : .caption)
                .foregroundStyle(.secondary).lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(dayOpeningLabel)
            .accessibilityHint("Opens this day's Day view. Back returns to this Week")
        }
        else
        {
            Text(list.subtitle)
                .font(boardAppearance.resolvedSubtitleItalic(list: list.appearance) ? .caption.italic() : .caption)
                .foregroundStyle(.secondary).lineLimit(1)
        }
    }


    ///
    /// @fcn        KanbanListView.listReorderGesture
    /// @brief      Sequence a title-area hold into horizontal Board-list dragging
    /// @details    Requires a 0.45-second hold within twelve points, then reports zero-threshold
    ///             drag geometry in the WeekListsViewport coordinate space
    ///
    /// @return     (some Gesture) hold/drag sequence with transient holding-state updates
    ///
    /// @post       Successful holds report optional drag values; ending calls onListDragEnded
    ///
    private var listReorderGesture: some Gesture                        /* List reorder gesture                                   */
    {                                                                   /* Long-press then drag sequence for reordering this list */
        LongPressGesture(minimumDuration: 0.45, maximumDistance: 12)
        .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(
            "WeekListsViewport"
        )))
        .updating($isHoldingList)
        {
            value, state, _ in
            if case .second(true, _) = value
            {
                state = true
            }
        }
        .onChanged
        {
            value in
            if case .second(true, let drag) = value
            {                                           /* Drag sample following a successful list long press */
                onListDragChanged(drag)
            }
        }
        .onEnded
        {
            _ in
            onListDragEnded()
        }
    }


    ///
    /// @fcn        KanbanListView.usesCompactCards(_:)
    /// @brief      Resolve whether an item uses compact Board detail
    /// @details    Applies the Board appearance resolver to the Card and List overrides without
    ///             changing their retained settings
    ///
    /// @param[in]  card  Canonical item whose resolved preview or navigation context is requested
    ///
    /// @return     (Bool) true when the effective Card detail choice is compact
    ///
    private func usesCompactCards(_ card: KanbanCard) -> Bool
    {
        boardAppearance.resolvedCardDetail(card: card.appearance, list: list.appearance) == .compact
    }


    ///
    /// @fcn        KanbanListView.cardHeight(for:)
    /// @brief      Calculate a scaled card preview height
    /// @details    Uses the compact height or the selected presentation's minimum height before
    ///             applying the card scale
    ///
    /// @param[in]  card  Card or note being inspected or changed
    ///
    /// @return     (CGFloat) compact or presentation-minimum height multiplied by the current card
    ///             scale
    ///
    private func cardHeight(for card: KanbanCard) -> CGFloat
    {
        (usesCompactCards(card) ? 64 : presentation.minimumCardHeight) * cardScale
    }


    ///
    /// @fcn        KanbanListView.fitsWeekRows
    /// @brief      Identify Week panels that should fit measured rows
    /// @details    Include standalone day columns and extra Week lists without a date
    ///
    /// @return     (Bool) Whether to use Week row sizing
    ///
    private var fitsWeekRows: Bool { isWeekColumn || isPastDay || isCurrentDay || !weekShortcuts.isEmpty }

    ///
    /// @fcn        KanbanListView.cardCollectionContentHeight
    /// @brief      Estimate the vertical space required by this list's rows
    /// @details    Uses measured card heights when available, scaled minimums for unmeasured rows,
    ///             44 points for dividers, and an allowance for the Add card row and spacing
    ///
    /// @return     (CGFloat) estimated collection height in points
    ///
    /// @post       No card order or layout state is modified
    ///
    private var cardCollectionContentHeight: CGFloat                            /* Card collection content height                  */
    {                                                                           /* Total card content height including row spacing */
        let rowHeight = visibleCards.reduce(CGFloat.zero)    /* Row height */
        {
        height, card in         /* Accumulated measured or estimated card heights  */
            if fitsWeekRows, let measured = measuredCardHeights[card.id], measured > 0
            {
                // Week columns should fit the rendered rows, including short inactive Cards.
                let compactDivider = card.isSectionDivider && boardAppearance.cardDetail == .compact
                let insets: CGFloat = card.isSectionDivider && usesNoteList ? 0 : (compactDivider ? 4 : 8)
                return height + measured + insets
            }
            return height
            + (card.isSectionDivider
                ? 44
                : (usesNoteList
                    ? (measuredCardHeights[card.id] ?? 72)
                    : max(measuredCardHeights[card.id] ?? 0, cardHeight(for: card))) + (usesNoteList ? 0 : 8))
        }


        let footer: CGFloat = isPastDay ? 16 : (fitsWeekRows ? measuredCaptureHeight + 8 + weekFooterSpacing : 64)
        let minimum: CGFloat = fitsWeekRows ? 44 : 88
        return max(minimum, rowHeight + footer + (showsAllComplete ? 168 : 0) + (guidanceVisible ? 220 : 0))
    }


    ///
    /// @fcn        KanbanListView.panelBottomPadding
    /// @brief      Resolve panel bottom padding for KanbanListView
    /// @details    Week columns include bottom space in their final row
    ///
    /// @return     (CGFloat) panel bottom padding
    ///
    private var panelBottomPadding: CGFloat { fitsWeekRows ? 0 : 24 }

    ///
    /// @fcn        KanbanListView.weekFooterSpacing
    /// @brief      Resolve Week footer spacing for KanbanListView
    /// @details    Keep the same inset below the Add row with shortcuts open or closed
    ///
    /// @return     (CGFloat) today footer spacing
    ///
    private var weekFooterSpacing: CGFloat { fitsWeekRows && !isPastDay ? 15 : 0 }

    ///
    /// @fcn        KanbanListView.shortcutHeight
    /// @brief      Resolve shortcut height for KanbanListView
    /// @details    Returns `availableListHeight - headerHeight < 260 ? 64 : 110`
    ///
    /// @return     (CGFloat) shortcut height
    ///
    private var shortcutHeight: CGFloat {
        availableListHeight - headerHeight < 260 ? 64 : 110
    }

    ///
    /// @fcn        KanbanListView.cardCollectionHeight
    /// @brief      Fit the card collection within remaining panel space
    /// @details    Subtracts the header and bottom allowance from available height, clamps
    ///             remaining space to at least one point, and caps it by estimated content height
    ///
    /// @return     (CGFloat) visible card-collection height
    ///
    /// @post       Header measurement and card content remain unchanged
    ///
    private var cardCollectionHeight: CGFloat           /* Card collection height                                       */
    {                                                   /* Card collection height capped by the remaining list viewport */
        let availableHeight = max(                                                      /* Available height */
            1, availableListHeight - (hidesPanelHeader ? 0 : headerHeight) - panelBottomPadding)        /* Vertical space remaining after header and panel padding      */

        // Today scrolls the shortcuts with the Cards. The panel ends at the footer anchor.
        let footer: CGFloat = !weekShortcuts.isEmpty && shortcutPull.isOpen ? shortcutHeight : 0
        return min(cardCollectionContentHeight + footer, availableHeight)
    }


    ///
    /// @fcn        KanbanListView.cardInsertionMarker(before:)
    /// @brief      Render the insertion boundary for the current card-drop target
    /// @details    Shows an accent line only when this list and boundary match the active
    ///             destination. The marker is noninteractive and hidden from accessibility
    ///
    /// @param[in]  cardID  Board-local identity of the card being dragged or moved
    ///
    /// @return     (some View) insertion line or empty view for an inactive boundary
    ///
    @ViewBuilder
    private func cardInsertionMarker(before cardID: Int?) -> some View
    {
        if isCardDropTarget && dropBeforeCardID == cardID
        {
            Rectangle().fill(Color.accentColor).frame(height: 4)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }


    ///
    /// @fcn        KanbanListView.cardDropSurface
    /// @brief      Present card drop surface in KanbanListView
    /// @details    Composes `BoardCardDropSurface` for KanbanListView
    ///
    /// @return     (some View) card drop surface view
    ///
    private var cardDropSurface: some View      /* Card drop surface                                        */
    {                                           /* Native drop receiver covering the list's card collection */
        BoardCardDropSurface(
            token: cardDragToken,
            isEnabled: editMode != .active,
            onChanged:
            {
                point in
                if let cardID = draggedCardID
                {                                       /* Active record identity paired with drop pointer updates */
                    onCardDragChanged(cardID, point)
                }
            },
            onDrop: onCardDrop)
    }




    ///
    /// @fcn        KanbanListView.panelHeader
    /// @brief      Compose the List title, subtitle, and header actions
    /// @details    Keeps header gestures and measurement in a separate compiler expression
    ///
    /// @return     (some View) the composed List panel content
    ///
    @ViewBuilder private var panelHeader: some View     /* Panel header */
    {
        if !hidesPanelHeader
        {
            VStack(alignment: .leading, spacing: 0)
            {
                HStack(alignment: .firstTextBaseline, spacing: 8)
                {
                    ItemAppearanceMark(appearance: list.headerAppearance())
                    if isNamingNewList
                    {
                        InlineBoardListTitle(
                            list: list,
                            onSave:
                            {
                                title in
                                onEditList?(title, list.subtitle, list.newItemPresentation) == true
                            }, onFinish: onFinishNaming
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                    }
                    else
                    {
                        Text(styledListTitle)
                        .modifier(PastDayDateHeader(isPast: isPastDay))
                        .font(.title3.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                    }

                    if isCurrentDay
                    {
                        Text("Today")
                        .font(.caption2.weight(.bold))
                        .lineLimit(1).fixedSize()
                        .foregroundStyle(Color(red: 0.39, green: 0.25, blue: 0.05))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(WeekDayHighlight.gold.opacity(0.25), in: Capsule())
                        .accessibilityHidden(true)
                    }

                    if showsListCounts
                    {
                        Text("\(list.cards.filter { !$0.isSectionDivider } .count)")
                        .fixedSize()
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .gesture(listReorderGesture, including: isNamingNewList ? .none : .all)
                .simultaneousGesture(
                    TapGesture().onEnded
                    {
                        if !isNamingNewList && canOpenFocusedList && !isHoldingList
                        {
                            onOpenDayView?()
                        }
                    }
                )
                .accessibilityElement(children: isNamingNewList ? .contain : .combine)
                .modifier(
                    DayHeaderAccessibility(label: dayOpeningLabel, action: canOpenFocusedList ? onOpenDayView : nil)
                )
                .accessibilityHint(
                    canOpenFocusedList
                    ? (canOpenDatedDay
                        ?
                            """
                            Opens this day. Back returns to this Week. Touch and hold to drag this \
                            list instead
                            """
                        :
                            """
                            Opens this list. Back returns to this Board. Touch and hold to drag \
                            this list instead
                            """
                        )
                    :
                        """
                        Touch and hold to drag this list. Keep holding near either screen edge to \
                        move across the board
                        """
                )
                .accessibilityActions {
                    if allowsShortcutPull {
                        Button(shortcutPull.isOpen ? "Hide List shortcuts" : "Show List shortcuts") {
                            shortcutPull.toggle()
                        }
                    }
                }
                .accessibilityAction(named: "Move earlier")
                {
                    if canMoveEarlier
                    {
                        onMoveList(-1)
                    }
                }

                .accessibilityAction(named: "Move later")
                {
                    if canMoveLater
                    {
                        onMoveList(1)
                    }
                }

                .onChange(of: isHoldingList)
                {
                    _, holding in
                    if !holding
                    {
                        onListDragEnded()
                    }
                }

                .sensoryFeedback(.selection, trigger: isHoldingList)
                HStack(spacing: 0)
                {
                    VStack(alignment: .leading, spacing: 3)
                    {
                        if presentation == .standard
                        {
                            listSubtitle
                                .opacity(isPastDay ? 0.80 : 1)
                        }
                    }

                    .frame(maxWidth: .infinity, alignment: .leading)

                    if isWatching
                    {
                        Image(systemName: "eye.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }


                    Button
                    {
                        activeSheet = .listActions
                    }
                    label:
                    {
                        Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }

                    .buttonStyle(.plain)
                    .accessibilityLabel("\(list.title) list actions")
                }
            }

            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 4)
            .background(isCurrentDay ? WeekDayHighlight.gold.opacity(0.16) : Color.clear)
            .itemBannerBackground(effectiveAppearance)
            .background
            {
                GeometryReader
                {
                    header in
                    Color.clear
                    .onAppear
                    {
                        headerHeight = header.size.height
                    }
                    .onChange(of: header.size.height)
                    {
                        _, height in

                        headerHeight = height
                    }
                }
            }
        }
    }


    ///
    /// @fcn        KanbanListView.cardCollection
    /// @brief      Compose the List guidance, Card rows, and capture footer
    /// @details    Preserves row identity, ordering, drag targets, and collection sizing
    ///
    /// @return     (some View) the composed List panel content
    ///
    private var cardCollection: some View
    {
        ScrollViewReader { proxy in
            cardRows(proxy)
        }
    }

    ///
    /// @fcn        KanbanListView.captureFooter
    /// @brief      Present capture footer in KanbanListView
    /// @details    Composes `InlineListCapture` for KanbanListView
    ///
    /// @return     (some View) capture footer view
    ///
    @ViewBuilder private var captureFooter: some View
    {
        if isPastDay
        {
            // Retain the native drop receiver even when a past day has no visible Cards.
            Color.clear.frame(height: 8).accessibilityHidden(true)
        }
        else
        {
            InlineListCapture(
                list: list, draft: $inlineCaptureDraft,
                textColor: boardAppearance.resolvedAddItemTextColor(list: list.appearance, title: list.title)?.color
                ?? .primary,
                isPresented: guidanceFooterVisible
                ?? (!list.cards.isEmpty || DefaultListTutorial.guidance(for: list.title) == nil),
                onCreate: onAddCard,
                onOpenComposer:
                {
                    newItemPresentation = nil
                    activeSheet = .newCard
                },
                keepsFocusAfterSubmit: false,
                onChoosePresentation:
                {
                    presentation in
                    newItemPresentation = presentation
                    activeSheet = .newCard
                }
            )
        }
    }

    ///
    /// @fcn        KanbanListView.cardRows(_:)
    /// @brief      Present card rows in KanbanListView
    /// @details    Includes “Delete Divider” in the rendered content
    ///
    /// @param[in]  proxy  Proxy (ScrollViewProxy)
    ///
    /// @return     (some View) card rows view
    ///
    private func cardRows(_ proxy: ScrollViewProxy) -> some View
    {
        List
        {
            SessionListGuidance(
                list: list, labels: labelLibrary,
                onReveal:
                {
                    guidanceVisible = true
                },
                onPresentationChange:
                {
                    guidanceFooterVisible = $0
                }, onVisibilityChange: { guidanceVisible = $0 }, interactionRequest: guidanceInteractionRequest
            )
            .environment(\.defaultMinListRowHeight, 0)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if showsAllComplete { CompletedListMessage() }
            ForEach(visibleCards)
            {
                card in

                if card.isSectionDivider
                {
                    DaySectionRow(card: card, cards: list.cards, onUpdate: onUpdateCard)
                    .id(card.id)
                    .accessibilityLabel(
                        card.visibleSectionHeading.map
                        {
                                                        "Edit section heading: " + $0
                        }
                        ?? (card.isSectionHeader ? "Edit section header" : "Edit section divider")
                    )
                    .background
                    {
                        if editMode != .active && !card.isSectionHeader
                        {
                            BoardCardDragSource(
                                token: cardDragToken,
                                onBegan:
                                {
                                    onCardDragBegan(card.id, $0)
                                },
                                onChanged:
                                {
                                    onCardDragChanged(card.id, $0)
                                },
                                onEnded:
                                {
                                    onCardDragEnded(card.id, false, nil)
                                })
                        }
                    }
                    .opacity(draggedCardID == card.id ? 0.45 : 1)
                    .overlay(alignment: .top)
                    {
                        cardInsertionMarker(before: card.id)
                    }
                    .background
                    {
                        GeometryReader
                        {
                            geometry in
                            if fitsWeekRows
                            {
                                Color.clear.preference(key: BoardCardHeightPreferenceKey.self,
                                    value: [card.id: geometry.size.height])
                            }
                            if draggedCardID != nil {
                                Color.clear.preference(
                                    key: BoardCardFramePreferenceKey.self,
                                    value: [card.id: geometry.frame(in: .global)])
                            }
                        }
                    }
                    .background
                    {
                        cardDropSurface
                    }
                    .contextMenu
                    {
                        ItemDisplayFormatMenu(card: card, onUpdate: onUpdateCard)
                        CardDestinationMenu(card: card)
                        Button("Delete Divider", systemImage: "trash", role: .destructive)
                        {
                            deletingCard = card
                        }
                    }

                    .accessibilityAction(named: "Delete Divider")
                    {
                        deletingCard = card
                    }
                    .listRowInsets(
                        usesNoteList
                        ? EdgeInsets()
                        : EdgeInsets(
                            top: boardAppearance.cardDetail == .compact ? 2 : 4, leading: 4,
                            bottom: boardAppearance.cardDetail == .compact ? 2 : 4, trailing: 4)
                    )
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                else
                {
                    NavigationLink(value: card)
                    {
                        Group
                        {
                            if usesNoteList
                            {
                                SingleListNoteRow(
                                    card: card, onToggle:
                                    {
                                        toggleWithFeedback(card)
                                    },
                                    onArchive:
                                    {
                                        _ = onArchiveCard(card.id)
                                    }, onDelete:
                                    {
                                        onDeleteCard(card.id)
                                    }, onUpdateCard: onUpdateCard)
                            }
                            else
                            {
                                KanbanCardView(
                                    card: card,
                                    height: cardHeight(for: card),
                                    displaySettings: displaySettings,
                                    cardBackground: boardAppearance.cardBackground,
                                    compactCards: usesCompactCards(card),
                                    titleColor: boardAppearance.resolvedTitleColor(
                                        card: card.appearance, list: list.appearance),
                                    supportingTextColor: boardAppearance.resolvedTextColor(
                                        card: card.appearance, list: list.appearance),
                                    listedOnDate: assignedDate,
                                    presentation: presentation,
                                    labelLibrary: labelLibrary,
                                    onUpdateCard: onUpdateCard,
                                    onDeleteCard:
                                    {
                                        onDeleteCard(card.id)
                                    },
                                    onArchiveCard:
                                    {
                                        _ = onArchiveCard(card.id)
                                    }
                                )
                                {
                                    toggleWithFeedback(card)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .background
                        {
                            GeometryReader
                            {
                                geometry in
                                Color.clear.preference(
                                    key: BoardCardHeightPreferenceKey.self,
                                    value: [card.id: geometry.size.height]
                                )
                            }
                        }
                    }

                    .buttonStyle(.plain)
                    .modifier(HideNavigationLinkIndicator())
                    .id(card.id)
                    .modifier(DaySectionRail(cardID: card.id, cards: list.cards))
                    .background
                    {
                        if editMode != .active
                        {
                            BoardCardDragSource(
                                token: cardDragToken,
                                onBegan:
                                {
                                    onCardDragBegan(card.id, $0)
                                },
                                onChanged:
                                {
                                    onCardDragChanged(card.id, $0)
                                },
                                onEnded:
                                {
                                    onCardDragEnded(card.id, false, nil)
                                })
                        }
                    }
                    .accessibilityActions
                    {
                        ForEach(cardMoveDestinations)
                        {
                            list in
                            Button("Move to \(list.title)")
                            {
                                onMoveCardToList(card.id, list.id)
                            }
                        }
                    }

                    .opacity(draggedCardID == card.id ? 0.45 : 1)
                    .overlay(alignment: .top)
                    {
                        cardInsertionMarker(before: card.id)
                    }
                    .background
                    {
                        GeometryReader
                        {
                            geometry in
                            if draggedCardID != nil {
                                Color.clear.preference(
                                    key: BoardCardFramePreferenceKey.self,
                                    value: [card.id: geometry.frame(in: .global)])
                            }
                        }
                    }
                    .background
                    {
                        cardDropSurface
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .background
                    {
                        if !hidesPanelHeader
                        {
                            BoardCardSwipeZone(onRowSwipe: rowSwipeObserved,
                                               enabled: editMode != .active)
                        }
                    }
                    .modifier(
                        ListItemSwipeDelete(
                            enabled: editMode != .active,
                            onRequest:
                            {
                                if let onSwipeDelete
                                {
                                    onSwipeDelete(card)
                                }
                                else
                                {
                                    deletingCard = card
                                }
                            }
                        )
                    )
                }
            }
            .onMove
            {
                sourceOffsets, destinationOffset in
                guard editMode == .active,
                let move = DaySections.visibleMove(
                    list.cards, sourceOffsets: sourceOffsets, destinationOffset: destinationOffset, visibleRows: visibleCards)
                else
                {
                    return
                }

                onMoveCard(move.id, move.index)
            }
            .moveDisabled(editMode != .active)


            captureFooter
            .onGeometryChange(for: CGFloat.self) { geometry in
                fitsWeekRows && !isPastDay ? geometry.size.height : 0
            } action: { height in
                if height > 0 { measuredCaptureHeight = height }
            }
            .background
            {
                cardDropSurface
            }
            .overlay(alignment: .top)
            {
                cardInsertionMarker(before: nil)
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4 + weekFooterSpacing, trailing: 8))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if !weekShortcuts.isEmpty && shortcutPull.isOpen {
                WeekTodayShortcuts(destinations: weekShortcuts, pull: shortcutPull) {
                    shortcutPull.close()
                    openedWeekShortcut = $0
                }
                .padding(.horizontal, 2)
                .frame(height: shortcutHeight)
                .anchorPreference(key: WeekShortcutTop.self, value: .top) { $0 }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .id("week.shortcuts")
                .transition(.opacity)
            }
        }

        // A Week column has no tutorial. Keep the List's native row selection
        // free of the guide's competing tap recognizer and state updates.
        .simultaneousGesture(guidanceVisible
            ? TapGesture().onEnded { guidanceInteractionRequest += 1 } : nil)
        .listStyle(.plain)
        // List sizes its rows from this environment; hidden guidance must occupy zero height
        .environment(\.defaultMinListRowHeight, 0)
        .environment(\.editMode, $editMode)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(weekShortcuts.isEmpty ? .automatic : .always, axes: .vertical)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .contentMargins(.bottom, !shortcutPull.isOpen && cardCollectionContentHeight > cardCollectionHeight ? 80 : 0, for: .scrollContent)
        .background(.clear)
        .frame(height: cardCollectionHeight)
        .background(BoardViewportScrollProbe(memory: viewportMemory, key: "list:\(list.id)",
            showsBottomBoundary: !shortcutPull.isOpen && presentation == .standard && allowsBottomBoundary,
            onScrollMotion: { moving in if moving && guidanceVisible { guidanceInteractionRequest += 1 } },
            shortcutPull: allowsShortcutPull ? shortcutPull : nil))
        // Native swipe presentation survives isEditing = false. Only departed Lists receive
        // a reset after Board scrolling settles; the incoming List keeps its native identity
        .id(swipeDismissalGeneration)
        .modifier(RevealCreatedContent(lists: [list], existingProxy: proxy))
        .onChange(of: shortcutPull.isOpen) { _, open in
            guard open else { return }
            withAnimation(reduceCompletionMotion ? nil : .spring(duration: 0.32, bounce: 0.12)) {
                proxy.scrollTo("week.shortcuts", anchor: .bottom)
            }
        }
        .onPreferenceChange(BoardCardHeightPreferenceKey.self)
        {
            heights in

            var updated = measuredCardHeights           /* Edited value to publish */

            updated.merge(heights, uniquingKeysWith:
                {
                    _, latest in
                    latest
                })
            if updated != measuredCardHeights
            {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) { measuredCardHeights = updated }
            }
        }

        .padding(.horizontal, 4)
        .padding(.bottom, panelBottomPadding)
    }


    ///
    /// @fcn        KanbanListView.body
    /// @brief      Compose a list panel with card rows, ordering, and action sheets
    /// @details    Measures the title header, supports hold-to-drag and accessible list movement,
    ///             and wires card completion/edit/archive/delete plus native row reordering.
    ///             List Actions Add card dismisses that sheet before presenting the creation form
    ///
    /// @return     (some View) tinted, height-limited list panel with modal actions
    /// @pre        The parent installs KanbanCard destinations and supplies consistent list callbacks
    /// @post       Content edits delegate to the parent; tint/watch and edit mode remain local.
    ///             Ending the hold resets drag through the parent callback
    ///
    @Environment(\.boardRowSwipeObserved) private var rowSwipeObserved
    @Environment(\.boardSwipeDismissalGeneration) private var swipeDismissalGeneration

    ///
    /// @fcn        KanbanListView.listPanel
    /// @brief      Present list panel in KanbanListView
    /// @details    Composes `VStack`, `GeometryReader` and `RoundedRectangle` for KanbanListView
    ///
    /// @return     (some View) list panel view
    ///
    private var listPanel: some View
    {                           /* List panel and card collection */
        VStack(spacing: 0)
        {
            panelHeader
            cardCollection
        }

        .backgroundPreferenceValue(WeekShortcutTop.self) { anchor in
            GeometryReader { proxy in
                panelBackground.frame(height: WeekShortcutTop.height(anchor, in: proxy))
            }
            .allowsHitTesting(false)
        }
        .overlayPreferenceValue(WeekShortcutTop.self) { anchor in
            GeometryReader { proxy in
                let bottom = WeekShortcutTop.height(anchor, in: proxy)
                panelBorder.frame(height: bottom)
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(usesNoteList ? 0 : 0.18), radius: 10, y: 5)
    }

    ///
    /// @fcn        KanbanListView.panelBackground
    /// @brief      Present panel background in KanbanListView
    /// @details    Composes `ZStack`, `Color` and `StudioSurfaceView` for KanbanListView
    ///
    /// @return     (some View) panel background view
    ///
    private var panelBackground: some View
    {
        ZStack
        {
            (usesNoteList ? Color(.systemBackground) : listTint.color).opacity(
                effectiveAppearance.resolvedListBackgroundOpacity)
            if let surface = list.appearance?.studioSurface
            {
                StudioSurfaceView(surface: surface)
            }
            if isPastDay
            {
                (dayColorScheme == .dark
                    ? Color(red: 0.42, green: 0.39, blue: 0.33)
                    : Color(red: 0.85, green: 0.81, blue: 0.72))
                    .opacity(dayColorScheme == .dark ? 0.16 : 0.22)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    ///
    /// @fcn        KanbanListView.panelBorder
    /// @brief      Present panel border in KanbanListView
    /// @details    Composes `RoundedRectangle` for KanbanListView
    ///
    /// @return     (some View) panel border view
    ///
    private var panelBorder: some View
    {
        Color.clear
        .overlay
        {
            RoundedRectangle(cornerRadius: 18)
            .stroke(isCardDropTarget ? Color.accentColor : .clear, lineWidth: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }

        .overlay
        {
            if isCurrentDay && !hidesPanelHeader
            {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isCardDropTarget ? Color.accentColor : WeekDayHighlight.gold, lineWidth: 4)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    ///
    /// @fcn        KanbanListView.body
    /// @brief      Build the kanban list view interface
    /// @details    Includes “Cancel” in the rendered content
    ///
    /// @return     (some View) kanban list view content
    ///
    var body: some View
    {
        listPanel
        .onChange(of: isCenteredColumn) { _, centered in
            if !centered { shortcutPull.close() }
        }
        .onChange(of: allowsShortcutPull) { _, enabled in
            if !enabled { shortcutPull.close() }
        }
        .onDisappear { shortcutPull.close() }
        .fullScreenCover(item: $openedWeekShortcut) { reference in
            WorkspacePinnedListView(reference: reference, returnDestinationTitle: "Week")
                .environment(\.workspaceBottomBarHeight, 0)
        }
        .confirmationDialog(
            "Delete \(deletingCard?.word ?? "card")?",
            isPresented: Binding(
                get:
                {
                    deletingCard != nil
                }, set:
                {
                    if !$0
                    {
                        deletingCard = nil
                    }
                }
            ), titleVisibility: .visible
        )
        {
            Button("Delete \(deletingCard?.presentation.title ?? "item")", role: .destructive)
            {
                if let target = deletingCard,
                list.cards.contains(where:
                    {
                        $0.id == target.id && $0.createdAt == target.createdAt
                    })
                {
                    onDeleteCard(target.id)
                }


                deletingCard = nil
            }


            Button("Cancel", role: .cancel)
            {
                deletingCard = nil
            }
        }
        message:
        {
            Text(
                """
                Permanently deletes this item, its details, and its bookmark. This cannot be \
                undone
                """
            )
        }

        .onChange(of: listActionsRequest, initial: true)
        {
            _, request in
            guard request > 0 else
            {
                return
            }

            activeSheet = .listActions

            onConsumeListActions()
        }
        .onChange(of: ListCheckmarkReset.values(in: list))
        {
            _, _ in
            if checkmarkReset?.canRestore(list) == false
            {
                checkmarkReset = nil
            }
        }
        .environment(\.studioCardSurface, list.appearance?.studioCardSurface ?? boardAppearance.studioCardSurface)
        .environment(\.inheritedSubtitleItalic, boardAppearance.resolvedSubtitleItalic(list: list.appearance))
        .onDisappear
        {
            checkmarkReset = nil
        }
        .sheet(
            item: $activeSheet,
            onDismiss:
            {
                if opensDayAfterDismissal
                {
                    opensDayAfterDismissal = false

                    onOpenDayView?()
                    return
                }

                guard opensNewCardAfterDismissal else
                {
                    return
                }

                opensNewCardAfterDismissal = false
                activeSheet = .newCard
            }
        )
        {
            presentedSheet in
            switch presentedSheet
            {
            case .listActions:
                KanbanListActionsSheet(
                    checkmarkReset: $checkmarkReset,
                    onUpdateCard: onUpdateCard,
                    list: list,
                    canMoveEarlier: canMoveEarlier,
                    canMoveLater: canMoveLater,
                    isWatching: $isWatching,
                    isPastDay: isPastDay,
                    onAddItem:
                    {
                        presentation in
                        newItemPresentation = presentation
                        opensNewCardAfterDismissal = true
                        activeSheet = nil
                    },
                    onCopyList: onCopyList,
                    onMoveToBoard: onMoveToBoard,
                    onMoveList: onMoveList,
                    onSortList: onSortList,
                    cardEditMode: $editMode,
                    onArchiveCompleted: onArchiveCompleted,
                    archivedCards: $archivedCards,
                    onRestoreArchivedCard: onRestoreArchivedCard,
                    onDeleteArchivedCard: onDeleteArchivedCard,
                    canRemoveList: canRemoveList,
                    onArchiveList: onArchiveList,
                    onDeleteList: onDeleteList,
                    onEditList: onEditList,
                    onAppearance: onAppearance,
                    inheritedAddItemTextColor: boardAppearance.resolvedAddItemTextColor(list: nil, title: list.title)?
                    .color ?? .primary,
                    onOpenDayView: onOpenDayView == nil
                    ? nil
                    :
                    {
                        opensDayAfterDismissal = true
                        activeSheet = nil
                    }
                )
                .databaseActivityOverlay()
            case .newCard:
                ListItemComposer(
                    list: list, draftKey: ListCreationDraft.key(collectionID: draftCollectionID, listID: list.id),
                    initialTitle: inlineCaptureDraft.title,
                    initialPresentation: newItemPresentation,
                    onCreate:
                    {
                        capture in
                        guard onAddCard(capture) else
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
    }
}


///
/// Leave all non-past header styling inherited exactly as before.
///
/// @section    Purpose
///     Distinguish a past day from today's active planning surface
///
private struct PastDayDateHeader: ViewModifier
{
    let isPast: Bool

    ///
    /// @fcn        PastDayDateHeader.body(content:)
    /// @brief      Apply the past day date header modifier
    /// @details    Uses `content.foregroundStyle`
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) past day date header content
    ///
    @ViewBuilder func body(content: Content) -> some View
    {
        if isPast { content.foregroundStyle(.secondary) }
        else { content }
    }
}

///
/// Track the bottom of the painted panel without resizing the scroll view during a drag.
///
/// @section    Purpose
///     Locate the upper edge of the shortcut area below today's list
///
private struct WeekShortcutTop: PreferenceKey
{
    ///
    /// @fcn        WeekShortcutTop.defaultValue
    /// @brief      Resolve default value for WeekShortcutTop
    /// @details    Returns `nil`
    ///
    /// @return     (Anchor<CGPoint>?) default value when available
    ///
    static var defaultValue: Anchor<CGPoint>? { nil }

    ///
    /// @fcn        WeekShortcutTop.reduce(value:nextValue:)
    /// @brief      Handle reduce for WeekShortcutTop
    /// @details    Sets `value` before returning
    ///
    /// @param[in,out] value      Input value
    /// @param[in]     nextValue  Callback for next value
    ///
    /// @return     (Void) No return value
    ///
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
        value = nextValue() ?? value
    }


    ///
    /// @fcn        WeekShortcutTop.height(_:in:)
    /// @brief      Resolve height for WeekShortcutTop
    /// @details    Uses `min` and `max`
    ///
    /// @param[in]  anchor  Anchor (Anchor<CGPoint>?)
    /// @param[in]  proxy   Proxy (GeometryProxy)
    ///
    /// @return     (CGFloat) height
    ///
    static func height(_ anchor: Anchor<CGPoint>?, in proxy: GeometryProxy) -> CGFloat {
        guard let anchor else { return proxy.size.height }
        return min(proxy.size.height, max(0, proxy[anchor].y))
    }
}

///
/// Sit on the Week background, clear of the List border and Card drop targets.
///
/// @section    Purpose
///     Open common planning destinations from today's Week list
///
private struct WeekTodayShortcuts: View
{
    let destinations: [WorkspaceListDestination]
    let pull: WeekShortcutPull
    let open: (WorkspaceListReference) -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressing = false

    ///
    /// @fcn        WeekTodayShortcuts.body
    /// @brief      Build the week today shortcuts interface
    /// @details    Composes `ViewThatFits` for WeekTodayShortcuts
    ///
    /// @return     (some View) week today shortcuts content
    ///
    var body: some View
    {
        ViewThatFits(in: .vertical)
        {
            row(showsLabels: true)
            row(showsLabels: false)
        }
        .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
        .opacity(pull.isFading ? 0 : 1)
        .task(id: pressing || voiceOver) {
            await pull.dismissIfIdle(paused: pressing || voiceOver || UIAccessibility.isSwitchControlRunning,
                                     reduceMotion: reduceMotion)
        }
    }

    ///
    /// @fcn        WeekTodayShortcuts.row(showsLabels:)
    /// @brief      Present row in WeekTodayShortcuts
    /// @details    Composes `HStack`, `ForEach` and `Button` for WeekTodayShortcuts
    ///
    /// @param[in]  showsLabels  Shows labels (Bool)
    ///
    /// @return     (some View) row view
    ///
    private func row(showsLabels: Bool) -> some View
    {
        HStack(alignment: .top, spacing: 4)
        {
            ForEach(destinations) { destination in
                let owner = destination.owner
                Button { open(destination.reference) } label: {
                    VStack(spacing: 4)
                    {
                        Group {
                            if owner.isBrew {
                                PlenactTeapot(steaming: false).frame(width: 32, height: 32)
                            } else {
                                Image(systemName: destination.list.appearance?.icon?.rawValue ?? owner.icon.rawValue)
                                    .font(.system(size: 24, weight: .medium))
                            }
                        }
                        .frame(height: 34)
                        .foregroundStyle(destination.list.resolvedIconColor(collectionColor: owner.color)?.color
                            ?? owner.libraryIdentityColor)
                        .brightness(0.32)
                        if showsLabels {
                            Text(owner.title).font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            Text("\(owner.cardCount)").font(.caption2).foregroundStyle(.white.opacity(0.85))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ShortcutPressStyle(pressing: $pressing))
                .accessibilityLabel(owner.title)
                .accessibilityValue("\(owner.cardCount) items")
                .accessibilityIdentifier("week.today." + owner.title)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

///
/// Observe the native button press without adding a gesture to the scrolling List.
///
/// @section    Purpose
///     Give feedback while a shortcut is pressed
///
private struct ShortcutPressStyle: ButtonStyle
{
    @Binding var pressing: Bool

    ///
    /// @fcn        ShortcutPressStyle.makeBody(configuration:)
    /// @brief      Present make body in ShortcutPressStyle
    /// @details    Uses `configuration.isPressed`
    ///
    /// @param[in]  configuration  Configuration (Configuration)
    ///
    /// @return     (some View) make body view
    ///
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.65 : 1)
            .onChange(of: configuration.isPressed) { _, pressed in pressing = pressed }
            .onDisappear { if configuration.isPressed { pressing = false } }
    }
}

///
/// Observe only direct finger travel beyond the end of the native List. Momentum, programmatic
/// scrolling and Card drags cannot arm the shortcuts.
///
/// @section    Purpose
///     Distinguish deliberate travel past the list boundary from normal scrolling
///
@MainActor @Observable
final class WeekShortcutPull: NSObject
{
    static let threshold: CGFloat = 44
    private(set) var progress: CGFloat = 0
    private(set) var isOpen = false
    private(set) var isFading = false

    ///
    /// @fcn        WeekShortcutPull.dismissIfIdle(paused:reduceMotion:sleep:)
    /// @brief      Dismiss if idle
    /// @details    Requires `isOpen, !Task.isCancelled` before continuing
    ///
    /// @param[in]  paused        Paused (Bool)
    /// @param[in]  reduceMotion  Reduce motion (Bool)
    /// @param[in]  sleep         Callback for sleep
    ///
    /// @return     (Void) No return value
    ///
    func dismissIfIdle(paused: Bool, reduceMotion: Bool,
                       sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) async {
        guard isOpen, !Task.isCancelled else { return }
        isFading = false
        guard !paused else { return }
        do {
            try await sleep(.seconds(1.5))
            guard isOpen, !Task.isCancelled else { return }
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.3)) { isFading = true }
                try await sleep(.milliseconds(300))
            }
            guard isOpen, !Task.isCancelled else { return }
            close()
        } catch {
            // The row disappeared or a new press took ownership of the countdown.
        }
    }


    @ObservationIgnored private(set) weak var scroll: UIScrollView?
    @ObservationIgnored private var origin: CGFloat = 0
    @ObservationIgnored private var didPulse = false

    ///
    /// @fcn        WeekShortcutPull.attach(to:)
    /// @brief      Connect the pull gesture to the list
    /// @details    Requires `self.scroll !== scroll` before continuing
    ///
    /// @param[in]  scroll  Scroll (UIScrollView)
    ///
    /// @return     (Void) No return value
    ///
    func attach(to scroll: UIScrollView) {
        guard self.scroll !== scroll else { return }
        detach()
        self.scroll = scroll
        scroll.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
    }


    ///
    /// @fcn        WeekShortcutPull.detach
    /// @brief      Handle detach for WeekShortcutPull
    /// @details    Uses `scroll?.panGestureRecognizer.removeTarget`
    ///
    /// @return     (Void) No return value
    ///
    func detach() {
        scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
        scroll = nil
    }


    ///
    /// @fcn        WeekShortcutPull.pan(_:)
    /// @brief      Handle pan for WeekShortcutPull
    /// @details    Uses `gesture.translation` and `gesture.state`
    ///
    /// @param[in]  gesture  Gesture (UIPanGestureRecognizer)
    ///
    /// @return     (Void) No return value
    ///
    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        guard let scroll else { return }
        let bottom = max(-scroll.adjustedContentInset.top,
            scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
        let translation = gesture.translation(in: scroll)
        switch gesture.state {
        case .began:
            begin(overscroll: scroll.contentOffset.y - bottom)
        case .changed:
            update(overscroll: scroll.contentOffset.y - bottom, translation: translation)
        case .ended:
            finish()
        case .cancelled, .failed:
            progress = 0
        default: break
        }
    }


    ///
    /// @fcn        WeekShortcutPull.begin(overscroll:)
    /// @brief      Begin tracking travel at the bottom of today's list
    /// @details    Sets `origin`, `didPulse` and `progress` before returning
    ///
    /// @param[in]  overscroll  Overscroll (CGFloat)
    ///
    /// @return     (Void) No return value
    ///
    func begin(overscroll: CGFloat) {
        origin = max(0, overscroll)
        didPulse = false
        progress = 0
    }


    ///
    /// @fcn        WeekShortcutPull.update(overscroll:translation:)
    /// @brief      Update the shortcut reveal as the finger moves
    /// @details    Sets `progress`, `distance` and `didPulse` before returning
    ///
    /// @param[in]  overscroll   Overscroll (CGFloat)
    /// @param[in]  translation  Translation (CGPoint)
    ///
    /// @return     (Void) No return value
    ///
    func update(overscroll: CGFloat, translation: CGPoint) {
        guard abs(translation.y) > abs(translation.x) else { progress = 0; return }
        if isOpen {
            if translation.y > 16 { close() }
            return
        }
        let distance = min(-translation.y, overscroll - origin)
        progress = min(1, max(0, distance / Self.threshold))
        if progress == 1 && !didPulse {
            didPulse = true
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }


    ///
    /// @fcn        WeekShortcutPull.finish
    /// @brief      Resolve the shortcut reveal when tracking ends
    /// @details    Sets `isOpen` and `progress` before returning
    ///
    /// @return     (Void) No return value
    ///
    func finish() {
        if progress == 1 { isOpen = true }
        progress = 0
    }


    ///
    /// @fcn        WeekShortcutPull.close
    /// @brief      Hide the Week shortcuts
    /// @details    Sets `progress`, `isOpen` and `isFading` before returning
    ///
    /// @return     (Void) No return value
    ///
    func close() {
        progress = 0
        isOpen = false
        isFading = false
    }


    ///
    /// @fcn        WeekShortcutPull.toggle
    /// @brief      Switch the visibility of the Week shortcuts
    /// @details    Sets `progress` and `isOpen` before returning
    ///
    /// @return     (Void) No return value
    ///
    func toggle() {
        if isOpen { close(); return }
        progress = 0
        isOpen = true
    }
}
