// -------------------------------------------------------------------------------------------------
// @file       LibraryBrowse.swift
// @brief      Derived Library filters and owner-qualified browsing
// @details    Builds upcoming previews and label matches without duplicating canonical Card records
//             or taking persistence ownership
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Defines the Library's browse categories
///
/// @section    Purpose
///     Provides labels and search prompts for user collections, labels, examples, templates, and
///     help
///
enum LibraryBrowseFilter: String, CaseIterable, Identifiable
{
    case all = "All", lists = "Lists", boards = "Boards", labels = "Labels", examples = "Examples", templates =
            "Templates", help = "Help"

    ///
    /// @fcn        LibraryBrowseFilter.id
    /// @brief      Identify LibraryBrowseFilter values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String                      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        LibraryBrowseFilter.searchPrompt
    /// @brief      Search prompt for LibraryBrowseFilter
    /// @details    Maps each case to its search prompt, including `all`, `lists` and `boards`
    ///
    /// @return     (String) search prompt
    ///
    var searchPrompt: String    /* Search prompt */
    {
        switch self
        {
        case .all:
                    "Find in your Plans"
        case .lists:
                    "Find in your Lists"
        case .boards:
                    "Find in your Boards"
        case .labels:
                    "Find in your Labels"
        case .templates:
                    "Find in Templates"
        case .examples:
                    "Find in Examples"
        case .help:
                    "Find in Help"
        }
    }

    ///
    /// @fcn        LibraryBrowseFilter.symbol
    /// @brief      Resolve symbol for LibraryBrowseFilter
    /// @details    Maps each case to its symbol, including `all`, `lists` and `boards`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String          /* Selected symbol name */
    {
        switch self
        {
        case .all:
                    "books.vertical";

        case .lists:
                    "list.bullet";

        case .boards:
                    "rectangle.split.3x1";

        case .labels:
                    "tag";

        case .templates:
                    "square.stack.3d.up";

        case .examples:
                    "sparkles";

        case .help:
                    "questionmark.circle"
        }
    }

    ///
    /// @fcn        LibraryBrowseFilter.accent
    /// @brief      Resolve accent for LibraryBrowseFilter
    /// @details    Maps each case to its accent, including `all`, `lists` and `boards`
    ///
    /// @return     (Color) accent
    ///
    var accent: Color           /* Selected accent color */
    {
        switch self
        {
        case .all:
            .blue;

        case .lists:
            .teal;

        case .boards:
            .indigo;

        case .labels:
            .purple;

        case .templates:
            .orange;

        case .examples:
            .pink;

        case .help:
            .teal
        }
    }

    ///
    /// @fcn        LibraryBrowseFilter.browsesCollections
    /// @brief      Check the browses collections condition for LibraryBrowseFilter
    /// @details    Evaluates `self == .all || self == .lists || self == .boards`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var browsesCollections: Bool        /* Browses collections */
    {
        self == .all || self == .lists || self == .boards
    }

    ///
    /// @fcn        LibraryBrowseFilter.searchHint
    /// @brief      Search hint for LibraryBrowseFilter
    /// @details    Maps each case to its search hint, including `templates`, `examples` and `help`
    ///
    /// @return     (String) search hint
    ///
    var searchHint: String      /* Search hint */
    {
        switch self
        {
        case .templates:
                    "Search saved routines and template starting points"
        case .examples:
                    "Search example names, descriptions, and previews"
        case .help:
                    "Search help titles and instructions"
        case .labels:
                    "Search labels assigned to active items"
        default:
                    "Search your personal collections, cards, and notes"
        }
    }

    ///
    /// @fcn        LibraryBrowseFilter.searchContext
    /// @brief      Search context for LibraryBrowseFilter
    /// @details    Maps each case to its search context, including `templates`, `examples` and
    ///             `help`
    ///
    /// @return     (String) search context
    ///
    var searchContext: String           /* Search context */
    {
        switch self
        {
        case .templates:
                    "Templates · Routines and reusable starting points"
        case .examples:
                    "Examples · Explore before adding"
        case .help:
                    "Help · Guides and reference"
        case .labels:
                    "Labels · Active cards across Week and Plans"
        default:
                    "Your Plans · Collections, cards, and notes"
        }
    }


    ///
    /// @fcn        LibraryBrowseFilter.includes(_:)
    /// @brief      Check whether an active collection belongs in this Library filter
    /// @details    Requires a collection-browsing filter and matches list or board kind unless the
    ///             All filter is selected
    ///
    /// @param[in]  collection  Personal collection supplying the owner context
    ///
    /// @return     (Bool) true for an active collection of a kind included by this browsing filter
    ///
    func includes(_ collection: PersonalCollection) -> Bool
    {
        collection.appearsInLibrary && browsesCollections
        && (self == .all || (self == .lists ? collection.kind == .list : collection.kind == .board))
    }
}


///
/// Distinguish a passed start from an overdue finish independently of shelf ordering.
///
/// @section    Purpose
///     Describe the schedule state of an item on the Library shelf
///
enum LibraryPlateScheduleStatus
{
    case upcoming, started, overdue, important

    ///
    /// @fcn        LibraryPlateScheduleStatus.symbol
    /// @brief      Resolve symbol for LibraryPlateScheduleStatus
    /// @details    Maps each case to its symbol, including `overdue`, `important` and `upcoming`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String
    {
        switch self
        {
        case .overdue: "exclamationmark.circle.fill"
        case .important: "star.fill"
        case .upcoming, .started: "clock"
        }
    }
}

///
/// Represents a ranked upcoming Library item
///
/// @section    Purpose
///     Pairs its canonical owner, list, and Card with the reason, rank, and reference date used by
///     the preview
///
struct LibraryPlateItem: Identifiable
{
    let collection: PersonalCollection          /* Personal collection record        */
    let list:       KanbanList                  /* List under consideration          */
    let card:       KanbanCard                  /* Card under consideration          */
    let reason:     String                      /* Validation or failure explanation */
    let rank:       Int                         /* Item sort priority                */
    let date:       Date                        /* Date used by this operation       */

    var scheduleStatus: LibraryPlateScheduleStatus = .upcoming

    ///
    /// @fcn        LibraryPlateItem.canToggleCompletion
    /// @brief      Check whether LibraryPlateItem can toggle completion
    /// @details    Checks the presentation, edit lock and active-plan status before allowing
    ///             completion
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var canToggleCompletion: Bool {
        card.presentation == .card && !card.isEditingLocked && !card.isOutsideActivePlan && !card.isSectionDivider
    }

    ///
    /// @fcn        LibraryPlateItem.target(weekKey:)
    /// @brief      Resolve target for LibraryPlateItem
    /// @details    Uses `PlanningSearchResult`
    ///
    /// @param[in]  weekKey  Week key (String?)
    ///
    /// @return     (PlanningSearchResult) target
    ///
    func target(weekKey: String?) -> PlanningSearchResult {
        PlanningSearchResult(weekKey: weekKey, collectionID: collection.id, collectionTitle: collection.title,
                             listID: list.id, listTitle: list.title, card: card)
    }


    ///
    /// @fcn        LibraryPlateItem.id
    /// @brief      Identify LibraryPlateItem values
    /// @details    Combines the collection UUID with the Card identifier
    ///
    /// @return     (String) id
    ///
    var id:         String      /* Record or view identity */
    {
            "\(collection.id.uuidString).\(card.id)"
    }
}


///
/// Builds the upcoming Library preview selection
///
/// @section    Purpose
///     Ranks unfinished, non-divider content by date-bearing urgency and importance while retaining
///     owner-qualified identities
///
enum LibraryPlateSelection
{
    ///
    /// @fcn        LibraryPlateSelection.items(in:weeks:important:now:calendar:limit:)
    /// @brief      Rank unfinished content by its earlier assigned start or end date
    /// @details    Chooses the earlier start/end falling on the current local day. Only when no
    ///             incomplete items qualify today does undated Important content become eligible.
    ///             Excludes other dated days, completed items, archived sources, and dividers
    ///
    /// @param[in]  collections  Personal collection values available to the operation
    /// @param[in]  weeks        Live Weeks with their dated Day list mappings
    /// @param[in]  important    Importance selections or the Important filter state
    /// @param[in]  now          Reference time used instead of an implicit clock read
    /// @param[in]  calendar     Calendar supplying local-day, time-zone, and week-boundary rules
    /// @param[in]  limit        Maximum preview items, or nil for the complete selection
    ///
    /// @return     ([LibraryPlateItem]) ranked upcoming or important unfinished Library items
    ///
    static func items(
        in collections: [PersonalCollection],
        weeks:          [DatedPlanningWeek] = [],
        important:      [LibraryRecentItem],
        now:            Date     = .now,
        calendar:       Calendar = .current,
        limit:          Int?     = 4
    ) -> [LibraryPlateItem]
    {
        let today                     = calendar.startOfDay(for: now)           /* Current local day      */
        var fallback: [LibraryPlateItem] = []
        var items: [LibraryPlateItem] = []                                      /* Items being processed  */

        // Prefer live Week contents when a library snapshot includes the same owner.
        let weekIDs = Set(weeks.map(\.id))
        let owners = collections.filter { !weekIDs.contains($0.id) } + weeks.map(\.collection)
        var dayKeys: [UUID: [Int: String]] = [:]
        for week in weeks
        {
            for (key, listID) in week.dayListIDs
            {
                dayKeys[week.id, default: [:]][listID] = key
            }
        }

        for collection in owners where collection.isActive && !collection.isBrew
        {
            for list in collection.lists where !list.isArchived
            {
                lazy var day = dayKeys[collection.id]?[list.id].flatMap { PlanningDate.date($0, calendar: calendar) }

                ///
                /// @fcn        LibraryPlateSelection.items.assigned(_:_:)
                /// @brief      Resolve assigned for items
                /// @details    Uses `PlanReminderPlanner.timedDate`
                ///
                /// @param[in]  date  Date used for the operation
                /// @param[in]  kind  Kind (CardDateKind)
                ///
                /// @return     (Date?) assigned when available
                ///
                func assigned(_ date: Date?, _ kind: CardDateKind) -> Date?
                {
                    guard let date, !kind.includesDate else { return date }
                    return PlanReminderPlanner.timedDate(date, kind: kind, day: day, calendar: calendar)
                }


                for card in list.cards where !card.isSectionDivider && !card.isTitleChecked && !card.isOutsideActivePlan
                {
                    let marked =                        /* Owner-qualified importance state */
                        important.contains(LibraryRecentItem(collectionID: collection.id, cardID: card.id))
                    let assignedStart = assigned(card.startDate, card.startDateKind)
                    let assignedEnd = assigned(card.dueDate, card.dueDateKind)
                    let start = assignedStart.flatMap
                    {
                        calendar.isDate($0, inSameDayAs: today) ? $0 : nil
                    }
                    let end = assignedEnd.flatMap
                    {
                        calendar.isDate($0, inSameDayAs: today) ? $0 : nil
                    }
                    // Dated items outside today are never treated as undated priorities
                    if start == nil && end == nil && (assignedStart != nil || assignedEnd != nil)
                    {
                        continue
                    }
                    let usesStart = start.map { start in end.map { start < $0 } ?? true } ?? false
                    let due = usesStart ? start : end
                    let kind = usesStart ? card.startDateKind : card.dueDateKind
                    let dateLabel = usesStart ? card.startDateLabel : card.dueDateLabel

                    let rank: Int               /* Item sort priority                */
                    let reason: String          /* Validation or failure explanation */
                    let status: LibraryPlateScheduleStatus

                    if let end, card.dueDateKind.includesTime && end < now
                    {
                        rank = 0
                        reason = "Overdue · " + card.dueDateLabel
                        status = .overdue
                    }
                    else if let due, kind.includesTime && due < now
                    {
                        rank = 0;
                        reason = (usesStart ? "Started · " : "Overdue · ") + dateLabel
                        status = usesStart ? .started : .overdue
                    }
                    else if let due, calendar.isDate(due, inSameDayAs: now)
                    {
                        rank = 1;
                        status = .upcoming

                        reason =
                        kind.includesTime
                            ? (usesStart ? "Starts at " : "Due at ")
                                + CardDateKind.time.label(for: due)
                            : (usesStart ? "Starts today" : "Due today")
                    }
                    else if marked
                    {
                        rank = 3;
                        reason = "Marked important"
                        status = .important
                    }
                    else
                    {
                        continue
                    }

                    let item = LibraryPlateItem(
                        collection: collection, list: list, card: card, reason: reason, rank: rank,
                        date: due ?? .distantFuture, scheduleStatus: status)
                    if due == nil { fallback.append(item) }
                    else { items.append(item) }
                }
            }
        }

        if items.isEmpty { items = fallback }
        return Array(
            items.sorted
            {
                if $0.rank != $1.rank
                {
                    return $0.rank < $1.rank
                }

                if $0.date != $1.date
                {
                    return $0.date < $1.date
                }

                return $0.id < $1.id
            } .prefix(limit ?? items.count))
    }
}


///
/// Defines the environment callback for opening a Library item
///
/// @section    Purpose
///     Uses an inert default so views outside a Library route do not create visit-history side
///     effects
///
struct LibraryItemOpenedKey: EnvironmentKey
{
    static let defaultValue: (Int) -> Void =    /* Fallback environment callback */
    {
        _ in
    }
}


///
/// Exposes the current Library item-open callback
///
/// @section    Purpose
///     Lets descendants report a viewed Card to the owner without coupling them to its
///     recent-history storage
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.libraryItemOpened
    /// @brief      Resolve library item opened for EnvironmentValues
    /// @details    Uses `LibraryItemOpenedKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     ((Int) -> Void) library item opened
    ///
    var libraryItemOpened: (Int) -> Void        /* Library item opened callback */
    {
        get
        {
            self[LibraryItemOpenedKey.self]
        }

        set
        {
            self[LibraryItemOpenedKey.self] = newValue
        }
    }
}


///
/// Renders one upcoming Library preview tile
///
/// @section    Purpose
///     Displays the item's reason and owner styling in a Dynamic Type-scaled tile without changing
///     the source record
///
struct LibraryPlateTile: View
{
    let item:                                                LibraryPlateItem           /* Item under consideration */
    @ScaledMetric(relativeTo: .body) private var tileWidth:  CGFloat = 132              /* Tile width               */
    @ScaledMetric(relativeTo: .body) private var tileHeight: CGFloat = 165              /* Tile height              */

    ///
    /// @fcn        LibraryPlateTile.body
    /// @brief      Build the library plate tile interface
    /// @details    Composes `VStack`, `HStack` and `Image` for LibraryPlateTile
    ///
    /// @return     (some View) library plate tile content
    ///
    var body: some View         /* Library Plate layout */
    {
        VStack(alignment: .leading, spacing: 8)
        {
            HStack
            {
                Image(systemName: item.scheduleStatus.symbol)
                    .foregroundStyle(item.scheduleStatus == .overdue ? Color.red
                        : item.scheduleStatus == .started ? Color.orange : item.collection.libraryIdentityColor)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
            }

            Text(item.card.word).completedItemTitle(item.card.isTitleChecked, font: .subheadline.weight(.semibold), color: .primary).lineLimit(3)
            ForEach(Array(item.card.scheduleBadges(on: nil).enumerated()), id: \.offset)
            {
                _, badge in
                Text(badge.label)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
        }
        .padding(12)
        .frame(width: tileWidth, alignment: .leading)
        .frame(minHeight: tileHeight, alignment: .topLeading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .overlay
        {
            RoundedRectangle(cornerRadius: 14).fill(item.collection.libraryIdentityColor.opacity(0.10))
            .allowsHitTesting(false)
        }
        .overlay
        {
            RoundedRectangle(cornerRadius: 14).strokeBorder(
                item.collection.libraryIdentityColor.opacity(0.3), lineWidth: 1
            ).allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.collection.title + ", " + item.reason)
    }
}


///
/// Browses workspace Cards carrying a selected label
///
/// @section    Purpose
///     Resolves live owner-qualified matches, filters their displayed context, and opens the chosen
///     source item
///
struct LibraryLabelMatchesView: View
{
    @AppStorage(CompletedCardDisplay.hideCardsKey) private var hidesCompletedCards = false

    let label: KanbanLabel                                              /* Resolved display label         */
    @Environment(\.planningCalendarAccess) private var access           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                         /* Close the current presentation */
    @State private var query = ""                                       /* Search text                    */

    @State private var openedCard: PlanningSearchResult?        /* Opened card                    */

    ///
    /// @fcn        LibraryLabelMatchesView.matches
    /// @brief      Resolve matches for LibraryLabelMatchesView
    /// @details    Uses `WorkspaceBrowseIndex.owners`, `WorkspaceBrowseIndex.labels` and
    ///             `LabelLibraryStore.load`
    ///
    /// @return     ([PlanningSearchResult]) matches
    ///
    private var matches: [PlanningSearchResult]         /* Matching source entries */
    {
        let owners =                                                                                    /* Qualified record owners */
            WorkspaceBrowseIndex.owners(document: access?.document, library: access?.library ?? [])
        let all    =                                                                                    /* Matching all entry      */
        WorkspaceBrowseIndex.labels(in: owners, catalog: LabelLibraryStore.load()).first
        {
            $0.id == label.id
        }?
        .matches ?? []
        let query =                                                     /* Lookup attributes or search text */
            query.trimmingCharacters(in: .whitespacesAndNewlines)

        return all.filter
        {
            !CompletedCardDisplay.hides($0.card, enabled: hidesCompletedCards)
            && (query.isEmpty || $0.card.word.localizedStandardContains(query)
            || $0.card.searchContext.contains { $0.localizedStandardContains(query) }
            || $0.listTitle.localizedStandardContains(query) || $0.collectionTitle.localizedStandardContains(query))
        }
    }

    ///
    /// @fcn        LibraryLabelMatchesView.body
    /// @brief      Build the library label matches view interface
    /// @details    Includes “No active cards or notes match this label” and “Done” in the rendered
    ///             content
    ///
    /// @return     (some View) library label matches view content
    ///
    var body: some View         /* Library Label Matches layout */
    {
        NavigationStack
        {
            List
            {
                if matches.isEmpty
                {
                    Text("No active cards or notes match this label").foregroundStyle(.secondary)
                }

                ForEach(matches)
                {
                    result in
                    Button
                    {
                        openedCard = result
                    }
                    label:
                    {
                        HStack(spacing: 12)
                        {
                            Image(systemName: result.card.presentation == .note ? "note.text" :
                                "rectangle"
                            )
                            .foregroundStyle(label.color.color)
                            VStack(alignment: .leading, spacing: 4)
                            {
                                Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .headline, color: .primary)
                                Text(result.collectionTitle + " · " + result.listTitle).font(.caption).foregroundStyle(
                                    .secondary)
                            }

                            Spacer()
                            Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                        } .padding(.vertical, 6)
                    } .buttonStyle(.plain)
                }
            }
            .navigationTitle(label.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchHelp(query)
            .searchable(text: $query, prompt: "Find in this label")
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
            .fullScreenCover(item: $openedCard)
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
                            openedCard = nil;

                            dismiss()
                        })
                }
                else if let collection = access?.library.first(where:
                    {
                        $0.id == result.collectionID && $0.isActive
                    })
                {
                    PlanningSearchLibraryView(
                        collection: collection, initialListID: result.listID, initialCardID: result.card.id,
                        onLeaveForHome:
                        {
                            openedCard = nil;

                            dismiss()
                        })
                }
            }
        }
    }
}


///
/// Library plate swipe
///
/// @section    Purpose
///     Upward intent is locked at gesture recognition so horizontal browsing never becomes Delete
///
enum LibraryPlateSwipe
{
    ///
    /// @fcn        LibraryPlateSwipe.isUpward(_:)
    /// @brief      Recognize upward intent only when vertical movement clearly exceeds horizontal
    ///             movement
    /// @details    Evaluates `translation.height < 0 && -translation.height >
    ///             abs(translation.width) * 1.5`
    ///
    /// @param[in]  translation  Gesture translation measured in points
    ///
    /// @return     (Bool) True when the translation expresses predominantly upward movement
    ///
    static func isUpward(_ translation: CGSize) -> Bool
    {
        translation.height < 0 && -translation.height > abs(translation.width) * 1.5
    }


    ///
    /// @fcn        LibraryPlateSwipe.commits(_:)
    /// @brief      Require upward intent and at least 64 points of travel before committing Delete
    /// @details    Evaluates `isUpward(translation) && translation.height <= -64`
    ///
    /// @param[in]  translation  Gesture translation measured in points
    ///
    /// @return     (Bool) True when upward movement reaches the deletion threshold
    ///
    static func commits(_ translation: CGSize) -> Bool
    {
        isUpward(translation) && translation.height <= -64
    }
}

///
/// Library plate swipe button
///
/// @section    Purpose
///     Keep tap, hold and upward deletion mutually exclusive while allowing horizontal scrolling
///
struct LibraryPlateSwipeButton: View
{
    let item: LibraryPlateItem
    let onOpen: () -> Void
    let onToggleCompletion: () -> Void
    let onDelete: () -> Void
    @GestureState private var gestureActive = false
    @State private var upwardIntent: Bool?
    @State private var lift: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    ///
    /// @fcn        LibraryPlateSwipeButton.body
    /// @brief      Build the library plate swipe button interface
    /// @details    Includes “Delete” in the rendered content
    ///
    /// @return     (some View) library plate swipe button content
    ///
    var body: some View
    {
        LibraryPlateTile(item: item)
        .offset(y: reduceMotion ? 0 : lift)
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
        .accessibilityHint(item.card.isEditingLocked ? "Opens this item directly"
            : item.canToggleCompletion ? "Tap to open, hold to complete, or swipe up to delete"
            : "Opens this item. Swipe up to delete, with Undo available")
        .accessibilityActions {
            if item.canToggleCompletion {
                Button(item.card.isTitleChecked ? "Mark incomplete" : "Mark complete", action: onToggleCompletion)
            }
            if !item.card.isEditingLocked { Button("Delete", action: onDelete) }
        }
        .onChange(of: gestureActive)
        {
            _, active in
            if !active
            {
                upwardIntent = nil
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { lift = 0 }
            }
        }
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.5, maximumDistance: 12)
            .exclusively(before: DragGesture(minimumDistance: 20)
            .updating($gestureActive) { _, active, _ in active = true }
            .onChanged
            {
                value in
                guard !item.card.isEditingLocked else { return }
                if upwardIntent == nil { upwardIntent = LibraryPlateSwipe.isUpward(value.translation) }
                if upwardIntent == true { lift = max(-80, min(0, value.translation.height)) }
            }
            // Tap cannot succeed after the drag has recognized, even if deletion removes the tile
            .exclusively(before: TapGesture()))
            .onEnded
            {
                result in
                switch result
                {
                case .first(let held):
                    if held && item.canToggleCompletion { onToggleCompletion() }
                case .second(.first(let value)):
                    let commit = upwardIntent == true && LibraryPlateSwipe.commits(value.translation)
                    upwardIntent = nil
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { lift = 0 }
                    if commit && !item.card.isEditingLocked { onDelete() }
                case .second(.second):
                    onOpen()
                }
            })
    }
}

///
/// Library plate lifecycle
///
/// @section    Purpose
///     Validates owner-qualified shelf references against the latest source before deleting
///
enum LibraryPlateLifecycle
{
    ///
    /// @fcn        LibraryPlateLifecycle.deleting(_:from:)
    /// @brief      Build a deletion snapshot from a matching active owner and unlocked, non-divider
    ///             item
    /// @details    Uses `owner.lists.first`, `list.cards.first` and `next.permanentlyDeleteCard`
    ///
    /// @param[in]  item   Owner-qualified Coming Soon item
    /// @param[in]  owner  Current collection snapshot
    ///
    /// @return     (PersonalCollection?) Updated owner snapshot, or nil when deletion is no longer
    ///             eligible
    ///
    static func deleting(_ item: LibraryPlateItem, from owner: PersonalCollection) -> PersonalCollection?
    {
        guard owner.id == item.collection.id, owner.isActive,
              let list = owner.lists.first(where: { $0.id == item.list.id && !$0.isArchived }),
              let card = list.cards.first(where:
                { $0.id == item.card.id && $0.createdAt == item.card.createdAt }),
              !card.isEditingLocked, !card.isSectionDivider else { return nil }
        var next = owner
        next.permanentlyDeleteCard(card.id)
        return next
    }
}


///
/// Measure the real scroll content, including Dynamic Type, without adding a scroll item.
///
/// @section    Purpose
///     Track the visible bounds of a Coming Soon tile
///
struct ComingSoonTileBounds: PreferenceKey {
    ///
    /// @fcn        ComingSoonTileBounds.defaultValue
    /// @brief      Resolve default value for ComingSoonTileBounds
    /// @details    Returns `nil`
    ///
    /// @return     (Anchor<CGRect>?) default value when available
    ///
    static var defaultValue: Anchor<CGRect>? { nil }

    ///
    /// @fcn        ComingSoonTileBounds.reduce(value:nextValue:)
    /// @brief      Handle reduce for ComingSoonTileBounds
    /// @details    Sets `value` before returning
    ///
    /// @param[in,out] value      Input value
    /// @param[in]     nextValue  Callback for next value
    ///
    /// @return     (Void) No return value
    ///
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

///
/// Coming soon dust
///
/// @section    Purpose
///     Provide the particle effect for Coming Soon
///
struct ComingSoonDust: View {
    let tile: Anchor<CGRect>
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date.now

    static let sweepDuration = 6.5 / 0.75

    ///
    /// @fcn        ComingSoonDust.space(beside:in:rtl:)
    /// @brief      Resolve space for ComingSoonDust
    /// @details    Requires `right - left >= 78, size.height >= 72` before continuing
    ///
    /// @param[in]  tile  Tile (CGRect)
    /// @param[in]  size  Available dimensions
    /// @param[in]  rtl   Rtl (Bool)
    ///
    /// @return     (CGRect?) space when available
    ///
    static func space(beside tile: CGRect, in size: CGSize, rtl: Bool) -> CGRect? {
        let edge = CardShelfEdgeFade.edgeWidth
        let gap: CGFloat = 4
        let left = rtl ? edge : tile.maxX + gap
        let right = rtl ? tile.minX - gap : size.width - edge
        guard right - left >= 78, size.height >= 72 else { return nil }
        let width = min(416, right - left)
        return CGRect(x: rtl ? right - width : left, y: 0, width: width, height: size.height)
    }


    ///
    /// @fcn        ComingSoonDust.body
    /// @brief      Build the coming soon dust interface
    /// @details    Composes `GeometryReader`, `TimelineView` and `ComingSoonDustDrawing` for
    ///             ComingSoonDust
    ///
    /// @return     (some View) coming soon dust content
    ///
    var body: some View {
        GeometryReader { proxy in
            let rtl = direction == .rightToLeft
            if let area = Self.space(beside: proxy[tile], in: proxy.size, rtl: rtl) {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active)) { time in
                    let elapsed = max(0, time.date.timeIntervalSince(start))
                    ComingSoonDustDrawing(progress: reduceMotion ? 1 : elapsed / Self.sweepDuration)
                }
                .frame(width: area.width, height: area.height)
                .clipped()
                .position(x: area.midX, y: area.midY)
            }
        }
    }
}

///
/// Keep phase continuous across sweeps. Each particle wraps at zero opacity.
///
/// @section    Purpose
///     Draw individual particles within the available tile area
///
struct ComingSoonDustDrawing: View {
    let progress: Double

    // Double the horizontal travel without stretching the dots and stars.
    // Ease the outer tail into the shelf margin on narrow phones.

    ///
    /// @fcn        ComingSoonDustDrawing.horizontal(_:halfWidth:)
    /// @brief      Resolve horizontal for ComingSoonDustDrawing
    /// @details    Requires `distance > linear` before continuing
    ///
    /// @param[in]  x          X (CGFloat)
    /// @param[in]  halfWidth  Half width (CGFloat)
    ///
    /// @return     (CGFloat) horizontal
    ///
    static func horizontal(_ x: CGFloat, halfWidth: CGFloat) -> CGFloat {
        let limit = max(1, halfWidth - 7)
        let linear = limit * 0.8
        let distance = abs(x) * 2
        guard distance > linear else { return 2 * x }
        let margin = limit - linear
        let offset = linear + margin * tanh((distance - linear) / margin)
        return x < 0 ? -offset : offset
    }


    @Environment(\.colorScheme) private var scheme

    ///
    /// @fcn        ComingSoonDustDrawing.body
    /// @brief      Build the coming soon dust drawing interface
    /// @details    Composes `Color`, `Canvas` and `CGFloat` for ComingSoonDustDrawing
    ///
    /// @return     (some View) coming soon dust drawing content
    ///
    var body: some View {
        let phase = progress
        let ink = scheme == .dark ? Color(red: 1, green: 0.84, blue: 0.57)
                                  : Color(red: 0.49, green: 0.29, blue: 0.13)
        return Canvas { context, size in
            let scale = min(min(size.width, 208) / 168, size.height / 140)
            guard scale > 0 else { return }

            ///
            /// @fcn        ComingSoonDustDrawing.body.horizontal(_:)
            /// @brief      Resolve horizontal for body
            /// @details    Returns `Self.horizontal(x, halfWidth: size.width / (2 * scale))`
            ///
            /// @param[in]  x  X (CGFloat)
            ///
            /// @return     (CGFloat) horizontal
            ///
            func horizontal(_ x: CGFloat) -> CGFloat {
                Self.horizontal(x, halfWidth: size.width / (2 * scale))
            }


            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)

            // A rising curl with a long, tapering tail.

            ///
            /// @fcn        ComingSoonDustDrawing.body.point(_:)
            /// @brief      Resolve point for body
            /// @details    Sets `radius` and `angle` before returning
            ///
            /// @param[in]  t  T (Double)
            ///
            /// @return     (CGPoint) point
            ///
            func point(_ t: Double) -> CGPoint {
                let radius = 58 - 51 * t
                let angle = 2.23 - t * 8.1 + 0.22 * sin(phase * 2 * .pi)
                return CGPoint(x: 10 + radius * cos(angle) - 40 * pow(1 - t, 5),
                               y: -6 + radius * sin(angle) * 0.82 + 13 * pow(1 - t, 3))
            }


            for strand in 0..<3 {
                var curve = Path()
                for step in 0...64 {
                    let t = Double(step) / 64
                    var p = point(t * (1 - Double(strand) * 0.27))
                    p.x = horizontal(p.x)
                    p.y += Double(strand) * (5 + 3 * cos(t * 5 + phase * 4))
                    if step == 0 { curve.move(to: p) } else { curve.addLine(to: p) }
                }
                let opacity = 0.36 - Double(strand) * 0.09
                context.stroke(curve, with: .linearGradient(Gradient(colors: [
                    .clear, ink.opacity(opacity * 0.65), ink.opacity(opacity), .clear
                ]), startPoint: CGPoint(x: horizontal(-64), y: 0), endPoint: CGPoint(x: horizontal(68), y: 0)), lineWidth: 1.1)
            }
            for index in 0..<44 {
                let seed = Double(index)
                let t = (seed * 0.618034 + phase * (0.55 + 0.14 * sin(seed))).truncatingRemainder(dividingBy: 1)
                let center = point(t)
                let spread = 4 + 16 * pow(sin(seed * 27.1), 2)
                let x = horizontal(center.x + spread * cos(seed * 5 + phase * 3))
                let y = center.y + spread * sin(seed * 3 + phase * 4)
                let strength = sin(.pi * t)
                let radius = 0.7 + 1.3 * pow(cos(seed * 23), 2)
                let dot = CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)
                let tint = index.isMultiple(of: 3) ? Color.orange : ink
                context.fill(Path(ellipseIn: dot), with: .color(tint.opacity(0.62 * strength)))
            }
            for (index, center) in [CGPoint(x: -40, y: 6), CGPoint(x: 44, y: -37), CGPoint(x: 20, y: 31)].enumerated() {
                let light = 0.5 + 0.5 * sin(phase * 10 + Double(index) * 4)
                let r = 3.5 + light * 3
                var glint = Path()
                glint.move(to: CGPoint(x: 0, y: -r))
                for end in [CGPoint(x: r * 0.72, y: 0), CGPoint(x: 0, y: r),
                            CGPoint(x: -r * 0.72, y: 0), CGPoint(x: 0, y: -r)] {
                    glint.addQuadCurve(to: end, control: .zero)
                }
                let star = glint.offsetBy(dx: horizontal(center.x), dy: center.y - 3 * light)
                context.fill(star, with: .color(ink.opacity(0.4 + light * 0.35)))
            }
        }
    }
}
