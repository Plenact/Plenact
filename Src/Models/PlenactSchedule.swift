import Foundation

/// One native endpoint. Exact values keep their existing lossless native coding keys.
/// Never manufacture a Date for an open intention or a calendar window.
struct PlenactSchedule: Hashable, Sendable, Codable {
    var date: Date? {
        didSet {
            if date != nil { intent.when = nil }
            else if oldValue != nil { intent = Intent() }
        }
    }
    var kind: CardDateKind = .date {
        didSet { if kind.includesTime { intent.period = nil } }
    }
    var intent = Intent()
    var isSet: Bool { date != nil || intent.when != nil }

    enum Expression: String, Codable, CaseIterable, Sendable {
        case laterToday = "later_today", tomorrow, thisWeek = "this_week", weekend = "this_weekend"
        case nextWeek = "next_week", month = "this_month", soon, whenFree = "when_free", someday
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
        var isOpen: Bool { self == .soon || self == .whenFree || self == .someday }
    }

    struct Timing: Codable, Hashable, Sendable {
        enum Kind: String, Codable, Sendable { case window, open }
        let kind: Kind
        let expression: Expression
        let anchor, start, end: String?

        static func resolve(_ phrase: Expression, on day: Date, calendar: Calendar) -> Self {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = calendar.timeZone
            cal.firstWeekday = calendar.firstWeekday
            let key = PlanningDate.key(day, calendar: cal)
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

        /// Only an unambiguous single day can suggest moving an item.
        func placementDay(calendar: Calendar) -> Date? {
            guard let start, start == end else { return nil }
            return PlanningDate.date(start, calendar: calendar)
        }

        func includes(_ day: Date, calendar: Calendar) -> Bool {
            guard let start, let end else { return false }
            let key = PlanningDate.key(day, calendar: calendar)
            return start <= key && key <= end
        }

        func bounds(_ calendar: Calendar) -> String? {
            guard let start, let end, let a = PlanningDate.date(start, calendar: calendar),
                  let b = PlanningDate.date(end, calendar: calendar) else { return nil }
            var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
            style.timeZone = calendar.timeZone
            return a.formatted(style) + (start == end ? "" : " – " + b.formatted(style))
        }

        func label(now: Date = .now, calendar: Calendar = .current) -> String {
            if let anchor, anchor != PlanningDate.key(now, calendar: calendar), let range = bounds(calendar) {
                return range
            }
            return expression.title
        }
    }

    enum Period: String, Codable, CaseIterable, Sendable {
        case morning, afternoon, afterWork = "after_work", evening, tonight
    }
    enum Importance: String, Codable, CaseIterable, Sendable {
        case mild, moderate, important, veryImportant = "very_important", essential
    }
    enum Commitment: String, Codable, CaseIterable, Sendable {
        case considering, tentative, intended, confirmed
    }
    enum Flexibility: String, Codable, CaseIterable, Sendable {
        case fixed, somewhatFlexible = "somewhat_flexible", veryFlexible = "very_flexible", wheneverPossible = "whenever_possible"
    }

    /// Native coding supplement. Exact timing stays in the original Date + precision fields.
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

        var stored: Self? { self == Self() ? nil : self }
        var isFlexible: Bool { when != nil }
        var templateCopy: Self {
            var copy = self
            copy.context = nil
            return copy
        }
        func label(_ base: String?, calendar: Calendar = .current) -> String? {
            guard let primary = when?.label(calendar: calendar) ?? base else { return nil }
            return [primary, period?.rawValue.replacingOccurrences(of: "_", with: " ").capitalized,
                    commitment == .tentative ? "Tentative" : nil].compactMap { $0 }.joined(separator: " · ")
        }
        func valid(date: Date?, kind: CardDateKind) -> Bool {
            guard version == "1.0", context?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != true else { return false }
            if let when { return date == nil && kind == .date && when.isValid }
            return (date != nil || stored == nil) && (period == nil || kind == .date)
        }
    }
}

/// An arrival can occur anywhere in [start, finish). No extra timestamps are persisted.
struct ExpectedWindow: Equatable {
    let start: Date
    let finish: Date

    init?(start: Date?, finish: Date?) {
        guard let start, let finish, start < finish else { return nil }
        self.start = start
        self.finish = finish
    }

    enum Phase { case upcoming, open, ended }

    func phase(at now: Date) -> Phase {
        if now < start { return .upcoming }
        return now < finish ? .open : .ended
    }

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
    var expectedWindow: ExpectedWindow? {
        guard startSchedule.intent.expected == true,
              startDateKind == .dateAndTime, dueDateKind == .dateAndTime else { return nil }
        return ExpectedWindow(start: startDate, finish: dueDate)
    }

    var flexibleTimings: [PlenactSchedule.Timing] {
        [startSchedule.intent.when, finishSchedule.intent.when].compactMap { $0 }
    }
    func hasWindow(on day: Date, calendar: Calendar) -> Bool {
        flexibleTimings.contains { $0.includes(day, calendar: calendar) }
    }
    var hasScheduleDetails: Bool {
        startSchedule.intent.stored != nil || finishSchedule.intent.stored != nil
    }
}
