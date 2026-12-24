// -------------------------------------------------------------------------------------------------
// @file       TodayFocus.swift
// @brief      Derived Focus entries, filtering, and direct detail access
// @details    Combines configured selection sources and section context while preserving personal
//             importance and caller-specific return routes. Gives item taps a soft selection glow,
//             icon-based completion, and guarded in-place editing of visible schedule values
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Resolves colors for combined Today Focus filters
///
/// @section    Purpose
///     Keeps deliberately chosen combination hues distinct instead of blending selections into an
///     ambiguous average
///
struct TodayFocusFilterColor
{
    ///
    /// @fcn        TodayFocusFilterColor.rgb(upNext:important:bookmarked:dark:)
    /// @brief      Choose the distinct RGB color for a Focus-filter combination
    /// @details    Uses the selected-filter bit combination and light or dark palette; returns nil
    ///             for the unfiltered All state
    ///
    /// @param[in]  upNext      Whether the Up Next filter is selected
    /// @param[in]  important   Importance selections or the Important filter state
    /// @param[in]  bookmarked  Whether the Bookmarked filter is selected
    /// @param[in]  dark        Whether to use the dark-appearance palette
    ///
    /// @return     (( red: Double, green: Double, blue: Double )?) selected combination color, or
    ///             nil for All
    ///
    static func rgb(upNext: Bool, important: Bool, bookmarked: Bool, dark: Bool = false) -> (
        red: Double, green: Double, blue: Double
    )?
    {
        let selection =                                                         /* Current selection state */
            (upNext ? 1 : 0) | (important ? 2 : 0) | (bookmarked ? 4 : 0)
        // A blue, B red, C green; AB purple, AC teal, BC orange, ABC neutral
        let light: [Int: Int] = [                       /* Light-appearance color */
            1: 0x1D4ED8, 2: 0xB42336, 4: 0x276524,
            3: 0x7E22CE, 5: 0x00666B, 6: 0x9A4100, 7: 0x535766
        ]
        let night: [Int: Int] = [                       /* Night lookup entries */
            1: 0x93B8FF, 2: 0xFF9BA8, 4: 0xA3DA83,
            3: 0xD3A6FF, 5: 0x70D8D4, 6: 0xFFBB78, 7: 0xC9CBD4
        ]

        guard let hex = (dark ? night : light) [selection] else
        {
            return nil
        }

        return (
            Double((hex >> 16) & 255) / 255,
            Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255
        )
    }


    ///
    /// @fcn        TodayFocusFilterColor.color(upNext:important:bookmarked:dark:)
    /// @brief      Resolve the Focus combination color for display
    /// @details    Converts the shared RGB selection into a SwiftUI color and uses the unfiltered
    ///             fallback when no specific filter is active
    ///
    /// @param[in]  upNext      Whether the Up Next filter is selected
    /// @param[in]  important   Importance selections or the Important filter state
    /// @param[in]  bookmarked  Whether the Bookmarked filter is selected
    /// @param[in]  dark        Whether to use the dark-appearance palette
    ///
    /// @return     (Color) palette color for the selected filters, or the All-state fallback
    ///
    static func color(upNext: Bool = false, important: Bool = false, bookmarked: Bool = false, dark: Bool) -> Color
    {
        guard let rgb = rgb(upNext: upNext, important: important, bookmarked: bookmarked, dark: dark) else
        {
            return dark ? .white : .black
        }

        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}


///
/// Presents Today's filtered focus items
///
/// @section    Purpose
///     Renders derived entries with optional section grouping, importance controls, and direct
///     detail navigation without duplicating the Day's records
///
struct TodayFocusSection: View
{
    @State var swipeNavigation = ListSwipeNavigation()
    @AppStorage(CompletedCardDisplay.hideCardsKey) private var hidesCompletedCards = false

    let list:              KanbanList?          /* Canonical Week list matching the current local weekday */
    let cards:             [KanbanCard]         /* Non-divider cards on that list                         */
    let entries:           [TodayFocusEntry]    /* Entries being processed                                */
    let groupsBySection:   Bool                 /* Groups by section                                      */
    var visibleItemCount:  Int = 4              /* Visible item count                                     */
    let chronological:     Bool                 /* Time-ordered entries                                   */

    ///
    /// Completing row for TodayFocusSection
    ///
    /// @section    Purpose
    ///     Retain the Focus row, original position, and token while its completion animates
    ///
    private struct CompletingRow
    {
        let entry: TodayFocusEntry
        let index: Int
        let token = UUID()
    }
    @State private var completingRows: [Int: CompletingRow] = [:]
    @State private var collapsingRowIDs: Set<Int> = []

    ///
    /// @fcn        TodayFocusSection.completionWorkKey
    /// @brief      Restart section-owned animation work when the saved completion reaches Focus
    /// @details    Uses `completingRows.keys.sorted`, `cards.first` and `entries.contains`
    ///
    /// @return     (String) pending identities with their canonical completion and visibility
    ///             states
    ///
    private var completionWorkKey: String
    {
        completingRows.keys.sorted().map
        {
            id in
            let pending = completingRows[id]!
            let checked = cards.first(where: { $0.id == id })?.isTitleChecked == true
            let included = entries.contains(where: { $0.card.id == id })
            return "\(pending.token):\(checked):\(included)"
        }.joined(separator: "|")
    }

    ///
    /// @fcn        TodayFocusSection.displayEntries
    /// @brief      Retain completed rows at their former slots until their departure finishes
    /// @details    Uses `completingRows.values.sorted`, `displayed.contains` and `cards.first`
    ///
    /// @return     ([TodayFocusEntry]) live entries with temporary completion previews
    ///
    private var displayEntries: [TodayFocusEntry]
    {
        var displayed = entries
        for pending in completingRows.values.sorted(by: { $0.index < $1.index })
        {
            guard !displayed.contains(where: { $0.id == pending.entry.id }),
                  let live = cards.first(where: { $0.id == pending.entry.card.id }) else { continue }
            let entry = TodayFocusEntry(card: live, sectionID: pending.entry.sectionID, heading: pending.entry.heading)
            displayed.insert(entry, at: min(pending.index, displayed.count))
        }
        return displayed.filter { completingRows[$0.card.id] != nil || !CompletedCardDisplay.hides($0.card, enabled: hidesCompletedCards) }
    }

    ///
    /// @fcn        TodayFocusSection.toggleCompletion(_:)
    /// @brief      Save completion immediately while retaining the outgoing row for its animation
    /// @details    Requires `completingRows[entry.card.id] == nil` before continuing
    ///
    /// @param[in]  entry  Focus entry whose completion control was tapped
    ///
    /// @return     (Void) No return value
    ///
    private func toggleCompletion(_ entry: TodayFocusEntry)
    {
        guard completingRows[entry.card.id] == nil else { return }
        if !entry.card.isTitleChecked, let index = displayEntries.firstIndex(where: { $0.id == entry.id })
        {
            completingRows[entry.card.id] = CompletingRow(entry: entry, index: index)
        }
        onToggleCard(entry.card.id)
    }


    ///
    /// @fcn        TodayFocusSection.openCards
    /// @brief      Open cards for TodayFocusSection
    /// @details    Returns `displayEntries.map(\.card)`
    ///
    /// @return     ([KanbanCard]) open cards
    ///
    private var openCards: [KanbanCard]         /* Open cards */
    {
        displayEntries.map(\.card)
    }

    var includesImportant                             = false           /* Includes important      */
    var includesBookmarked                            = false           /* Includes bookmarked     */
    var includesUpNext                                = false           /* Includes up next        */
    var filtersChangedAt:  Date?                      = nil             /* Filters changed at      */
    var bookmarkedCardIDs: Set<Int>                   = []              /* Bookmarked card i ds    */
    var importantCardIDs:  Set<Int>                   = []              /* Important card i ds     */
    var onChangeFilters:   (Bool, Bool, Bool) -> Void =                 /* Change filters callback */
    {
        _, _, _ in
    }

    var onRemoveBookmark: (Int) -> Void =       /* Remove bookmark callback */
    {
        _ in
    }

    var onUpdateDate: (KanbanCard, Bool) -> Bool =      /* Update date callback */
    {
        _, _ in false
    }

    var onOutcome: ((KanbanCard, CardOutcome, String?) -> Void)? = nil
    let onToggleCard:    (Int)        -> Void           /* Toggle local completion state           */
    let onOpenCard:      (KanbanCard) -> Void           /* Open card callback                      */
    let onDeleteCard:    (Int)        -> Bool           /* Delete card callback                    */
    var onSwipeDeleteCard: ((KanbanCard) -> Void)? = nil
    let onOpenTodayList: ()           -> Void           /* Open the focused single-list Today view */
    var onOpenTodayWeek: (() -> Void)? = nil


    ///
    /// @fcn        TodayFocusSection.focusNavigationLinks
    /// @brief      Present focus navigation links in TodayFocusSection
    /// @details    Includes “Day view” and “Week view” in the rendered content
    ///
    /// @return     (some View) focus navigation links view
    ///
    @ViewBuilder
    private var focusNavigationLinks: some View
    {
        Button(action: onOpenTodayList)
        {
            HStack(spacing: 6)
            {
                Image(systemName: "arrow.left")
                    .accessibilityHidden(true)
                Image(systemName: "list.bullet")
                    .accessibilityHidden(true)
                Text("Day view")
                    .opacity(showsSelectionContext ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .fixedSize()
            .frame(minHeight: 44)
        }
        .accessibilityLabel("Day view")
        .accessibilityHint("Open today’s list in Day view")
        .accessibilityIdentifier("today.focus.openDay")

        if let onOpenTodayWeek
        {
            Spacer(minLength: 16)
            Button(action: onOpenTodayWeek)
            {
                HStack(spacing: 6)
                {
                    Text("Week view")
                        .opacity(showsSelectionContext ? 1 : 0)
                        .accessibilityHidden(true)
                    Image(systemName: "rectangle.split.3x1")
                        .accessibilityHidden(true)
                    Image(systemName: "arrow.right")
                        .accessibilityHidden(true)
                }
                .fixedSize()
                .frame(minHeight: 44)
            }
            .accessibilityLabel("Week view")
            .accessibilityHint("Open Week view at today’s list")
            .accessibilityIdentifier("today.focus.openWeek")
        }
    }


    ///
    /// @fcn        TodayFocusSection.focusDateControl(_:card:isStart:)
    /// @brief      Open a Focus date independently of Card navigation
    /// @details    Preserves the surrounding label styling, consumes the date tap, and leaves
    ///             locked items display-only. The section owns the editor across row reordering
    ///
    /// @param[in]  label    Visible date or time text
    /// @param[in]  card     Item whose selected date will be edited
    /// @param[in]  isStart  Whether to edit its start rather than due date
    ///
    /// @return     (some View) an accessible in-place schedule control
    ///
    private func focusDateControl(_ label: String, card: KanbanCard, isStart: Bool) -> some View
    {
        Button
        {
            guard focusSwipeTapGuard.allowsTap() else { return }
            editsStartDate = isStart
            if card.isTitleChecked { completedDateCard = card }
            else { editingDateCard = card }
        }
        label:
        {
            Text(label)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .highPriorityGesture(TapGesture().onEnded
        {
            guard focusSwipeTapGuard.allowsTap(), !card.isEditingLocked else
            {
                return
            }

            editsStartDate = isStart
            if card.isTitleChecked { completedDateCard = card }
            else { editingDateCard = card }
        })
        .disabled(card.isEditingLocked)
        .accessibilityLabel("Edit \(isStart ? "start date" : "due date") for \(card.word)")
        .accessibilityValue(label)
        .accessibilityIdentifier("today.focus.\(isStart ? "startDate" : "dueDate").\(card.id)")
    }


    ///
    /// @fcn        TodayFocusSection.isPad
    /// @brief      Check whether TodayFocusSection is pad
    /// @details    Evaluates `UIDevice.current.userInterfaceIdiom == .pad`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isPad: Bool     /* Pad state */
    {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    @ScaledMetric(relativeTo: .body) private var phoneRowHeight: CGFloat = 48           /* Phone row height */
    @ScaledMetric(relativeTo: .body) private var padRowHeight:   CGFloat = 54           /* Pad row height   */
    @ScaledMetric(relativeTo: .body) private var phoneTaskSize:  CGFloat = 18           /* Phone task size  */
    @ScaledMetric(relativeTo: .body) private var padTaskSize:    CGFloat = 20           /* Pad task size    */

    ///
    /// @fcn        TodayFocusSection.rowHeight
    /// @brief      Resolve row height for TodayFocusSection
    /// @details    Returns `isPad ? padRowHeight : phoneRowHeight`
    ///
    /// @return     (CGFloat) row height
    ///
    private var rowHeight:                                       CGFloat        /* Row height */
    {
        isPad ? padRowHeight : phoneRowHeight
    }

    @Environment(\.dynamicTypeSize) private var readingSize
    @Environment(\.displayScale) private var displayScale                       /* Display scale                */
    @State private var measuredListingHeight: CGFloat?                          /* Measured listing height      */
    @Environment(\.colorScheme) private var colorScheme                         /* Color scheme                 */
    @State private var showsFilterChooser = false                               /* Filter Chooser visibility    */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference    */
    @State private var showsSelectionContext = true                             /* Selection Context visibility */
    @State private var contextRevision       = UUID()                           /* Context revision             */

    ///
    /// @fcn        TodayFocusSection.filterColor
    /// @brief      Filter color for TodayFocusSection
    /// @details    Uses `TodayFocusFilterColor.color`
    ///
    /// @return     (Color) filter color
    ///
    private var filterColor: Color      /* Filter color */
    {
        TodayFocusFilterColor.color(
            upNext: includesUpNext, important: includesImportant,
            bookmarked: includesBookmarked, dark: colorScheme == .dark)
    }

    @State private var editsStartDate = true    /* Edits start date */

    @State private var selectedFocusCard: KanbanCard?           /* Pending item retained during visible tap feedback */
    @State private var completedDateCard: KanbanCard?
    @State private var editingDateCard: KanbanCard?             /* Editing date card                                 */
    @AppStorage("Plenact.TodayFocus.didRevealDelete.v1") private var didRevealFocusDelete = false
    @State private var focusSwipeTapGuard = FocusSwipeTapGuard()
    @State private var exposedDeleteCardID: Int?
    @State private var deletingCard: KanbanCard?                /* Deleting card                                     */

    @ScaledMetric(relativeTo: .caption) private var headingHeight: CGFloat = 28         /* Heading height */


    ///
    /// @fcn        TodayFocusSection.beginsGroup(_:)
    /// @brief      Check whether an entry begins a visible Focus section
    /// @details    Requires section grouping and a known entry; the first entry or a change from
    ///             the preceding section ID begins a group
    ///
    /// @param[in]  entry  Focus entry carrying its card and section context
    ///
    /// @return     (Bool) true for the first visible entry or a changed section when grouping is
    ///             enabled
    ///
    private func beginsGroup(_ entry: TodayFocusEntry) -> Bool
    {
        guard groupsBySection, let index = displayEntries.firstIndex(where:
            {
                $0.id == entry.id
            }) else
        {
            return false
        }

        return index == 0 || displayEntries[index - 1].sectionID != entry.sectionID
    }


    ///
    /// @fcn        TodayFocusSection.rowCapacity
    /// @brief      Resolve row capacity for TodayFocusSection
    /// @details    Uses `max` and `contains`
    ///
    /// @return     (Int) row capacity
    ///
    private var rowCapacity: Int        /* Row capacity */
    {
        visibleItemCount == 0 ? max(displayEntries.count, 1) : ((1 ... 12).contains(visibleItemCount) ? visibleItemCount : 4)
    }

    ///
    /// @fcn        TodayFocusSection.visibleHeadingCount
    /// @brief      Resolve visible heading count for TodayFocusSection
    /// @details    Uses `displayEntries.filter` and `collapsingRowIDs.contains`
    ///
    /// @return     (Int) visible heading count
    ///
    private var visibleHeadingCount: Int        /* Visible heading count */
    {
        displayEntries.filter { !collapsingRowIDs.contains($0.card.id) }.prefix(rowCapacity).filter
        {
            beginsGroup($0)
        } .count
    }

    ///
    /// @fcn        TodayFocusSection.rowsHeight
    /// @brief      Resolve rows height for TodayFocusSection
    /// @details    Uses `displayEntries.filter` and `collapsingRowIDs.contains`
    ///
    /// @return     (CGFloat) rows height
    ///
    private var rowsHeight: CGFloat     /* Rows height */
    {
        rowHeight * CGFloat(min(displayEntries.filter { !collapsingRowIDs.contains($0.card.id) }.count, rowCapacity)) + headingHeight * CGFloat(visibleHeadingCount)
    }

    ///
    /// @fcn        TodayFocusSection.listingCapacity
    /// @brief      Resolve listing capacity for TodayFocusSection
    /// @details    Returns `rowHeight * CGFloat(rowCapacity) + headingHeight *
    ///             CGFloat(visibleHeadingCount) + 3 / displayScale`
    ///
    /// @return     (CGFloat) listing capacity
    ///
    private var listingCapacity: CGFloat        /* Listing capacity */
    {
        rowHeight * CGFloat(rowCapacity) + headingHeight * CGFloat(visibleHeadingCount) + 3 / displayScale
    }

    ///
    /// @fcn        TodayFocusSection.listingHeight
    /// @brief      Resolve listing height for TodayFocusSection
    /// @details    Returns `measuredListingHeight ?? rowsHeight`
    ///
    /// @return     (CGFloat) listing height
    ///
    private var listingHeight: CGFloat          /* Listing height */
    {
        measuredListingHeight ?? rowsHeight
    }


    ///
    /// @fcn        TodayFocusSection.filterLabel
    /// @brief      Filter label for TodayFocusSection
    /// @details    Uses `selected.joined`
    ///
    /// @return     (String?) filter label when available
    ///
    private var filterLabel: String?    /* Filter label */
    {
        let selected = [        /* Current selection */
            (includesUpNext, "Up Next"), (includesImportant, "Important"), (includesBookmarked,
                "Bookmarked"
            )
        ]
        .filter
        {
            $0.0
        } .map
        {
            $0.1
        }

        return selected.isEmpty ? nil : selected.joined(separator: " or ")
    }


    ///
    /// @fcn        TodayFocusSection.focusTitle
    /// @brief      Present focus title in TodayFocusSection
    /// @details    Includes “Today's Focus”, “All items” and “Close Focus filters” in the rendered
    ///             content
    ///
    /// @return     (some View) focus title view
    ///
    private var focusTitle: some View           /* Focus title */
    {
        Button
        {
            showsFilterChooser = true
        }
        label:
        {
            VStack(alignment: .leading, spacing: 2)
            {
                Text("Today's Focus")
                .font(isPad ? .title2.weight(.semibold) : .title3.weight(.semibold))
            }
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -10)
        .accessibilityLabel("Today's Focus")
        .accessibilityValue(filterLabel ?? "All items")
        .accessibilityHint("Choose Up Next, important, or bookmarked items to show")
        .accessibilityIdentifier("today.focus.filters")
        .popover(isPresented: $showsFilterChooser)
        {
            VStack(alignment: .leading, spacing: 4)
            {
                HStack(spacing: 0)
                {
                    Button
                    {
                        onChangeFilters(false, false, false)
                    }
                    label:
                    {
                        Text("All items")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityValue(filterLabel == nil ? "Selected" : "")
                    if filterLabel == nil
                    {
                        Button
                        {
                            showsFilterChooser = false
                        }
                        label:
                        {
                            Image(systemName: "checkmark")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Close Focus filters")
                        .accessibilityIdentifier("today.focus.filters.close")
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(TodayFocusFilterColor.color(dark: colorScheme == .dark))
                Divider()
                Toggle(
                    isOn: Binding(
                        get:
                        {
                            includesUpNext
                        }, set:
                        {
                            onChangeFilters(includesImportant, includesBookmarked, $0)
                        })
                )
                {
                    Text("Up Next").foregroundStyle(
                        TodayFocusFilterColor.color(upNext: true, dark: colorScheme == .dark))
                }

                Toggle(
                    isOn: Binding(
                        get:
                        {
                            includesImportant
                        }, set:
                        {
                            onChangeFilters($0, includesBookmarked, includesUpNext)
                        })
                )
                {
                    Text("Important").foregroundStyle(
                        TodayFocusFilterColor.color(important: true, dark: colorScheme == .dark))
                }

                Toggle(
                    isOn: Binding(
                        get:
                        {
                            includesBookmarked
                        }, set:
                        {
                            onChangeFilters(includesImportant, $0, includesUpNext)
                        })
                )
                {
                    Text("Bookmarked").foregroundStyle(
                        TodayFocusFilterColor.color(bookmarked: true, dark: colorScheme == .dark))
                }

                Text("Show items matching any selection").font(.caption).foregroundStyle(filterColor).padding(.top, 8)
            }
            .toggleStyle(.switch)
            .buttonStyle(.plain)
            .padding(16)
            .frame(idealWidth: 290)
            .presentationCompactAdaptation(.popover)
        }
    }


    ///
    /// @fcn        TodayFocusSection.showsSchedule
    /// @brief      Keep time and whole-day progress tied to time-aware Focus selections
    /// @details    All items is represented by no active filter flags; Up Next also enables
    ///             schedule information when combined with other selection sources
    ///
    /// @return     (Bool) whether time and whole-list progress belong in this Focus presentation
    ///
    private var showsSchedule: Bool     /* Schedule visibility */
    {
        TodayFocusPresentation.showsSchedule(important: includesImportant, bookmarked: includesBookmarked,
            upNext: includesUpNext)
    }


    ///
    /// @fcn        TodayFocusSection.completionButton
    /// @brief      Present completion button in TodayFocusSection
    /// @details    Composes `Button`, `Text` and `Rectangle` for TodayFocusSection
    ///
    /// @return     (some View) completion button view
    ///
    private var completionButton: some View     /* Completion button */
    {
        let completedCount = cards.filter(\.isTitleChecked).count       /* Completed count */

        return Button(action: onOpenTodayList)
        {
            Text("\(completedCount) of \(cards.count) complete")
            .font(isPad ? .subheadline : .caption)
            .italic()
            .foregroundStyle(.primary.opacity(0.72))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Today’s list: \(completedCount) of \(cards.count) complete")
        .accessibilityHint(
            completedCount < cards.count
            ? "Opens today's list at the first unfinished item"
            : "Opens today's completed list"
        )
        .accessibilityIdentifier("today.focus.progress")
    }


    ///
    /// @fcn        TodayFocusSection.focusRows
    /// @brief      Present focus rows in TodayFocusSection
    /// @details    Composes `List`, `ForEach` and `VStack` for TodayFocusSection
    ///
    /// @return     (some View) focus rows view
    ///
    private var focusRows: some View    /* Focus rows */
    {
        List
        {
            ForEach(displayEntries)
            {
                entry in

                let card = entry.card           /* Card under consideration */

                VStack(alignment: .leading, spacing: 0)
                {
                    if beginsGroup(entry)
                    {
                        Text(entry.heading ?? (entry.sectionID == nil ? "Before first section" :
                            "Untitled section"
                        ))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: headingHeight, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    }

                    HStack(spacing: 8)
                    {
                        CompletedItemMutationButton(card: card, action:
                        {
                            guard focusSwipeTapGuard.allowsTap() else { return }
                            toggleCompletion(entry)
                        }, onOutcome: { value, note in onOutcome?(card, value, note) })
                        {
                            TodayFocusItemMark(card: card)
                            .frame(width: isPad ? 48 : 44, height: rowHeight)
                            .contentShape(Rectangle())
                        }

                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            """
                            Mark \(card.word) \(
                                card.isTitleChecked ? "incomplete" : "complete"
                            )
                            """
                        )
                        .accessibilityValue(card.isTitleChecked ? "Completed" : "Not completed")
                        .accessibilityIdentifier("today.focus.completion.\(card.id)")
                        .disabled(card.isEditingLocked)

                        Button
                        {
                            guard focusSwipeTapGuard.allowsTap() else { return }
                            selectedFocusCard = card
                        }
                        label:
                        {
                            let layout = readingSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                : AnyLayout(HStackLayout())
                            layout
                            {
                                VStack(alignment: .leading, spacing: 1)
                                {
                                    Text(card.resolvedTodayFocusTitle).completedItemTitle(card.isTitleChecked, font: .system(size: isPad ? padTaskSize : phoneTaskSize, weight: .medium), color: .primary)
                                    .lineLimit(1)
                                }

                                if !readingSize.isAccessibilitySize { Spacer(minLength: 8) }
                                if showsSchedule, card.expectedWindow != nil {
                                    EmptyView() // The window has its own action beside the title.
                                }
                                else if showsSchedule, card.hasScheduleDetails, let summary = entry.scheduleLabel {
                                    focusDateControl(summary, card: card, isStart: card.startSchedule.isSet)
                                        .font(.caption).foregroundStyle(.secondary)
                                        .multilineTextAlignment(.trailing)
                                }
                                else if showsSchedule, let time = entry.previewTimeLabel
                                {
                                    focusDateControl(time, card: card, isStart: entry.previewTime?.isStart == true)
                                    .font(.caption)
                                    .foregroundStyle(.primary.opacity(0.72))
                                    .monospacedDigit()
                                    .fixedSize(horizontal: !readingSize.isAccessibilitySize, vertical: false)
                                }
                                else
                                {
                                    let hasBookmark =                           /* Bookmark availability */
                                        bookmarkedCardIDs.contains(card.id)

                                    HStack(spacing: 3)
                                    {
                                        if hasBookmark
                                        {
                                            Button
                                            {
                                                onRemoveBookmark(card.id)
                                            }
                                            label:
                                            {
                                                Image(systemName: "bookmark.fill")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .frame(minWidth: 28, minHeight: 40)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .highPriorityGesture(TapGesture().onEnded
                                            {
                                                onRemoveBookmark(card.id)
                                            })
                                            .accessibilityLabel("Remove bookmark from \(card.word)")
                                            .accessibilityIdentifier(
                                                "today.focus.bookmark.\(card.id)"
                                            )
                                        }

                                        ImportantItemIndicator(cardID: card.id)
                                    }
                                    .fixedSize(horizontal: true, vertical: false)
                                }

                                if !readingSize.isAccessibilitySize {
                                    Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                }
                            }

                            .frame(maxWidth: .infinity, minHeight: rowHeight)
                            .contentShape(Rectangle())
                        }

                        .buttonStyle(TodayFocusSelectionStyle(isSelected: selectedFocusCard?.id == card.id))
                        .accessibilityLabel("Open \(card.resolvedTodayFocusTitle)")
                        .accessibilityValue(
                            [
                                (showsSchedule ? entry.previewTime : nil).map
                                {
                                    ($0.isStart ? "Start time " : "Due time ")
                                    + $0.date.formatted(date: .omitted, time: .shortened)
                                },
                                importantCardIDs.contains(card.id) ? "Important" : nil,
                                bookmarkedCardIDs.contains(card.id) ? "Bookmarked" : nil
                            ].compactMap
                            {
                                $0
                            } .joined(separator: ", "))
                        if showsSchedule, let window = card.expectedWindow {
                            ExpectedFocusControl(window: window, card: card,
                                receive: { if focusSwipeTapGuard.allowsTap() { toggleCompletion(entry) } },
                                open: { if focusSwipeTapGuard.allowsTap() { selectedFocusCard = card } })
                                .id(window.finish)
                        }
                    }
                }
                .modifier(CompletionMotion(checked: card.isTitleChecked))
                .offset(y: reduceMotion || !collapsingRowIDs.contains(card.id) ? 0 : -rowHeight)
                .opacity(collapsingRowIDs.contains(card.id) ? 0 : 1)
                .frame(height: collapsingRowIDs.contains(card.id) ? 0 : nil, alignment: .top)
                .clipped()
                .animation(.easeInOut(duration: reduceMotion ? 0.2 : 0.3), value: collapsingRowIDs.contains(card.id))
                .allowsHitTesting(completingRows[card.id] == nil)
                .modifier(SlidingFocusDeleteAction(cardID: card.id, exposedID: $exposedDeleteCardID,
                    onSwipe: {
                        focusSwipeTapGuard.recordSwipe()
                        selectedFocusCard = nil
                    }, onReveal: { didRevealFocusDelete = true })
                {
                    if let onSwipeDeleteCard { onSwipeDeleteCard(card) }
                    else { deletingCard = card }
                })
                .environment(\.defaultMinListRowHeight, 0)
                // Leave a clear lane for the List's vertical scroll indicator beside the row arrow
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 12))
                .listRowSeparator(collapsingRowIDs.contains(card.id) || entry.id == displayEntries.last?.id ? .hidden : .visible, edges: .bottom)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, rowHeight)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: rowsHeight)
        .task(id: selectedFocusCard?.id)
        {
            guard let selected = selectedFocusCard else
            {
                return
            }

            do
            {
                try await Task.sleep(for: .milliseconds(400))
            }
            catch
            {
                return
            }

            guard !Task.isCancelled,
                  let current = entries.first(where: { $0.card.id == selected.id })?.card
            else
            {
                selectedFocusCard = nil

                return
            }

            swipeNavigation.perform { onOpenCard(current) }

            selectedFocusCard = nil
        }
        .onDisappear
        {
            swipeNavigation.cancel()
            selectedFocusCard = nil
        }
    }


    ///
    /// @fcn        TodayFocusSection.body
    /// @brief      Summarize the current weekday list and preview unfinished cards
    /// @details    Displays title-completion progress, distinct empty/all-complete states, quick
    ///             completion controls, and an action to open today's list
    ///
    /// @return     (some View) raised Today focus panel
    ///
    /// @pre        cards and openCards describe the supplied list and exclude section dividers
    /// @post       Completion and navigation are delegated to supplied callbacks
    ///
    var body: some View                                 /* Today Focus layout                                  */
    {                                                   /* Weekday-list progress and unfinished-card shortcuts */
        VStack(alignment: .leading, spacing: 10)
        {
            ViewThatFits(in: .horizontal)
            {
                if !readingSize.isAccessibilitySize {
                    HStack(alignment: .firstTextBaseline, spacing: 12)
                    {
                        focusTitle
                        Spacer(minLength: 0)
                        if list != nil && showsSchedule
                        {
                            completionButton
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4)
                {
                    focusTitle
                    if list != nil && showsSchedule
                    {
                        completionButton
                    }
                }
            }


            if list != nil
            {
                if showsSelectionContext
                {
                    Text(TodayFocusPresentation.context(important: includesImportant, bookmarked: includesBookmarked,
                        upNext: includesUpNext, chronological: chronological))
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("today.focus.context")
                        .transition(.opacity)
                }

                Divider().accessibilityHidden(true)

                Group
                {
                    if cards.isEmpty
                    {
                        if list?.cards.contains(where: { !$0.isSectionDivider && $0.isOutsideActivePlan }) == true
                        {
                            VStack(alignment: .leading, spacing: 8)
                            {
                                Text("No active items in today’s list")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Button("Open today’s list to review items", action: onOpenTodayList)
                                    .font(.subheadline).frame(minHeight: 44)
                            }
                        }
                        else
                        {
                            Text("This list is ready for its first card")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    else if openCards.isEmpty
                    {
                        Label(
                            cards.allSatisfy(\.isTitleChecked)
                            ? "Everything on this list is complete"
                            : "No unfinished items match your Focus filters",
                            systemImage: cards.allSatisfy(\.isTitleChecked)
                            ? "checkmark.circle.fill" : "line.3.horizontal.decrease.circle"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 40, alignment: .leading)
                        if !cards.allSatisfy(\.isTitleChecked)
                        {
                            Button("Show all items")
                            {
                                onChangeFilters(false, false, false)
                            }
                            .font(.subheadline).frame(minHeight: 44)
                        }
                    }
                    else
                    {
                        VStack(alignment: .leading, spacing: 8)
                        {
                            focusRows
                                .accessibilityLabel("Today's Focus items")
                            if !didRevealFocusDelete
                            {
                                Text("Swipe left on an item to reveal Delete")
                                    .font(.caption.italic())
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityLabel("Each item has a Delete action")
                                    .accessibilityIdentifier("today.focus.swipeHint")
                                    .transition(.opacity)
                                    .task
                                    {
                                        do { try await Task.sleep(for: .seconds(8)) }
                                        catch { return }
                                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25))
                                        { didRevealFocusDelete = true }
                                    }
                            }
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self)
                {
                    geometry in
                    geometry.size.height
                }
                action:
                {
                    height in

                    measuredListingHeight = height
                }


                HStack
                {
                    focusNavigationLinks
                }
                .buttonStyle(.plain)
                .foregroundStyle(showsSelectionContext ? Color.accentColor : Color.secondary)
                .font(.system(.subheadline, design: .serif).italic().weight(.medium))

            }
            else
            {
                Text("No list for today")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }

        .frame(maxWidth: .infinity, alignment: .leading)
        .alert("Edit completed item?", isPresented: Binding(
            get: { completedDateCard != nil }, set: { if !$0 { completedDateCard = nil } }))
        {
            Button("Edit item")
            {
                if let card = completedDateCard, !card.isEditingLocked { editingDateCard = card }
                completedDateCard = nil
            }
            Button("Cancel", role: .cancel) { completedDateCard = nil }
        }
        message: { Text("This item is marked complete. Are you sure you want to change its schedule?") }
        .sheet(item: $editingDateCard)
        {
            card in
            CardDateEditorSheet(
                title: editsStartDate ? "Start date" : "Due date",
                date: editsStartDate ? card.startDate : card.dueDate,
                kind: editsStartDate ? card.startDateKind : card.dueDateKind,
                oppositeDate: editsStartDate ? card.dueDate : card.startDate,
                oppositeKind: editsStartDate ? card.dueDateKind : card.startDateKind,
                isStart: editsStartDate,
                reminder: card.planReminder,
                reminderDay: Date(),
                intent: editsStartDate ? card.startSchedule.intent : card.finishSchedule.intent,
                onSchedule: { schedule, reminder in
                    var edited = card
                    if editsStartDate {
                        edited.startSchedule = schedule
                        edited.planReminder = reminder
                    } else { edited.finishSchedule = schedule }
                    return onUpdateDate(edited, editsStartDate)
                })
            .presentationDetents([.large])
            .databaseActivityOverlay()
        }
        .confirmationDialog(
            deletingCard?.presentation == .note ? "Delete Note?" : "Delete Card?",
            isPresented: Binding(
                get:
                {
                    deletingCard != nil
                },
                set:
                {
                    if !$0
                    {
                        deletingCard = nil
                    }
                }
            ),
            presenting: deletingCard
        )
        {
            card in
            Button("Delete", role: .destructive)
            {
                guard
                list?.cards.contains(where:
                    {
                        $0.id == card.id && $0.createdAt == card.createdAt
                    }) == true
                else
                {
                    return
                }

                _ = onDeleteCard(card.id)
                deletingCard = nil
            }

            Button("Cancel", role: .cancel)
            {
                deletingCard = nil
            }
        }
        message:
        {
            card in
            Text("Permanently delete “\(card.word)”? This cannot be undone")
        }
        .onChange(of: cards)
        {
            _, current in
            let restored = collapsingRowIDs.filter
            {
                id in current.contains(where: { $0.id == id && !$0.isTitleChecked })
            }
            guard !restored.isEmpty else { return }
            withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.4))
            {
                for id in restored
                {
                    completingRows.removeValue(forKey: id)
                    collapsingRowIDs.remove(id)
                }
            }
        }
        .task(id: completionWorkKey)
        {
            guard !completingRows.isEmpty else { return }
            do
            {
                // A stable section task survives native row recycling. Its key changes when
                // canonical completion arrives, so an older snapshot cannot skip the fade
                try await Task.sleep(for: .milliseconds(reduceMotion ? 35 : 200))
                let pending = completingRows
                let departing = pending.keys.filter
                {
                    id in
                    cards.first(where: { $0.id == id })?.isTitleChecked == true
                        && (hidesCompletedCards || !entries.contains(where: { $0.card.id == id }))
                }
                let retained = pending.keys.filter
                {
                    id in
                    cards.first(where: { $0.id == id })?.isTitleChecked == true
                        && !hidesCompletedCards && entries.contains(where: { $0.card.id == id })
                }
                if departing.isEmpty && retained.isEmpty
                {
                    // A rejected edit must not leave its checkbox disabled indefinitely.
                    // A successful save changes completionWorkKey and cancels this fallback
                    try await Task.sleep(for: .seconds(1))
                    for (id, row) in pending where completingRows[id]?.token == row.token
                    {
                        completingRows.removeValue(forKey: id)
                    }
                    return
                }
                withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.3))
                {
                    collapsingRowIDs.formUnion(departing)
                }
                try await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 300))
                for id in departing + retained where completingRows[id]?.token == pending[id]?.token
                {
                    completingRows.removeValue(forKey: id)
                    collapsingRowIDs.remove(id)
                }
            }
            catch { }
        }
        .onDisappear
        {
            completingRows.removeAll()
            collapsingRowIDs.removeAll()
        }
        .onChange(of: list?.id)
        {
            _, _ in
            completingRows.removeAll()
            collapsingRowIDs.removeAll()
        }
        .onChange(of: filterLabel)
        {
            _, _ in

            contextRevision = UUID()
        }
        .onChange(of: chronological)
        {
            _, _ in

            contextRevision = UUID()
        }
        .onChange(of: showsFilterChooser)
        {
            wasOpen, isOpen in
            if wasOpen && !isOpen
            {
                contextRevision = UUID()
            }
        }
        .task(id: contextRevision)
        {
            showsSelectionContext = true

            do
            {
                try await Task.sleep(for: .seconds(3))
            }
            catch
            {
                return
            }
            guard !Task.isCancelled else
            {
                return
            }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6))
            {
                showsSelectionContext = false
            }
        }
        .modifier(TodayPanelSurface(backgroundOpacity: 0.82))
        .padding(.bottom, list == nil ? 0 : max(0, listingCapacity - listingHeight))
    }
}


///
/// Hosts a direct Today Focus Card destination
///
/// @section    Purpose
///     Dismisses back to Today and forwards edits to the owning workspace rather than inserting an
///     intermediate Day route
///
struct TodayFocusCardDetailView: View
{
    @AppStorage(BoardAppearance.weekStorageKey) private var subtitleBoardAppearanceData =       /* Subtitle board appearance data */
        Data()


    let card:                        KanbanCard         /* Card under consideration */
    @Binding var lists:              [KanbanList]       /* Ordered List records     */
    @Binding var labelLibrary:       LabelLibrary       /* Label library            */
    @Binding var savedCardIDs:       Set<Int>           /* Saved card i ds          */
    let currentUserName:             String             /* Current user name        */
    let onArchive: (Int) -> Bool
    let onDelete:                    (Int) -> Bool      /* Delete the selected item */

    @State private var keyboardCard: KanbanCard?        /* Keyboard card            */


    ///
    /// @fcn        TodayFocusCardDetailView.keyboardNavigation(for:)
    /// @brief      Build keyboard navigation among current Focus entries
    /// @details    Resolves previous and next candidates from the live Focus context before
    ///             changing the detail selection
    ///
    /// @param[in]  card  Card or note being inspected or changed
    ///
    /// @return     (CardKeyboardNavigation) available previous and next actions scoped to the
    ///             current Focus entries
    ///
    private func keyboardNavigation(for card: KanbanCard) -> CardKeyboardNavigation
    {
        let neighbors = CardKeyboardNeighbors.resolve(card, in: lists)          /* Adjacent items or Lists */

        return CardKeyboardNavigation(
            previous: neighbors.previous == nil
            ? nil :
            {
                keyboardCard = CardKeyboardNeighbors.resolve(card, in: lists).previous
            },
            next: neighbors.next == nil ? nil :
            {
                keyboardCard = CardKeyboardNeighbors.resolve(card, in: lists).next
            })
    }


    ///
    /// @fcn        TodayFocusCardDetailView.body
    /// @brief      Build the today focus card detail view interface
    /// @details    Composes `NavigationStack`, `CardDetailView` and `BoardAppearance` for
    ///             TodayFocusCardDetailView
    ///
    /// @return     (some View) today focus card detail view content
    ///
    var body: some View         /* Today Focus Card Detail layout */
    {
        let card = keyboardCard ?? self.card    /* Card under consideration */

        NavigationStack
        {
            CardDetailView(
                card: card, labelLibrary: $labelLibrary,
                currentUserName: currentUserName, savedCardIDs: $savedCardIDs,
                onTitleToggle:
                {
                    updated in
                    guard
                    let owner = lists.firstIndex(where:
                        {
                            $0.cards.contains(where:
                                {
                                    $0.id == card.id && $0.createdAt == card.createdAt
                                })
                        }),
                    let index = lists[owner].cards.firstIndex(where:
                        {
                            $0.id == card.id
                        })
                    else
                    {
                        return
                    }

                    guard lists[owner].cards[index].acceptsContentUpdate(updated) else
                    {
                        return
                    }

                    lists[owner].cards[index] = updated
                },
                onArchive: {
                    guard lists.contains(where: { list in
                        !list.isArchived && list.cards.contains {
                            $0.id == card.id && $0.createdAt == card.createdAt
                        }
                    }) else { return false }
                    return onArchive(card.id)
                },
                onDelete:
                {
                    onDelete(card.id)
                }, listedOnDate: .now
            )
            .id(card.id)
            .environment(\.cardKeyboardNavigation, keyboardNavigation(for: card))
            .environment(\.studioCardSurface,
                lists.first { $0.cards.contains { $0.id == card.id } }?.appearance?.studioCardSurface
                ?? ((try? BoardAppearance.decodeWeek(subtitleBoardAppearanceData)) ?? BoardAppearance()).studioCardSurface)
            .environment(\.inheritedSubtitleItalic,
                ((try? BoardAppearance.decodeWeek(subtitleBoardAppearanceData)) ?? BoardAppearance())
                    .resolvedSubtitleItalic(list: lists.first
                    {
                        $0.cards.contains
                        {
                            $0.id == card.id
                        }
                    }?.appearance))
        }
    }
}


///
/// Applies an in-place Focus schedule edit to its current workspace record
///
/// @section    Purpose
///     Resolves identity and the current editing lock at save time, then merges only the chosen
///     date into live content. Ordinary List assignment retains the existing edit-history behavior
///
enum TodayFocusDateUpdate
{
    ///
    /// @fcn        TodayFocusDateUpdate.apply(_:isStart:to:)
    /// @brief      Merge a selected start or due value into the current Card
    /// @details    Rejects deleted, replaced, archived-list, and locked records. Unrelated content
    ///             and the other date remain current even when the editor began with an old
    ///             snapshot
    ///
    /// @param[in]     edited   Snapshot carrying the edited date and precision
    /// @param[in]     isStart  Whether the edited value is the start date rather than the due date
    /// @param[in,out] lists    Live active workspace lists receiving the accepted edit
    ///
    /// @return     (Bool) true when the current record accepts the schedule update
    ///
    static func apply(_ edited: KanbanCard, isStart: Bool, to lists: inout [KanbanList]) -> Bool
    {
        guard let owner = lists.firstIndex(where:
            {
                !$0.isArchived && $0.cards.contains
                {
                    $0.id == edited.id && $0.createdAt == edited.createdAt
                }
            }), let index = lists[owner].cards.firstIndex(where:
            {
                $0.id == edited.id
            })
        else
        {
            return false
        }

        var current = lists[owner].cards[index]         /* Current operation snapshot */

        guard !current.isEditingLocked else
        {
            return false
        }

        if isStart
        {
            current.startSchedule = edited.startSchedule.isSet ? edited.startSchedule : .init()
            current.planReminder = edited.planReminder
        }

        else
        {
            current.finishSchedule = edited.finishSchedule.isSet ? edited.finishSchedule : .init()
        }

        guard CardScheduleRules.isValid(current) else { return false }
        lists[owner].cards[index] = current

        return true
    }
}


///
/// Gives Focus items a compact visual identity and completion state
///
/// @section    Purpose
///     Uses picture previews or custom icons when configured, otherwise the item's standard type
///     symbol. A small completion badge preserves that identity when checked; the row supplies the
///     completion button separately from title navigation and trailing actions
///
private struct TodayFocusItemMark: View
{
    let card: KanbanCard                                                        /* Card under consideration */
    @ScaledMetric(relativeTo: .body) private var markSize: CGFloat = 18         /* Mark size                */


    ///
    /// @fcn        TodayFocusItemMark.body
    /// @brief      Render a compact picture, custom symbol, or default item-type symbol
    /// @details    Matches picture-mode List previews and honors custom icon colors. Completed
    ///             items retain their artwork with a check badge. The enclosing button owns the
    ///             accessible completion label and action
    ///
    /// @return     (some View) a consistently sized mark subordinate to the item title
    ///
    var body: some View         /* Today Focus Item Mark layout */
    {
        Group
        {
            if card.displayFormat == .picture, let attachment = card.coverAttachment
            {
                CardCoverPreview(attachment: attachment, height: markSize)
                .frame(width: markSize, height: markSize)
                .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            else if card.appearance?.customIcon != nil
            {
                ItemAppearanceMark(appearance: card.appearance, isCompleted: card.isTitleChecked)
            }
            else
            {
                Image(systemName: card.appearance?.icon?.rawValue
                    ?? (card.presentation == .note ? ItemDisplayFormat.note : .card).symbol)
                .font(.system(size: markSize - 3, weight: .regular))
                .foregroundStyle(card.appearance?.iconColor?.color ?? Color.secondary)
                .completedItemIcon(card.isTitleChecked)
            }
        }
        .frame(width: markSize, height: markSize)
        .overlay(alignment: .bottomTrailing)
        {
            if card.isTitleChecked
            {
                Image(systemName: "checkmark.circle.fill")
                .font(.system(size: markSize * 0.65, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, CompletionMark.sage)
                .background(Circle().fill(Color(.systemBackground)))
                .offset(x: 4, y: 4)
            }
        }
        .accessibilityHidden(true)
    }
}


///
/// Gives Today Focus item selection a brief warm visual response
///
/// @section    Purpose
///     Combines native press state with a short accepted-selection highlight so feedback is visible
///     before navigation. The owner cancels pending navigation when its rows disappear
///
private struct TodayFocusSelectionStyle: ButtonStyle
{
    let isSelected: Bool                                                        /* Selected state            */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference */


    ///
    /// @fcn        TodayFocusSelectionStyle.makeBody(configuration:)
    /// @brief      Glow behind the selected item’s text and symbol silhouettes
    /// @details    Retains the glow briefly after release until the owner opens the selected Card.
    ///             Alpha-based shadows follow the rendered glyphs, leaving row space transparent.
    ///             Reduce Motion uses an immediate gold glyph tint without an animated glow.
    ///             Decorative layers do not intercept touches or add accessibility elements
    ///
    /// @param[in]  configuration  Native button label and current pressed state
    ///
    /// @return     (some View) original item label with transient selection feedback
    ///
    func makeBody(configuration: Configuration) -> some View
    {
        let highlighted = configuration.isPressed || isSelected         /* Current-day highlight state */
        let gold        = Color(red: 0.90, green: 0.69, blue: 0.27)     /* Gold operation value        */

        configuration.label
            .compositingGroup()
            .shadow(color: gold.opacity(highlighted && !reduceMotion ? 0.4 : 0), radius: 2)
            .shadow(color: gold.opacity(highlighted && !reduceMotion ? 0.825 : 0), radius: 6)
            .overlay
            {
                if reduceMotion
                {
                    gold.opacity(highlighted ? 0.55 : 0)
                        .mask(configuration.label)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .animation(
                reduceMotion ? nil : .easeOut(duration: highlighted ? 0.08 : 0.4),
                value: highlighted
            )
    }
}


///
/// Today focus celebration
///
/// @section    Purpose
///     Recognize a user-confirmed final Focus completion and retain one celebration per local day
///
enum TodayFocusCelebration
{
    static let key = "Plenact.TodayFocus.CelebratedDay.v1"

    ///
    /// @fcn        TodayFocusCelebration.isEligible(before:after:changedID:date:now:calendar:)
    /// @brief      Recognize a final check-off without consuming the once-per-day celebration
    /// @details    Uses `before.filter`, `after.filter` and `calendar.isDate`
    ///
    /// @param[in]  before     Before ([KanbanCard])
    /// @param[in]  after      After ([KanbanCard])
    /// @param[in]  changedID  Changed ID (Int)
    /// @param[in]  date       Date used for the operation
    /// @param[in]  now        Reference time for comparisons
    /// @param[in]  calendar   Calendar used for local date calculations
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isEligible(before: [KanbanCard], after: [KanbanCard], changedID: Int,
                           date: Date, now: Date = .now, calendar: Calendar = .current) -> Bool
    {
        let previous = before.filter { !$0.isSectionDivider && !$0.isOutsideActivePlan }
        let current = after.filter { !$0.isSectionDivider && !$0.isOutsideActivePlan }
        return calendar.isDate(date, inSameDayAs: now) && !previous.isEmpty
            && Set(previous.map(\.id)) == Set(current.map(\.id))
            && previous.filter({ !$0.isTitleChecked }).map(\.id) == [changedID]
            && current.allSatisfy(\.isTitleChecked)
            && current.contains(where: { $0.id == changedID })
    }


    ///
    /// @fcn        TodayFocusCelebration.claim(before:after:changedID:date:now:calendar:defaults:)
    /// @brief      Celebrate only an accepted last-item completion in today's nonempty List
    /// @details    Requires `defaults.string(forKey: key) != day` before continuing
    ///
    /// @param[in]  before     List items before the user's completion action
    /// @param[in]  after      Canonical saved items after the action
    /// @param[in]  changedID  Identity the user checked
    /// @param[in]  date       Represented Focus date
    /// @param[in]  now        Current instant, injectable for local-day checks
    /// @param[in]  calendar   Calendar defining the user's local day
    /// @param[in]  defaults   Preferences retaining the last celebrated day
    ///
    /// @return     (Bool) True once per day after a genuine transition to all items completed
    ///
    static func claim(before: [KanbanCard], after: [KanbanCard], changedID: Int,
                      date: Date, now: Date = .now, calendar: Calendar = .current,
                      defaults: UserDefaults = .standard) -> Bool
    {
        guard isEligible(before: before, after: after, changedID: changedID,
                         date: date, now: now, calendar: calendar) else { return false }
        let day = PlanningDate.key(now, calendar: calendar)
        guard defaults.string(forKey: key) != day else { return false }
        defaults.set(day, forKey: key)
        return true
    }
}

///
/// Today focus celebration view
///
/// @section    Purpose
///     Offer a brief, quiet acknowledgement of completing Today's Focus without blocking the app
///
struct TodayFocusCelebrationView: View
{
    ///
    /// @fcn        TodayFocusCelebrationView.body
    /// @brief      Build the today focus celebration view interface
    /// @details    Includes “You made room for what mattered” and “Today’s Focus is complete” in
    ///             the rendered content
    ///
    /// @return     (some View) today focus celebration view content
    ///
    var body: some View
    {
        VStack(spacing: 12)
        {
            Image(systemName: "sparkles")
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(.teal)
                .accessibilityHidden(true)
            Text("You made room for what mattered")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Today’s Focus is complete")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: 340)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24).stroke(.teal.opacity(0.25), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.12), radius: 24, y: 8)
        .padding(24)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}


///
/// A final accepted check-off waits for both feedback surfaces to close before celebration
///
/// @section    Purpose
///     Wait for editing and undo interactions to finish before celebrating completion
///
struct DeferredFocusCelebration: Identifiable
{
    let id = UUID()
    let listID: Int
    let before: [KanbanCard]
    let changedID: Int
    let date: Date

    ///
    /// @fcn        DeferredFocusCelebration.claim(after:currentListID:noticeIsVisible:editorIsPresented:now:calendar:defaults:)
    /// @brief      Revalidate live completion and ownership before consuming the daily celebration
    /// @details    Requires `!noticeIsVisible, !editorIsPresented, currentListID == listID` before
    ///             continuing
    ///
    /// @param[in]  after              After ([KanbanCard])
    /// @param[in]  currentListID      Current list ID (Int?)
    /// @param[in]  noticeIsVisible    Notice is visible (Bool)
    /// @param[in]  editorIsPresented  Editor is presented (Bool)
    /// @param[in]  now                Reference time for comparisons
    /// @param[in]  calendar           Calendar used for local date calculations
    /// @param[in]  defaults           Preference store to read or update
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func claim(after: [KanbanCard], currentListID: Int?, noticeIsVisible: Bool,
               editorIsPresented: Bool, now: Date = .now, calendar: Calendar = .current,
               defaults: UserDefaults = .standard) -> Bool
    {
        guard !noticeIsVisible, !editorIsPresented, currentListID == listID else { return false }
        return TodayFocusCelebration.claim(before: before, after: after, changedID: changedID,
                                          date: date, now: now, calendar: calendar, defaults: defaults)
    }
}


///
/// Keep the row mounted so a revealed Delete action can slide closed before navigation.
///
/// @section    Purpose
///     Expose the delete action during a swipe in Today's Focus
///
struct SlidingFocusDeleteAction<ID: Equatable>: ViewModifier
{
    let cardID: ID
    @Binding var exposedID: ID?
    var enabled = true
    var actionIdentifier = "today.focus.swipeDelete"
    var onSwipe: () -> Void = {}
    var onReveal: () -> Void = {}
    let onDelete: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var actionWidth: CGFloat = 82

    ///
    /// @fcn        SlidingFocusDeleteAction.isOpen
    /// @brief      Check whether SlidingFocusDeleteAction is open
    /// @details    Evaluates `exposedID == cardID`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var isOpen: Bool { exposedID == cardID }

    ///
    /// @fcn        SlidingFocusDeleteAction.offset
    /// @brief      Resolve offset for SlidingFocusDeleteAction
    /// @details    Returns `min(0, max(-actionWidth, (isOpen ? -actionWidth : 0) + drag))`
    ///
    /// @return     (CGFloat) offset
    ///
    private var offset: CGFloat { min(0, max(-actionWidth, (isOpen ? -actionWidth : 0) + drag)) }

    ///
    /// @fcn        SlidingFocusDeleteAction.body(content:)
    /// @brief      Apply the sliding focus delete action modifier
    /// @details    Uses `sliding`
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) sliding focus delete action content
    ///
    func body(content: Content) -> some View
    {
        if enabled { sliding(content) } else { content }
    }


    ///
    /// @fcn        SlidingFocusDeleteAction.sliding(_:)
    /// @brief      Present sliding in SlidingFocusDeleteAction
    /// @details    Includes “Delete” in the rendered content
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) sliding view
    ///
    private func sliding(_ content: Content) -> some View {
        content
            .offset(x: offset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 18)
                    .updating($drag) { value, state, _ in
                        guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                        state = value.translation.width
                    }
                    .onChanged { value in
                        guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                        onSwipe()
                    }
                    .onEnded { value in
                        guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                        onSwipe()
                        let target = (isOpen ? -actionWidth : 0) + value.translation.width
                        let revealsDelete = target < -actionWidth * 0.35
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22))
                        { exposedID = revealsDelete ? cardID : nil }
                        if revealsDelete { onReveal() }
                    })
            .overlay(alignment: .trailing)
            {
                Button(role: .destructive)
                {
                    close()
                    onDelete()
                }
                label:
                {
                    Label("Delete", systemImage: "trash")
                        .font(.caption.weight(.semibold))
                        .frame(width: actionWidth, height: 44)
                        .foregroundStyle(.white)
                        .background(.red, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .offset(x: actionWidth + offset)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
                .accessibilityIdentifier(actionIdentifier)

            }
        .clipped()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: isOpen)
        .accessibilityAction(named: "Delete", onDelete)
        .onReceive(NotificationCenter.default.publisher(for: .listSwipeActionsShouldReset)) { event in
            if isOpen && !reduceMotion { (event.object as? SwipeResetRequest)?.needsRender = true }
            close()
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { close() } }
        .onDisappear { if isOpen { exposedID = nil } }
    }


    ///
    /// @fcn        SlidingFocusDeleteAction.close
    /// @brief      Close the swipe action
    /// @details    Requires `isOpen` before continuing
    ///
    /// @return     (Void) No return value
    ///
    private func close()
    {
        guard isOpen else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { exposedID = nil }
    }
}


///
/// A horizontal swipe's release must not activate an underlying row Button.
///
/// @section    Purpose
///     Prevent a finishing swipe from also opening the row
///
struct FocusSwipeTapGuard
{
    private var blockedUntil: ContinuousClock.Instant?

    ///
    /// @fcn        FocusSwipeTapGuard.recordSwipe(at:)
    /// @brief      Record swipe for FocusSwipeTapGuard
    /// @details    Uses `instant.advanced`
    ///
    /// @param[in]  instant  Instant (ContinuousClock.Instant)
    ///
    /// @return     (Void) No return value
    ///
    mutating func recordSwipe(at instant: ContinuousClock.Instant = .now)
    {
        blockedUntil = instant.advanced(by: .milliseconds(250))
    }


    ///
    /// @fcn        FocusSwipeTapGuard.allowsTap(at:)
    /// @brief      Check whether FocusSwipeTapGuard allows tap
    /// @details    Uses `blockedUntil.map`
    ///
    /// @param[in]  instant  Instant (ContinuousClock.Instant)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func allowsTap(at instant: ContinuousClock.Instant = .now) -> Bool
    {
        blockedUntil.map { instant >= $0 } ?? true
    }
}

///
/// Expected focus control
///
/// @section    Purpose
///     Show the expected window for an item in Today's Focus
///
private struct ExpectedFocusControl: View {
    let window: ExpectedWindow
    let card: KanbanCard
    let receive: () -> Void
    let open: () -> Void
    @State private var leftOpen = false

    ///
    /// @fcn        ExpectedFocusControl.body
    /// @brief      Build the expected focus control interface
    /// @details    Includes “Mark received”, “Open to reschedule” and “Leave open” in the rendered
    ///             content
    ///
    /// @return     (some View) expected focus control content
    ///
    var body: some View {
        TimelineView(.explicit([Date.now, window.start, window.finish].sorted())) { context in
            let phase = window.phase(at: context.date)
            if phase == .ended && !card.isTitleChecked && !leftOpen && !card.isEditingLocked {
                Menu {
                    Button("Mark received", systemImage: "checkmark.circle", action: receive)
                    Button("Open to reschedule", systemImage: "calendar", action: open)
                    Button("Leave open") { leftOpen = true }
                } label: {
                    Label("Did it arrive?", systemImage: "questionmark.circle")
                        .font(.caption).frame(minHeight: 44)
                }
                .accessibilityLabel("Did \(card.resolvedTodayFocusTitle) arrive?")
            } else {
                Button(action: open) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(phase == .open && !card.isTitleChecked ? "Window open" : "Expected")
                            .fontWeight(.medium)
                        Text(window.label(on: context.date)).monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.orange.opacity(phase == .open && !card.isTitleChecked ? 0.18 : 0.06),
                                in: RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain)
            }
        }
    }
}
