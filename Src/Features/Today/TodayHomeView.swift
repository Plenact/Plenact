// -------------------------------------------------------------------------------------------------
// @file       TodayHomeView.swift
// @brief      Today's main composition and capture entry points
// @details    Presents the selected Day, shortcuts, planning context, and full capture destinations
//             without duplicating canonical tasks. Focus observes live workspace edits directly; a
//             separate clock advances time-sensitive selections and weekday changes
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Focus completion undo history
///
/// @section    Purpose
///     Retains only identities and completion state for newest-first Focus Undo
///
struct FocusCompletionUndoHistory
{
    ///
    /// Entry for FocusCompletionUndoHistory
    ///
    /// @section    Purpose
    ///     Retain only the identity and presentation needed to undo a Focus completion
    ///
    struct Entry
    {
        let token = UUID()
        let listID: Int
        let cardID: Int
        let createdAt: Date?
        let presentation: ItemPresentation
    }
    private(set) var entries: [Entry] = []

    ///
    /// @fcn        FocusCompletionUndoHistory.record(_:listID:)
    /// @brief      Retain one accepted Focus completion without copying editable content
    /// @details    Uses `entries.append`
    ///
    /// @param[in]  card    Card to process
    /// @param[in]  listID  List ID (Int)
    ///
    /// @return     (Void) No return value
    ///
    mutating func record(_ card: KanbanCard, listID: Int)
    {
        entries.append(Entry(listID: listID, cardID: card.id, createdAt: card.createdAt, presentation: card.presentation))
    }


    ///
    /// @fcn        FocusCompletionUndoHistory.undo(in:)
    /// @brief      Restore only the latest live item's completion field
    /// @details    Uses `lists.firstIndex` and `entries.removeLast`
    ///
    /// @param[in,out] lists  Lists (inout [KanbanList])
    ///
    /// @return     (Bool) true after a valid restoration or an already-unchecked item
    ///
    mutating func undo(in lists: inout [KanbanList]) -> Bool
    {
        guard let entry = entries.last,
              let listIndex = lists.firstIndex(where: { $0.id == entry.listID && !$0.isArchived }),
              let cardIndex = lists[listIndex].cards.firstIndex(where:
                { $0.id == entry.cardID && $0.createdAt == entry.createdAt && !$0.isSectionDivider }),
              !lists[listIndex].cards[cardIndex].isEditingLocked else { return false }
        lists[listIndex].cards[cardIndex].isTitleChecked = false
        entries.removeLast()
        return true
    }


    ///
    /// @fcn        FocusCompletionUndoHistory.expire
    /// @brief      Discard expired shortcuts while retaining canonical completion edits
    /// @details    Uses `entries.removeAll()`
    ///
    /// @return     (Void) No return value
    ///
    mutating func expire()
    {
        entries.removeAll()
    }
}


///
/// Presents today's plan selection and direct access to existing board lists
///
/// @section    Purpose
///     Provide a calm entry point into the user's existing day list without duplicating task data
///
/// @note       The selected list is stored locally for the current calendar date
///
struct TodayHomeView: View
{
    #if DEBUG
    static var accountFrameProbe: ((CGRect) -> Void)?
    static var dayLookupProbe: (() -> Void)?

    ///
    /// @fcn        TodayHomeView.seedPresentationForTesting(card:shortcut:)
    /// @brief      Seed a real Today cover before mounting the test window
    /// @details    Exercise either the direct Focus route or a pinned list
    ///
    /// @param[in]  card      Focus destination when no shortcut is supplied
    /// @param[in]  shortcut  Optional pinned list to open
    ///
    /// @return     (Void) Sets the initial presentation
    ///
    mutating func seedPresentationForTesting(card: KanbanCard, shortcut: WorkspaceListReference?)
    {
        if let shortcut { _openedShortcut = State(initialValue: shortcut) }
        else { _openedFocusCard = State(initialValue: card) }
    }
    #endif
    @Environment(\.dynamicTypeSize) private var readingSize
    @Environment(\.controlSize) private var readingControlSize
    @State var swipeNavigation = ListSwipeNavigation()
    @ScaledMetric(relativeTo: .subheadline) private var browseIconSize: CGFloat =       /* Browse icon size         */
        30
    @ScaledMetric(relativeTo: .subheadline) private var browseTextSize: CGFloat =       /* Browse text size         */
        18.75
    @AppStorage(PlanPreferencesStore.key) private var planPreferencesData       =       /* Plan preferences data    */
        Data()
    @EnvironmentObject private var welcomeCue: TodayWelcomeCue                          /* Welcome cue              */
    @Environment(\.accessibilityReduceMotion) private var reduceWelcomeMotion           /* Reduce welcome motion    */
    @Environment(\.planningCalendarAccess) private var planningCalendarAccess           /* Planning calendar access */


    ///
    /// @fcn        TodayHomeView.calendarDayList(_:in:)
    /// @brief      Resolve the active list representing a particular day
    /// @details    Uses the available current-week snapshot or retained calendar mapping and
    ///             returns nil when no active matching list is available
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  snapshot  Snapshot values or directory used for the operation
    ///
    /// @return     (KanbanList?) active list mapped to the requested date, or nil when unavailable
    ///
    private func calendarDayList(_ date: Date, in snapshot: [KanbanList]? = nil) -> KanbanList?
    {
        #if DEBUG
        Self.dayLookupProbe?()
        #endif
        let lists = snapshot ?? self.lists      /* Ordered List records */

        if let id = planningCalendarAccess?.document.week(for: date)?.dayListIDs[PlanningDate.key(date)],
        let list = lists.first(where:
            {
                $0.id == id && !$0.isArchived
            })
        {
            return list
        }

        return TodayListSelection.currentDayList(in: lists, date: date)
    }


    @Binding var lists:         [KanbanList]                            /* Shared local Board lists                           */
    @Binding var archivedLists: [KanbanList]                            /* Archived Week lists retained for example-load undo */
    @Binding var savedCardIDs:  Set<Int>                                /* Device-local bookmarks used by card details        */
    let profile:                LocalProfile?                           /* Current local profile and preferences              */
    let onSaveProfile:          (LocalProfile) -> Void                  /* Save local identity and personalization            */
    let onRemoveProfile:        ()             -> Void                  /* Remove only local profile information              */
    let onAddCard:                                                      /* Add card callback                                  */
    (Int, String, String, String, ItemPresentation?, [String]?) ->
    Void                                                                /* Create canonical Week records                 */
    let onAddQuickCard: ((Int, String)                   -> Void)?      /* Inline creation with a transient Week preview */
    let onAddCapture:           (QuickCaptureSubmission) -> Bool        /* Add capture callback                          */
    let onToggleCardCompletion: (Int, Int)               -> Void        /* Toggle local card completion                  */
    let onOpenBoardList:        (Int)                    -> Void        /* Route to Board at the selected list ID        */
    let onOpenBoardCard:        (Int, Int)               -> Void        /* Route to a Week card by list/card IDs         */
    let onArchiveCard:          (Int)                    -> Bool        /* Retain a canonical Week card                  */
    let onRestoreDeletedCard: (([KanbanList], Set<Int>) -> Bool)?
    let onDeleteCard:           (Int)                    -> Bool        /* Report successful confirmed Week card removal */
    let onArchiveList:          (Int)                    -> Bool        /* Retain a canonical Week list                  */
    let onDeleteList:           (Int)                    -> Bool        /* Report successful confirmed Week list removal */
    let quickCreateRequest:     Int                                     /* Center-bar requests for the Today composer    */

    @Environment(\.openFirstRunSetup) private var openFirstRunSetup
    @State private var showsAccountSettings                                   = false           /* Account sheet presentation */

    @State private var selectedTodayListID: Int?                                        /* Board list selected for today's plan */
    @State private var listPickerMode:      TodayListPickerMode?                        /* Active list picker presentation mode */
    @AppStorage("Plenact.LibraryImportant.v1") private var focusImportantData =         /* Focus important data                 */
        Data()
    @State private var focusCompletionUndo = FocusCompletionUndoHistory()
    @State private var focusDeletionUndo = ListSwipeUndo()
    @State private var bookmarkNoticeRevision          = UUID()                         /* Bookmark notice revision             */
    @State private var completionSuggestion: CompletionReflectionRequest?
    @State private var focusReflectionEditor: CompletionReflectionRequest?
    @State private var isFocusReflectionPresented = false
    @State private var pendingFocusCelebration: DeferredFocusCelebration?
    @State private var focusCelebrationToken: UUID?
    @State private var showsHeaderCalendar = false
    @State private var pendingHeaderDay: Date?
    @State private var focusDate                       = Date.now                       /* Focus date                           */
    @State private var perspectiveSectionTop:  CGFloat = 0                              /* Perspective section top              */
    @State private var browseRetreated = false
    @State private var perspectiveInFocus = false
    @State private var shortcutsSectionBottom: CGFloat = 0                              /* Shortcuts section bottom             */
    @State private var showsTodayList                  = false                          /* Focused single-list presentation     */
    @Environment(\.todayToolbarRequest) private var toolbarRequest
    @Environment(\.todayPreparationRequest) private var preparationRequest
    @Environment(\.todayWorkspaceIsActive) private var workspaceActive
    @State private var centerRequest = 0
    @State private var todaySpace: TodaySpace = .today
    @State private var perspectivePlanDate: Date       = .now                           /* Perspective plan date                */
    @State private var showsPerspectivePlan            = false                          /* Perspective Plan visibility          */

    @State private var removedFocusBookmark: Int?                       /* Removed focus bookmark     */
    @State private var focusFiltersChangedAt:  Date?                    /* Focus filters changed at   */
    @State private var openedFocusCard:        KanbanCard?              /* Opened focus card          */
    @ObservedObject private var reviewNotifications =                   /* Review notifications       */
        ReviewRhythmNotifications.shared
    @State private var reviewRoute: ReviewRhythmRoute?                  /* Review route               */
    @State private var showsReviewRhythmSettings           =            /* Reminder editor visibility */
        false
    @AppStorage(TodayListPins.key) private var listPinData = Data()     /* List pin data              */
    @State private var shortcutSourceImage: UIImage?
    @State private var shortcutCardCreation: TodayShortcutCreation?
    @State private var shortcutNoteCreation: TodayShortcutCreation?
    @State private var openedShortcut: WorkspaceListReference?          /* Opened shortcut            */

    @State private var quickCaptureTitle                 = ""           /* Draft title for inline card capture       */
    @State private var quickComposerInitialTitle         = ""           /* Quick-capture title handed to full editor */
    @State private var showsQuickNoteEditor              = false        /* Full-size quick card editor presentation  */
    @State private var showsTemplates                    = false        /* Templates visibility                      */

    @State private var focusedListID: Int?                                              /* Current-day list selected when opening Focus */
    @State private var pendingTemplate:             QuickCaptureTemplate?               /* Pending template                             */
    @State private var composerInitialPresentation: ItemPresentation?                   /* Composer initial presentation                */
    @State private var composerTemplate:            QuickCaptureTemplate?               /* Composer template                            */
    @State private var captureAction:               TodayCaptureAction?                 /* Capture action                               */
    @Environment(\.openTemplateLibrary) private var openTemplateLibrary                 /* Open template library                        */
    @State private var showsSearch                    = false                           /* Local Board search presentation              */
    @State private var presentComposerAfterListChoice = false                           /* Deferred center-plus request                 */
    @State private var labelLibrary                   = LabelLibraryStore.load()        /* Local categorized label definitions          */
    @State private var isContentScrolled              = false                           /* If content is passing beneath the header     */


    ///
    /// @fcn        TodayHomeView.selectedTodayList
    /// @brief      Resolve today's saved list selection against the current board
    /// @details    Uses the in-memory date selection, or the profile default when no selection is
    ///             set; an unavailable effective ID returns no list rather than choosing another
    ///             destination
    ///
    /// @return     (KanbanList?) selected list from the supplied active snapshot
    ///
    /// @post       No preference is read or changed during resolution
    ///
    private var selectedTodayList: KanbanList?          /* Selected today list                      */
    {                                                   /* Board list selected for the current date */
        let resolvedListID = selectedTodayListID        /* Calendar-derived or explicitly chosen Today list */

        guard let resolvedListID else
        {                               /* Available Week destination for new content */
            return nil
        }               /* No saved or default list selection */


        return lists.first
        {
            $0.id == resolvedListID
        }
    }


    ///
    /// @fcn        TodayHomeView.todayHeader
    /// @brief      Build the Today title, current date, search, and profile controls
    /// @details    Presents accessible entry buttons for Board search and local Account within the
    ///             shared maximum content width
    ///
    /// @return     (some View) Today header content
    ///
    /// @post       Tapping controls updates sheet-presentation state without modifying Board data
    ///
    private var todayHeader: some View          /* Today header                         */
    {                                           /* Today's heading and account controls */
        HStack(alignment: .center, spacing: 0)
        {
            Button { swipeNavigation.perform { showsHeaderCalendar = true } } label:
            {
                VStack(alignment: .leading, spacing: 4)
                {
                    Text("Today")
                    .font(.largeTitle.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    Text(Date.now.formatted(date: readingSize.isAccessibilitySize ? .abbreviated : .complete,
                                            time: .omitted))
                    .font(.subheadline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel("Today, " + Date.now.formatted(date: .complete, time: .omitted))
            .accessibilityHint("Choose a date to open its list in Week view")
            .accessibilityIdentifier("today.chooseDay")
            .accessibilityAction(named: Text("Open Pre · Shape your day"))
            { todaySpace = .pre }
            .accessibilityAction(named: Text("Open Post · Check in and reflect"))
            { todaySpace = .post }


            Spacer()

            Button
            {
                showsSearch = true
            }
            label:
            {
                WorkspaceHeaderIcon(systemName: "magnifyingglass")
            }

            .buttonStyle(.plain)
            .accessibilityLabel("Search Plenact")

            Button
            {
                if profile == nil, let openFirstRunSetup
                {
                    swipeNavigation.perform { openFirstRunSetup() }
                }
                else { swipeNavigation.perform { showsAccountSettings = true } }
            }
            label:
            {
                ProfileAvatarView(profile: profile, size: 44)
                .modifier(TodayWelcomeGlow(highlighted: welcomeCue.highlights(.profile), circular: true))
            }

            .buttonStyle(.plain)
            .frame(width: 44, height: 44)
            .layoutPriority(1)
            .accessibilityIdentifier("today.account")
            #if DEBUG
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                Self.accountFrameProbe?(frame)
            }
            #endif
            .accessibilityLabel(profile == nil ? "Create local profile" :
                "Open Account"
            )
        }

        .frame(maxWidth: .infinity, alignment: .leading)
    }


    ///
    /// @fcn        TodayHomeView.swipeDeleteFocusCard(_:)
    /// @brief      Handle a delete swipe in Today's Focus
    /// @details    Checks both the Card identifier and creation date in the focused day before
    ///             proceeding
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Void) No return value
    ///
    private func swipeDeleteFocusCard(_ card: KanbanCard)
    {
        guard let list = calendarDayList(focusDate, in: lists),
              list.cards.contains(where: { $0.id == card.id && $0.createdAt == card.createdAt })
        else { return }
        removedFocusBookmark = nil
        focusCompletionUndo.expire()
        focusDeletionUndo.delete(card, from: list, bookmarks: savedCardIDs,
                                 reduceMotion: reduceWelcomeMotion,
                                 cleanMedia: planningCalendarAccess?.cleanDeletedMedia, save: onDeleteCard)
    }


    ///
    /// @fcn        TodayHomeView.restoreFocusDeletion(_:)
    /// @brief      Merge a Focus deletion with current Lists and bookmarks before requesting
    ///             checked restoration
    /// @details    Uses `deletion.restoring`
    ///
    /// @param[in]  deletion  Retained deletion snapshot and its restoration metadata
    ///
    /// @return     (Bool) True only when the owner callback accepts the restoration
    ///
    private func restoreFocusDeletion(_ deletion: ListSwipeUndo.Deletion) -> Bool
    {
        if deletion.ownerID != nil { return planningCalendarAccess?.restoreRemoval?(deletion) == true }
        guard let restore = onRestoreDeletedCard,
              let (snapshot, bookmarks) = deletion.restoring(in: lists + archivedLists, bookmarks: savedCardIDs)
        else { return false }
        return restore(snapshot, bookmarks)
    }


    ///
    /// @fcn        TodayHomeView.todayHeaderPanel
    /// @brief      Place the Today header on a clipped paper-backed panel
    /// @details    Extends decoration through the top safe area and shows a bottom fade when
    ///             observed scroll content moves beneath the header
    ///
    /// @return     (some View) padded header with noninteractive background and fade
    ///
    /// @post       Rendering does not change scroll or navigation state
    ///
    private var todayHeaderPanel: some View     /* Today header panel                   */
    {                                           /* Styled container for Today's heading */
        todayHeader
        .padding(.horizontal, 20)
        .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? -22 : 4)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background
        {
            GeometryReader
            {
                geometry in
                ZStack(alignment: .top)
                {
                    Color(.systemBackground)

                    Image("TodayPaper")
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: geometry.size.width,
                        height: geometry.size.width * (2796.0 / 1290.0),
                        alignment: .top
                    )
                    .clipped()
                }

                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                .clipped()
            }

            .clipped()
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }

        .overlay(alignment: .bottom)
        {
            if isContentScrolled
            {
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.14)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 10)
                .offset(y: 8)
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }

        .animation(.easeOut(duration: 0.15), value: isContentScrolled)
    }


    ///
    /// @fcn        TodayHomeView.focusCompletionUndoNotice
    /// @brief      Offer newest-first Undo for Focus check-offs above the workspace toolbar
    /// @details    Composes `FocusCompletionNotice` for TodayHomeView
    ///
    /// @return     (some View) completion notice while accepted check-offs remain undoable
    ///
    @ViewBuilder
    private var focusCompletionUndoNotice: some View
    {
        if let entry = focusCompletionUndo.entries.last
        {
            let reflection = completionSuggestion.flatMap { request in
                request.listID == entry.listID && request.cardID == entry.cardID
                    && request.card(in: lists)?.createdAt == entry.createdAt
                    && request.card(in: lists)?.currentCompletion?.id == request.id ? request : nil
            }
            FocusCompletionNotice(
                presentationTitle: entry.presentation.title,
                itemTitle: reflection?.card(in: lists)?.word,
                onUndo: {
                    withAnimation(.easeInOut(duration: reduceWelcomeMotion ? 0.2 : 0.4))
                    {
                        _ = focusCompletionUndo.undo(in: &lists)
                        completionSuggestion = nil
                        pendingFocusCelebration = nil
                    }
                },
                onReflection: reflection.map { selected in
                    {
                        isFocusReflectionPresented = true
                        focusReflectionEditor = selected
                    }
                },
                onDismiss: {
                    completionSuggestion = nil
                    focusCompletionUndo.expire()
                })
            .id(entry.token)
            .transition(reduceWelcomeMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }


    ///
    /// @fcn        TodayHomeView.focusBookmarkUndoNotice
    /// @brief      Offer a short-lived way to restore the last Focus bookmark
    /// @details    Anchored to the screen above the workspace toolbar, independently of scrolling
    ///             content. Lives outside the filtered rows so removing their membership cannot
    ///             dismiss Undo. Slides into and out of its fixed position; Reduce Motion uses a
    ///             short fade. Restores only the removed identifier, preserving any other bookmark
    ///             edits
    ///
    /// @return     (some View) accessible bottom notice while a removal is pending
    ///
    @ViewBuilder
    private var focusBookmarkUndoNotice: some View      /* Focus bookmark undo notice */
    {
        if let cardID = removedFocusBookmark
        {
            HStack
            {
                Text("Bookmark removed")
                Spacer()
                Button("Undo")
                {
                    savedCardIDs.insert(cardID)

                    removedFocusBookmark = nil
                    bookmarkNoticeRevision = UUID()
                }
                .fontWeight(.semibold)
                .accessibilityIdentifier("today.focus.bookmark.undo")
            }
            .font(.subheadline)
            .padding(16)
            .background(
                .regularMaterial,
                in: UnevenRoundedRectangle(
                    topLeadingRadius: 14,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 14
                )
            )
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .accessibilityElement(children: .contain)
            .transition(
                reduceWelcomeMotion
                ? .opacity
                : .offset(y: 90).combined(with: .opacity)
            )
        }
    }


    ///
    /// @fcn        TodayHomeView.init(lists:archivedLists:savedCardIDs:profile:onSaveProfile:onRemoveProfile:onAddCard:onAddQuickCard:onAddCapture:onToggleCardCompletion:onOpenBoardList:onOpenBoardCard:onArchiveCard:onDeleteCard:onRestoreDeletedCard:onArchiveList:onDeleteList:quickCreateRequest:)
    /// @brief      Initialize Today with Board lists, local profile state, and callbacks
    /// @details    Restores the date-specific list selection and connects profile persistence and
    ///             Board navigation actions
    ///
    /// @param[in]  lists                   Binding to active Week lists
    /// @param[in]  archivedLists           Binding to archived Week lists retained for example-load
    ///                                     undo
    /// @param[in]  savedCardIDs            Binding to device-local Week bookmarks
    /// @param[in]  profile                 Optional local identity and personalization
    /// @param[in]  onSaveProfile           Callback that saves a complete local profile
    /// @param[in]  onRemoveProfile         Callback that removes only local profile data
    /// @param[in]  onAddCard               Callback receiving destination ID, title, and
    ///                                     description
    /// @param[in]  onAddQuickCard          Callback for on add quick card
    /// @param[in]  onAddCapture            Checked callback creating the complete capture
    ///                                     submission in its destination
    /// @param[in]  onToggleCardCompletion  Callback receiving list/card identities to toggle
    /// @param[in]  onOpenBoardList         Callback opening a Week list by ID
    /// @param[in]  onOpenBoardCard         Callback opening a Week card by list/card IDs
    /// @param[in]  onArchiveCard           Optional owner action retaining the selected Card in its
    ///                                     archive
    /// @param[in]  onDeleteCard            Checked owner action permanently removing the selected
    ///                                     Card
    /// @param[in]  onRestoreDeletedCard    Callback for on restore deleted card
    /// @param[in]  onArchiveList           Optional owner action retaining the selected List in its
    ///                                     archive
    /// @param[in]  onDeleteList            Checked owner action permanently removing the selected
    ///                                     List
    /// @param[in]  quickCreateRequest      Observable request counter for the central New control
    ///
    /// @return     (TodayHomeView) configured Today screen
    ///
    /// @pre        lists reflects the current in-memory board state
    /// @post       The initial selection is resolved; when neither saved nor profile choice exists,
    ///             a resolved starter selection is stored for today. Board content is unchanged
    ///
    init(
        lists:                  Binding<[KanbanList]>,
        archivedLists:          Binding<[KanbanList]>,
        savedCardIDs:           Binding<Set<Int>>,
        profile:                LocalProfile?,
        onSaveProfile:          @escaping (LocalProfile)                                              -> Void,
        onRemoveProfile:        @escaping ()                                                          -> Void,
        onAddCard:              @escaping (Int, String, String, String, ItemPresentation?, [String]?) -> Void,
        onAddQuickCard:         ((Int, String)                                                        -> Void)? = nil,
        onAddCapture:           @escaping (QuickCaptureSubmission)                                    -> Bool,
        onToggleCardCompletion: @escaping (Int, Int)                                                  -> Void,
        onOpenBoardList:        @escaping (Int)                                                       -> Void,
        onOpenBoardCard:        @escaping (Int, Int)                                                  -> Void,
        onArchiveCard:          @escaping (Int)                                                       -> Bool,
        onDeleteCard:           @escaping (Int)                                                       -> Bool,
        onRestoreDeletedCard:   (([KanbanList], Set<Int>) -> Bool)? = nil,
        onArchiveList:          @escaping (Int)                                                       -> Bool,
        onDeleteList:           @escaping (Int)                                                       -> Bool,
        quickCreateRequest:     Int
    )
    {
        self._lists = lists
        self._archivedLists = archivedLists
        self._savedCardIDs = savedCardIDs
        self.profile = profile
        self.onSaveProfile = onSaveProfile
        self.onRemoveProfile = onRemoveProfile
        self.onAddCard = onAddCard
        self.onAddQuickCard = onAddQuickCard
        self.onAddCapture = onAddCapture
        self.onToggleCardCompletion = onToggleCardCompletion
        self.onOpenBoardList = onOpenBoardList
        self.onOpenBoardCard = onOpenBoardCard
        self.onArchiveCard = onArchiveCard
        self.onDeleteCard = onDeleteCard
        self.onRestoreDeletedCard = onRestoreDeletedCard
        self.onArchiveList = onArchiveList
        self.onDeleteList = onDeleteList
        self.quickCreateRequest = quickCreateRequest

        _selectedTodayListID = State(
            initialValue: TodayListSelection.currentDayList(in: lists.wrappedValue, date: .now)?.id)
    }


    ///
    /// @fcn        TodayHomeView.cardCount(in:)
    /// @brief      Count actionable cards in a board list
    /// @details    Excludes divider rows because they organize content rather than represent tasks
    ///
    /// @param[in]  list  Board list whose cards are counted
    ///
    /// @return     (Int) number of non-divider cards in the list
    ///
    /// @pre        list contains its current card collection
    /// @post       No list data is modified
    ///
    private func cardCount(in list: KanbanList) -> Int
    {
        list.cards.filter
        {
            !$0.isSectionDivider
        } .count
    }


    ///
    /// @fcn        TodayHomeView.yourShortcutsSection
    /// @brief      Pinned, owner-qualified list shortcuts chosen by the user and persisted across
    ///             launches
    /// @details    Composes `TodayShortcutGrid`, `Transaction` and `TodayShortcutCreation` for
    ///             TodayHomeView
    ///
    /// @return     (some View) your shortcuts section view
    ///
    private var yourShortcutsSection: some View         /* Your shortcuts section */
    {
        let owners = WorkspaceBrowseIndex.owners(                       /* Qualified record owners    */
            document: planningCalendarAccess?.document, library: planningCalendarAccess?.library.filter(\.appearsInLibrary) ?? [])
        let available = WorkspaceBrowseIndex.lists(in: owners)          /* Available operation inputs */
        let pinned    =                                                 /* Ordered shortcut selection */
            TodayListPins.decode(listPinData).compactMap
        {
            reference in
            available.first
            {
                $0.reference == reference
            }
        }

        return TodayShortcutGrid(pinned: pinned, onOpen:
            {
                reference in
                guard openedShortcut == nil else { return }
                swipeNavigation.perform
                {
                    shortcutSourceImage = reduceWelcomeMotion ? nil : TodayShortcutTransition.capture()
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { openedShortcut = reference }
                }
            }, onCreate:
            {
                reference, presentation in
                let request = TodayShortcutCreation(reference: reference, presentation: presentation)
                if presentation == .note { shortcutNoteCreation = request }
                else { shortcutCardCreation = request }
            })
            .offset(y: -5)
    }


    ///
    /// @fcn        TodayHomeView.browseListsAction
    /// @brief      Provide the Browse this week entry point
    /// @details    Opens the shared list picker in navigation mode rather than Today-selection mode
    ///
    /// @return     (some View) accessible list-browsing button
    ///
    /// @post       Tapping sets listPickerMode to browseAll
    ///
    private var browseListsAction: some View    /* Browse lists action       */
    {                                           /* Library navigation action */
        Button
        {
            listPickerMode = .browseAll
        }
        label:
        {
            HStack(spacing: 10)
            {
                Spacer(minLength: 0)
                Text("Browse this week")
                .font(.system(size: browseTextSize))
                browseWeekIcon
                Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }

            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }

        .buttonStyle(.plain)
        .padding(.horizontal, 4)
    }


    ///
    /// @fcn        TodayHomeView.browseWeekIcon
    /// @brief      Fill the three familiar Week rectangles with the perspective artwork's warm
    ///             palette
    /// @details    Composes `Canvas`, `CGRect` and `Color` for TodayHomeView
    ///
    /// @return     (some View) A decorative icon that scales with the existing Browse this week
    ///             control
    ///
    private var browseWeekIcon: some View
    {
        Canvas { context, size in
            let tiles: [(CGRect, Color)] = [
                (CGRect(x: 0, y: 0, width: 0.49, height: 0.48),
                 Color(red: 0.83, green: 0.65, blue: 0.35)),
                (CGRect(x: 0.08, y: 0.58, width: 0.40, height: 0.40),
                 Color(red: 0.35, green: 0.55, blue: 0.52)),
                (CGRect(x: 0.61, y: 0.08, width: 0.39, height: 0.84),
                 Color(red: 0.58, green: 0.67, blue: 0.52))
            ]
            for (tile, color) in tiles
            {
                let rect = CGRect(x: tile.minX * size.width, y: tile.minY * size.height,
                    width: tile.width * size.width, height: tile.height * size.height)
                context.fill(Path(roundedRect: rect, cornerRadius: size.height * 0.08),
                    with: .color(color))
            }
        }
        .frame(width: browseIconSize * 1.22, height: browseIconSize)
        .accessibilityHidden(true)
    }


    ///
    /// @fcn        TodayHomeView.addQuickCard
    /// @brief      Submit a nonempty inline title to today's selected list
    /// @details    Trims surrounding whitespace and adds a card with no description. With no
    ///             selected list, opens the picker and keeps the draft for later submission
    ///
    /// @return     (Void) invokes onAddCard and clears the title when a destination resolves
    ///
    /// @post       Blank input does nothing; missing selection does not create or discard a card
    ///
    private func addQuickCard()
    {
        let title = quickCaptureTitle.trimmingCharacters(in: .whitespacesAndNewlines)           /* Clean card title */

        guard !title.isEmpty else
        {
            return
        }


        guard let selectedTodayList else
        {                                       /* Current list targeted by Today actions */
            listPickerMode = .chooseToday

            return
        }


        if let onAddQuickCard
        {
            onAddQuickCard(selectedTodayList.id, title)
        }
        else
        {
            onAddCard(selectedTodayList.id, title, "", "", nil, nil)
        }

        quickCaptureTitle = ""
    }


    ///
    /// @fcn        TodayHomeView.openQuickNoteEditor
    /// @brief      Request the full composer after ensuring a Today destination exists
    /// @details    Opens immediately for a resolved selection; otherwise records a deferred
    ///             composer request and presents the Today list picker
    ///
    /// @return     (Void) updates composer or list-picker presentation state
    ///
    /// @post       No card is created until the composer submits its content
    ///
    private func openQuickNoteEditor()
    {
        composerTemplate = nil
        captureAction = nil

        guard selectedTodayList != nil else
        {
            presentComposerAfterListChoice = true
            listPickerMode = .chooseToday

            return
        }


        presentQuickNoteEditor()
    }


    ///
    /// @fcn        TodayHomeView.openCapture(_:)
    /// @brief      Prepare the selected quick-capture mode
    /// @details    Cancels the welcome cue, clears the template, and retains the capture action.
    ///             Requests a Today List first when no destination is selected; otherwise opens the
    ///             full composer
    ///
    /// @param[in]  action  Requested quick-capture mode, including photo, voice, or drawing entry
    ///
    /// @return     (Void) opens capture or requests its missing destination
    ///
    private func openCapture(_ action: TodayCaptureAction)
    {
        welcomeCue.cancel()

        composerTemplate = nil
        captureAction = action

        guard selectedTodayList != nil else
        {
            presentComposerAfterListChoice = true
            listPickerMode = .chooseToday

            return
        }

        presentQuickNoteEditor()
    }


    ///
    /// @fcn        TodayHomeView.presentQuickNoteEditor
    /// @brief      Open the full-featured quick capture editor
    /// @details    Selects the current quick-note creation presentation from the Today home view
    ///
    /// @return     (Void) no return value
    ///
    private func presentQuickNoteEditor()
    {
        quickComposerInitialTitle = quickCaptureTitle
        quickCaptureTitle = ""
        showsQuickNoteEditor = true
    }


    ///
    /// @fcn        TodayHomeView.selectTodayList(_:)
    /// @brief      Save a board list as today's plan
    /// @details    Updates view state and the current date preference, dismisses the list picker,
    ///             and yields before opening any deferred full-composer request
    ///
    /// @param[in]  list  Existing board list selected for today
    ///
    /// @return     (Void) updates the local Today preference and dismisses the picker
    ///
    /// @pre        list is present in the current board list collection
    /// @post       The selected list ID is stored locally for the current date
    ///
    private func selectTodayList(_ list: KanbanList)
    {
        selectedTodayListID = list.id

        let shouldPresentComposer = presentComposerAfterListChoice      /* Deferred New-button action */

        presentComposerAfterListChoice = false
        listPickerMode = nil

        if shouldPresentComposer
        {
            Task
            {
                @MainActor in
                await Task.yield()
                presentQuickNoteEditor()
            }
        }
    }


    ///
    /// @fcn        TodayHomeView.ensureCurrentWeekdayList
    /// @brief      Ensure Quick capture targets an active list for the real local weekday
    /// @details    Recreates a missing or renamed weekday list as a new blank list, retaining all
    ///             existing active and archived records and reserving IDs across both partitions
    ///
    /// @return     (Void) updates Today selection and the shared Week snapshots when necessary
    ///
    /// @post       No existing list or card is replaced or removed
    ///
    private func ensureCurrentWeekdayList()
    {
        if let current = calendarDayList(.now)
        {
            selectedTodayListID = current.id;

            return
        }

        let result      =                                                               /* Result being assembled */
            TodayListSelection.ensureCurrentDayList(lists: lists + archivedLists)
        let activeLists = result.lists.filter                                           /* Active lists           */
        {
            !$0.isArchived
        }                       /* Updated active Week lists     */

        let retainedLists = result.lists.filter(\.isArchived)           /* Preserved archived Week lists */

        if activeLists != lists
        {
            lists = activeLists
        }


        if retainedLists != archivedLists
        {
            archivedLists = retainedLists
        }


        selectedTodayListID = result.dayList.id
    }


    ///
    /// @fcn        TodayHomeView.body
    /// @brief      Build the Today front-door screen
    /// @details    Composes quick capture, Today focus, applied labels, and list browsing.
    ///             Coordinates profile, example-load/undo, focused-list, search, label, and
    ///             composer sheets
    ///
    /// @return     (some View) scrollable Today content and its list picker sheet
    ///
    /// @pre        lists contains the current board state and callbacks are configured
    /// @post       Callbacks route Board edits/navigation; label changes persist locally, and
    ///             example-load/undo callbacks replace both active and archived Week partitions
    ///
    var body: some View
    {
        #if DEBUG
        let _ = PerformanceStack.sample("today")
        #endif
        TodayPlanView(
            date: focusDate, calendar: planningCalendarAccess?.document.calendar ?? .current,
            workspaceSelection: $todaySpace, centerContent: AnyView(TodayComponent { AnyView(centerContent) }))
        .environment(\.todayWorkspaceIsActive, workspaceActive && !showsTodayList)
        .environment(\.todayScrollToTopRequest, centerRequest)
        .allowsHitTesting(!showsTodayList)
        .accessibilityHidden(showsTodayList)
        .overlay { TodayComponent { AnyView(dayOverlay) } }
        .onChange(of: toolbarRequest) { _, _ in
            if ToolbarShortcut.today(space: todaySpace, showingDay: showsTodayList) == .openDay {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                ensureCurrentWeekdayList()
                focusedListID = selectedTodayListID
                showsTodayList = focusedListID != nil
            } else {
                showsTodayList = false
                todaySpace = .today
                centerRequest += 1
            }
        }
        .onChange(of: preparationRequest) { _, _ in showsTodayList = false }
        .onChange(of: workspaceActive) { _, active in
            if !active {
                showsTodayList = false
                todaySpace = .today
            }
        }
    }

    ///
    /// @fcn        TodayHomeView.dayOverlay
    /// @brief      Show the focused Day within the Today tab
    /// @details    Keep the shared toolbar available while Day owns its own navigation stack
    ///
    /// @return     (some View) the focused Day when presented
    ///
    @ViewBuilder
    private var dayOverlay: some View
    {
        if showsTodayList, let focusedList = lists.first(where:
            {
                $0.id == focusedListID
            })
        {                               /* Current list associated with the focus selection */
            TodayListDetailView(
                autoDismissesDaySummary: true,
                lists: $lists,
                reservedLists: archivedLists,
                labelLibrary: $labelLibrary,
                savedCardIDs: $savedCardIDs,
                listID: focusedList.id,
                currentUserName: profile?.displayName ?? "You",
                onClose:
                {
                    showsTodayList = false
                },
                onOpenWeek:
                {
                    showsTodayList = false

                    onOpenBoardList(focusedList.id)
                },
                onPermanentDelete: onDeleteCard,
                onArchiveCard: onArchiveCard,
                onRestoreDeletedCard: onRestoreDeletedCard,
                focusesFirstUncheckedTask: true,
                representedDate: .now
            )
            .background(Color(.systemBackground).ignoresSafeArea())
        }
    }

    // Build the page and Focus in separate SwiftUI passes. Creating both inline
    // can exhaust the iPhone main-thread stack during a profile change.

    ///
    /// Today component for TodayHomeView
    ///
    /// @section    Purpose
    ///     Build Today content separately to limit main-thread stack usage
    ///
    private struct TodayComponent: View
    {
        let content: () -> AnyView

        ///
        /// @fcn        TodayHomeView.TodayComponent.body
        /// @brief      Build the today component interface
        /// @details    Returns `content()`
        ///
        /// @return     (some View) today component content
        ///
        var body: some View { content() }
    }

    ///
    /// @fcn        TodayHomeView.focusContent
    /// @brief      Present focus content in TodayHomeView
    /// @details    Composes `JSONDecoder`, `Group` and `TodayFocusSection` for TodayHomeView
    ///
    /// @return     (some View) focus content view
    ///
    @ViewBuilder
    private var focusContent: some View
    {
        // Read live workspace inputs directly; the clock only advances time-based selection
        let focusLists        = lists                       /* Focus lists          */
        let focusBookmarks    = savedCardIDs                /* Focus bookmarks      */
        let importantFocusIDs =                             /* Important focus i ds */
        planningCalendarAccess?.document.weeks.first(where:
            {
                $0.startKey == planningCalendarAccess?.document.currentWeekKey
            }).map
        {
            LibraryImportanceSelection.cardIDs(collectionID: $0.id, data: focusImportantData)
        }

        ?? []
        // Keep the Focus identity stable while its contents and preferences change
        let focusPreferences =      /* Focus preferences */
        (try? JSONDecoder().decode(LocalProfilePreferences.self, from: planPreferencesData))
        ?? PlanPreferencesStore.load()

        Group
        {
            let focus = calendarDayList(    /* Today Focus selection            */
                focusDate, in: focusLists)          /* Active list matching the current weekday */
            let cards =                     /* Card records under consideration */
            focus?.cards.filter
            {
                !$0.isSectionDivider && !$0.isOutsideActivePlan
            }

            ?? []           /* Actionable records in the weekday list   */

            TodayFocusSection(
                list: focus,
                cards: cards,
                entries: focusPreferences.todayFocusEntries(
                    in: focus?.cards ?? [], on: focusDate,
                    calendar: planningCalendarAccess?.document.calendar ?? .current,
                    importantCardIDs: importantFocusIDs,
                    bookmarkedCardIDs: focusBookmarks),
                groupsBySection: focusPreferences.todayFocusGroupsBySection,
                visibleItemCount: focusPreferences.todayFocusItemCount,
                chronological: focusPreferences.keepsDayListsInTimeOrder || focusPreferences.todayFocusOrder == .chronological,
                includesImportant: focusPreferences.todayFocusIncludesImportant,
                includesBookmarked: focusPreferences.todayFocusIncludesBookmarked,
                includesUpNext: focusPreferences.todayFocusIncludesUpNext,
                filtersChangedAt: focusFiltersChangedAt,
                bookmarkedCardIDs: focusBookmarks,
                importantCardIDs: importantFocusIDs,
                onChangeFilters:
                {
                    important, bookmarked, upNext in

                    var updated =                   /* Edited value to publish */
                        PlanPreferencesStore.load()

                    updated.todayFocusIncludesImportant = important
                    updated.todayFocusIncludesBookmarked = bookmarked
                    updated.todayFocusIncludesUpNext = upNext

                    var candidate = profile
                    candidate?.preferences = updated
                    guard LocalProfileStore.commit(candidate, preferences: updated) else { return }
                    if let candidate { onSaveProfile(candidate) }

                    focusFiltersChangedAt = .now
                },
                onRemoveBookmark:
                {
                    cardID in
                    guard savedCardIDs.remove(cardID) != nil else
                    {
                        return
                    }

                    removedFocusBookmark = cardID
                    bookmarkNoticeRevision = UUID()
                },
                onUpdateDate:
                {
                    edited, isStart in
                    TodayFocusDateUpdate.apply(edited, isStart: isStart, to: &lists)
                },
                onOutcome: { card, value, note in
                    guard let focus, let list = lists.firstIndex(where: { $0.id == focus.id }),
                          let index = lists[list].cards.firstIndex(of: card) else { return }
                    lists[list].cards[index].setOutcome(value, note: note)
                },
                onToggleCard:
                {
                    cardID in
                    if let focus
                    {                                               /* Weekday list available for navigation */
                        let before = lists.first(where: { $0.id == focus.id })?.cards.first(where: { $0.id == cardID })
                        let previousItems =
                            lists.first { $0.id == focus.id }?.cards ?? []
                        onToggleCardCompletion(focus.id, cardID)
                        if let before, !before.isTitleChecked,
                           lists.first(where: { $0.id == focus.id })?.cards.first(where: { $0.id == cardID })?.isTitleChecked == true
                        {
                            if let after = lists.first(where: { $0.id == focus.id })?
                                .cards.first(where: { $0.id == cardID })
                            {
                                completionSuggestion = CompletionReflectionRequest(
                                    before: before, after: after, listID: focus.id)
                            }
                            withAnimation(.easeInOut(duration: 0.3))
                            {
                                focusCompletionUndo.record(before, listID: focus.id)
                            }
                            let updatedItems =
                                lists.first { $0.id == focus.id }?.cards ?? []
                            let calendar =
                                planningCalendarAccess?.document.calendar ?? .current
                            if TodayFocusCelebration.isEligible(before: previousItems,
                                after: updatedItems, changedID: cardID, date: focusDate,
                                calendar: calendar)
                            {
                                pendingFocusCelebration = DeferredFocusCelebration(
                                    listID: focus.id, before: previousItems,
                                    changedID: cardID, date: focusDate)
                            }
                        }
                    }
                },
                onOpenCard:
                {
                    card in

                    openedFocusCard = card
                },
                onDeleteCard: onDeleteCard,
                onSwipeDeleteCard: swipeDeleteFocusCard,
                onOpenTodayList:
                {
                    swipeNavigation.perform
                    {
                        focusedListID = focus?.id
                        showsTodayList = focus != nil
                    }
                },
                onOpenTodayWeek:
                {
                    if let focus
                    {
                        swipeNavigation.perform { onOpenBoardList(focus.id) }
                    }
                }
            )
            .onChange(of: Calendar.current.startOfDay(for: focusDate))
            {
                _, _ in
                ensureCurrentWeekdayList()
            }
        }
    }

    ///
    /// @fcn        TodayHomeView.centerContent
    /// @brief      Preserve the existing capture, Focus, shortcuts, and lower perspective screen
    /// @details    Includes “Done” in the rendered content
    ///
    /// @return     (some View) center content view
    ///
    private var centerContent: some View         /* Today planning workspace               */
    {                           /* Today screen and list-selection sheets */
        NavigationStack
        {
            ScrollView
            {
                GeometryReader
                {
                    geometry in
                    Color.clear.preference(
                        key: TodayScrollOffsetPreferenceKey.self,
                        value: geometry.frame(in: .named("TodayScroll")).minY
                    )
                }

                .frame(height: 0)
                .id(TodayScrollToTop.topID)

                VStack(alignment: .leading, spacing: 16)
                {
                    if UIDevice.current.userInterfaceIdiom == .pad
                    {
                        TimelineView(.everyMinute)
                        {
                            context in
                            TodayPlanSummaryPanel(
                                date: context.date, calendar: planningCalendarAccess?.document.calendar ?? .current,
                                sources: planningCalendarAccess?.searchableItems ?? [],
                                welcomesPlan: welcomeCue.highlights(.plan), onOpen:
                                {
                                    todaySpace = .pre
                                }
                            )
                            .padding(16)
                        }
                        // Reclaim the action row’s 52 points from the space before capture
                        .padding(.bottom, -16)
                    }

                    VStack(spacing: 0)
                    {
                        TodaySloganView()
                        .frame(minHeight: 40)
                        quickCaptureSection
                        .modifier(TodayPanelSurface(backgroundOpacity: 0.5))
                    }


                    StrikePlanTile()
                    TodayComponent { AnyView(focusContent) }

                    yourShortcutsSection
                    .onGeometryChange(for: CGFloat.self)
                    {
                        $0.frame(in: .named("TodaySectionContent")).maxY
                    }
                    action:
                    {
                        shortcutsSectionBottom = $0
                    }

                    browseListsAction
                    .opacity(browseRetreated ? 0 : 1)
                    .offset(y: browseRetreated && !reduceWelcomeMotion ? -100 : 0)
                    .allowsHitTesting(!browseRetreated)
                    .accessibilityHidden(browseRetreated)
                    .animation(
                        reduceWelcomeMotion ? nil : .easeInOut(duration: 0.8),
                        value: browseRetreated)
                    .padding(.top, -8)
                    TimelineView(.everyMinute)
                    {
                        context in

                        let calendar     =                                              /* Date calculation calendar */
                            planningCalendarAccess?.document.calendar ?? .current
                        let tomorrow     =                                              /* Following local day       */
                            calendar.date(byAdding: .day, value: 1, to: context.date) ?? context.date
                        let tomorrowList =                                              /* Tomorrow list             */
                            planningCalendarAccess?.document.weeks.compactMap
                        {
                            $0.list(on: tomorrow)
                        }
                        .first

                        TodayPerspectiveSection(
                            completed: calendarDayList(context.date)?.cards.filter
                            {
                                !$0.isSectionDivider && $0.isTitleChecked
                            }
                            ?? [],
                            tomorrowList: tomorrowList,
                            onReview:
                            {
                                reviewRoute = $0
                            },
                            onSettings:
                            {
                                showsReviewRhythmSettings = true
                            },
                            onReflect:
                            {
                                todaySpace = .post
                            },
                            onPrepare:
                            {
                                perspectivePlanDate = tomorrow
                                showsPerspectivePlan = true
                            })
                    }
                    // Keep reflection distinct without a long blank break after browsing the Week
                    .modifier(TodayPerspectiveFocusTracking(isInFocus: $perspectiveInFocus))
                    .padding(.top, UIDevice.current.userInterfaceIdiom == .phone ? 56 : 16)
                    .onGeometryChange(for: CGFloat.self)
                    {
                        $0.frame(in: .named("TodaySectionContent")).minY
                    }
                    action:
                    {
                        perspectiveSectionTop = $0
                    }
                }
                .padding(20)
                // Restore the space reclaimed by removing capture’s heading and destination caption on iPhone
                .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? 0 : 10)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, UIDevice.current.userInterfaceIdiom == .phone ? 64 : 112)
                .containerRelativeFrame(.horizontal)
                .coordinateSpace(name: "TodaySectionContent")
            }
            .scrollTargetBehavior(
                TodaySectionSnapBehavior(
                    perspectiveTop: perspectiveSectionTop,
                    shortcutsBottom: shortcutsSectionBottom, enabled: !reduceWelcomeMotion)
            )
            .modifier(TodayBrowseRetreatTracking(
                isLowerSection: perspectiveInFocus, isHidden: $browseRetreated))
            .modifier(TodayScrollFadeTracking(isScrolled: $isContentScrolled))
            .modifier(TodayScrollToTop(
                animation: reduceWelcomeMotion ? nil : .easeInOut(duration: 0.35)))
            .safeAreaInset(edge: .top, spacing: 0)
            {
                HStack(spacing: 0)
                {
                    Spacer(minLength: 0)
                    todayHeaderPanel
                    Spacer(minLength: 0)
                }

                .containerRelativeFrame(.horizontal)
                .zIndex(1)
            }
            .task
            {
                // Advance Up Next and the weekday at least once a minute without caching Card data
                while !Task.isCancelled
                {
                    focusDate = .now

                    do
                    {
                        try await Task.sleep(for: .seconds(60))
                    }
                    catch
                    {
                        return
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification))
            {
                _ in

                focusDate = .now
            }
            .task(id: welcomeCue.requestID)
            {
                await welcomeCue.play(
                    reduceMotion: reduceWelcomeMotion,
                    planPulseSpeed: UIDevice.current.userInterfaceIdiom == .pad ? 1 : 1.3)
            }
            .onDisappear
            {
                welcomeCue.cancel()
                focusCelebrationToken = nil
                pendingFocusCelebration = nil
            }
            .onChange(of: reduceWelcomeMotion)
            {
                _, _ in
                welcomeCue.cancel()
            }
            .simultaneousGesture(TapGesture().onEnded
                {
                    welcomeCue.cancel()
                })
            .simultaneousGesture(DragGesture(minimumDistance: 4).onChanged
                {
                    _ in
                    welcomeCue.cancel()
                })
            .onChange(of: quickCaptureTitle)
            {
                _, _ in
                welcomeCue.cancel()
            }
            .modifier(ListSwipeUndoBanner(history: $focusDeletionUndo,
                                          accessibilityID: "today.focus.delete.undo",
                                          clearsWorkspaceToolbar: true, restore: restoreFocusDeletion))
            .scrollBounceBehavior(.always, axes: .vertical)
            .scrollIndicators(.hidden)
            .onChange(of: planningCalendarAccess?.document.currentWeekKey)
            {
                _, _ in

                removedFocusBookmark = nil
                bookmarkNoticeRevision = UUID()
                focusCompletionUndo.expire()
                focusDeletionUndo.expire()
                pendingFocusCelebration = nil
            }
            .task(id: readyFocusCelebrationID)
            {
                await presentQueuedFocusCelebration()
            }
            .task(id: focusCompletionUndo.entries.last?.token)
            {
                guard !focusCompletionUndo.entries.isEmpty else { return }
                guard !UIAccessibility.isVoiceOverRunning else { return }
                do { try await Task.sleep(for: CompletionReflectionRequest.displayDuration) }
                catch { return }
                guard !UIAccessibility.isVoiceOverRunning else { return }
                withAnimation(.easeOut(duration: CompletionReflectionRequest.fadeDuration))
                {
                    focusCompletionUndo.expire()
                    completionSuggestion = nil
                }
            }
            .task(id: bookmarkNoticeRevision)
            {
                guard removedFocusBookmark != nil else
                {
                    return
                }
                do
                {
                    try await Task.sleep(for: .seconds(1.5))
                }
                catch
                {
                    return
                }

                removedFocusBookmark = nil
            }
            .onDisappear
            {
                swipeNavigation.cancel()
                removedFocusBookmark = nil
                bookmarkNoticeRevision = UUID()
                focusCompletionUndo.expire()
                focusDeletionUndo.expire()
                pendingFocusCelebration = nil
            }
            .background
            {
                GeometryReader
                {
                    geometry in
                    Image("TodayPaper")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .overlay { StudioWorkspaceBackground(destination: .today) }
                    .accessibilityHidden(true)
                }

                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: showsAccountSettings || showsHeaderCalendar || showsTodayList
                || openedShortcut != nil || openedFocusCard != nil || reviewRoute != nil
                || showsReviewRhythmSettings || showsPerspectivePlan
                || shortcutCardCreation != nil || shortcutNoteCreation != nil)
            { _, presented in
                if presented { NotificationCenter.default.post(name: .listSwipeActionsShouldReset, object: nil) }
            }
            .fullScreenCover(item: $openedShortcut, onDismiss: { shortcutSourceImage = nil })
            {
                reference in
                WorkspacePinnedListView(reference: reference)
                .environment(\.dynamicTypeSize, readingSize)
                .environment(\.controlSize, readingControlSize)
                .environment(\.workspaceBottomBarHeight, 0)
                .overlay
                {
                    if let image = shortcutSourceImage
                    {
                        TodayShortcutFadeCurtain(image: image)
                        {
                            shortcutSourceImage = nil
                        }
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                    }
                }
                .allowsHitTesting(shortcutSourceImage == nil)
            }
            .sheet(item: $shortcutCardCreation)
            {
                TodayShortcutComposer(request: $0)
                    .environment(\.dynamicTypeSize, readingSize)
                    .environment(\.controlSize, readingControlSize)
            }
            .fullScreenCover(item: $shortcutNoteCreation)
            {
                TodayShortcutComposer(request: $0)
                    .environment(\.dynamicTypeSize, readingSize)
                    .environment(\.controlSize, readingControlSize)
                    .environment(\.workspaceBottomBarHeight, 0)
            }
            .sheet(isPresented: $showsHeaderCalendar, onDismiss:
            {
                guard let date = pendingHeaderDay else { return }
                pendingHeaderDay = nil
                guard planningCalendarAccess?.navigateToWeek(on: date) == true else
                {
                    DatabaseActivity.shared.report("This day could not be opened. Please try again")
                    return
                }
            })
            {
                PlanningDaySelector(initialDate: focusDate, selectsImmediately: true)
                { date in
                    pendingHeaderDay = date
                    showsHeaderCalendar = false
                }
                .environment(\.calendar, planningCalendarAccess?.document.calendar ?? .current)
            }
            .sheet(item: $reviewRoute)
            {
                ReviewRhythmDestination(route: $0)
            }
            .sheet(isPresented: $showsReviewRhythmSettings)
            {
                ReviewRhythmSettingsView()
            }
            .task(id: reviewNotifications.pending?.id)
            {
                // Preserve a tapped reminder until the current editor/sheet is closed
                while let pending = reviewNotifications.pending, !Task.isCancelled
                {
                    let root =                                          /* Workspace or view root */
                        UIApplication.shared.connectedScenes.compactMap
                    {
                        $0 as? UIWindowScene
                    }
                    .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController

                    if UIApplication.shared.applicationState == .active, root != nil,
                    root?.presentedViewController == nil,
                    reviewRoute == nil
                    {
                        reviewRoute = pending
                        reviewNotifications.pending = nil

                        break
                    }

                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            .sheet(isPresented: $showsPerspectivePlan)
            {
                TodayPlanView(
                    date: perspectivePlanDate, calendar: planningCalendarAccess?.document.calendar ?? .current)
            }
            .sheet(isPresented: $showsAccountSettings)
            {
                AccountSettingsView(
                    profile: profile,
                    lists: lists,
                    nativeLists: $lists, previewArchive: archivedLists,
                    onSave: onSaveProfile,
                    onRemove: onRemoveProfile
                )
            }

            .fullScreenCover(item: $openedFocusCard)
            {
                card in
                TodayFocusCardDetailView(
                    card: card, lists: $lists, labelLibrary: $labelLibrary,
                    savedCardIDs: $savedCardIDs, currentUserName: profile?.displayName ??
                        "You",
                    onArchive: onArchiveCard, onDelete: onDeleteCard
                )
                .environment(\.dynamicTypeSize, readingSize)
                .environment(\.controlSize, readingControlSize)
                .environment(\.detailUndoContext, DetailUndoContext(history: $focusDeletionUndo, lists: $lists))
                .environment(\.workspaceBottomBarHeight, 0)
            }
            .sheet(
                isPresented: $showsQuickNoteEditor,
                onDismiss:
                {
                    if !quickComposerInitialTitle.isEmpty && quickCaptureTitle.isEmpty
                    {
                        quickCaptureTitle = quickComposerInitialTitle
                    }


                    quickComposerInitialTitle = ""
                    composerTemplate = nil
                    composerInitialPresentation = nil
                    captureAction = nil
                }
            )
            {
                if let selectedTodayList
                {                               /* Current list receiving the Today edit */
                    QuickNoteComposer(
                        lists: $lists,
                        initialListID: selectedTodayList.id,
                        initialTitle: quickComposerInitialTitle,
                        template: composerTemplate,
                        captureAction: captureAction,
                        initialPresentation: composerInitialPresentation,
                        onCreated: { quickComposerInitialTitle = "" },
                        onSaveCapture:
                        {
                            capture in

                            let saved = onAddCapture(capture)           /* Saved state under review */

                            if saved
                            {
                                quickComposerInitialTitle = ""
                            }

                            return saved
                        }
                    )
                    {
                        listID, title, description, subtitle, presentation, actions in
                        onAddCard(listID, title, description, subtitle, presentation, actions)

                        quickComposerInitialTitle = ""
                    }

                    .databaseActivityOverlay()
                }
            }

            .sheet(
                isPresented: $showsTemplates,
                onDismiss:
                {
                    guard let template = pendingTemplate else
                    {
                        return
                    }

                    pendingTemplate = nil

                    ensureCurrentWeekdayList()

                    composerTemplate = template
                    captureAction = nil

                    presentQuickNoteEditor()
                }
            )
            {
                QuickCaptureTemplatesView
                {
                    template in

                    pendingTemplate = template
                    showsTemplates = false
                }
            }

            .modifier(PlanningSharedSearchPresentation(isPresented: $showsSearch))


            .onAppear
            {
                labelLibrary = LabelLibraryStore.load()

                ensureCurrentWeekdayList()
            }

            .onChange(of: quickCreateRequest)
            {
                _, _ in

                composerInitialPresentation = .card

                openQuickNoteEditor()
            }

            .onChange(of: lists)
            {
                _, _ in
                ensureCurrentWeekdayList()
                if showsTodayList
                {
                    focusedListID = selectedTodayListID
                    if focusedListID == nil { showsTodayList = false }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification))
            {
            _ in

                focusDate = .now

                ensureCurrentWeekdayList()
                if showsTodayList
                {
                    focusedListID = selectedTodayListID
                    if focusedListID == nil { showsTodayList = false }
                }
            }

            .onChange(of: labelLibrary)
            {
                _, updatedLibrary in
                LabelLibraryStore.save(updatedLibrary)
            }

            .sheet(item: $focusReflectionEditor, onDismiss: {
                isFocusReflectionPresented = false
            })
            { selected in
                if let card = selected.card(in: lists), card.currentCompletion?.id == selected.id
                {
                    CompletionReflectionSheet(card: card,
                        onSave: { eventID, rating, text in
                            selected.save(in: $lists, eventID: eventID, rating: rating, text: text)
                        }, onDelete: { event in selected.deleteEarlier(in: $lists, event: event) })
                }
                else
                {
                    VStack
                    {
                        ContentUnavailableView("Completion no longer available",
                                               systemImage: "checkmark.circle")
                        Button("Done") { focusReflectionEditor = nil }.padding()
                    }
                }
            }
            .sheet(item: $listPickerMode)
            {
                mode in

                NavigationStack
                {
                    List
                    {
                        ForEach(lists)
                        {
                            list in

                            Button
                            {
                                switch mode
                                {
                                case .chooseToday:
                                    selectTodayList(list)
                                case .browseAll:

                                    listPickerMode = nil

                                    onOpenBoardList(list.id)
                                }
                            }
                            label:
                            {
                                HStack
                                {
                                    VStack(alignment: .leading, spacing: 4)
                                    {
                                        Text(list.title)
                                        .foregroundStyle(.primary)

                                        Text("\(cardCount(in: list)) items")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    }


                                    Spacer()

                                    if selectedTodayListID == list.id
                                    {
                                        Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                    }
                                }

                                .contentShape(Rectangle())
                            }

                            .buttonStyle(.plain)
                            .accessibilityHint(
                                mode == .chooseToday ? "Sets this as today's plan" :
                                    "Opens this list on the board"
                            )
                            .modifier(
                                ContentLifecycleActions(
                                    title: list.title, kind: "List",
                                    onArchive:
                                    {
                                        onArchiveList(list.id)
                                    }, onDelete:
                                    {
                                        onDeleteList(list.id)
                                    }
                                ))
                        }
                    }

                    .navigationTitle(mode.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar
                    {
                        ToolbarItem(placement: .confirmationAction)
                        {
                            Button("Done")
                            {
                                listPickerMode = nil
                            }
                        }
                    }
                }

                .presentationDetents([.medium, .large])
            }
        }
        .overlay
        {
            if let token = focusCelebrationToken
            {
                TodayFocusCelebrationView()
                    .transition(reduceWelcomeMotion ? .opacity
                        : .scale(scale: 0.94).combined(with: .opacity))
                    .task(id: token)
                    {
                        do { try await Task.sleep(for: .milliseconds(2500)) }
                        catch { return }
                        guard focusCelebrationToken == token else { return }
                        withAnimation(.easeOut(duration: 0.3)) { focusCelebrationToken = nil }
                    }
            }
        }
        .overlay
        {
            VStack(spacing: 8)
            {
                focusCompletionUndoNotice
                focusBookmarkUndoNotice
            }
            .padding(.horizontal, 20)
            .modifier(WorkspaceNoticePlacement(fallback: 12))
            .animation(
                .easeInOut(duration:
                    reduceWelcomeMotion ? 0.15 : (removedFocusBookmark != nil ? 0.5 : 1.75)),
                value: removedFocusBookmark != nil
            )
            .animation(.easeOut(duration: CompletionReflectionRequest.fadeDuration),
                       value: focusCompletionUndo.entries.last?.token)
        }
    }


    ///
    /// @fcn        TodayHomeView.quickCaptureSection
    /// @brief      Build inline card capture and full-editor access
    /// @details    Empty Plus opens the full composer; a title creates an inline Card. Missing
    ///             destinations prompt for a List while retaining the draft
    ///
    /// @return     (some View) title field, composer button, and quick-add controls
    ///
    /// @post       Submission and selection actions delegate to the Today capture helpers
    ///
    private var quickCaptureSection: some View          /* Quick capture section                         */
    {                                                   /* Inline capture controls for the selected list */
        VStack(alignment: .leading, spacing: 8)
        {
            HStack(spacing: 8)
            {
                Button
                {
                    showsTemplates = true
                }
                label:
                {
                    Image(systemName: "plus.square")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .offset(x: readingSize.isAccessibilitySize ? 0 : -16)
                .buttonStyle(.plain)
                .accessibilityLabel("Browse templates")

                TextField(readingSize.isAccessibilitySize ? "Add…" : "Add a card to today…",
                          text: $quickCaptureTitle)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .onSubmit(addQuickCard)
                .accessibilityLabel("Quick capture card title")
                .accessibilityHint(
                    selectedTodayList.map
                    {
                                                "Adds to \($0.title)"
                    }
                    ?? "Choose today's list before adding a card"
                )
                .frame(minWidth: 0, maxWidth: .infinity)
                .offset(x: readingSize.isAccessibilitySize ? 0 : -31)

                HStack(spacing: 0)
                {
                    Button
                    {
                        if quickCaptureTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        {
                            composerInitialPresentation = .card
                            openQuickNoteEditor()
                        }
                        else
                        {
                            addQuickCard()
                        }
                    }
                    label:
                    {
                        Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }

                    .offset(x: readingSize.isAccessibilitySize ? 0 : 35)
                    .buttonStyle(.plain)
                    .accessibilityLabel(quickCaptureTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Open new card editor" : "Add card to today's list")

                    Button(action: openQuickNoteEditor)
                    {
                        Image(systemName: "arrow.up.right")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }

                    .offset(x: readingSize.isAccessibilitySize ? 0 : 18)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open full card editor")
                }
            }

            .padding(.horizontal, readingSize.isAccessibilitySize ? 0 : 12)
            .background
            {
                RoundedRectangle(cornerRadius: 8)
                .fill(.background)
                .allowsHitTesting(false)
            }


            TodayCaptureActions(onSelect: openCapture)

            if selectedTodayList == nil
            {                                           /* Keep an explicit way to choose a missing destination */
                Button("Choose today's list first")
                {
                    listPickerMode = .chooseToday
                }

                .font(.caption)
                .buttonStyle(.plain)
            }
        }

        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


///
/// One Focus check-off notice keeps Undo and the matching optional reflection together
///
/// @section    Purpose
///     Acknowledge completion of the focused activities
///
struct FocusCompletionNotice: View
{
    let presentationTitle: String
    let itemTitle: String?
    let onUndo: () -> Void
    let onReflection: (() -> Void)?
    let onDismiss: () -> Void

    ///
    /// @fcn        FocusCompletionNotice.body
    /// @brief      Present both actions within a single surface, without resizing or reordering the
    ///             list
    /// @details    Includes “Undo”, “Undo checked off” and “Dismiss completion notice” in the
    ///             rendered content
    ///
    /// @return     (some View) focus completion notice content
    ///
    var body: some View
    {
        VStack(alignment: .leading, spacing: 4)
        {
            HStack(spacing: 8)
            {
                Text(presentationTitle + " checked off")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Undo", systemImage: "arrow.uturn.backward", action: onUndo)
                    .foregroundStyle(Color.accentColor)
                    .fontWeight(.semibold).frame(minHeight: 44)
                    .accessibilityLabel("Undo checked off")
                    .accessibilityIdentifier("today.focus.completion.undo")
                Button(action: onDismiss)
                {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel("Dismiss completion notice")
            }
            if let onReflection
            {
                Button(action: onReflection)
                {
                    HStack(spacing: 10)
                    {
                        Image(systemName: "text.bubble")
                        VStack(alignment: .leading, spacing: 3)
                        {
                            Text("How did it go?").fontWeight(.semibold)
                            Text("Optional reflection" + (itemTitle.map { " · " + $0 } ?? ""))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("completion.reflectionSuggestion")
            }
        }
        .buttonStyle(.plain)
        .font(.subheadline)
        .padding(.horizontal, 16).padding(.top, 8)
        .padding(.bottom, onReflection == nil ? 8 : 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.focus.completion.notice")
    }
}


extension TodayHomeView
{
    ///
    /// @fcn        TodayHomeView.readyFocusCelebrationID
    /// @brief      Wait for the combined notice and the reflection editor's actual dismissal
    ///             completion
    /// @details    Waits for completion undo and reflection editing to clear before offering a
    ///             celebration
    ///
    /// @return     (UUID?) ready focus celebration ID when available
    ///
    private var readyFocusCelebrationID: UUID?
    {
        guard focusCompletionUndo.entries.isEmpty, focusReflectionEditor == nil,
              !isFocusReflectionPresented else { return nil }
        return pendingFocusCelebration?.id
    }

    ///
    /// @fcn        TodayHomeView.presentQueuedFocusCelebration
    /// @brief      Present praise after feedback has cleared; Undo or changed plans cancel it
    ///             safely
    /// @details    Uses `Task.sleep`, `pending.claim` and `UIAccessibility.post`
    ///
    /// @return     (Void) No return value
    ///
    private func presentQueuedFocusCelebration() async
    {
        guard let pending = pendingFocusCelebration, readyFocusCelebrationID == pending.id else { return }
        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
        guard !Task.isCancelled, pendingFocusCelebration?.id == pending.id,
              readyFocusCelebrationID == pending.id else { return }
        let current = calendarDayList(focusDate, in: lists)
        let calendar = planningCalendarAccess?.document.calendar ?? .current
        pendingFocusCelebration = nil
        guard pending.claim(after: current?.cards ?? [], currentListID: current?.id,
                            noticeIsVisible: !focusCompletionUndo.entries.isEmpty,
                            editorIsPresented: isFocusReflectionPresented || focusReflectionEditor != nil,
                            calendar: calendar) else { return }
        withAnimation(.easeOut(duration: 0.3)) { focusCelebrationToken = UUID() }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        UIAccessibility.post(notification: .announcement,
            argument: "Today's Focus is complete. You made room for what mattered")
    }
}
