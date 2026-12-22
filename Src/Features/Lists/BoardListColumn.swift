// --------------------------------------------------------------------------------------------------
// @file       BoardListColumn.swift
// @brief      One Board List column and its canonical Card rows
// @details    Composes List headings, previews, creation controls, and row actions while retaining
//             native List identity and owner callbacks
//
// --------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


// -------------------------------------- MARK: - Kanban List ----------------------------------- //


///
/// Displays one kanban list and its cards
///
/// @section    Purpose
///     Keep a list title, list metadata, add-card action, and vertically scrollable card collection together
///
struct KanbanListView: View
{
    @Environment(\.workspaceCompletionFilter) private var completionFilter
    private var hidesCompletedCards: Bool { completionFilter?.hidden ?? false }
    @Environment(\.accessibilityReduceMotion) private var reduceCompletionMotion
    @State private var completing = Set<Int>()
    private var visibleCards: [KanbanCard] {
        DaySections.visible(list.cards, hidingCompleted: hidesCompletedCards, retaining: completing)
    }
    private var showsAllComplete: Bool { hidesCompletedCards && visibleCards.isEmpty && CompletedCardDisplay.allComplete(list.cards) }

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
    var onMoveSection: (Int, Int) -> Void =             /* Move section callback                                   */
    {
        _, _ in
    }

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
    var isPastDay = false
    @Environment(\.colorScheme) private var dayColorScheme
    var isCurrentDay                                  = false                   /* Current Day state             */
    var weekShortcuts: [WorkspaceListDestination] = []
    @State private var openedWeekShortcut: WorkspaceListReference?
    var assignedDate: Date?                           = nil                     /* Assigned date                 */
    var datedTitle:   String?                         = nil                     /* Dated title                   */
    var allowsBottomBoundary = true
    var hidesPanelHeader                              = false                   /* Hides panel header            */
    var listActionsRequest                            = 0                       /* List actions request          */
    var onConsumeListActions: () -> Void              =                         /* Consume list actions callback */
    {
    }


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

    private var effectiveAppearance: ItemAppearance     /* Effective appearance */
    {
        boardAppearance.resolved(list.appearance)
    }

    private var usesNoteList: Bool      /* Uses note list */
    {
        hidesPanelHeader && list.singleListViewMode == .noteList
    }

    private var listTint: KanbanListTint        /* List tint */
    {
        effectiveAppearance.listBackground ?? .neutral
    }

    @State private var editMode:     EditMode = .inactive       /* Indicates whether the list is in edit mode */
    /// Measured height of the list header used to size its card collection
    @State private var headerHeight: CGFloat = 72       /* Measured list-header height with an initial estimate */
    /// Measured card heights keyed by stable card identity
    @State private var measuredCardHeights: [Int: CGFloat] = [:]        /* Actual card-row heights keyed by identity */

    @State private var deletingCard: KanbanCard?        /* Swipe deletion awaiting confirmation       */
    /// Dynamic Type scaling factor applied to card content
    @ScaledMetric(relativeTo: .body) private var cardScale =    /* Card scale                                         */
    1.0                                                         /* Text-size scale applied to minimum card dimensions */
    /// Transient state indicating a list title is being held for reordering
    @GestureState private var isHoldingList = false     /* Long-press state enabling the list-reorder gesture */


    ///
    /// @fcn        KanbanListView.listReorderGesture
    /// @brief      Sequence a title-area hold into horizontal Board-list dragging
    /// @details    Requires a 0.45-second hold within twelve points, then reports zero-threshold
    ///             drag geometry in the WeekListsViewport coordinate space
    ///
    /// @return     (some Gesture) hold/drag sequence with transient holding-state updates
    /// @post       Successful holds report optional drag values; ending calls onListDragEnded
    ///
    private var canOpenFocusedList: Bool { onOpenDayView != nil }

    private var canOpenDatedDay: Bool           /* Open Dated Day availability */
    {
        assignedDate != nil && onOpenDayView != nil
    }

    private var dayOpeningLabel: String         /* Day opening label */
    {
        assignedDate.map
        {
            (isCurrentDay ? "Today. Open " : "Open ") + $0.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
        }
        ?? "Open \(list.title)"
    }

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
    /// @fcn        KanbanListView.cardHeight
    /// @brief      Calculate a scaled card preview height
    /// @details    Uses the compact height or the selected presentation's minimum height before applying the card
    ///             scale
    ///
    /// @param[in]  card  Card or note being inspected or changed
    ///
    /// @return     (CGFloat) compact or presentation-minimum height multiplied by the current card scale
    ///
    private func cardHeight(for card: KanbanCard) -> CGFloat
    {
        (usesCompactCards(card) ? 64 : presentation.minimumCardHeight) * cardScale
    }


    ///
    /// @fcn        KanbanListView.cardCollectionContentHeight
    /// @brief      Estimate the vertical space required by this list's rows
    /// @details    Uses measured card heights when available, scaled minimums for unmeasured rows,
    ///             44 points for dividers, and an allowance for the Add card row and spacing
    ///
    /// @return     (CGFloat) estimated collection height in points
    /// @post       No card order or layout state is modified
    ///
    private var cardCollectionContentHeight: CGFloat                            /* Card collection content height                  */
    {                                                                           /* Total card content height including row spacing */
        let rowHeight = visibleCards.reduce(CGFloat.zero)    /* Row height */
        {
        height, card in         /* Accumulated measured or estimated card heights  */
            height
            + (card.isSectionDivider
                ? 44
                : (usesNoteList
                    ? (measuredCardHeights[card.id] ?? 72)
                    : max(measuredCardHeights[card.id] ?? 0, cardHeight(for: card))) + (usesNoteList ? 0 : 8))
        }


        let content = max(88, rowHeight + 64 + (showsAllComplete ? 168 : 0) + (guidanceVisible ? 220 : 0))
        return content + (weekShortcuts.isEmpty ? 0 : 100)
    }


    ///
    /// @fcn        KanbanListView.cardCollectionHeight
    /// @brief      Fit the card collection within remaining panel space
    /// @details    Subtracts the measured header and 24-point bottom allowance from available height,
    ///             clamps remaining space to at least one point, and caps it by estimated content height
    ///
    /// @return     (CGFloat) visible card-collection height
    /// @post       Header measurement and card content remain unchanged
    ///
    private var cardCollectionHeight: CGFloat           /* Card collection height                                       */
    {                                                   /* Card collection height capped by the remaining list viewport */
        let availableHeight = max(                                                      /* Available height */
            1, availableListHeight - (hidesPanelHeader ? 0 : headerHeight) - 24)        /* Vertical space remaining after header and panel padding      */

        return min(cardCollectionContentHeight, availableHeight)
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

                    Text("\(list.cards.filter { !$0.isSectionDivider } .count)")
                    .fixedSize()
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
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
    /// @return     (some View) the composed List panel content
    ///
    @ViewBuilder private var cardCollection: some View          /* Card collection */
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
                    DaySectionRow(
                        card: card, cards: list.cards, onUpdate: onUpdateCard,
                        onMove:
                        {
                            onMoveSection(card.id, $0)
                        }
                    )

                    .buttonStyle(.plain)
                    .modifier(HideNavigationLinkIndicator())
                    .id(card.id)
                    .accessibilityLabel(
                        card.sectionHeading.map
                        {
                                                        "Edit section heading: " + $0
                        }
                        ?? "Edit section divider"
                    )
                    .background
                    {
                        if editMode != .active && card.sectionHeading == nil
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
                            Color.clear.preference(
                                key: BoardCardFramePreferenceKey.self,
                                value: [card.id: geometry.frame(in: .global)])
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
                            Color.clear.preference(
                                key: BoardCardFramePreferenceKey.self,
                                value: [card.id: geometry.frame(in: .global)])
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
            .background
            {
                cardDropSurface
            }
            .overlay(alignment: .top)
            {
                cardInsertionMarker(before: nil)
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if !weekShortcuts.isEmpty
            {
                WeekTodayShortcuts(destinations: weekShortcuts) { openedWeekShortcut = $0 }
                    .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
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
        .contentMargins(.vertical, 0, for: .scrollContent)
        .contentMargins(.bottom, cardCollectionContentHeight > cardCollectionHeight ? 80 : 0, for: .scrollContent)
        .background(.clear)
        .frame(height: cardCollectionHeight)
        .background(BoardViewportScrollProbe(memory: viewportMemory, key: "list:\(list.id)",
            showsBottomBoundary: presentation == .standard && allowsBottomBoundary,
            onScrollMotion: { moving in if moving && guidanceVisible { guidanceInteractionRequest += 1 } }))
        // Native swipe presentation survives isEditing = false. Only departed Lists receive
        // a reset after Board scrolling settles; the incoming List keeps its native identity
        .id(swipeDismissalGeneration)
        .modifier(RevealCreatedContent(lists: [list]))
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
        .padding(.bottom, 24)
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

    var body: some View         /* Kanban List layout             */
    {                           /* List panel and card collection */
        VStack(spacing: 0)
        {
            panelHeader
            cardCollection
        }

        .background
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
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(usesNoteList ? 0 : 0.18), radius: 10, y: 5)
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
                newItemPresentation = nil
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
                    onAddCard:
                    {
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


/// Leave all non-past header styling inherited exactly as before.
private struct PastDayDateHeader: ViewModifier
{
    let isPast: Bool
    @ViewBuilder func body(content: Content) -> some View
    {
        if isPast { content.foregroundStyle(.secondary) }
        else { content }
    }
}

/// Keep the links in the native scroll area, outside the movable Card rows.
private struct WeekTodayShortcuts: View
{
    let destinations: [WorkspaceListDestination]
    let open: (WorkspaceListReference) -> Void

    var body: some View
    {
        VStack(spacing: 8)
        {
            Divider()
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
                            Text(owner.title).font(.caption.weight(.semibold))
                                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            Text("\(owner.cardCount)").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(owner.title)
                    .accessibilityValue("\(owner.cardCount) items")
                    .accessibilityIdentifier("week.today." + owner.title)
                }
            }
        }
    }
}
