// -------------------------------------------------------------------------------------------------
// @file       PlenactSchedule.swift
// @brief      Schedule endpoints and expected windows
// @details    Describes the timing of planned items and the boundaries of an expected arrival
//
// -------------------------------------------------------------------------------------------------

import Foundation

///
/// One native endpoint. Exact values keep their existing lossless native coding keys. Never
/// manufacture a Date for an open intention or a calendar window.
///
/// @section    Purpose
///     Represent one endpoint with its date, precision and scheduling intent
///
struct PlenactSchedule: Hashable, Sendable, Codable {
    ///
    /// @fcn        PlenactSchedule.date
    /// @brief      Resolve date for PlenactSchedule
    /// @details    Sets `intent.when` and `intent` before returning
    ///
    /// @return     (Date?) date when available
    ///
    var date: Date? {
        didSet {
            if date != nil { intent.when = nil }
            else if oldValue != nil { intent = Intent() }
        }
    }

    ///
    /// @fcn        PlenactSchedule.kind
    /// @brief      Resolve kind for PlenactSchedule
    /// @details    Uses `kind.includesTime`
    ///
    /// @return     (CardDateKind) kind
    ///
    var kind: CardDateKind = .date {
        didSet { if kind.includesTime { intent.period = nil } }
    }
    var intent = Intent()

    ///
    /// @fcn        PlenactSchedule.isSet
    /// @brief      Check whether PlenactSchedule is set
    /// @details    Evaluates `date != nil || intent.when != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isSet: Bool { date != nil || intent.when != nil }

    ///
    /// Expression for PlenactSchedule
    ///
    /// @section    Purpose
    ///     Describe relative timing without requiring an exact timestamp
    ///
    enum Expression: String, Codable, CaseIterable, Sendable {
        case laterToday = "later_today", tomorrow, thisWeek = "this_week", weekend = "this_weekend"
        case nextWeek = "next_week", month = "this_month", soon, whenFree = "when_free", someday

        ///
        /// @fcn        PlenactSchedule.Expression.title
        /// @brief      Resolve title for Expression
        /// @details    Maps each case to its title, including `laterToday`, `tomorrow` and
        ///             `thisWeek`
        ///
        /// @return     (String) title
        ///
        var title: String {
            switch self {
            case .laterToday: "Later today"
            case .tomorrow: "Tomorrow"
            case .thisWeek: "Sometime this week"
            case .weekend: "This weekend"
            case .nextWeek: "Next week"
            case .month: "Sometime this month"
            case .soon: "Soon"
            case .whenFree: "When I have time"
            case .someday: "Someday"
            }
        }

        ///
        /// @fcn        PlenactSchedule.Expression.isOpen
        /// @brief      Check whether Expression is open
        /// @details    Evaluates `self == .soon || self == .whenFree || self == .someday`
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        var isOpen: Bool { self == .soon || self == .whenFree || self == .someday }
    }

    ///
    /// Timing for PlenactSchedule
    ///
    /// @section    Purpose
    ///     Resolve a timing expression against the planning calendar
    ///
    struct Timing: Codable, Hashable, Sendable {
        ///
        /// Kind for Timing
        ///
        /// @section    Purpose
        ///     Identify the interpretation to apply to the timing expression
        ///
        enum Kind: String, Codable, Sendable { case window, open }
        let kind: Kind
        let expression: Expression
        let anchor, start, end: String?

        ///
        /// @fcn        PlenactSchedule.Timing.resolve(_:on:calendar:)
        /// @brief      Resolve the timing of a scheduled endpoint
        /// @details    Uses `PlanningDate.key`, `cal.date` and `cal.component`
        ///
        /// @param[in]  phrase    Phrase (Expression)
        /// @param[in]  day       Planning day to use
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (Self) resolve
        ///
        static func resolve(_ phrase: Expression, on day: Date, calendar: Calendar) -> Self {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = calendar.timeZone
            cal.firstWeekday = calendar.firstWeekday
            let key = PlanningDate.key(day, calendar: cal)

            ///
            /// @fcn        PlenactSchedule.Timing.resolve.offset(_:)
            /// @brief      Resolve offset for resolve
            /// @details    Returns `PlanningDate.key(cal.date(byAdding: .day, value: days, to: day)
            ///             ?? day, calendar: cal)`
            ///
            /// @param[in]  days  Days (Int)
            ///
            /// @return     (String) offset
            ///
            func offset(_ days: Int) -> String {
                PlanningDate.key(cal.date(byAdding: .day, value: days, to: day) ?? day, calendar: cal)
            }


            let weekday = cal.component(.weekday, from: day)
            let next = 7 - (weekday - cal.firstWeekday + 7) % 7
            let bounds: (Int, Int)
            switch phrase {
            case .laterToday: bounds = (0, 0)
            case .tomorrow: bounds = (1, 1)
            case .thisWeek: bounds = (0, next - 1)
            case .nextWeek: bounds = (next, next + 6)
            case .weekend:
                let sunday = (8 - weekday) % 7
                bounds = (max(0, sunday - 1), sunday)
            case .month:
                bounds = (0, (cal.range(of: .day, in: .month, for: day)?.count ?? 31) - cal.component(.day, from: day))
            case .soon, .whenFree, .someday:
                return Self(kind: .open, expression: phrase, anchor: nil, start: nil, end: nil)
            }
            return Self(kind: .window, expression: phrase, anchor: key, start: offset(bounds.0), end: offset(bounds.1))
        }


        ///
        /// @fcn        PlenactSchedule.Timing.isValid
        /// @brief      Check whether Timing is valid
        /// @details    Uses `expression.isOpen`, `PlanningDate.date` and `Self.resolve`
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        var isValid: Bool {
            if expression.isOpen { return kind == .open && anchor == nil && start == nil && end == nil }
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = .gmt
            guard let anchor, let day = PlanningDate.date(anchor, calendar: cal) else { return false }
            return (1...7).contains { weekday in
                cal.firstWeekday = weekday
                return Self.resolve(expression, on: day, calendar: cal) == self
            }
        }

        ///
        /// @fcn        PlenactSchedule.Timing.placementDay(calendar:)
        /// @brief      Only an unambiguous single day can suggest moving an item
        /// @details    Uses `PlanningDate.date`
        ///
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (Date?) placement day when available
        ///
        func placementDay(calendar: Calendar) -> Date? {
            guard let start, start == end else { return nil }
            return PlanningDate.date(start, calendar: calendar)
        }


        ///
        /// @fcn        PlenactSchedule.Timing.includes(_:calendar:)
        /// @brief      Check the includes condition for Timing
        /// @details    Uses `PlanningDate.key`
        ///
        /// @param[in]  day       Planning day to use
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func includes(_ day: Date, calendar: Calendar) -> Bool {
            guard let start, let end else { return false }
            let key = PlanningDate.key(day, calendar: calendar)
            return start <= key && key <= end
        }


        ///
        /// @fcn        PlenactSchedule.Timing.bounds(_:)
        /// @brief      Resolve bounds for Timing
        /// @details    Uses `PlanningDate.date`, `Date.FormatStyle` and `a.formatted`
        ///
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (String?) bounds when available
        ///
        func bounds(_ calendar: Calendar) -> String? {
            guard let start, let end, let a = PlanningDate.date(start, calendar: calendar),
                  let b = PlanningDate.date(end, calendar: calendar) else { return nil }
            var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
            style.timeZone = calendar.timeZone
            return a.formatted(style) + (start == end ? "" : " – " + b.formatted(style))
        }


        ///
        /// @fcn        PlenactSchedule.Timing.label(now:calendar:)
        /// @brief      Resolve label for Timing
        /// @details    Uses `PlanningDate.key`
        ///
        /// @param[in]  now       Reference time for comparisons
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (String) label
        ///
        func label(now: Date = .now, calendar: Calendar = .current) -> String {
            if let anchor, anchor != PlanningDate.key(now, calendar: calendar), let range = bounds(calendar) {
                return range
            }
            return expression.title
        }
    }

    ///
    /// Period for PlenactSchedule
    ///
    /// @section    Purpose
    ///     Describe the intended part of the day
    ///
    enum Period: String, Codable, CaseIterable, Sendable {
        case morning, afternoon, afterWork = "after_work", evening, tonight
    }

    ///
    /// Importance for PlenactSchedule
    ///
    /// @section    Purpose
    ///     Represent how strongly the timing matters
    ///
    enum Importance: String, Codable, CaseIterable, Sendable {
        case mild, moderate, important, veryImportant = "very_important", essential
    }

    ///
    /// Commitment for PlenactSchedule
    ///
    /// @section    Purpose
    ///     Represent how firmly the user has committed to the activity
    ///
    enum Commitment: String, Codable, CaseIterable, Sendable {
        case considering, tentative, intended, confirmed
    }

    ///
    /// Flexibility for PlenactSchedule
    ///
    /// @section    Purpose
    ///     Express how much the planned timing can change
    ///
    enum Flexibility: String, Codable, CaseIterable, Sendable {
        case fixed, somewhatFlexible = "somewhat_flexible", veryFlexible = "very_flexible", wheneverPossible = "whenever_possible"
    }

    ///
    /// Native coding supplement. Exact timing stays in the original Date + precision fields.
    ///
    /// @section    Purpose
    ///     Preserve the user's scheduling choices alongside the endpoint
    ///
    struct Intent: Hashable, Codable, Sendable {
        private(set) var version = "1.0"
        var when: Timing?
        var period: Period?
        var importance: Importance?
        var commitment: Commitment?
        var flexibility: Flexibility?
        var context: String?
        // Set only on the start endpoint. Older schedules omit this key.
        var expected: Bool?

        ///
        /// @fcn        PlenactSchedule.Intent.stored
        /// @brief      Resolve stored for Intent
        /// @details    Returns `self == Self() ? nil : self`
        ///
        /// @return     (Self?) stored when available
        ///
        var stored: Self? { self == Self() ? nil : self }

        ///
        /// @fcn        PlenactSchedule.Intent.isFlexible
        /// @brief      Check whether Intent is flexible
        /// @details    Evaluates `when != nil`
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        var isFlexible: Bool { when != nil }

        ///
        /// @fcn        PlenactSchedule.Intent.templateCopy
        /// @brief      Resolve template copy for Intent
        /// @details    Sets `copy` and `copy.context` before returning
        ///
        /// @return     (Self) template copy
        ///
        var templateCopy: Self {
            var copy = self
            copy.context = nil
            return copy
        }

        ///
        /// @fcn        PlenactSchedule.Intent.label(_:calendar:)
        /// @brief      Resolve label for Intent
        /// @details    Requires a value from `when?.label(calendar: calendar) ?? base` before
        ///             continuing
        ///
        /// @param[in]  base      Base (String?)
        /// @param[in]  calendar  Calendar used for local date calculations
        ///
        /// @return     (String?) label when available
        ///
        func label(_ base: String?, calendar: Calendar = .current) -> String? {
            guard let primary = when?.label(calendar: calendar) ?? base else { return nil }
            return [primary, period?.rawValue.replacingOccurrences(of: "_", with: " ").capitalized,
                    commitment == .tentative ? "Tentative" : nil].compactMap { $0 }.joined(separator: " · ")
        }


        ///
        /// @fcn        PlenactSchedule.Intent.valid(date:kind:)
        /// @brief      Check the valid condition for Intent
        /// @details    Uses `context?.trimmingCharacters`
        ///
        /// @param[in]  date  Date used for the operation
        /// @param[in]  kind  Kind (CardDateKind)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func valid(date: Date?, kind: CardDateKind) -> Bool {
            guard version == "1.0", context?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != true else { return false }
            if let when { return date == nil && kind == .date && when.isValid }
            return (date != nil || stored == nil) && (period == nil || kind == .date)
        }
    }
}

///
/// An arrival can occur anywhere in [start, finish). No extra timestamps are persisted.
///
/// @section    Purpose
///     Compare an expected interval with the current time and format it for display
///
struct ExpectedWindow: Equatable {
    let start: Date
    let finish: Date

    ///
    /// @fcn        ExpectedWindow.init(start:finish:)
    /// @brief      Initialize ExpectedWindow
    /// @details    Sets `start` and `finish` during construction
    ///
    /// @param[in]  start   Start (Date?)
    /// @param[in]  finish  Finish (Date?)
    ///
    /// @return     (ExpectedWindow?) Initialized instance or nil if initialization fails
    ///
    init?(start: Date?, finish: Date?) {
        guard let start, let finish, start < finish else { return nil }
        self.start = start
        self.finish = finish
    }


    ///
    /// Phase for ExpectedWindow
    ///
    /// @section    Purpose
    ///     Distinguish an upcoming window from one that is open or has ended
    ///
    enum Phase { case upcoming, open, ended }

    ///
    /// @fcn        ExpectedWindow.phase(at:)
    /// @brief      Determine whether the window is upcoming, open or ended
    /// @details    Treats the start as inclusive and the finish as the first instant after the
    ///             window
    ///
    /// @param[in]  now  Reference time for comparisons
    ///
    /// @return     (Phase) phase
    ///
    func phase(at now: Date) -> Phase {
        if now < start { return .upcoming }
        return now < finish ? .open : .ended
    }


    ///
    /// @fcn        ExpectedWindow.label(on:calendar:)
    /// @brief      Resolve label for ExpectedWindow
    /// @details    Uses `Date.FormatStyle`, `day.map` and `calendar.isDate`
    ///
    /// @param[in]  day       Planning day to use
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (String) label
    ///
    func label(on day: Date?, calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        var clock = Date.FormatStyle(date: .omitted, time: .shortened)
        clock.calendar = calendar
        clock.timeZone = calendar.timeZone
        let local = day.map { calendar.isDate(start, inSameDayAs: $0) } == true
        let sameDay = calendar.isDate(start, inSameDayAs: finish)
        return start.formatted(local ? clock : style) + "–" + finish.formatted(sameDay ? clock : style)
    }
}

extension KanbanCard {
    ///
    /// @fcn        KanbanCard.expectedWindow
    /// @brief      Resolve expected window for KanbanCard
    /// @details    Uses `ExpectedWindow`
    ///
    /// @return     (ExpectedWindow?) expected window when available
    ///
    var expectedWindow: ExpectedWindow? {
        guard startSchedule.intent.expected == true,
              startDateKind == .dateAndTime, dueDateKind == .dateAndTime else { return nil }
        return ExpectedWindow(start: startDate, finish: dueDate)
    }

    ///
    /// @fcn        KanbanCard.flexibleTimings
    /// @brief      Resolve flexible timings for KanbanCard
    /// @details    Collects available timing expressions in start then finish order
    ///
    /// @return     ([PlenactSchedule.Timing]) flexible timings
    ///
    var flexibleTimings: [PlenactSchedule.Timing] {
        [startSchedule.intent.when, finishSchedule.intent.when].compactMap { $0 }
    }

    ///
    /// @fcn        KanbanCard.hasWindow(on:calendar:)
    /// @brief      Check whether KanbanCard has window
    /// @details    Uses `flexibleTimings.contains`
    ///
    /// @param[in]  day       Planning day to use
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func hasWindow(on day: Date, calendar: Calendar) -> Bool {
        flexibleTimings.contains { $0.includes(day, calendar: calendar) }
    }


    ///
    /// @fcn        KanbanCard.hasScheduleDetails
    /// @brief      Check whether KanbanCard has schedule details
    /// @details    Evaluates `startSchedule.intent.stored != nil || finishSchedule.intent.stored !=
    ///             nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasScheduleDetails: Bool {
        startSchedule.intent.stored != nil || finishSchedule.intent.stored != nil
    }
}
