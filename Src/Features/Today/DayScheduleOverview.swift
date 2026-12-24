// -------------------------------------------------------------------------------------------------
// @file       DayScheduleOverview.swift
// @brief      Read-only planned-time and Day schedule summaries
// @details    Derives task duration and completion categories without treating planned task-hours
//             as tracked elapsed time
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Determines whether a dated List receives Today's highlight
///
/// @section    Purpose
///     Uses calendar-day comparison and excludes Lists without an assigned date
///
enum WeekDayHighlight
{
    ///
    /// @fcn        WeekDayHighlight.isToday(_:now:calendar:)
    /// @brief      Determine whether an assigned list date is today
    /// @details    Uses the supplied calendar's day comparison; an unassigned date never receives
    ///             the highlight
    ///
    /// @param[in]  assignedDate  Calendar date assigned to the list, or nil for an undated list
    /// @param[in]  now           Reference time used instead of an implicit clock read
    /// @param[in]  calendar      Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Bool) true if the assigned date falls on the same local day as the reference
    ///             time
    ///
    static func isToday(_ assignedDate: Date?, now: Date, calendar: Calendar) -> Bool
    {
        guard let assignedDate else
        {
            return false
        }

        return calendar.isDate(assignedDate, inSameDayAs: now)
    }


    static let gold = Color(red: 0.72, green: 0.49, blue: 0.12)         /* Gold operation value */
}


///
/// Day review language
///
/// @section    Purpose
///     Calendar-day language keeps the passage of time separate from task completion
///
struct DayReviewLanguage
{
    let day: Date
    let now: Date
    let calendar: Calendar

    ///
    /// @fcn        DayReviewLanguage.isPast
    /// @brief      Check whether DayReviewLanguage is past
    /// @details    Evaluates `calendar.startOfDay(for: day) < calendar.startOfDay(for: now)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isPast: Bool { calendar.startOfDay(for: day) < calendar.startOfDay(for: now) }

    ///
    /// @fcn        DayReviewLanguage.isToday
    /// @brief      Check whether DayReviewLanguage is today
    /// @details    Evaluates `calendar.isDate(day, inSameDayAs: now)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isToday: Bool { calendar.isDate(day, inSameDayAs: now) }

    ///
    /// @fcn        DayReviewLanguage.weekday
    /// @brief      Resolve weekday for DayReviewLanguage
    /// @details    Uses `formatter.string`
    ///
    /// @return     (String) weekday
    ///
    var weekday: String
    {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = .autoupdatingCurrent
        formatter.dateFormat = "EEEE"
        return formatter.string(from: day)
    }

    ///
    /// @fcn        DayReviewLanguage.heading
    /// @brief      Resolve heading for DayReviewLanguage
    /// @details    Selects a retrospective, current or prospective heading based on the displayed
    ///             day
    ///
    /// @return     (String) heading
    ///
    var heading: String
    {
        isPast ? "\(weekday) at a glance"
            : (isToday ? "The day you’re shaping" : "Your day at a glance")
    }

    ///
    /// @fcn        DayReviewLanguage.planTitle
    /// @brief      Resolve plan title for DayReviewLanguage
    /// @details    Uses the weekday in past plans and a dedicated title for today
    ///
    /// @return     (String) plan title
    ///
    var planTitle: String
    {
        isPast ? "View \(weekday)’s plan" : (isToday ? "Open today’s plan" : "Open day’s plan")
    }

    ///
    /// @fcn        DayReviewLanguage.completion(completed:total:)
    /// @brief      Describe task counts using past-day or current-day language without changing
    ///             completion state
    /// @details    Uses past tense when reporting totals for a previous day
    ///
    /// @param[in]  completed  Current completion state or completed-task count
    /// @param[in]  total      Total number of tasks
    ///
    /// @return     (String) Completion-count text appropriate to the represented day
    ///
    func completion(completed: Int, total: Int) -> String
    {
        isPast ? "Completed \(completed) of \(total) tasks"
            : "\(completed) of \(total) tasks complete"
    }
}


///
/// Presents a read-only Day schedule overview
///
/// @section    Purpose
///     Summarizes planned time above scrollable content without replacing restored Day position or
///     first-task navigation
///
struct DayScheduleOverview: View
{
    let cards:    [KanbanCard]                                          /* Card records under consideration */
    let labels:   LabelLibrary                                          /* Available label definitions      */
    let day:      Date                                                  /* Day under consideration          */
    var calendar: Calendar                               = .current     /* Date calculation calendar        */
    var onDismissSummary: (() -> Void)? = nil
    @State private var showsDetails                      = false        /* Details visibility               */
    let onOpenPlan: () -> Void
    @AppStorage(DailyPlanStore.key) private var planData = Data()       /* Plan data                        */

    ///
    /// @fcn        DayScheduleOverview.summary
    /// @brief      Resolve summary for DayScheduleOverview
    /// @details    Returns `DayTimeDistribution(cards: cards, labels: labels, day: day, calendar:
    ///             calendar)`
    ///
    /// @return     (DayTimeDistribution) summary
    ///
    private var summary: DayTimeDistribution    /* Aggregate operation results */
    {
        DayTimeDistribution(cards: cards, labels: labels, day: day, calendar: calendar)
    }

    ///
    /// @fcn        DayScheduleOverview.intention
    /// @brief      Resolve intention for DayScheduleOverview
    /// @details    Uses `DailyPlanStore.load` and `PlanningDate.key`
    ///
    /// @return     (String) intention
    ///
    private var intention: String       /* Saved daily intention */
    {
        ((try? DailyPlanStore.load().plans[PlanningDate.key(day, calendar: calendar)]?.intention) ??
            ""
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    ///
    /// @fcn        DayScheduleOverview.body
    /// @brief      Build the day schedule overview interface
    /// @details    Includes “Looking back”, “Planned time by tag, ” and “Outer ring · planned time
    ///             completed” in the rendered content
    ///
    /// @return     (some View) day schedule overview content
    ///
    var body: some View         /* Day Schedule Overview layout */
    {
        // Capture live content outside the clock; only the day context advances with time
        let data = summary
        let savedIntention = intention
        TimelineView(.everyMinute)
        {
            context in
            let language = DayReviewLanguage(day: day, now: context.date, calendar: calendar)
            VStack(alignment: .leading, spacing: 12)
            {
                if language.isPast
                {
                    Label("Looking back", systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                Text(language.heading)
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if language.isPast
                {
                    Text(day, style: .date).font(.caption).foregroundStyle(.secondary)
                }
                if !savedIntention.isEmpty
                {
                    Text(savedIntention).font(.subheadline).lineLimit(3)
                }

                Button
                {
                    showsDetails = true
                }
                label:
                {
                    ViewThatFits(in: .horizontal)
                    {
                        HStack(spacing: 16)
                        {
                            chart(data).saturation(language.isPast ? 0.65 : 1)
                            legend(data, language: language)
                        }

                        VStack(alignment: .leading, spacing: 12)
                        {
                            chart(data).saturation(language.isPast ? 0.65 : 1)
                            legend(data, language: language)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Planned time by tag, " + DayTimeDistribution.durationLabel(data.total))
                .accessibilityHint("Opens time allocation and completion details")
                if data.total > 0
                {
                    Text("Outer ring · planned time completed")
                    .font(.caption).foregroundStyle(.secondary)
                }

                Text(language.completion(completed: data.completedCount, total: data.taskCount))
                .font(.subheadline).foregroundStyle(.secondary)
                HStack
                {
                    Button(action: onOpenPlan)
                    {
                        Label(language.planTitle, systemImage: "arrow.right")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("day.openPlan")

                    if let onDismissSummary
                    {
                        Button(action: onDismissSummary)
                        {
                            Image(systemName: "chevron.up")
                            .font(.footnote.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Hide day summary")
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
            .sheet(isPresented: $showsDetails)
            {
                NavigationStack
                {
                    List
                    {
                        Section("Planned task-hours by tag")
                        {
                            ForEach(data.segments)
                            {
                                segment in
                                VStack(alignment: .leading, spacing: 5)
                                {
                                    Label(segment.title, systemImage: "circle.fill").foregroundStyle(segment.color.color)
                                    Text(
                                        """
                                        \(DayTimeDistribution.durationLabel(segment.planned)) planned \
                                        · \(DayTimeDistribution.durationLabel(segment.completed)) \
                                        complete
                                        """
                                    )
                                    .font(.subheadline)
                                    ProgressView(value: segment.completed, total: max(segment.planned, 1)).tint(
                                        segment.color.color)
                                } .padding(.vertical, 4)
                            }

                            if data.segments.isEmpty
                            {
                                Text(
                                    """
                                    No planned time was recorded. Tasks without timed intervals \
                                    still count toward completion
                                    """
                                )
                            }
                        }

                        Section("What this means")
                        {
                            Text(
                                """
                                Completion is the planned duration of tasks you’ve checked off—not \
                                time tracked or elapsed
                                """
                            )
                            Text(
                                """
                                Tasks with multiple tags divide their duration equally. Untagged tasks \
                                are Uncategorized. Notes and section headings are excluded
                                """
                            )
                            Text(
                                """
                                \(data.untimedCount) tasks have no valid timed interval on this day. \
                                They count in task progress, not in the ring.
                                """
                            )
                            Text(
                                """
                                Intervals crossing midnight contribute only the portion on this day. \
                                Equal start and end times do not imply 24 hours
                                """
                            )
                            if data.hasOverlaps
                            {
                                Text(
                                    """
                                    Some tasks overlap. Totals are planned task-hours and may exceed \
                                    the time available
                                    """
                                )
                            }
                        }
                    }
                    .navigationTitle("Your planned time")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar
                    {
                        ToolbarItem(placement: .confirmationAction)
                        {
                            Button("Done")
                            {
                                showsDetails = false
                            }
                        }
                    }
                }
            }
        }
    }


    ///
    /// @fcn        DayScheduleOverview.chart(_:)
    /// @brief      Draw planned tag distribution and completion arcs
    /// @details    Uses segment shares of planned time for the main ring and completed planned time
    ///             for the thin outer ring; the accompanying legend supplies accessible text
    ///
    /// @param[in]  data  Encoded input or media bytes
    ///
    /// @return     (some View) draw planned tag distribution and completion arcs
    ///
    private func chart(_ data: DayTimeDistribution) -> some View
    {
        ZStack
        {
            Circle().stroke(Color.secondary.opacity(0.12), lineWidth: 20)
            if data.total > 0
            {
                ForEach(data.segments)
                {
                    segment in

                    let start = data.segments.prefix    /* Range start */
                    {
                        $0.id != segment.id
                    } .reduce(0)
                    {
                        $0 + $1.planned
                    }
                    / data.total
                    let end = start + segment.planned / data.total      /* Range end                     */
                    let gap = min(0.004, (end - start) / 4)             /* Spacing between visible items */

                    Circle().trim(from: start + gap, to: end - gap)
                    .stroke(segment.color.color, style: StrokeStyle(lineWidth: 20, lineCap: .butt))
                    Circle().trim(from: start + gap, to: end - gap)
                    .stroke(segment.color.color.opacity(0.18), lineWidth: 4).padding(-16)
                    if segment.completed > 0
                    {
                        Circle().trim(from: start + gap, to: min(end - gap, start + segment.completed / data.total))
                        .stroke(segment.color.color, lineWidth: 4).padding(-16)
                    }
                }
                .rotationEffect(.degrees(-90))
            }

            VStack(spacing: 2)
            {
                Text(DayTimeDistribution.durationLabel(data.total)).font(.headline)
                Text("planned").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(19).frame(width: 148, height: 148)
        .accessibilityHidden(true)
    }


    ///
    /// @fcn        DayScheduleOverview.legend(_:language:)
    /// @brief      Summarize the leading planned-time categories
    /// @details    Shows up to three tag totals, an additional-tag count, and an empty-state prompt
    ///             when no timed work is available
    ///
    /// @param[in]  data      Encoded input or media bytes
    /// @param[in]  language  Language (DayReviewLanguage)
    ///
    /// @return     (some View) summarize the leading planned-time categories
    ///
    private func legend(_ data: DayTimeDistribution, language: DayReviewLanguage) -> some View
    {
        VStack(alignment: .leading, spacing: 7)
        {
            if data.total == 0
            {
                Text(language.isPast ? "No planned time recorded" : "Make room for your day")
                    .font(.subheadline)
                Text(language.isPast
                     ? "Tasks without times still count toward completion"
                     : "Add start and end times to see your planned balance")
                    .font(.caption).foregroundStyle(.secondary)
            }

            ForEach(data.segments.prefix(3))
            {
                segment in
                HStack(spacing: 5)
                {
                    Circle().fill(segment.color.color).frame(width: 7, height: 7)
                    Text(segment.title).lineLimit(1)
                    Text(DayTimeDistribution.durationLabel(segment.planned)).foregroundStyle(.secondary)
                } .font(.caption)
            }

            if data.segments.count > 3
            {
                Text("+\(data.segments.count - 3) tags").font(.caption).foregroundStyle(.secondary)
            }

            Text("Time & completion details").font(.caption).foregroundStyle(.tint)
        }
        .frame(minWidth: 120, alignment: .leading)
    }
}


///
/// Derives a read-only Day time distribution
///
/// @section    Purpose
///     Counts planned task durations and completion by category, keeping untimed Cards and Notes
///     distinct from tracked time
///
struct DayTimeDistribution
{
    ///
    /// Represents one category in the Day's planned-time distribution
    ///
    /// @section    Purpose
    ///     Keeps category identity and color alongside planned and completed task durations for
    ///     read-only schedule summaries
    ///
    struct Segment: Identifiable
    {
        let id:        String                   /* Record or view identity    */
        let title:     String                   /* User-facing title          */
        let color:     KanbanLabelColor         /* Resolved color value       */
        var planned:   TimeInterval             /* Items with saved schedules */
        var completed: TimeInterval             /* Completion state           */
    }

    let segments:       [Segment]       /* Visible schedule intervals */
    let taskCount:      Int             /* Task count                 */
    let completedCount: Int             /* Completed count            */
    let untimedCount:   Int             /* Untimed count              */
    let hasOverlaps:    Bool            /* Overlaps availability      */

    ///
    /// @fcn        DayTimeDistribution.total
    /// @brief      Resolve total for DayTimeDistribution
    /// @details    Uses `segments.reduce`
    ///
    /// @return     (TimeInterval) total
    ///
    var total:          TimeInterval    /* Total matching entries */
    {
        segments.reduce(0)
        {
            $0 + $1.planned
        }
    }

    ///
    /// @fcn        DayTimeDistribution.completedTime
    /// @brief      Resolve completed time for DayTimeDistribution
    /// @details    Uses `segments.reduce`
    ///
    /// @return     (TimeInterval) completed time
    ///
    var completedTime: TimeInterval     /* Completed time */
    {
        segments.reduce(0)
        {
            $0 + $1.completed
        }
    }


    ///
    /// @fcn        DayTimeDistribution.durationLabel(_:)
    /// @brief      Format a duration as a compact hour-minute label
    /// @details    Rounds seconds to the nearest minute and omits zero hour or minute components
    ///             for compact chart totals and legend entries
    ///
    /// @param[in]  seconds  Duration in seconds to round to a compact minute-based label
    ///
    /// @return     (String) rounded minute-based duration such as 45m, 2h, or 2h 15m
    ///
    static func durationLabel(_ seconds: TimeInterval) -> String
    {
        let minutes = Int((seconds / 60).rounded())             /* Minute count or offset            */
        let hours = minutes / 60, remainder = minutes % 60      /* Whole hours and remaining minutes */

        return hours == 0 ? "\(remainder)m" : (remainder == 0 ? "\(hours)h" :
            "\(hours)h \(remainder)m"
        )
    }


    ///
    /// @fcn        DayTimeDistribution.init(cards:labels:day:calendar:)
    /// @brief      Aggregate planned and completed time by tag for one day
    /// @details    Uses timed task intervals clipped to the represented calendar day, divides
    ///             multi-tag time equally, and records overlaps as additive planned time rather
    ///             than actual tracked time
    ///
    /// @param[in]  cards     Canonical card values in their current order
    /// @param[in]  labels    Label catalog used to resolve stored label IDs
    /// @param[in]  day       Calendar day represented by the result
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (DayTimeDistribution) initialized instance
    ///
    init(cards: [KanbanCard], labels: LabelLibrary, day: Date, calendar: Calendar)
    {
        let tasks = cards.filter        /* Linked priority tasks */
        {
            $0.displayFormat == .card && !$0.isOutsideActivePlan
        }

        taskCount = tasks.count
        completedCount = tasks.filter(\.isTitleChecked).count

        let dayStart                   = calendar.startOfDay(for: day)          /* Day start                     */
        let dayEnd                     =                                        /* Day end                       */
            calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        var buckets: [String: Segment] = [:]                                    /* Items grouped by schedule     */
        var intervals: [(Date, Date)]  = []                                     /* Schedule interval bounds      */
        var untimed                    = 0                                      /* Items without scheduled times */


        ///
        /// @fcn        DayTimeDistribution.init.resolve(_:kind:)
        /// @brief      Resolve one schedule endpoint for the represented day
        /// @details    Anchors time-only values to the day and excludes date-only values from
        ///             timed-duration calculations
        ///
        /// @param[in]  date  Represented date for the operation
        /// @param[in]  kind  Date, review, or collection kind selecting this operation's behavior
        ///
        /// @return     (Date?) timed endpoint resolved for the represented day, or nil for an
        ///             unusable endpoint
        ///
        func resolve(_ date: Date, kind: CardDateKind) -> Date?
        {
            guard kind.includesTime else
            {
                return nil
            }

            if kind == .time
            {
                let parts =                                                             /* Parsed value components */
                    calendar.dateComponents([.hour, .minute, .second], from: date)

                return calendar.date(
                    bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                    second: parts.second ?? 0, of: dayStart)
            }

            return date
        }


        for card in tasks
        {
            guard let rawStart = card.startDate, let rawEnd = card.dueDate,
            let start = resolve(rawStart, kind: card.startDateKind),
            var end = resolve(rawEnd, kind: card.dueDateKind)
            else
            {
                untimed += 1;

                continue
            }

            if end < start, card.startDateKind == .time, card.dueDateKind == .time
            {
                end = calendar.date(byAdding: .day, value: 1, to: end) ?? end
            }

            let clippedStart =                                          /* Interval clipped to the day */
                max(start, dayStart), clippedEnd = min(end, dayEnd)

            guard clippedEnd > clippedStart else
            {
                untimed += 1;

                continue
            }

            intervals.append((clippedStart, clippedEnd))

            let duration =                                              /* Elapsed or scheduled duration */
                clippedEnd.timeIntervalSince(clippedStart)
            let tags     = Set(card.labelIDs).sorted().compactMap       /* Search or category tags       */
            {
                id in
                labels.labels.first
                {
                    $0.id == id
                }
            }

            let count                                       =           /* Number of entries       */
                max(tags.count, 1)
            let parts: [(String, String, KanbanLabelColor)] =           /* Parsed value components */
            tags.isEmpty
            ? [("day.uncategorized", "Uncategorized", .gray)] : tags.map
            {
                ($0.id, $0.name, $0.color)
            }

            for (id, title, color) in parts
            {
                var segment =           /* Current schedule interval */
                    buckets[id] ?? Segment(id: id, title: title, color: color, planned: 0, completed: 0)

                segment.planned += duration / Double(count)

                if card.isTitleChecked
                {
                    segment.completed += duration / Double(count)
                }

                buckets[id] = segment
            }
        }

        untimedCount = untimed
        segments = buckets.values.sorted
        {
            $0.planned == $1.planned ? $0.id < $1.id : $0.planned > $1.planned
        }

        var latestEnd = Date.distantPast        /* Latest end                  */
        var overlap   = false                   /* Intersecting schedule range */

        for (start, end) in intervals.sorted(by:
            {
                $0.0 < $1.0
            })
        {
            if start < latestEnd
            {
                overlap = true
            }

            latestEnd = max(latestEnd, end)
        }

        hasOverlaps = overlap
    }
}


///
/// Past day completion
///
/// @section    Purpose
///     Completion confirmation depends on the represented list day, never a task's start/end date
///
enum PastDayCompletion
{
    ///
    /// @fcn        PastDayCompletion.needsConfirmation(day:completed:now:calendar:)
    /// @brief      Require confirmation only for a new completion belonging to a previous local day
    /// @details    Uses `DayReviewLanguage`
    ///
    /// @param[in]  day        Represented local day
    /// @param[in]  completed  Current completion state or completed-task count
    /// @param[in]  now        Clock used for retention or local-day calculations
    /// @param[in]  calendar   Calendar and timezone used for date interpretation
    ///
    /// @return     (Bool) True only for a new completion on a previous local day
    ///
    static func needsConfirmation(day: Date?, completed: Bool, now: Date,
                                  calendar: Calendar) -> Bool
    {
        guard !completed, let day else { return false }
        return DayReviewLanguage(day: day, now: now, calendar: calendar).isPast
    }


    ///
    /// @fcn        PastDayCompletion.complete(_:in:representedDay:)
    /// @brief      Complete the still-matching unlocked item without undoing an intervening
    ///             completion
    /// @details    Uses `lists.firstIndex`
    ///
    /// @param[in]     request         Previously captured completion request
    /// @param[in,out] lists           Current destination Lists
    /// @param[in]     representedDay  Day currently represented by the destination Lists
    ///
    /// @return     (Void) No return value
    ///
    static func complete(_ request: PastDayCompletionRequest, in lists: inout [KanbanList],
                         representedDay: Date?)
    {
        guard representedDay == request.day,
              let owner = lists.firstIndex(where: { $0.id == request.listID }),
              let index = lists[owner].cards.firstIndex(where: { $0.id == request.cardID }),
              !lists[owner].cards[index].isEditingLocked,
              !lists[owner].cards[index].isSectionDivider,
              !lists[owner].cards[index].isTitleChecked
        else { return }
        lists[owner].cards[index].isTitleChecked = true
    }


    ///
    /// @fcn        PastDayCompletion.message(day:calendar:)
    /// @brief      Format the represented day in the confirmation prompt using the planning
    ///             calendar
    /// @details    Uses `formatter.string`
    ///
    /// @param[in]  day       Represented local day
    /// @param[in]  calendar  Calendar and timezone used for date interpretation
    ///
    /// @return     (String) Localized-day confirmation text
    ///
    static func message(day: Date, calendar: Calendar) -> String
    {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = .full
        return "This task belongs to \(formatter.string(from: day)). Mark it complete for that day?"
    }
}

///
/// Past day completion request
///
/// @section    Purpose
///     Retain the requested Card, owner-local List, and represented day until confirmation
///
struct PastDayCompletionRequest
{
    let cardID: Int
    let listID: Int?
    let day: Date
}
