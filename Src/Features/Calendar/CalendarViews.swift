// --------------------------------------------------------------------------------------------------
// @file       CalendarViews.swift
// @brief      Calendar browsing and Week or Day selection
// @details    Derives visible date content and delegates canonical destination opening without
//             changing the active Week merely by browsing
//
// --------------------------------------------------------------------------------------------------
import CryptoKit
import SwiftUI
import UIKit


///
/// Browses planning dates and their stored content
///
/// @section    Purpose
///     Coordinates month selection, shared search, and Week routes through injected workspace
///     access
///
struct PlanningCalendarView: View
{
    var onLeaveForHome: () -> Void =    /* Leave for home callback */
    {
    }

    @Environment(\.planningCalendarAccess) private var access                           /* Checked calendar operations    */
    @Environment(\.dismiss) private var dismiss                                         /* Close the current presentation */
    @ScaledMetric(relativeTo: .subheadline) private var todayDateFontSize: CGFloat =    /* Today date font size           */
        17
    @State private var month                                                       =    /* Calendar month component       */
        Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var selectedDate                                                =    /* Selected date                  */
        Calendar.current.startOfDay(for: .now)
    @State private var showsSearch = false                                              /* Search visibility              */

    @State private var route: PlanningWeekRoute?        /* Requested navigation destination */


    ///
    /// @fcn        PlanningCalendarView.init
    /// @brief      Initialize calendar navigation around a requested date
    /// @details    Seeds the displayed month and selected local day using Calendar.current and retains the callback
    ///             used when leaving for home
    ///
    /// @param[in]  initialDate     Date initially selected when the view opens
    /// @param[in]  onLeaveForHome  Callback used after navigation leaves the calendar for home
    ///
    /// @return     (PlanningCalendarView) initialized instance
    ///
    init(
        initialDate:    Date = .now,
        onLeaveForHome: @escaping () -> Void =
        {
        })
    {
        self.onLeaveForHome = onLeaveForHome
        _month = State(initialValue: Calendar.current.dateInterval(of: .month, for: initialDate)?.start ?? initialDate)
        _selectedDate = State(initialValue: Calendar.current.startOfDay(for: initialDate))
    }

    private var displayCalendar: Calendar       /* Display calendar */
    {
        access?.document.calendar ?? .current
    }

    private var rows: [[Date]]          /* Rows used by this layout */
    {
        let calendar = displayCalendar          /* Date calculation calendar */

        guard let first = calendar.dateInterval(of: .month, for: month)?.start,
        let start = calendar.dateInterval(of: .weekOfYear, for: first)?.start,
        let count = calendar.range(of: .day, in: .month, for: month)?.count
        else
        {
            return []
        }

        let leading  =                                                          /* Leading layout position */
            calendar.dateComponents([.day], from: start, to: first).day ?? 0
        let rowCount = (leading + count + 6) / 7                                /* Row count               */

        return (0 ..< rowCount).map
        {
            row in
            (0 ..< 7).compactMap
            {
                calendar.date(byAdding: .day, value: row * 7 + $0, to: start)
            }
        }
    }

    private var symbols: [String]       /* Available SF Symbols */
    {
        let calendar = displayCalendar                                  /* Date calculation calendar */
        let values   = calendar.veryShortStandaloneWeekdaySymbols       /* Values being processed    */

        return (0 ..< 7).map
        {
            values[(calendar.firstWeekday - 1 + $0) % 7]
        }
    }


    ///
    /// @fcn        PlanningCalendarView.week
    /// @brief      Resolve a retained week or an unsaved empty preview
    /// @details    Uses the shared calendar document when available and otherwise constructs a week with the display
    ///             calendar without saving it
    ///
    /// @param[in]  date  Represented date for the operation
    ///
    /// @return     (DatedPlanningWeek) retained week or a newly constructed unsaved empty week
    ///
    private func week(on date: Date) -> DatedPlanningWeek
    {
        access?.document.week(for: date) ?? DatedPlanningWeek.make(for: date, calendar: displayCalendar)
    }


    ///
    /// @fcn        PlanningCalendarView.items
    /// @brief      Look up searchable content for a calendar date
    /// @details    Uses the shared calendar-content selector and returns an empty result when calendar access is
    ///             unavailable
    ///
    /// @param[in]  date  Represented date for the operation
    ///
    /// @return     ([PlanningSearchResult]) searchable items represented on the requested day, or an empty array
    ///             without access
    ///
    private func items(on date: Date) -> [PlanningSearchResult]
    {
        guard let access else
        {
            return []
        }

        return PlanningCalendarContent.items(on: date, document: access.document, sources: access.searchableItems)
    }


    ///
    /// @fcn        PlanningCalendarView.open
    /// @brief      Navigate to the selected calendar search result
    /// @details    Routes retained-week content within the calendar; library content opens through its owner callback
    ///             before leaving the calendar presentation
    ///
    /// @param[in]  result  Resolved search or Activity match to render or open
    ///
    /// @return     (Void) no return value
    ///
    private func open(_ result: PlanningSearchResult)
    {
        if let key = result.weekKey, let savedWeek = access?.document.weeks.first(where:
            {
                $0.startKey == key
            })
        {
            route = PlanningWeekRoute(week: savedWeek, dayID: result.listID, cardID: result.card.id)
        }
        else
        {
            access?.openLibraryCard(
                PersonalSavedCardTarget(
                    collectionID: result.collectionID, listID: result.listID, cardID: result.card.id))
            dismiss()
            onLeaveForHome()
        }
    }

    var body: some View         /* Planning Calendar layout */
    {
        NavigationStack
        {
            ScrollView
            {
                VStack(alignment: .leading, spacing: 20)
                {
                    monthGrid.dynamicTypeSize(.large)           // Seven columns stay legible; full dates are announced by VoiceOver
                    daySummary
                }
                .padding(16)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background
            {
                Color(.systemGroupedBackground)
                StudioWorkspaceBackground(destination: .calendar)
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0)
            {
                calendarHeader
            }
            .modifier(LowerCornerBackShortcut(action:
                    {
                        dismiss()
                    }))
            .modifier(
                PlanningSharedSearchPresentation(
                    isPresented: $showsSearch,
                    onLeaveForHome:
                    {
                        dismiss();
                        onLeaveForHome()
                    })
            )
            .fullScreenCover(item: $route)
            {
                route in
                PlanningCalendarWeekView(
                    week: route.week, initialDayID: route.dayID, initialCardID: route.cardID,
                    onLeaveForHome:
                    {
                        self.route = nil;

                        dismiss();
                        onLeaveForHome()
                    })
            }
        }
    }

    private var calendarHeader: some View       /* Calendar header */
    {
        HStack(spacing: 0)
        {
            Button
            {
                dismiss()
            }
            label:
            {
                WorkspaceHeaderIcon(systemName: "chevron.left")
            }
            .accessibilityLabel("Close Calendar")
            VStack(alignment: .leading, spacing: 4)
            {
                Text("Calendar")
                .font(.largeTitle.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Text("Plans across time")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button
            {
                showsSearch = true
            }
            label:
            {
                WorkspaceHeaderIcon(systemName: "magnifyingglass")
            }
            .accessibilityLabel("Search Plenact")
            Button
            {
                access?.openCurrentWeek();
                dismiss();
                onLeaveForHome()
            }
            label:
            {
                WorkspaceHeaderIcon(systemName: "rectangle.split.3x1")
            }
            .accessibilityLabel("Open This Week")
            Button
            {
                access?.openToday();
                dismiss();
                onLeaveForHome()
            }
            label:
            {
                WorkspaceHeaderIcon(systemName: "sun.max")
            }
            .accessibilityLabel("Open Today")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
        .background
        {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.18, blue: 0.25), Color(red: 0.22, green: 0.34, blue: 0.38)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea(edges: .top)
        }
    }


    private var monthGrid: some View    /* Month grid */
    {
        VStack(spacing: 10)
        {
            HStack
            {
                Button
                {
                    moveMonth(-1)
                }
                label:
                {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Previous month")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button
                {
                    moveMonth(1)
                }
                label:
                {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Next month")
            }

            HStack(spacing: 2)
            {
                Color.clear.frame(width: 44, height: 24)
                ForEach(Array(symbols.enumerated()), id: \.offset)
                {
                    _, symbol in
                    Text(symbol).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }

            ForEach(rows.indices, id: \.self)
            {
                index in

                let dates   = rows[index]               /* Dates used by this operation */
                let rowWeek = dates.first.map           /* Row week                     */
                {
                    week(on: $0)
                }

                let isCurrent =                                                 /* Current state */
                    rowWeek?.startKey == access?.document.currentWeekKey

                HStack(spacing: 2)
                {
                    if let rowWeek
                    {
                        Button
                        {
                            route = PlanningWeekRoute(week: rowWeek)
                        }
                        label:
                        {
                            Image(
                                systemName: rowWeek.hasContent || isCurrent
                                ? "rectangle.split.3x1.fill" : "rectangle.split.3x1"
                            )
                            .transformEffect(
                                CGAffineTransform(
                                    a: 1, b: 0,
                                    c: rowWeek.hasContent || isCurrent ? 0 : -0.22, d: 1, tx: 0, ty: 0)
                            )
                            .foregroundStyle(
                                isCurrent
                                ? Color.accentColor
                                : (rowWeek.hasContent
                                    ? Color(red: 0.45, green: 0.72, blue: 0.95)
                                    : Color.secondary.opacity(0.4))
                            )
                            .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(
                            """
                            Open \(isCurrent ? "this week" : rowWeek.rangeTitle)\(
                                rowWeek.hasContent ? ", saved content" : ", empty week"
                            )
                            """
                        )
                    }

                    ForEach(dates, id: \.self)
                    {
                        date in
                        dayButton(date)
                    }
                }
                .background(
                    isCurrent ? Color.accentColor.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 10))
            }

            HStack(spacing: 5)
            {
                Circle().fill(Color.accentColor).frame(width: 5, height: 5)
                Text("Items planned or scheduled · highlighted row is this week")
                .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }


    ///
    /// @fcn        PlanningCalendarView.dayButton
    /// @brief      Build a selectable calendar day cell
    /// @details    Shows the day number, today styling, selection state, and an item-presence dot based on the day's
    ///             searchable content
    ///
    /// @param[in]  date  Represented date for the operation
    ///
    /// @return     (some View) a selectable calendar day cell
    ///
    private func dayButton(_ date: Date) -> some View
    {
        let selected =                                                  /* Current selection */
            Calendar.current.isDate(date, inSameDayAs: selectedDate)
        let count    = items(on: date).count                            /* Number of entries */

        return Button
        {
            selectedDate = date
        }
        label:
        {
            VStack(spacing: 4)
            {
                Text(date.formatted(.dateTime.day()))
                .font(
                    displayCalendar.isDateInToday(date)
                    ? .system(size: todayDateFontSize, weight: .bold).italic()
                    : .subheadline
                )
                .foregroundStyle(selected ? Color.white : Color.primary)
                Circle().fill(count > 0 ? (selected ? Color.white : Color.accentColor) : .clear).frame(
                    width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 9))
            .opacity(Calendar.current.isDate(date, equalTo: month, toGranularity: .month) ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(count) items")
    }

    private var daySummary: some View           /* Day summary */
    {
        VStack(alignment: .leading, spacing: 14)
        {
            HStack
            {
                Text(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).font(.headline)
                Spacer()
                Button
                {
                    var target = week(on: selectedDate)                 /* Target under consideration  */
                    let listID = target.prepareDay(selectedDate)        /* Owner-local List identifier */

                    route = PlanningWeekRoute(week: target, dayID: listID)
                }
                label:
                {
                    Image(systemName: "arrow.up.right.square").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Open this day's list")
            }

            let selectedItems = items(on: selectedDate)         /* Selected items */

            if selectedItems.isEmpty
            {
                Text("Nothing planned yet. Open this day to add your first item").foregroundStyle(.secondary)
            }

            ForEach(selectedItems)
            {
                result in
                Button
                {
                    open(result)
                }
                label:
                {
                    PlanningCalendarResultRow(result: result)
                }
                .buttonStyle(.plain)
                if result.id != selectedItems.last?.id
                {
                    Divider()
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }


    ///
    /// @fcn        PlanningCalendarView.moveMonth
    /// @brief      Advance the displayed calendar month
    /// @details    Adds the requested month offset and leaves the current month unchanged if calendar arithmetic
    ///             fails
    ///
    /// @param[in]  amount  Signed calendar-month offset
    ///
    /// @return     (Void) no return value
    ///
    private func moveMonth(_ amount: Int)
    {
        if let next = Calendar.current.date(byAdding: .month, value: amount, to: month)
        {
            month = next
        }
    }
}


///
/// Renders a workspace search match with its source context
///
/// @section    Purpose
///     Shows Card or Note identity, completion state, and owner/List labels without mutating the
///     source item
///
struct PlanningCalendarResultRow: View
{
    let result: PlanningSearchResult    /* Result being assembled */

    var body:   some View       /* Planning Calendar Result layout */
    {
        HStack(alignment: .top, spacing: 12)
        {
            Image(
                systemName: result.card.displayFormat == .card
                ? (result.card.isTitleChecked ? "checkmark.square.fill" : "square") : "doc.text"
            )
            .foregroundStyle(result.card.isTitleChecked ? Color.green : Color.secondary)
            VStack(alignment: .leading, spacing: 4)
            {
                if result.card.closedWithoutCompletion { Text(result.card.outcome.title).font(.caption).foregroundStyle(.secondary) }
                Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .body, color: .primary)
                Text("\(result.collectionTitle) · \(result.listTitle)").font(.caption).foregroundStyle(.secondary)
            }

            Spacer()
            Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}


///
/// Selects the Week currently being browsed
///
/// @section    Purpose
///     Changes the displayed Board without silently replacing Today's active calendar Week
///
/// Existing callers retain their destination-resolution and checked navigation callbacks.
struct PlanningWeekSelector: View
{
    let document: PlanningCalendarDocument
    let sources: [PlanningSearchResult]
    let opensDay: Bool
    let onSelect: (DatedPlanningWeek, Date) -> Void
    let initialDate: Date
    @Environment(\.dismiss) private var dismiss

    init(initialDate: Date, document: PlanningCalendarDocument, selectedWeekKey: String,
         sources: [PlanningSearchResult] = [], opensDay: Bool = false,
         onSelect: @escaping (DatedPlanningWeek, Date) -> Void)
    {
        self.document = document
        self.sources = sources
        self.opensDay = opensDay
        self.onSelect = onSelect
        if !opensDay, PlanningDate.weekKey(initialDate, calendar: document.calendar) != selectedWeekKey,
           let selectedWeek = PlanningDate.date(selectedWeekKey, calendar: document.calendar)
        {
            self.initialDate = selectedWeek
        }
        else { self.initialDate = initialDate }
    }

    var body: some View
    {
        PlenactNavigationCalendar(initialDate: initialDate, calendar: document.calendar,
                                 opensWeek: !opensDay, itemCount: { date in
            PlanningCalendarContent.items(on: date, document: document, sources: sources).count
        }) { date in
            let week = document.week(for: date) ?? DatedPlanningWeek.make(for: date, calendar: document.calendar)
            onSelect(week, date)
            dismiss()
        }
    }

    static func choices(document: PlanningCalendarDocument, referenceDate: Date) -> [DatedPlanningWeek]
    {
        var choices =                                           /* Available user selections */
            Dictionary(uniqueKeysWithValues: document.weeks.map
            {
                ($0.startKey, $0)
            })

        for offset in -8 ... 8
        {
            guard let date = document.calendar.date(byAdding: .weekOfYear, value: offset, to: referenceDate) else
            {
                continue
            }

            let key =                                                   /* Local Week boundary key */
                PlanningDate.weekKey(date, calendar: document.calendar)

            if choices[key] == nil
            {
                choices[key] = DatedPlanningWeek.make(for: date, calendar: document.calendar)
            }
        }

        return choices.values.sorted
        {
            $0.startKey < $1.startKey
        }
    }


    ///
    /// @fcn        PlanningWeekSelector.monthDays
    /// @brief      Create a six-week calendar selection grid
    /// @details    Begins at the calendar week containing the month's first day and returns up to forty-two dates;
    ///             unavailable boundaries yield an empty grid
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     ([Date]) six-week grid dates starting at the week containing the month's first day
    ///
    static func monthDays(_ date: Date, calendar: Calendar) -> [Date]
    {
        guard let first = calendar.dateInterval(of: .month, for: date)?.start,
        let gridStart = calendar.dateInterval(of: .weekOfYear, for: first)?.start
        else
        {
            return []
        }

        return (0 ..< 42).compactMap
        {
            calendar.date(byAdding: .day, value: $0, to: gridStart)
        }
    }

}

/// A day-navigation adapter; all navigation entry points now confirm with a day tap.
struct PlanningDaySelector: View
{
    let initialDate: Date
    let onSelect: (Date) -> Void
    @Environment(\.calendar) private var calendar
    @Environment(\.dismiss) private var dismiss

    init(initialDate: Date, selectsImmediately: Bool = true, onSelect: @escaping (Date) -> Void)
    {
        self.initialDate = initialDate
        self.onSelect = onSelect
    }

    var body: some View
    {
        PlenactNavigationCalendar(initialDate: initialDate, calendar: calendar) { date in
            onSelect(date)
            dismiss()
        }
    }
}

/// Shared navigation state. Month browsing never confirms a choice or mutates a workspace.
struct PlenactCalendarNavigationState
{
    let calendar: Calendar
    private(set) var visibleMonth: Date
    let initialDate: Date
    private(set) var hasSelected = false

    init(initialDate: Date, calendar: Calendar)
    {
        self.calendar = calendar
        self.initialDate = calendar.startOfDay(for: initialDate)
        visibleMonth = calendar.dateInterval(of: .month, for: initialDate)?.start ?? initialDate
    }

    mutating func moveMonth(by amount: Int)
    {
        guard let first = calendar.dateInterval(of: .month, for: visibleMonth)?.start,
              let next = calendar.date(byAdding: .month, value: amount, to: first) else { return }
        visibleMonth = next
    }

    mutating func showToday(_ today: Date)
    {
        visibleMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
    }

    /// Accept even the initially highlighted day, once per presentation.
    mutating func select(_ date: Date) -> Date?
    {
        guard !hasSelected else { return nil }
        hasSelected = true
        return calendar.startOfDay(for: date)
    }
}

/// One paper-and-teal calendar presentation for opening a Day or its containing Week.
/// Selection is local until a deliberate day tap; dismissing or browsing performs no action.
/// Shared sheet framing; calendar taps navigate once without creating or modifying saved content.
struct PlenactNavigationCalendar: View
{
    let calendar: Calendar
    let opensWeek: Bool
    let itemCount: ((Date) -> Int)?
    let onSelect: (Date) -> Void
    @State private var selection: PlenactCalendarNavigationState
    @Environment(\.colorScheme) private var colorScheme

    init(initialDate: Date, calendar: Calendar, opensWeek: Bool = false,
         itemCount: ((Date) -> Int)? = nil, onSelect: @escaping (Date) -> Void)
    {
        self.calendar = calendar
        self.opensWeek = opensWeek
        self.itemCount = itemCount
        self.onSelect = onSelect
        _selection = State(initialValue: PlenactCalendarNavigationState(initialDate: initialDate, calendar: calendar))
    }

    var body: some View
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 22)
            {
                PlenactCalendarHeading(title: opensWeek ? "Choose a week" : "Choose a day",
                    subtitle: opensWeek ? "A little room to see what’s ahead" : "Make room for the day you have in mind")
                PlenactCalendarMonthView(selectedDate: selection.initialDate, calendar: calendar,
                    opensWeek: opensWeek, itemCount: itemCount) { date in
                        guard let chosen = selection.select(date) else { return }
                        onSelect(chosen)
                    }
                    .disabled(selection.hasSelected)
                Text(opensWeek ? "Tap a date to open its week" : "Tap a date to open its day")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, 16).padding(.top, 30).padding(.bottom, 24)
        }
        .background(PlenactCalendarPalette.paper(colorScheme).ignoresSafeArea())
        .presentationBackground(PlenactCalendarPalette.paper(colorScheme))
        .presentationDetents([.height(720), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .accessibilityIdentifier("planning.navigationCalendar")
    }
}

/// Shared paper and ink choices for navigation and scheduling in light/dark appearance.
enum PlenactCalendarPalette
{
    static func paper(_ scheme: ColorScheme) -> Color
    {
        scheme == .dark ? Color(red: 0.12, green: 0.15, blue: 0.15)
            : Color(red: 0.975, green: 0.958, blue: 0.925)
    }
    static func teal(_ scheme: ColorScheme) -> Color
    {
        scheme == .dark ? Color(red: 0.40, green: 0.83, blue: 0.78)
            : Color(red: 0.04, green: 0.39, blue: 0.39)
    }
}

struct PlenactCalendarHeading: View
{
    let title: String
    let subtitle: String
    var systemImage = "calendar"
    @Environment(\.colorScheme) private var colorScheme
    var body: some View
    {
        HStack(alignment: .top, spacing: 12)
        {
            Image(systemName: systemImage)
                .font(.title2).foregroundStyle(PlenactCalendarPalette.teal(colorScheme))
                .frame(width: 48, height: 48)
                .background(PlenactCalendarPalette.teal(colorScheme).opacity(0.10),
                            in: RoundedRectangle(cornerRadius: 15))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5)
            {
                Text(title).font(.system(.title2, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

/// Reusable month grid. Browsing is independent of the caller’s navigation or draft selection.
struct PlenactCalendarMonthView: View
{
    let selectionHint: String?
    let selectedDate: Date
    let calendar: Calendar
    let opensWeek: Bool
    let itemCount: ((Date) -> Int)?
    let onSelect: (Date) -> Void
    @State private var navigation: PlenactCalendarNavigationState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(selectedDate: Date, calendar: Calendar, opensWeek: Bool = false, selectionHint: String? = nil,
         itemCount: ((Date) -> Int)? = nil, onSelect: @escaping (Date) -> Void)
    {
        self.selectionHint = selectionHint
        self.selectedDate = selectedDate
        self.calendar = calendar
        self.opensWeek = opensWeek
        self.itemCount = itemCount
        self.onSelect = onSelect
        _navigation = State(initialValue: PlenactCalendarNavigationState(initialDate: selectedDate,
                                                                        calendar: calendar))
    }

    private var teal: Color { PlenactCalendarPalette.teal(colorScheme) }
    private var todayColor: Color
    {
        colorScheme == .dark ? Color(red: 0.95, green: 0.73, blue: 0.36)
            : Color(red: 0.62, green: 0.37, blue: 0.08)
    }
    private var days: [Date]
    {
        PlanningWeekSelector.monthDays(navigation.visibleMonth, calendar: calendar)
    }
    private var weekdays: [String]
    {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }
    private func formatted(_ date: Date, includeDay: Bool) -> String
    {
        var style = includeDay ? Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day().year()
            : Date.FormatStyle.dateTime.month(.wide).year()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = calendar.locale ?? .current
        return date.formatted(style)
    }

    private func changeMonth(_ amount: Int)
    {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16))
        {
            navigation.moveMonth(by: amount)
        }
    }

    var body: some View
    {
                VStack(spacing: 16)
                {
                    HStack(spacing: 4)
                    {
                        Button { changeMonth(-1) } label:
                        {
                            Image(systemName: "chevron.left").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Previous month")
                        .accessibilityIdentifier("planning.calendar.previousMonth")
                        Text(formatted(navigation.visibleMonth, includeDay: false))
                            .font(.headline).frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                        Button { changeMonth(1) } label:
                        {
                            Image(systemName: "chevron.right").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Next month")
                        .accessibilityIdentifier("planning.calendar.nextMonth")
                    }
                    .foregroundStyle(teal)
                    HStack(spacing: 0)
                    {
                        ForEach(Array(weekdays.enumerated()), id: \.offset)
                        { _, symbol in
                            Text(symbol.uppercased()).font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                        }
                    }
                    .accessibilityHidden(true)
                    VStack(spacing: 4)
                    {
                        ForEach(0..<6) { row in
                            HStack(spacing: 0)
                            {
                                ForEach(Array(days.dropFirst(row * 7).prefix(7)), id: \.self)
                                { date in dayButton(date) }
                            }
                            .background(weekIsSelected(row) ? teal.opacity(0.09) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    HStack(spacing: 6)
                    {
                        Circle().strokeBorder(todayColor, lineWidth: 1.5).frame(width: 10, height: 10)
                        Text("Today").font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Button("This month")
                        {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16))
                            { navigation.showToday(.now) }
                        }
                        .font(.subheadline.weight(.medium)).foregroundStyle(teal)
                        .frame(minHeight: 44)
                        .accessibilityLabel("Show the current month")
                        .accessibilityHint("Browses to the current month without changing the selection")
                        .accessibilityIdentifier("planning.calendar.thisMonth")
                    }
                    if itemCount != nil
                    {
                        HStack(spacing: 6)
                        {
                            Circle().fill(teal).frame(width: 5, height: 5)
                            Text("Items planned or scheduled").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground).opacity(colorScheme == .dark ? 0.6 : 0.78),
                            in: RoundedRectangle(cornerRadius: 24))
        .buttonStyle(.plain)
    }

    private func weekIsSelected(_ row: Int) -> Bool
    {
        guard opensWeek, let date = days.dropFirst(row * 7).first else { return false }
        return PlanningDate.weekKey(date, calendar: calendar)
            == PlanningDate.weekKey(selectedDate, calendar: calendar)
    }

    private func dayButton(_ date: Date) -> some View
    {
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let today = calendar.isDateInToday(date)
        let inMonth = calendar.isDate(date, equalTo: navigation.visibleMonth, toGranularity: .month)
        let count = itemCount?(date)
        return Button
        {
            onSelect(calendar.startOfDay(for: date))
        }
        label:
        {
            VStack(spacing: 3)
            {
                Text(String(calendar.component(.day, from: date)))
                    .font(.body.weight(selected ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.65)
                Circle().fill((count ?? 0) > 0 ? (selected ? Color(.systemBackground) : teal) : Color.clear)
                    .frame(width: 4, height: 4).accessibilityHidden(true)
            }
            .foregroundStyle(selected ? Color(.systemBackground) : (inMonth ? Color.primary : Color.secondary))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(selected ? teal : Color.clear, in: RoundedRectangle(cornerRadius: 12))
            .overlay
            {
                if today
                {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(todayColor, lineWidth: 1.5)
                        .padding(2)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(formatted(date, includeDay: true))
        .accessibilityValue((today ? "Today. " : "") + (count.map { "\($0) items" } ?? ""))
        .accessibilityHint(selectionHint ?? (opensWeek ? "Open the week containing this day" : "Open this day"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("planning.calendar.day." + PlanningDate.key(date, calendar: calendar))
    }
}


/// A date field that keeps browsing local until the user explicitly confirms a destination.
struct PlenactCalendarDateField: View
{
    let title: String
    @Binding var selection: Date
    var opensWeek = false
    @Environment(\.calendar) private var calendar
    @State private var showsCalendar = false

    private var formattedSelection: String
    {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().year()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = calendar.locale ?? .current
        return selection.formatted(style)
    }

    var body: some View
    {
        Button { showsCalendar = true } label:
        {
            HStack
            {
                Text(title).foregroundStyle(.primary)
                Spacer()
                Text(formattedSelection)
                    .foregroundStyle(.secondary)
                Image(systemName: "calendar").foregroundStyle(.tint)
            }
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityHint("Choose a date, then confirm to use it")
        .sheet(isPresented: $showsCalendar)
        {
            PlenactCalendarDestinationSheet(title: title, initialDate: selection, opensWeek: opensWeek)
            { selection = $0 }
        }
    }
}

/// Destination draft has no owner mutation until the explicit confirmation callback.
struct PlenactCalendarDestinationSheet: View
{
    let title: String
    let opensWeek: Bool
    let onConfirm: (Date) -> Void
    @State private var date: Date
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    init(title: String, initialDate: Date, opensWeek: Bool = false,
         onConfirm: @escaping (Date) -> Void)
    {
        self.title = title
        self.opensWeek = opensWeek
        self.onConfirm = onConfirm
        _date = State(initialValue: initialDate)
    }

    var body: some View
    {
        NavigationStack
        {
            PlenactCalendarSelectionPanel(title: title, selection: $date, opensWeek: opensWeek)
                .navigationTitle("Choose a date").navigationBarTitleDisplayMode(.inline)
                .toolbar
                {
                    ToolbarItem(placement: .cancellationAction)
                    { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction)
                    { Button(opensWeek ? "Use week" : "Use date") { onConfirm(date); dismiss() } }
                }
        }
        .tint(PlenactCalendarPalette.teal(colorScheme))
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
    }
}

/// Shared destination calendar body; caller retains Move/Choose and its checked write behavior.
struct PlenactCalendarSelectionPanel: View
{
    let title: String
    @Binding var selection: Date
    var opensWeek = false
    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme

    var body: some View
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 22)
            {
                PlenactCalendarHeading(title: title,
                    subtitle: "Choose a date, then confirm when you’re ready")
                PlenactCalendarMonthView(selectedDate: selection, calendar: calendar,
                    opensWeek: opensWeek, selectionHint: "Select this date; confirmation applies your choice")
                { selection = calendar.startOfDay(for: $0) }
            }
            .padding(16).padding(.top, 14)
        }
        .background(PlenactCalendarPalette.paper(colorScheme).ignoresSafeArea())
        .tint(PlenactCalendarPalette.teal(colorScheme))
        .toolbarBackground(PlenactCalendarPalette.paper(colorScheme), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .presentationBackground(PlenactCalendarPalette.paper(colorScheme))
        .accessibilityIdentifier("planning.destinationCalendar")
    }
}
