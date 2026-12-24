// -------------------------------------------------------------------------------------------------
// @file       ActivityView.swift
// @brief      Recent, bookmarked, and focused Activity presentation
// @details    Resolves retained references against live owners and opens direct item destinations
//             that return to their calling Activity surface
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Identifies a saved Card in a personal collection
///
/// @section    Purpose
///     Carries the owner UUID and local List and Card identities needed to open the correct
///     retained source
///
struct PersonalSavedCardTarget: Equatable
{
    let collectionID: UUID      /* Owning personal collection         */
    let listID:       Int       /* Containing collection-local list   */
    let cardID:       Int       /* Collection-local bookmarked record */
}


///
/// Identifies a bookmarked Card within the Week snapshot
///
/// @section    Purpose
///     Retains the containing list ID and title so selecting a Saved row can resolve its original
///     content
///
enum SavedActivityResult: Identifiable
{
    case week(SavedCardResult)
    case personal(PersonalCollectionBookmarkedCard)

    ///
    /// @fcn        SavedActivityResult.card
    /// @brief      Resolve card for SavedActivityResult
    /// @details    Maps each case to its card, including `week` and `personal`
    ///
    /// @return     (KanbanCard) card
    ///
    var card: KanbanCard { switch self { case .week(let value): value.card; case .personal(let value): value.card } }

    ///
    /// @fcn        SavedActivityResult.ownerID
    /// @brief      Resolve owner ID for SavedActivityResult
    /// @details    Uses `personal`
    ///
    /// @return     (UUID?) owner ID when available
    ///
    var ownerID: UUID? { if case .personal(let value) = self { return value.collectionID }; return nil }

    ///
    /// @fcn        SavedActivityResult.id
    /// @brief      Identify SavedActivityResult values
    /// @details    Maps each case to its id, including `week` and `personal`
    ///
    /// @return     (String) id
    ///
    var id: String { switch self { case .week(let value): "week/\(value.listID)/\(value.card.id)"; case .personal(let value): "personal/" + value.id } }
}

///
/// Retain the exact source shown when Delete was requested. IDs can repeat across owners.
///
/// @section    Purpose
///     Retain the item and its original location for recovery from Activity
///
struct ActivityItemDeletion {
    let ownerID: UUID
    let isWeek: Bool
    let listID: Int
    let card: KanbanCard
    let location: String

    ///
    /// @fcn        ActivityItemDeletion.matches(_:)
    /// @brief      Check whether ActivityItemDeletion matches
    /// @details    Uses `owner.lists.first` and `list.cards.first`
    ///
    /// @param[in]  owner  Owner (PersonalCollection)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func matches(_ owner: PersonalCollection) -> Bool {
        guard owner.id == ownerID, owner.isActive, !card.isEditingLocked, !card.isSectionDivider,
              let list = owner.lists.first(where: { $0.id == listID && !$0.isArchived }),
              list.cards.first(where: { $0.id == card.id }) == card else { return false }
        return true
    }


    ///
    /// @fcn        ActivityItemDeletion.updatedOwner(_:)
    /// @brief      Resolve updated owner for ActivityItemDeletion
    /// @details    Requires `matches(owner)` before continuing
    ///
    /// @param[in]  owner  Owner (PersonalCollection)
    ///
    /// @return     (PersonalCollection?) updated owner when available
    ///
    func updatedOwner(_ owner: PersonalCollection) -> PersonalCollection? {
        guard matches(owner) else { return nil }
        var updated = owner
        updated.permanentlyDeleteCard(card.id)
        return updated
    }
}


extension ListSwipeUndo.Deletion {
    ///
    /// @fcn        ListSwipeUndo.Deletion.restoredActivityOwner(_:)
    /// @brief      Resolve restored activity owner for Deletion
    /// @details    Sets `result`, `updated` and `updated.lists` before returning
    ///
    /// @param[in]  owner  Owner (PersonalCollection)
    ///
    /// @return     (PersonalCollection?) restored activity owner when available
    ///
    func restoredActivityOwner(_ owner: PersonalCollection) -> PersonalCollection? {
        guard owner.id == ownerID, owner.isActive,
              let result = restoring(in: owner.lists, bookmarks: owner.savedCardIDs) else { return nil }
        var updated = owner
        updated.lists = result.0
        updated.savedCardIDs = result.1
        return updated
    }
}

///
/// Saved card result
///
/// @section    Purpose
///     Associate a saved Card with its location for opening from Activity
///
struct SavedCardResult: Identifiable
{
    let card:      KanbanCard           /* Saved card data           */
    let listID:    Int                  /* List opened when selected */
    let listTitle: String               /* Containing list title     */

    ///
    /// @fcn        SavedCardResult.id
    /// @brief      Identify a bookmarked-card row
    /// @details    Reuses the card's stable identity in the Week snapshot
    ///
    /// @return     (Int) card identity
    ///
    /// @pre        Card IDs are unique within the displayed Week Board
    /// @post       Bookmark membership and card content remain unchanged
    ///
    var id: Int         /* Owner-local numeric ID */
    {
        card.id
    }           /* Saved card's stable Board-local identity */
}


///
/// Defines the active Activity content selection
///
/// @section    Purpose
///     Distinguishes the available Saved and focus categories while keeping the underlying Cards in
///     their original owners
///
enum ActivityFocus: String, CaseIterable, Identifiable
{
    case dueSoon = "Due soon", stillOpen = "Still open", saved = "Saved", labels = "By label"

    ///
    /// @fcn        ActivityFocus.id
    /// @brief      Identify ActivityFocus values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String                                                      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        ActivityFocus.symbol
    /// @brief      Resolve symbol for ActivityFocus
    /// @details    Maps each case to its symbol, including `saved`, `dueSoon` and `stillOpen`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String          /* Selected symbol name */
    {
        switch self
        {
        case .saved:
                    "bookmark";

        case .dueSoon:
                    "clock";

        case .stillOpen:
                    "clock.arrow.circlepath";

        case .labels:
                    "tag"
        }
    }
}


///
/// Activity preview
///
/// @section    Purpose
///     Limit the initial Activity rows while keeping the rest available on demand
///
enum ActivityPreview: Int, CaseIterable
{
    case three = 3, five = 5, seven = 7, ten = 10, all = 0
    static let key = "Plenact.ActivityPreviewCount"

    ///
    /// @fcn        ActivityPreview.title
    /// @brief      Resolve title for ActivityPreview
    /// @details    Uses `String`
    ///
    /// @return     (String) title
    ///
    var title: String { self == .all ? "All" : String(rawValue) }

    ///
    /// @fcn        ActivityPreview.visible(_:)
    /// @brief      Resolve visible for ActivityPreview
    /// @details    Returns `self == .all ? total : min(total, rawValue)`
    ///
    /// @param[in]  total  Total (Int)
    ///
    /// @return     (Int) visible
    ///
    func visible(_ total: Int) -> Int
    {
        self == .all ? total : min(total, rawValue)
    }
}

///
/// Selects Activity content by its focus rules
///
/// @section    Purpose
///     Evaluates due-soon and other derived views without changing completion, importance, or
///     stored Card data
///
enum ActivityFocusSelection
{
    ///
    /// @fcn        ActivityFocusSelection.dueGroup(_:now:calendar:includingCompleted:)
    /// @brief      Resolve due group for ActivityFocusSelection
    /// @details    Uses `calendar.startOfDay` and `calendar.date`
    ///
    /// @param[in]  card                Card to process
    /// @param[in]  now                 Reference time for comparisons
    /// @param[in]  calendar            Calendar used for local date calculations
    /// @param[in]  includingCompleted  Including completed (Bool)
    ///
    /// @return     (ActivityFocus?) due group when available
    ///
    static func dueGroup(_ card: KanbanCard, now: Date, calendar: Calendar,
                         includingCompleted: Bool = false) -> ActivityFocus?
    {
        guard !card.isSectionDivider, !card.closedWithoutCompletion,
              includingCompleted || !card.isTitleChecked,
              card.dueDateKind.includesDate, let due = card.dueDate else { return nil }
        let today = calendar.startOfDay(for: now)
        if due < (card.dueDateKind.includesTime ? now : today) { return .stillOpen }
        guard let horizon = calendar.date(byAdding: .day, value: 7, to: today),
              due < horizon else { return nil }
        return .dueSoon
    }


    ///
    /// @fcn        ActivityFocusSelection.isDueSoon(_:now:calendar:)
    /// @brief      Check whether ActivityFocusSelection is due soon
    /// @details    Evaluates `dueGroup(card, now: now, calendar: calendar) == .dueSoon`
    ///
    /// @param[in]  card      Card to process
    /// @param[in]  now       Reference time for comparisons
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isDueSoon(_ card: KanbanCard, now: Date = .now, calendar: Calendar = .current) -> Bool
    {
        dueGroup(card, now: now, calendar: calendar) == .dueSoon
    }


    ///
    /// @fcn        ActivityFocusSelection.dueReason(_:now:calendar:)
    /// @brief      Describe a card's due status for Activity
    /// @details    Compares its due date with the reference time and local day to produce the
    ///             contextual reason text
    ///
    /// @param[in]  card      Card or note being inspected or changed
    /// @param[in]  now       Reference time used instead of an implicit clock read
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (String) still-open, due-today, or due text; an empty string when no due date
    ///             exists
    ///
    static func dueReason(_ card: KanbanCard, now: Date = .now, calendar: Calendar = .current) -> String
    {
        guard let due = card.dueDate else
        {
            return ""
        }

        if dueGroup(card, now: now, calendar: calendar, includingCompleted: true) == .stillOpen
        {
            return "Still open · " + card.dueDateLabel
        }

        if calendar.isDate(due, inSameDayAs: now)
        {
            return "Due today · " + card.dueDateLabel
        }

        return "Due · " + card.dueDateLabel
    }
}


///
/// Activity card completion
///
/// @section    Purpose
///     Updates only the completion field of a live, editable Activity item
///
enum ActivityCardCompletion
{
    ///
    /// @fcn        ActivityCardCompletion.updatedList(_:cardID:checked:)
    /// @brief      Prepare a completion edit without replacing unrelated card content
    /// @details    Uses `list.cards.firstIndex`
    ///
    /// @param[in]  list     Current owner list
    /// @param[in]  cardID   Owner-local card identity
    /// @param[in]  checked  Requested completion state
    ///
    /// @return     (KanbanList?) edited list, or nil for missing, archived, or locked content
    ///
    static func updatedList(_ list: KanbanList, cardID: Int, checked: Bool) -> KanbanList?
    {
        guard !list.isArchived,
              let index = list.cards.firstIndex(where: { $0.id == cardID }),
              !list.cards[index].isSectionDivider, !list.cards[index].isEditingLocked else { return nil }
        var updated = list
        updated.cards[index].isTitleChecked = checked
        return updated
    }
}


///
/// Defines the toolbar's revisit destinations
///
/// @section    Purpose
///     Supplies labels, symbols, and explanations for recent, bookmarked, and archived content
///
enum ToolbarRevisitDestination: String, CaseIterable, Identifiable
{
    case recent, bookmarked, archived

    ///
    /// @fcn        ToolbarRevisitDestination.id
    /// @brief      Identify ToolbarRevisitDestination values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String                      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        ToolbarRevisitDestination.title
    /// @brief      Resolve title for ToolbarRevisitDestination
    /// @details    Maps each case to its title, including `recent`, `bookmarked` and `archived`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        switch self
        {
        case .recent:
                    "Recently viewed";

        case .bookmarked:
                    "Bookmarked";

        case .archived:
                    "Archived content"
        }
    }

    ///
    /// @fcn        ToolbarRevisitDestination.symbol
    /// @brief      Resolve symbol for ToolbarRevisitDestination
    /// @details    Maps each case to its symbol, including `recent`, `bookmarked` and `archived`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String          /* Selected symbol name */
    {
        switch self
        {
        case .recent:
                    "clock.arrow.circlepath";

        case .bookmarked:
                    "bookmark";

        case .archived:
                    "archivebox"
        }
    }

    ///
    /// @fcn        ToolbarRevisitDestination.detail
    /// @brief      Resolve detail for ToolbarRevisitDestination
    /// @details    Maps each case to its detail, including `recent`, `bookmarked` and `archived`
    ///
    /// @return     (String) detail
    ///
    var detail: String          /* Owned action detail */
    {
        switch self
        {
        case .recent:
                    "Pick up where you left off"
        case .bookmarked:
                    "Return to something you kept"
        case .archived:
                    "Find collections you put away"
        }
    }
}


///
/// Presents the toolbar's revisit choices
///
/// @section    Purpose
///     Delegates destination selection to the caller so the existing Activity navigation remains
///     authoritative
///
struct ToolbarRevisitMenu: View
{
    let onChoose: (ToolbarRevisitDestination) -> Void           /* Choose callback */

    ///
    /// @fcn        ToolbarRevisitMenu.body
    /// @brief      Build the toolbar revisit menu interface
    /// @details    Includes “Revisit” in the rendered content
    ///
    /// @return     (some View) toolbar revisit menu content
    ///
    var body:     some View     /* Toolbar Revisit Menu layout */
    {
        VStack(alignment: .leading, spacing: 4)
        {
            Text("Revisit").font(.headline).accessibilityAddTraits(.isHeader).padding(.bottom, 8)
            ForEach(ToolbarRevisitDestination.allCases)
            {
                choice in
                Button
                {
                    onChoose(choice)
                }
                label:
                {
                    HStack(spacing: 12)
                    {
                        Image(systemName: choice.symbol).frame(width: 24).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 3)
                        {
                            Text(choice.title).font(.subheadline)
                            Text(choice.detail).font(.caption).foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("toolbar.revisit." + choice.rawValue)
            }
        }
        .padding(16).frame(idealWidth: 290)
    }
}


///
/// Presents recent, bookmarked, and archived Activity content
///
/// @section    Purpose
///     Resolves retained references against live calendar and Library owners and presents direct
///     item routes that return to Activity
///
struct SavedCardsView: View
{
    @Environment(\.planningCalendarAccess) private var completionAccess
    @Environment(\.workspaceBottomBarHeight) private var completionToolbarHeight
    @Environment(\.workspaceBottomBarTopInset) private var completionToolbarTopInset
    @State private var pendingCompletions: [LibraryRecentItem] = []

    let planningDocument:   PlanningCalendarDocument?                   /* Planning document   */
    var revisitDestination: Binding<ToolbarRevisitDestination?> =       /* Revisit destination */
        .constant(nil)

    ///
    /// @fcn        SavedCardsView.revisit
    /// @brief      Resolve revisit for SavedCardsView
    /// @details    Returns `revisitDestination.wrappedValue`
    ///
    /// @return     (ToolbarRevisitDestination?) revisit when available
    ///
    private var revisit:    ToolbarRevisitDestination?          /* Requested Activity destination */
    {
        revisitDestination.wrappedValue
    }

    @AppStorage(ActivitySavedOrderStore.key) private var savedOrderData = Data()

    ///
    /// @fcn        SavedCardsView.currentWeekID
    /// @brief      Resolve current week ID for SavedCardsView
    /// @details    Uses `planningDocument?.weeks.first`
    ///
    /// @return     (UUID?) current week ID when available
    ///
    private var currentWeekID: UUID? {
        planningDocument?.weeks.first { $0.startKey == planningDocument?.currentWeekKey }?.id
    }

    ///
    /// @fcn        SavedCardsView.orderedSavedItems
    /// @brief      Resolve ordered saved items for SavedCardsView
    /// @details    Uses `ActivitySavedOrderStore.newestFirst`, `savedCards.map` and
    ///             `personalSavedCards.map`
    ///
    /// @return     ([SavedActivityResult]) ordered saved items
    ///
    private var orderedSavedItems: [SavedActivityResult]
    {
        let weekID = currentWeekID
        return ActivitySavedOrderStore.newestFirst(savedCards.map(SavedActivityResult.week)
            + personalSavedCards.map(SavedActivityResult.personal), card: { $0.card },
            ownerID: { $0.ownerID ?? weekID }, hints: ActivitySavedOrderStore.decode(savedOrderData))
    }

    @AppStorage(ActivityRecentStore.key) private var recentData                        =        /* Recent data              */
        Data()
    @AppStorage("Plenact.ActivityShowsCovers") private var showsCovers                 =        /* Covers visibility        */
        true
    @AppStorage("Plenact.ActivityRecentSquareCards") private var usesSquareRecentCards =        /* Uses square recent cards */
        false
    @Environment(\.accessibilityReduceMotion) private var reduceRecentMotion                    /* Reduce recent motion     */
    @State private var isBrowserCollapsed = false
    @State private var recentShelfHeight: CGFloat = 0
    @State private var isRecentShelfCollapsed = false                                           /* Recent disclosure state  */
    @Environment(\.appReturnResetRequest) private var appReturnResetRequest                     /* App return reset request */
    @State private var query                           = ""                                     /* Search text              */
    @State private var showsSearch                     = false                                  /* Search visibility        */
    @State private var confirmsClear                   = false                                  /* Confirms clear           */
    @State private var focus:            ActivityFocus = .dueSoon                                 /* Today Focus selection    */
    @AppStorage(ActivityPreview.key) private var preview = ActivityPreview.five
    @State private var showingAll = false
    @State private var now = Date.now

    ///
    /// @fcn        SavedCardsView.limit
    /// @brief      Resolve limit for SavedCardsView
    /// @details    Returns `showingAll || revisit != nil ? .all : preview`
    ///
    /// @return     (ActivityPreview) limit
    ///
    private var limit: ActivityPreview { showingAll || revisit != nil ? .all : preview }

    @State private var historicalTarget: ActivityRecentResult?          /* Historical target   */
    @State private var selectedLabelID:  String?                        /* Selected label ID   */
    @State private var focusLabelLibrary             =                  /* Focus label library */
        LabelLibraryStore.load()

    ///
    /// @fcn        SavedCardsView.focusCalendar
    /// @brief      Resolve focus calendar for SavedCardsView
    /// @details    Returns `planningDocument?.calendar ?? .current`
    ///
    /// @return     (Calendar) focus calendar
    ///
    private var focusCalendar: Calendar         /* Focus calendar */
    {
        planningDocument?.calendar ?? .current
    }


    ///
    /// @fcn        SavedCardsView.availableFocusItems
    /// @brief      Resolve available focus items for SavedCardsView
    /// @details    Uses `list.isArchived`, `card.isSectionDivider` and `items.append`
    ///
    /// @return     ([ActivityRecentResult]) available focus items
    ///
    private var availableFocusItems: [ActivityRecentResult]     /* Available focus items */
    {
        var items: [ActivityRecentResult] = []          /* Items being processed */

        for week in planningDocument?.weeks ?? []
        {
            let current =                                               /* Current operation snapshot */
                week.startKey == planningDocument?.currentWeekKey

            for list in (current ? lists : week.collection.lists) where !list.isArchived
            {
                for card in list.cards where !card.isSectionDivider
                {
                    items.append(
                        ActivityRecentResult(
                            item: LibraryRecentItem(collectionID: week.id, cardID: card.id), card: card, list: list,
                            location: list.title + " · " + week.compactRangeTitle, week: week, isCurrent: current))
                }
            }
        }

        for collection in collections where collection.isActive
        {
            for list in collection.lists where !list.isArchived
            {
                for card in list.cards where !card.isSectionDivider
                {
                    items.append(
                        ActivityRecentResult(
                            item: LibraryRecentItem(collectionID: collection.id, cardID: card.id), card: card,
                            list: list,
                            location: collection.title == list.title
                            ? collection.title : collection.title + " · " + list.title, week: nil, isCurrent: false)
                    )
                }
            }
        }

        return items
    }

    ///
    /// @fcn        SavedCardsView.availableFocusLabels
    /// @brief      Resolve available focus labels for SavedCardsView
    /// @details    Uses `availableFocusItems.flatMap`, `assigned.union` and `assigned.compactMap`
    ///
    /// @return     ([KanbanLabel]) available focus labels
    ///
    private var availableFocusLabels: [KanbanLabel]     /* Available focus labels */
    {
        let assigned = Set(availableFocusItems.flatMap          /* Mapped assigned values */
            {
                $0.card.labelIDs
            })

        let membership = LabelMembership(focusLabelLibrary)
        let visible = assigned.union(assigned.compactMap { membership.parents[$0] })
        return focusLabelLibrary.labels.filter
        {
            visible.contains($0.id)
        }
        .sorted
        {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    ///
    /// @fcn        SavedCardsView.selectedFocusLabel
    /// @brief      Resolve selected focus label for SavedCardsView
    /// @details    Uses `availableFocusLabels.first`
    ///
    /// @return     (KanbanLabel?) selected focus label when available
    ///
    private var selectedFocusLabel: KanbanLabel?        /* Selected focus label */
    {
        availableFocusLabels.first
        {
            $0.id == selectedLabelID
        }
    }

    ///
    /// @fcn        SavedCardsView.focusedItems(_:)
    /// @brief      Resolve focused items for SavedCardsView
    /// @details    Uses `items.filter`, `ActivityFocusSelection.dueGroup` and
    ///             `pendingCompletions.contains`
    ///
    /// @param[in]  items  Items ([ActivityRecentResult])
    ///
    /// @return     ([ActivityRecentResult]) focused items
    ///
    private func focusedItems(_ items: [ActivityRecentResult]) -> [ActivityRecentResult]
    {
        switch focus
        {
        case .saved:
            return []
        case .dueSoon, .stillOpen:
            let calendar = focusCalendar
            return items.filter { result in
                ActivityFocusSelection.dueGroup(result.card, now: now, calendar: calendar,
                    includingCompleted: pendingCompletions.contains { $0.id == result.id }) == focus
            }.sorted {
                let lhs = $0.card.dueDate ?? .distantFuture
                let rhs = $1.card.dueDate ?? .distantFuture
                if lhs == rhs { return $0.id < $1.id }
                return focus == .stillOpen ? lhs > rhs : lhs < rhs
            }
        case .labels:
            guard let selectedLabelID else { return [] }
            let membership = LabelMembership(focusLabelLibrary)
            return items.filter { membership.matches($0.card.labelIDs, labelID: selectedLabelID) }
        }
    }


    ///
    /// @fcn        SavedCardsView.moreButton(_:action:)
    /// @brief      Present more button in SavedCardsView
    /// @details    Composes `Button`, `HStack` and `Text` for SavedCardsView
    ///
    /// @param[in]  remaining  Remaining (Int)
    /// @param[in]  action     Callback for action
    ///
    /// @return     (some View) more button view
    ///
    private func moreButton(_ remaining: Int, action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            HStack {
                Text("View \(remaining) more")
                Image(systemName: "arrow.right")
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }


    ///
    /// @fcn        SavedCardsView.focusHeading
    /// @brief      Present focus heading in SavedCardsView
    /// @details    Includes “Show items” and “Activity view: ” in the rendered content
    ///
    /// @return     (some View) focus heading view
    ///
    private var focusHeading: some View         /* Focus heading */
    {
        Menu
        {
            Picker("Show items", selection: $focus)
            {
                ForEach(ActivityFocus.allCases)
                {
                    option in
                    Label(option.rawValue, systemImage: option.symbol).tag(option)
                }
            }
        }
        label:
        {
            HStack(spacing: 8)
            {
                Label(focus.rawValue, systemImage: focus.symbol).font(.title2.weight(.semibold))
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
            } .foregroundStyle(.primary).frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .tint(.primary)
        .accessibilityLabel("Activity view: " + focus.rawValue)
    }

    ///
    /// @fcn        SavedCardsView.browserCollapsePrompt(_:)
    /// @brief      Make the browser's introduction a full-width collapse target
    /// @details    Includes “Collapse ” in the rendered content
    ///
    /// @param[in]  text  Description of the selected Activity section
    ///
    /// @return     (some View) accessible introductory button
    ///
    private func browserCollapsePrompt(_ text: String) -> some View
    {
        Button
        {
            exposedActivityItem = nil
            isBrowserCollapsed = true
        }
        label:
        {
            Text(text).font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Collapse " + focus.rawValue)
        .accessibilityHint(text)
        .accessibilityIdentifier("activity.browser.collapse")
    }


    ///
    /// @fcn        SavedCardsView.expandBrowser
    /// @brief      Present expand browser in SavedCardsView
    /// @details    Includes “Expand ” in the rendered content
    ///
    /// @return     (some View) expand browser view
    ///
    @ViewBuilder
    private var expandBrowser: some View
    {
        Button { isBrowserCollapsed = false } label: {
            VStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill(.secondary.opacity(0.6)).frame(height: 2)
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Expand " + focus.rawValue)
        .accessibilityIdentifier("activity.browser.expand")
    }

    ///
    /// @fcn        SavedCardsView.activitySwipe(_:)
    /// @brief      Present activity swipe in SavedCardsView
    /// @details    Composes `SlidingFocusDeleteAction` for SavedCardsView
    ///
    /// @param[in]  target  Target (ActivityItemDeletion?)
    ///
    /// @return     (some ViewModifier) activity swipe view
    ///
    private func activitySwipe(_ target: ActivityItemDeletion?) -> some ViewModifier {
        SlidingFocusDeleteAction(cardID: target.map { "\($0.ownerID)/\($0.listID)/\($0.card.id)" } ?? "",
            exposedID: $exposedActivityItem, enabled: target?.card.isEditingLocked == false,
            actionIdentifier: "activity.swipeDelete", onSwipe: { swipeGuard.recordSwipe() },
            onDelete: { deletingCard = target })
    }


    ///
    /// @fcn        SavedCardsView.acceptsRowTap
    /// @brief      Check whether SavedCardsView accepts row tap
    /// @details    Requires `swipeGuard.allowsTap()` before continuing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func acceptsRowTap() -> Bool {
        guard swipeGuard.allowsTap() else { return false }
        guard exposedActivityItem == nil else {
            exposedActivityItem = nil
            return false
        }
        return true
    }


    ///
    /// @fcn        SavedCardsView.focusContent(_:)
    /// @brief      Present focus content in SavedCardsView
    /// @details    Includes “Choose a label” in the rendered content
    ///
    /// @param[in]  focusedItems  Focused items ([ActivityRecentResult])
    ///
    /// @return     (some View) focus content view
    ///
    private func focusContent(_ focusedItems: [ActivityRecentResult]) -> some View         /* Focus content */
    {
        Group
        {
            if focus == .labels
            {
                Menu
                {
                    ForEach(availableFocusLabels)
                    {
                        label in
                        Button
                        {
                            selectedLabelID = label.id
                        }
                        label:
                        {
                            Label(label.name, systemImage: selectedLabelID == label.id ? "checkmark" :
                                "tag"
                            )
                        }
                    }
                }
                label:
                {
                    HStack
                    {
                        if let label = selectedFocusLabel
                        {
                            KanbanLabelChip(label: label)
                        }
                        else
                        {
                            Text("Choose a label")
                        }

                        Image(systemName: "chevron.down").font(.caption)
                    } .frame(minHeight: 44)
                } .disabled(availableFocusLabels.isEmpty)
                browserCollapsePrompt("Cards and notes using this label across your Week and Plans")
            }
            else
            {
                browserCollapsePrompt(
                    focus == .stillOpen ? "Items whose due date or time has passed" :
                    "Upcoming items due today or in the next six days"
                )
            }

            if focusedItems.isEmpty
            {
                Text(
                    focus == .labels
                    ? (availableFocusLabels.isEmpty
                        ? "Add labels to a card or note to browse them here"
                        : "No items match this label and search")
                    : (focus == .stillOpen ? "Nothing still open matches this view" : "Nothing due soon matches this view")
                )
                .font(.subheadline).foregroundStyle(.secondary)
            }

            ForEach(focusedItems.prefix(limit.visible(focusedItems.count)))
            {
                result in
                HStack(alignment: .top, spacing: 12)
                {
                    if focus != .labels && result.card.presentation == .card
                    {
                        CompletedItemMutationButton(card: result.card, action: {
                            guard acceptsRowTap() else { return }
                            if result.card.isTitleChecked
                            {
                                undoCompletion(result.item)
                            }
                            else if saveCompletion(result, checked: true)
                            {
                                withAnimation(.easeInOut(duration: 0.25))
                                {
                                    pendingCompletions.append(result.item)
                                }
                            }
                        }, onOutcome: { choice, note in
                            if !saveCompletion(result, checked: false, outcome: choice, note: note) {
                                DatabaseActivity.shared.report("Could not save the outcome")
                            }
                        }) {
                            Image(systemName: result.card.isTitleChecked ? "checkmark.square.fill" :
                                "square"
                            )
                                .foregroundStyle(result.card.isTitleChecked ? Color.green : Color.secondary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(result.card.isEditingLocked)
                        .accessibilityLabel(result.card.isTitleChecked ? "Undo checked off: " + result.card.word :
                            "Check off: "
                         + result.card.word)
                        .accessibilityValue(result.card.isTitleChecked ? "Completed" :
                            "Not completed"
                        )
                        .accessibilityIdentifier("activity.dueSoon.check." + result.id)
                    }
                    else
                    {
                        Image(systemName: result.card.presentation == .note ? "note.text" :
                            "rectangle"
                        )
                            .foregroundStyle(Color.accentColor)
                    }

                    Button
                    {
                        openRecent(result)
                    }
                    label:
                    {
                        HStack(alignment: .top)
                        {
                            VStack(alignment: .leading, spacing: 4)
                            {
                                Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .subheadline.weight(.semibold), color: .primary)

                                Text(result.location).font(.caption).foregroundStyle(.secondary)
                                Text(focus != .labels
                                     ? ActivityFocusSelection.dueReason(result.card, now: now, calendar: focusCalendar)
                                     : "Label: " + (selectedFocusLabel?.name ?? ""))
                                    .font(.caption).foregroundStyle(focus == .dueSoon ? Color.orange : Color.secondary)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens this item in " + result.location)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
                .modifier(activitySwipe(ActivityItemDeletion(ownerID: result.item.collectionID,
                    isWeek: result.week != nil, listID: result.list.id,
                    card: result.card, location: result.location)))
                .transition(reduceRecentMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }


    ///
    /// @fcn        SavedCardsView.deleteItem(_:)
    /// @brief      Delete item for SavedCardsView
    /// @details    Uses `planningDocument?.weeks.first`, `collections.first` and `target.matches`
    ///
    /// @param[in]  target  Target (ActivityItemDeletion)
    ///
    /// @return     (Void) No return value
    ///
    private func deleteItem(_ target: ActivityItemDeletion) {
        let source: [KanbanList]
        let bookmarks: Set<Int>
        if target.isWeek && target.ownerID == currentWeekID {
            source = lists
            bookmarks = savedCardIDs
        } else {
            let owner = target.isWeek
                ? planningDocument?.weeks.first(where: { $0.id == target.ownerID })?.collection
                : collections.first(where: { $0.id == target.ownerID })
            guard let owner, target.matches(owner) else { deletionFailed = true; return }
            source = owner.lists
            bookmarks = owner.savedCardIDs
        }
        guard let list = source.first(where: { $0.id == target.listID && !$0.isArchived }),
              list.cards.contains(target.card) else { deletionFailed = true; return }
        let previous = deletionHistory.deletions.last?.token
        deletionHistory.delete(target.card, from: list, bookmarks: bookmarks,
            reduceMotion: reduceRecentMotion, cleanMedia: completionAccess?.cleanDeletedMedia,
            ownerID: target.ownerID, save: { _ in onDeleteCard(target) })
        guard previous != deletionHistory.deletions.last?.token else { deletionFailed = true; return }
        pendingCompletions.removeAll {
            $0.collectionID == target.ownerID && $0.cardID == target.card.id
        }
    }


    ///
    /// @fcn        SavedCardsView.saveCompletion(_:checked:outcome:note:)
    /// @brief      Save completion through the item's current, owner-qualified workspace
    /// @details    Requires a value from `completionAccess` before continuing
    ///
    /// @param[in]  result   Live Activity item and its owner
    /// @param[in]  checked  Requested completion state
    /// @param[in]  outcome  Outcome (CardOutcome?)
    /// @param[in]  note     Note (String?)
    ///
    /// @return     (Bool) whether the canonical owner accepted and persisted the edit
    ///
    private func saveCompletion(_ result: ActivityRecentResult, checked: Bool,
                                outcome: CardOutcome? = nil, note: String? = nil) -> Bool
    {
        guard let access = completionAccess else { return false }

        ///
        /// @fcn        SavedCardsView.saveCompletion.applyingChange(to:)
        /// @brief      Resolve applying change for saveCompletion
        /// @details    Uses `ActivityCardCompletion.updatedList` and `list.cards.firstIndex`
        ///
        /// @param[in]  list  List containing the affected items
        ///
        /// @return     (KanbanList?) applying change when available
        ///
        func applyingChange(to list: KanbanList) -> KanbanList? {
            guard let outcome else {
                return ActivityCardCompletion.updatedList(list, cardID: result.card.id, checked: checked)
            }
            guard !list.isArchived, let index = list.cards.firstIndex(of: result.card),
                  !result.card.isEditingLocked else { return nil }
            var edited = list
            edited.cards[index].setOutcome(outcome, note: note)
            return edited
        }


        if var week = access.document.weeks.first(where: { $0.id == result.item.collectionID })
        {
            if week.startKey == access.document.currentWeekKey
            {
                // Activity receives active lists; retain archived lists in the persisted Week
                for liveList in lists
                {
                    if let index = week.collection.lists.firstIndex(where: { $0.id == liveList.id })
                    {
                        week.collection.lists[index] = liveList
                    }
                    else
                    {
                        week.collection.lists.append(liveList)
                    }
                }
            }
            guard let index = week.collection.lists.firstIndex(where: { $0.id == result.list.id }),
                  let updated = applyingChange(to: week.collection.lists[index])
            else { return false }
            week.collection.lists[index] = updated
            return access.saveWeek(week)
        }
        guard var collection = access.library.first(where: { $0.id == result.item.collectionID && $0.isActive }),
              let index = collection.lists.firstIndex(where: { $0.id == result.list.id }),
              let updated = applyingChange(to: collection.lists[index])
        else { return false }
        collection.lists[index] = updated
        return access.saveLibrary(collection)
    }


    ///
    /// @fcn        SavedCardsView.undoCompletion(_:)
    /// @brief      Restore only the live completion state and remove its pending notice
    /// @details    Uses `availableFocusItems.first` and `pendingCompletions.removeAll`
    ///
    /// @param[in]  item  Owner-qualified identity of the completed card
    ///
    /// @return     (Void) No return value
    ///
    private func undoCompletion(_ item: LibraryRecentItem)
    {
        guard let result = availableFocusItems.first(where: { $0.id == item.id }),
              !result.card.isTitleChecked || saveCompletion(result, checked: false) else { return }
        withAnimation(.easeInOut(duration: 0.3))
        {
            pendingCompletions.removeAll { $0.id == item.id }
        }
    }


    ///
    /// @fcn        SavedCardsView.completionNotice
    /// @brief      Keep the completion Undo action clear of the workspace toolbar
    /// @details    Includes “Card checked off”, “Undo” and “Undo checked off” in the rendered
    ///             content
    ///
    /// @return     (some View) transient completion notice, including newest-first Undo
    ///
    @ViewBuilder private var completionNotice: some View
    {
        if let pending = pendingCompletions.last
        {
            HStack(spacing: 16)
            {
                Label("Card checked off", systemImage: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(.primary)
                Spacer(minLength: 8)
                Button("Undo", systemImage: "arrow.uturn.backward") { undoCompletion(pending) }
                    .font(.headline).frame(minHeight: 44)
                    .accessibilityLabel("Undo checked off")
                    .accessibilityIdentifier("activity.dueSoon.undo")
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .padding(.horizontal, 16)
            .modifier(WorkspaceNoticePlacement(fallback: 12))
            .transition(reduceRecentMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }


    ///
    /// Resolves a retained Activity reference to live content
    ///
    /// @section    Purpose
    ///     Pairs the recent-item identity with its Card, List, location, and optional dated Week
    ///     for direct navigation
    ///
    private struct ActivityRecentResult: Identifiable
    {
        let item:      LibraryRecentItem        /* Item under consideration       */
        let card:      KanbanCard               /* Card under consideration       */
        let list:      KanbanList               /* List under consideration       */
        let location:  String                   /* Resolved place metadata        */
        let week:      DatedPlanningWeek?       /* Dated Week under consideration */
        let isCurrent: Bool                     /* Current state                  */

        ///
        /// @fcn        SavedCardsView.ActivityRecentResult.id
        /// @brief      Identify ActivityRecentResult values
        /// @details    Returns `item.id`
        ///
        /// @return     (String) id
        ///
        var id:        String           /* Record or view identity */
        {
            item.id
        }
    }


    ///
    /// @fcn        SavedCardsView.matches(_:_:)
    /// @brief      Match saved content against the current search text
    /// @details    Searches the supplied title and location so users can find items by either
    ///             content or owner context
    ///
    /// @param[in]  title     Display title or proposed title text
    /// @param[in]  location  Human-readable owner and list location used for matching
    ///
    /// @return     (Bool) true when the current search matches the supplied title or location
    ///
    private func matches(_ title: String, _ location: String) -> Bool
    {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || (title + " " + location).localizedStandardContains(query.trimmingCharacters(in: .whitespacesAndNewlines))
    }


    ///
    /// @fcn        SavedCardsView.recents
    /// @brief      Resolve recents for SavedCardsView
    /// @details    Uses `ActivityRecentStore.load`, `items.compactMap` and `collections.first`
    ///
    /// @return     ([ActivityRecentResult]) recents
    ///
    private var recents: [ActivityRecentResult]         /* Recently accessed items */
    {
        let items =             /* Items being processed */
        recentData.isEmpty
        ? ActivityRecentStore.load()
        : ((try? JSONDecoder().decode([LibraryRecentItem].self, from: recentData)) ?? [])

        return items.compactMap
        {
            item in
            if let collection = collections.first(where:
                {
                    $0.id == item.collectionID && $0.isActive
                }),
            let list = collection.lists.first(where:
                {
                    !$0.isArchived && $0.cards.contains(where:
                        {
                            $0.id == item.cardID && !$0.isSectionDivider
                        })
                }),
            let card = list.cards.first(where:
                {
                    $0.id == item.cardID
                }),
            matches(card.word, collection.title + " " + list.title)
            {
                return ActivityRecentResult(
                    item: item, card: card, list: list,
                    location: collection.title == list.title ? collection.title : collection.title +
                        " · "
                     + list.title,
                    week: nil, isCurrent: false)
            }

            guard let week = planningDocument?.weeks.first(where:
                {
                    $0.id == item.collectionID
                }) else
            {
                return nil
            }

            let current =                                               /* Current operation snapshot      */
                week.startKey == planningDocument?.currentWeekKey
            let source  =                                               /* Source value for this operation */
                current ? lists : week.collection.lists

            guard
            let list = source.first(where:
                {
                    !$0.isArchived && $0.cards.contains(where:
                        {
                            $0.id == item.cardID && !$0.isSectionDivider
                        })
                }),
            let card = list.cards.first(where:
                {
                    $0.id == item.cardID
                }), matches(card.word, list.title)
            else
            {
                return nil
            }

            return ActivityRecentResult(
                item: item, card: card, list: list, location: list.title + " · " + week.compactRangeTitle, week: week,
                isCurrent: current)
        }
    }


    ///
    /// @fcn        SavedCardsView.openRecent(_:)
    /// @brief      Navigate to an owner-qualified recent Activity item
    /// @details    Resolves the retained item against available workspace content and opens its
    ///             current destination
    ///
    /// @param[in]  result  Resolved search or Activity match to render or open
    ///
    /// @return     (Void) no return value
    ///
    private func openRecent(_ result: ActivityRecentResult)
    {
        guard acceptsRowTap() else { return }
        historicalTarget = result
    }


    ///
    /// @fcn        SavedCardsView.recentSection
    /// @brief      Present recent section in SavedCardsView
    /// @details    Includes “Recent” and “Recent card size” in the rendered content
    ///
    /// @return     (some View) recent section view
    ///
    private var recentSection: some View        /* Recent section */
    {
        let results = recents
        let isCollapsed = revisit == nil && isRecentShelfCollapsed      /* Shelf disclosure on the main Activity view */

        return VStack(alignment: .leading, spacing: 0)
        {
            if revisit == nil
            {
                HStack
                {
                    Button
                    {
                        withAnimation(reduceRecentMotion ? nil : .easeInOut(duration: 0.2))
                        {
                            usesSquareRecentCards.toggle()
                        }
                    }
                    label:
                    {
                        Text("Recent").font(.headline)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityLabel("Recent card size")
                    .accessibilityValue(usesSquareRecentCards ? "Square" : "Full size")
                    .accessibilityHint(usesSquareRecentCards ? "Show full-size recent cards" :
                        "Show square recent cards"
                    )
                    .accessibilityIdentifier("activity.recent.toggleSize")
                    Text(results.count.formatted()).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if !isCollapsed && results.count > limit.visible(results.count)
                    {
                        moreButton(results.count - limit.visible(results.count)) {
                            revisitDestination.wrappedValue = .recent
                        }
                    }

                    Button
                    {
                        withAnimation(reduceRecentMotion ? nil : .easeInOut(duration: 0.875))
                        {
                            isRecentShelfCollapsed.toggle()
                        }
                    }
                    label:
                    {
                        Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isCollapsed ? "Expand Recent" : "Collapse Recent")
                    .accessibilityIdentifier("activity.recent.toggleDisclosure")
                }
            }
            recentShelfContent(results)
                .padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self)
                {
                    $0.size.height
                }
                action:
                {
                    recentShelfHeight = $0
                }
                .frame(height: isCollapsed ? 0 : (recentShelfHeight > 0 ? recentShelfHeight : nil),
                       alignment: .top)
                .clipped()
                .opacity(isCollapsed ? 0 : 1)
                .allowsHitTesting(!isCollapsed)
                .accessibilityHidden(isCollapsed)
        }
    }


    ///
    /// @fcn        SavedCardsView.recentShelfContent(_:)
    /// @brief      Present recent shelf content in SavedCardsView
    /// @details    Composes `Text`, `ScrollView` and `HStack` for SavedCardsView
    ///
    /// @param[in]  recents  Recents ([ActivityRecentResult])
    ///
    /// @return     (some View) recent shelf content view
    ///
    @ViewBuilder
    private func recentShelfContent(_ recents: [ActivityRecentResult]) -> some View           /* Recent cards or empty state */
    {
        if recents.isEmpty
        {
            Text(
                query.isEmpty
                ? "Recently created or opened Cards and Notes will appear here" :
                    "No recent items match your search"
            )
            .font(.subheadline).foregroundStyle(.secondary)
        }
        else
        {
            ScrollView(.horizontal, showsIndicators: false)
            {
                HStack(spacing: 10)
                {
                    ForEach(recents.prefix(limit.visible(recents.count)))
                    {
                        result in
                        Button
                        {
                            openRecent(result)
                        }
                        label:
                        {
                            VStack(alignment: .leading, spacing: usesSquareRecentCards ? 6 : 8)
                            {
                                if showsCovers, let cover = result.card.coverAttachment
                                {
                                    CardCoverPreview(attachment: cover, height: usesSquareRecentCards ? 40 : 64)
                                        .frame(height: usesSquareRecentCards ? 40 : 64).clipShape(
                                            RoundedRectangle(cornerRadius: 8))
                                }

                                Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .subheadline.weight(.semibold), color: .primary).lineLimit(usesSquareRecentCards ? 2 : 3)
                                Spacer(minLength: 0)
                                Text(result.location).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            .padding(12)
                            .frame(
                                width: usesSquareRecentCards && !showsCovers ? 144 : 156,
                                height: usesSquareRecentCards ? (showsCovers ? 156 : 144) : (showsCovers ? 210 : 144),
                                alignment: .topLeading
                            )
                            .clipped()
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                        } .buttonStyle(.plain).accessibilityHint("Reopen this item in " + result.location)
                    }
                }
            }
            .frame(height: usesSquareRecentCards ? (showsCovers ? 156 : 144) : (showsCovers ? 210 : 144))
            .modifier(CardShelfEdgeFade())
        }
    }


    let lists:                [KanbanList]                      /* Current Board snapshot                               */
    let savedCardIDs:         Set<Int>                          /* Local bookmark set                                   */
    @Binding var collections: [PersonalCollection]              /* Collections whose archived boards can be restored    */
    let onOpenBoardCard:      (Int, Int) -> Void                /* Open the exact bookmarked item                       */
    let onOpenPersonalCard:                                     /* Open personal card callback                          */
    (PersonalSavedCardTarget)                  -> Void          /* Navigate to a bookmarked personal record             */
    let onRestoreBoard:                 (UUID) -> Void          /* Restore a saved board by identity                    */
    let onDeleteBoard:                  (UUID) -> Bool          /* Save permanent collection removal and report success */
    let onArchiveCard:                  (Int)  -> Bool          /* Archive a Week bookmark's canonical card             */
    let onDeleteCard: (ActivityItemDeletion) -> Bool
    @State private var deletingBoard:   PersonalCollection?     /* Saved collection awaiting removal                    */
    let onRestoreCard: (ListSwipeUndo.Deletion) -> Bool
    @State private var exposedActivityItem: String?
    @State private var swipeGuard = FocusSwipeTapGuard()
    @State private var deletionHistory = ListSwipeUndo()
    @State private var deletingCard: ActivityItemDeletion?
    @State private var deletionFailed = false
    @State private var inspectingBoard: PersonalCollection?     /* Archived collection being browsed                    */

    ///
    /// @fcn        SavedCardsView.savedCards
    /// @brief      Resolve bookmarks against available active cards
    /// @details    Traverses supplied lists in order, includes bookmarked non-divider cards, and
    ///             retains containing-list provenance; stale bookmark IDs produce no rows
    ///
    /// @return     ([SavedCardResult]) currently available bookmarked cards
    ///
    /// @pre        The caller supplies active Week lists
    /// @post       Stale bookmark IDs are not removed from the stored set
    ///
    private var savedCards: [SavedCardResult]           /* Saved cards                                         */
    {                                                   /* Bookmarked cards paired with their containing lists */
        lists.flatMap
        {
            list in
            list.cards.compactMap
            {
                card in
                guard savedCardIDs.contains(card.id), !card.isSectionDivider, matches(card.word, list.title) else
                {
                    return nil
                }


                return SavedCardResult(card: card, listID: list.id, listTitle: list.title)
            }
        }
    }


    ///
    /// @fcn        SavedCardsView.archivedCollections
    /// @brief      Find archived collections matching the current search
    /// @details    Filters the archive by collection title without changing the stored order
    ///
    /// @return     ([PersonalCollection]) archived collections
    ///
    private var archivedCollections: [PersonalCollection]       /* Archived collections */
    {
        collections.filter
        {
            $0.isArchived == true && matches($0.title, "")
        }
    }

    ///
    /// @fcn        SavedCardsView.personalSavedCards
    /// @brief      Resolve active personal bookmarks without merging their local ID spaces
    /// @details    PersonalCollection supplies collection/list provenance and filters archived or
    ///             divider content before these results are rendered
    ///
    /// @return     ([PersonalCollectionBookmarkedCard]) available personal bookmark rows
    ///
    private var personalSavedCards: [PersonalCollectionBookmarkedCard]          /* Personal saved cards                */
    {                                                                           /* Active personal bookmarks for Saved */
        collections.filter(\.isActive).flatMap(\.bookmarkedCards).filter
        {
            matches($0.card.word, $0.collectionTitle + " " + $0.listTitle)
        }
    }




    ///
    /// @fcn        SavedCardsView.activityHeader
    /// @brief      Present Activity controls and the independent horizontal Recent carousel
    /// @details    Includes “Activity”, “Search Activity” and “Show cover previews” in the rendered
    ///             content
    ///
    /// @return     (some View) Activity heading, optional search, revisit controls, and Recent
    ///             cards
    ///
    private var activityHeader: some View       /* Activity header */
    {
        VStack(alignment: .leading, spacing: 16)
        {
            VStack(alignment: .leading, spacing: 4)
            {
                HStack(spacing: 0)
                {
                    if showingAll
                    {
                        Button("Activity", systemImage: "chevron.left") { showingAll = false }
                    }
                    else
                    {
                        Text("Activity").font(.largeTitle.weight(.bold))
                    }
                    Spacer()
                    Button
                    {
                        showsSearch.toggle();
                        if !showsSearch
                        {
                            query = ""
                        }
                    }
                    label:
                    {
                        WorkspaceHeaderIcon(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search Activity")
                    Menu
                    {
                        Toggle("Show cover previews", isOn: $showsCovers)
                        Button("Clear recent history", systemImage: "trash", role: .destructive)
                        {
                            confirmsClear = true
                        }
                    }
                    label:
                    {
                        WorkspaceHeaderIcon(systemName: "ellipsis.circle.fill")
                    }
                    .accessibilityLabel("Activity options")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.primary)

                if let revisit
                {
                    Text(revisit.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }

            .frame(maxWidth: .infinity, alignment: .leading)

            if showsSearch
            {
                TextField("Find in Activity", text: $query)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.search)
                .searchHelp(query, inline: true)
            }

            if revisit != nil
            {
                HStack
                {
                    Text(revisit?.title ?? "").font(.title2.weight(.semibold))
                    Spacer()
                    Button("All Activity")
                    {
                        revisitDestination.wrappedValue = nil
                    }
                    .font(.subheadline).frame(minHeight: 44)
                }
            }

            if !showingAll && (revisit == nil || revisit == .recent)
            {
                recentSection
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }


    ///
    /// @fcn        SavedCardsView.activityBrowserContents(_:saved:)
    /// @brief      Present the selected Activity browser rows and archived collection actions
    /// @details    Keeps existing owner-qualified opening and lifecycle callbacks inside a common
    ///             bounded scroll viewport for Saved, Due soon, By label, and archive destinations
    ///
    /// @param[in]  items  Items ([ActivityRecentResult])
    /// @param[in]  saved  Saved ([SavedActivityResult])
    ///
    /// @return     (some View) selected browser content without its own outer scrolling surface
    ///
    private func activityBrowserContents(_ items: [ActivityRecentResult], saved: [SavedActivityResult]) -> some View      /* Activity browser contents */
    {
        Group
        {
            if revisit == nil && focus == .saved
            {
                browserCollapsePrompt("Bookmarked cards and notes across your Week and Plans")
                    .padding(.top, 6)
            }
            if revisit == nil && focus != .saved
            {
                focusContent(items)
            }
            else if revisit == nil || revisit == .bookmarked
            {
                Group
                {
                    if saved.isEmpty
                    {
                        Label(
                            query.isEmpty ? "No saved items yet" : "No saved items match",
                            systemImage: "bookmark"
                        )
                        .font(.headline)
                        Text("Open a card and tap the bookmark to keep it here")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                    else
                    {
                        ForEach(saved.prefix(limit.visible(saved.count)))
                        { item in
                            switch item
                            {
                            case .week(let result):
                                Button
                                {
                                    if let item = availableFocusItems.first(where:
                                        {
                                            $0.isCurrent && $0.list.id == result.listID
                                            && $0.card.id == result.card.id
                                        })
                                    {
                                        openRecent(item)
                                    }
                                }
                                label:
                                {
                                    HStack(spacing: 12)
                                    {
                                        Image(systemName: "bookmark.fill")
                                        .foregroundStyle(.orange)
                                        VStack(alignment: .leading, spacing: 3)
                                        {
                                            Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .body, color: .primary)
                                            Text(result.listTitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        }


                                        Spacer()
                                        Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                    }

                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                                    .contentShape(Rectangle())
                                }

                                .buttonStyle(.plain)
                                .accessibilityHint("Opens this saved item")
                                .accessibilityActions
                                {
                                    Button("Archive Card")
                                    {
                                        _ = onArchiveCard(result.card.id)
                                    }
                                }
                                .modifier(activitySwipe(currentWeekID.map { id in
                                    ActivityItemDeletion(ownerID: id, isWeek: true, listID: result.listID,
                                        card: result.card, location: result.listTitle)
                                }))
                            case .personal(let result):
                                Button
                                {
                                    if let item = availableFocusItems.first(where:
                                        {
                                            $0.item.collectionID == result.collectionID
                                            && $0.list.id == result.listID && $0.card.id == result.card.id
                                        })
                                    {
                                        openRecent(item)
                                    }
                                }
                                label:
                                {
                                    HStack(spacing: 12)
                                    {
                                        Image(systemName: "bookmark.fill")
                                        .foregroundStyle(.orange)
                                        VStack(alignment: .leading, spacing: 3)
                                        {
                                            Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .body, color: .primary)
                                            Text(
                                                result.collectionTitle == result.listTitle
                                                ? result.collectionTitle
                                                : result.collectionTitle + " · " + result.listTitle
                                            )
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                        }


                                        Spacer()
                                        Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                    }

                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                                    .contentShape(Rectangle())
                                }

                                .buttonStyle(.plain)
                                .accessibilityHint(
                                    """
                                    Opens this item in \(result.collectionTitle), \
                                    \(result.listTitle)
                                    """
                                    )
                                .modifier(activitySwipe(ActivityItemDeletion(ownerID: result.collectionID, isWeek: false,
                                        listID: result.listID, card: result.card,
                                        location: result.collectionTitle == result.listTitle ? result.listTitle
                                            : result.collectionTitle + " · " + result.listTitle)))
                            }
                        }
                    }
                }


            }


            if revisit == nil
            {
                let total = focus == .saved ? saved.count : items.count
                if total > limit.visible(total)
                {
                    moreButton(total - limit.visible(total)) { showingAll = true }
                }
            }

            if (revisit == .archived || (revisit == nil && focus == .saved && !showingAll))
            && collections.contains(where:
                {
                    $0.isArchived == true
                })
            {
                VStack(alignment: .leading, spacing: 12)
                {
                    Text("Archived Collections").font(.title2.weight(.semibold))
                    ForEach(archivedCollections)
                    {
                        board in
                        HStack
                        {
                            Image(systemName: "archivebox").foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 4)
                            {
                                Button(board.title)
                                {
                                    inspectingBoard = board
                                }
                                .font(.headline)
                                Text(
                                    """
                                    \(board.lists.count) lists · \(
                                        board.lists.flatMap(\.allCards).filter {
                                            !$0.isSectionDivider
                                        }.count
                                    ) cards
                                    """
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }


                            Spacer()
                            Button("Restore")
                            {
                                onRestoreBoard(board.id)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Restore \(board.title)")
                            if !board.isPrimaryList
                            {
                                Button("Delete", systemImage: "trash", role: .destructive)
                                {
                                    deletingBoard = board
                                }
                                .labelStyle(.iconOnly)
                                .accessibilityLabel("Delete \(board.title)")
                            }
                        }
                    }


                    Text(
                        """
                        Restored boards appear in Plans. Restoring a Week Board creates a separate \
                        board and leaves your current Week unchanged
                        """
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                .padding(16)
            }

            if revisit == .archived && archivedCollections.isEmpty
            {
                ContentUnavailableView(
                    "No archived collections", systemImage: "archivebox",
                    description: Text(
                        query.isEmpty
                        ? "Collections you archive will be available here"
                        : "No archived collections match this search"))
            }
        }
    }


    // One vertical list keeps row gestures available in both preview and full views.

    ///
    /// @fcn        SavedCardsView.browserPanel
    /// @brief      Present browser panel in SavedCardsView
    /// @details    Includes “Still open” in the rendered content
    ///
    /// @return     (some View) browser panel view
    ///
    private var browserPanel: some View
    {
        let candidates = revisit == nil && focus != .saved
            ? availableFocusItems.filter { matches($0.card.word, $0.location) } : []
        let items = focusedItems(candidates)
        let saved = (revisit == .bookmarked || (revisit == nil && focus == .saved)) ? orderedSavedItems : []
        let total = focus == .saved ? saved.count : items.count
        return List
        {
            Group
            {
                activityHeader
                if revisit == nil
                {
                    HStack {
                        focusHeading
                        Spacer()
                        Text(total.formatted()).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if isBrowserCollapsed
                {
                    expandBrowser
                }
                else if revisit != .recent
                {
                    activityBrowserContents(items, saved: saved)
                }
                if revisit == nil && focus == .dueSoon && !showingAll
                {
                    let count = candidates.filter {
                        ActivityFocusSelection.dueGroup($0.card, now: now, calendar: focusCalendar) == .stillOpen
                    }.count
                    if count > 0
                    {
                        Button {
                            focus = .stillOpen
                        } label: {
                            HStack {
                                Label("Still open", systemImage: ActivityFocus.stillOpen.symbol)
                                Spacer()
                                Text(count.formatted())
                                Image(systemName: "chevron.right")
                            }
                            .font(.subheadline)
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .buttonStyle(.borderless)
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("activity.browser.contents")
        .id(showingAll)
        .id(focus)
    }

    ///
    /// @fcn        SavedCardsView.body
    /// @brief      Build the saved cards view interface
    /// @details    Includes “Clear recent history”, “Cancel” and “OK” in the rendered content
    ///
    /// @return     (some View) saved cards view content
    ///
    var body: some View         /* Activity and saved-item browser                  */
    {                           /* Saved-card directory and navigation destinations */
        ZStack
        {
            TodayPaperBackground()
            StudioWorkspaceBackground(destination: .activity).ignoresSafeArea()

            browserPanel
                .contentMargins(.top, 16, for: .scrollContent)
                .contentMargins(.bottom, completionToolbarHeight + completionToolbarTopInset + 12, for: .scrollContent)
                .id(revisit)
        }
        .task {
            while !Task.isCancelled {
                now = .now
                do { try await Task.sleep(for: .seconds(30)) }
                catch { return }
            }
        }
        .onChange(of: selectedLabelID) { exposedActivityItem = nil }
        .onChange(of: showingAll) { exposedActivityItem = nil }
        .overlay(alignment: .bottom) { if deletionHistory.deletions.isEmpty { completionNotice } }
        .modifier(ListSwipeUndoBanner(history: $deletionHistory,
            accessibilityID: "activity.delete.undo", clearsWorkspaceToolbar: true,
            restore: onRestoreCard))
        .task(id: pendingCompletions.last?.id)
        {
            guard !pendingCompletions.isEmpty else { return }
            do { try await Task.sleep(for: .seconds(4)) }
            catch { return }
            withAnimation(.easeInOut(duration: 0.45)) { pendingCompletions.removeAll() }
        }
        .onDisappear { pendingCompletions.removeAll(); deletionHistory.expire() }
        .id(appReturnResetRequest)
        .onChange(of: appReturnResetRequest)
        {
            _, _ in

            showingAll = false
            exposedActivityItem = nil
            isBrowserCollapsed = false
            focus = .dueSoon
            query = ""
            showsSearch = false
            selectedLabelID = nil
            revisitDestination.wrappedValue = nil
        }
        .onAppear
        {
            focusLabelLibrary = LabelLibraryStore.load()
        }
        .onChange(of: revisit, initial: true)
        {
            _, choice in
            showingAll = false
            exposedActivityItem = nil
            isBrowserCollapsed = false
            if choice != nil && choice != .recent
            {
                query = ""
                showsSearch = false
                focus = .saved
            }
        }
        .onChange(of: focus)
        {
            _, value in
            showingAll = false
            exposedActivityItem = nil
            isBrowserCollapsed = false
            if value == .labels && selectedFocusLabel == nil
            {
                selectedLabelID = availableFocusLabels.first?.id
            }
        }
        .onChange(of: availableFocusLabels)
        {
            _, labels in
            if !labels.contains(where:
                {
                    $0.id == selectedLabelID
                })
            {
                selectedLabelID = labels.first?.id
            }
        }
        .confirmationDialog("Clear recent history?", isPresented: $confirmsClear, titleVisibility: .visible)
        {
            Button("Clear recent history", role: .destructive)
            {
                ActivityRecentStore.clear()
            }
        }
        message:
        {
            Text(
                """
                Removes recent shortcuts from Activity and Plans. Your cards, notes, and Saved \
                items stay intact
                """
            )
        }
        .fullScreenCover(item: $historicalTarget)
        {
            result in
            if let week = result.week
            {
                PlanningCalendarWeekView(
                    week: week, initialDayID: result.list.id, initialCardID: result.card.id,
                    onLeaveForHome:
                    {
                        historicalTarget = nil
                    })
            }
            else if let collection = collections.first(where:
                {
                    $0.id == result.item.collectionID && $0.isActive
                })
            {
                PlanningSearchLibraryView(
                    collection: collection, initialListID: result.list.id, initialCardID: result.card.id,
                    onLeaveForHome:
                    {
                        historicalTarget = nil
                    })
            }
        }

        .confirmationDialog(
            "Delete \(deletingBoard?.title ?? "collection")?",
            isPresented: Binding(
                get:
                {
                    deletingBoard != nil
                }, set:
                {
                    if !$0
                    {
                        deletingBoard = nil
                    }
                }
            ), titleVisibility: .visible
        )
        {
            Button("Delete \(deletingBoard?.kind.rawValue ?? "item")", role: .destructive)
            {
                if let deletingBoard, !deletingBoard.isPrimaryList
                {                                                       /* Archived collection awaiting permanent deletion */
                    _ = onDeleteBoard(deletingBoard.id)
                }


                deletingBoard = nil
            }


            Button("Cancel", role: .cancel)
            {
                deletingBoard = nil
            }
        }
        message:
        {
            Text(
                """
                Permanently deletes this retained collection, active and archived lists/cards, and \
                bookmarks. This cannot be undone
                """
            )
        }

        .confirmationDialog(
            "Delete “\(deletingCard?.card.word ?? "item")”?",
            isPresented: Binding(get: { deletingCard != nil }, set: { if !$0 { deletingCard = nil } }),
            titleVisibility: .visible, presenting: deletingCard
        ) { target in
            Button("Delete \(target.card.presentation.title)", role: .destructive) {
                deleteItem(target)
            }
            Button("Cancel", role: .cancel) {}
        } message: { target in
            Text("Deletes the original \(target.card.presentation.title.lowercased()) from \(target.location) and removes its bookmark. You can briefly undo this in Activity.")
        }
        .alert("Couldn’t delete this item", isPresented: $deletionFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check the original list and try again. The item may have changed.")
        }

        .sheet(item: $inspectingBoard)
        {
            board in
            ArchivedCollectionContentsView(
                collection: Binding(
                    get:
                    {
                        collections.first
                        {
                            $0.id == board.id
                        }
                        ?? board
                    },
                    set:
                    {
                        updated in
                        guard
                        let index = collections.firstIndex(
                            where:
                            {                           /* Position of the archived collection to mutate */
                                $0.id == updated.id
                            })
                        else
                        {
                            return
                        }

                        do
                        {
                            var snapshot = collections          /* Directory snapshot saved before publishing archive changes */

                            snapshot[index] = updated

                            try PersonalCollectionStore.saveChecked(snapshot)

                            collections = snapshot
                        }
                        catch
                        {
                            DatabaseActivity.shared.report(
                                """
                                Could not delete archived content: \(error.localizedDescription) \
                                It has been retained
                                """
                            )
                        }
                    }
                ),
                onDeleteBoard:
                {
                    onDeleteBoard(board.id)
                },
                onRestoreBoard:
                {
                    onRestoreBoard(board.id)
                }
            )
            .databaseActivityOverlay()
        }
    }
}
