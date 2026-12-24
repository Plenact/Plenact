// -------------------------------------------------------------------------------------------------
// @file       PlanReminderModels.swift
// @brief      Saved reminder choices and deterministic owner-qualified scheduled activity planning
// @details    Defines item preferences, reminder targets and the events used for scheduling
//
// -------------------------------------------------------------------------------------------------
import Foundation

///
/// Local clock times for a repeating Card or Note
///
/// @section    Purpose
///     Keep recurrence independent of the item's ordinary Start and Finish dates
///
struct PlanRecurrence: Codable, Hashable, Sendable
{
    ///
    /// Frequency used by the reminder editor
    ///
    /// @section    Purpose
    ///     Retain the schedule and history when the user switches back to Once
    ///
    enum Frequency: String, Codable, Sendable
    {
        case once, times, interval
    }

    var frequency: Frequency = .once
    var start = PlanningDate.key(.now)
    var end: String?
    var weekdays = Set(1...7)
    var times: [Int] = []
    var first = 480
    var last = 1200
    var hours = 4
    var track = true
    var completed = Set<String>()
    var responseID: UUID?
    var recordsResponses: Bool?
    var responseDelay: Int?

    ///
    /// @fcn        PlanRecurrence.valid
    /// @brief      Validate local dates and clock choices before use
    /// @details    Reject invalid imported rules and duplicate clock times
    ///
    /// @return     (Bool) Whether the rule can be saved
    ///
    var valid: Bool
    {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let dates = [start, end].compactMap { $0 }
        return dates.allSatisfy { key in
            key.count == 10 && PlanningDate.date(key, calendar: utc).map { PlanningDate.key($0, calendar: utc) == key } == true
        } && (end ?? start) >= start && !weekdays.isEmpty && weekdays.isSubset(of: Set(1...7))
            && (1...24).contains(hours) && (0..<1440).contains(first) && (first..<1440).contains(last)
            && (frequency != .times || !times.isEmpty) && times.allSatisfy { (0..<1440).contains($0) }
            && Set(times).count == times.count
            && (recordsResponses != true || responseID != nil)
            && (responseDelay.map { [5, 10, 15, 30].contains($0) } ?? true)
    }

    ///
    /// @fcn        PlanRecurrence.minutes
    /// @brief      Resolve selected times in display order
    /// @details    Include the end of an interval window only when it falls on a step
    ///
    /// @return     ([Int]) Minutes after local midnight
    ///
    var minutes: [Int]
    {
        switch frequency {
        case .once: return []
        case .times: return times.sorted()
        case .interval: return Array(stride(from: first, through: last, by: max(1, hours) * 60))
        }
    }

    ///
    /// @fcn        PlanRecurrence.encode(to:)
    /// @brief      Save stable weekday and history arrays
    /// @details    Preserve deterministic portable exports regardless of Set iteration order
    ///
    /// @param[in]  encoder  Destination encoder
    ///
    /// @return     (Void) Writes the schedule and its history
    ///
    /// @throws     The destination cannot encode a field
    ///
    func encode(to encoder: Encoder) throws
    {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(frequency, forKey: .frequency)
        try fields.encode(start, forKey: .start)
        try fields.encodeIfPresent(end, forKey: .end)
        try fields.encode(weekdays.sorted(), forKey: .weekdays)
        try fields.encode(times, forKey: .times)
        try fields.encode(first, forKey: .first)
        try fields.encode(last, forKey: .last)
        try fields.encode(hours, forKey: .hours)
        try fields.encode(track, forKey: .track)
        try fields.encode(completed.sorted(), forKey: .completed)
        try fields.encodeIfPresent(responseID, forKey: .responseID)
        try fields.encodeIfPresent(recordsResponses, forKey: .recordsResponses)
        try fields.encodeIfPresent(responseDelay, forKey: .responseDelay)
    }


    ///
    /// @fcn        PlanRecurrence.slots(on:calendar:)
    /// @brief      Resolve a day's individual reminders in local time
    /// @details    Skip nonexistent wall times and use the first occurrence of repeated times
    ///
    /// @param[in]  day       Day to inspect
    /// @param[in]  calendar  Calendar in the current scheduling zone
    ///
    /// @return     ([Date]) Matching instants in chronological order
    ///
    func slots(on day: Date, calendar: Calendar) -> [Date]
    {
        let key = PlanningDate.key(day, calendar: calendar)
        guard key >= start, key <= (end ?? key), weekdays.contains(calendar.component(.weekday, from: day))
        else { return [] }
        return minutes.compactMap { minute in
            guard let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0,
                                           of: day, matchingPolicy: .strict, repeatedTimePolicy: .first),
                  calendar.isDate(date, inSameDayAs: day) else { return nil }
            return date
        }
    }


    ///
    /// @fcn        PlanRecurrence.key(_:calendar:)
    /// @brief      Identify a completion by local day and minute
    /// @details    Keep completed times stable across edits to other slots
    ///
    /// @param[in]  date      Scheduled occurrence
    /// @param[in]  calendar  Local scheduling calendar
    ///
    /// @return     (String) Sortable local day and clock time
    ///
    static func key(_ date: Date, calendar: Calendar) -> String
    {
        PlanningDate.key(date, calendar: calendar) + String(format: " %02d:%02d",
            calendar.component(.hour, from: date), calendar.component(.minute, from: date))
    }


    ///
    /// @fcn        PlanRecurrence.upcoming(after:calendar:)
    /// @brief      Build a bounded queue of independent notifications
    /// @details    Start at the later of today and the rule start, with room for sparse weekly rules
    ///
    /// @param[in]  now       Refresh instant
    /// @param[in]  calendar  Local scheduling calendar
    ///
    /// @return     ([Date]) Next sixty eligible times at most
    ///
    func upcoming(after now: Date, calendar: Calendar) -> [Date]
    {
        guard frequency != .once, valid, let initial = PlanningDate.date(start, calendar: calendar) else { return [] }
        var day = calendar.startOfDay(for: max(now, initial))
        var result: [Date] = []
        for _ in 0...420 {
            if let end, PlanningDate.key(day, calendar: calendar) > end { break }
            for date in slots(on: day, calendar: calendar) where date > now {
                if completed.contains(Self.key(date, calendar: calendar)) { continue }
                result.append(date)
                if result.count == 60 { return result }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }
}


///
/// Plan item reminder
///
/// @section    Purpose
///     Store the reminder choices specific to an item
///
struct PlanItemReminder: Codable, Hashable, Sendable
{
    ///
    /// Mode for PlanItemReminder
    ///
    /// @section    Purpose
    ///     Select the reminder behavior for an item
    ///
    enum Mode: String, Codable, CaseIterable, Identifiable, Sendable
    {
        case automatic, off, notification, alarm

        ///
        /// @fcn        PlanItemReminder.Mode.id
        /// @brief      Identify Mode values
        /// @details    Returns `rawValue`
        ///
        /// @return     (String) id
        ///
        var id: String { rawValue }

        ///
        /// @fcn        PlanItemReminder.Mode.title
        /// @brief      Resolve title for Mode
        /// @details    Maps each case to its title, including `automatic`, `off` and `notification`
        ///
        /// @return     (String) title
        ///
        var title: String
        {
            switch self
            {
            case .automatic: "Use Plan settings"
            case .off: "Off"
            case .notification: "Notification"
            case .alarm: "Alarm"
            }
        }
    }

    ///
    /// @fcn        PlanItemReminder.clearStartTiming
    /// @brief      Clear start timing
    /// @details    Sets `startReminderMinutes`, `dateOnlyTimeMinutes` and `timeOnlyDay` before
    ///             returning
    ///
    /// @return     (Void) No return value
    ///
    mutating func clearStartTiming() {
        startReminderMinutes = nil
        dateOnlyTimeMinutes = nil
        timeOnlyDay = nil
    }


    var mode: Mode = .automatic
    var leadMinutes: Int? = nil
    var followUpMinutes: Int? = nil
    var startReminderMinutes: [Int]? = nil
    var dateOnlyTimeMinutes: Int? = nil
    var recurrence: PlanRecurrence?
    var timeOnlyDay: Date? = nil

    ///
    /// @fcn        PlanItemReminder.init(mode:leadMinutes:followUpMinutes:)
    /// @brief      Initialize PlanItemReminder
    /// @details    Sets `mode`, `leadMinutes` and `followUpMinutes` during construction
    ///
    /// @param[in]  mode             Mode (Mode)
    /// @param[in]  leadMinutes      Lead minutes (Int?)
    /// @param[in]  followUpMinutes  Follow up minutes (Int?)
    ///
    /// @return     (PlanItemReminder) Initialized instance
    ///
    init(mode: Mode = .automatic, leadMinutes: Int? = nil, followUpMinutes: Int? = nil)
    {
        self.mode = mode; self.leadMinutes = leadMinutes; self.followUpMinutes = followUpMinutes
    }


    ///
    /// Coding keys for PlanItemReminder
    ///
    /// @section    Purpose
    ///     Map PlanItemReminder properties to their persisted field names
    ///
    private enum CodingKeys: String, CodingKey { case mode, leadMinutes, followUpMinutes, startReminderMinutes, dateOnlyTimeMinutes, timeOnlyDay, recurrence }

    ///
    /// @fcn        PlanItemReminder.init(from:)
    /// @brief      Initialize PlanItemReminder from the decoder
    /// @details    Reads the encoded representation and reconstructs PlanItemReminder from its
    ///             stored values
    ///
    /// @param[in]  decoder  Decoder positioned at the stored value
    ///
    /// @return     (PlanItemReminder) Initialized instance
    ///
    /// @throws     Reports `DecodingError.dataCorruptedError`
    ///
    init(from decoder: Decoder) throws
    {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        recurrence = try values.decodeIfPresent(PlanRecurrence.self, forKey: .recurrence)
        guard recurrence?.valid != false else {
            throw DecodingError.dataCorruptedError(forKey: .recurrence, in: values,
                debugDescription: "Invalid recurring reminder")
        }
        mode = try values.decodeIfPresent(Mode.self, forKey: .mode) ?? .automatic
        leadMinutes = try values.decodeIfPresent(Int.self, forKey: .leadMinutes)
        followUpMinutes = try values.decodeIfPresent(Int.self, forKey: .followUpMinutes)
        startReminderMinutes = try values.decodeIfPresent([Int].self, forKey: .startReminderMinutes)
        dateOnlyTimeMinutes = try values.decodeIfPresent(Int.self, forKey: .dateOnlyTimeMinutes)
        timeOnlyDay = try values.decodeIfPresent(Date.self, forKey: .timeOnlyDay)
        guard startReminderMinutes.map({ $0.allSatisfy { $0 >= 0 } && Set($0).count == $0.count }) ?? true,
              dateOnlyTimeMinutes.map({ (0..<1440).contains($0) }) ?? true,
              timeOnlyDay.map({ $0.timeIntervalSince1970.isFinite }) ?? true
        else { throw DecodingError.dataCorruptedError(forKey: .startReminderMinutes, in: values,
            debugDescription: "Invalid Start reminder choices") }
        guard leadMinutes.map(PlanReminderPreferences.leadChoices.contains) ?? true,
              followUpMinutes.map(PlanReminderPreferences.followUpChoices.contains) ?? true else
        {
            throw DecodingError.dataCorruptedError(forKey: .leadMinutes, in: values,
                debugDescription: "Unsupported item reminder timing")
        }
    }
}

///
/// Plan reminder preferences
///
/// @section    Purpose
///     Provide shared defaults for scheduling and delivering reminders
///
struct PlanReminderPreferences: Codable, Equatable
{
    static let key = "Plenact.PlanReminders.v1"
    var enabled = false
    var leadMinutes = 10
    var followUpMinutes = 0
    var defaultAlarm = false
    var includesNotes = true

    ///
    /// @fcn        PlanReminderPreferences.init
    /// @brief      Initialize PlanReminderPreferences
    /// @details    Keeps the default reminder preferences declared on the stored properties
    ///
    /// @return     (PlanReminderPreferences) Initialized instance
    ///
    init() { }


    ///
    /// Coding keys for PlanReminderPreferences
    ///
    /// @section    Purpose
    ///     Map PlanReminderPreferences properties to their persisted field names
    ///
    private enum CodingKeys: String, CodingKey
    { case enabled, leadMinutes, followUpMinutes, defaultAlarm, includesNotes }

    ///
    /// @fcn        PlanReminderPreferences.init(from:)
    /// @brief      Initialize PlanReminderPreferences from the decoder
    /// @details    Reads the encoded representation and reconstructs PlanReminderPreferences from
    ///             its stored values
    ///
    /// @param[in]  decoder  Decoder positioned at the stored value
    ///
    /// @return     (PlanReminderPreferences) Initialized instance
    ///
    /// @throws     Reports `DecodingError.dataCorruptedError`
    ///
    init(from decoder: Decoder) throws
    {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        leadMinutes = try values.decodeIfPresent(Int.self, forKey: .leadMinutes) ?? 10
        followUpMinutes = try values.decodeIfPresent(Int.self, forKey: .followUpMinutes) ?? 0
        defaultAlarm = try values.decodeIfPresent(Bool.self, forKey: .defaultAlarm) ?? false
        includesNotes = try values.decodeIfPresent(Bool.self, forKey: .includesNotes) ?? true
        guard Self.leadChoices.contains(leadMinutes), Self.followUpChoices.contains(followUpMinutes) else
        {
            throw DecodingError.dataCorruptedError(forKey: .leadMinutes, in: values,
                debugDescription: "Unsupported Plan reminder timing")
        }
    }


    ///
    /// @fcn        PlanReminderPreferences.load(from:)
    /// @brief      Read reminder preferences
    /// @details    Requires a value from `defaults.data(forKey: key)` before continuing
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Self) load
    ///
    /// @throws     Propagates errors from the throwing calls in load
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> Self
    {
        guard let data = defaults.data(forKey: key) else { return Self() }
        return try JSONDecoder().decode(Self.self, from: data)
    }


    ///
    /// @fcn        PlanReminderPreferences.save(to:)
    /// @brief      Store reminder preferences
    /// @details    Uses `Self.leadChoices.contains`, `Self.followUpChoices.contains` and
    ///             `defaults.data`
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `CocoaError`
    ///
    func save(to defaults: UserDefaults = .standard) throws
    {
        guard Self.leadChoices.contains(leadMinutes), Self.followUpChoices.contains(followUpMinutes)
        else { throw CocoaError(.validationMissingMandatoryProperty) }
        let data = try JSONEncoder().encode(self)
        if defaults.data(forKey: Self.key) != data
        {
            defaults.set(data, forKey: Self.key)
            if defaults === UserDefaults.standard
            { NotificationCenter.default.post(name: .planReminderContentChanged, object: nil) }
        }
    }


    static let leadChoices = [0, 5, 10, 15, 30, 60]
    static let followUpChoices = [0, 15, 30, 60, 120]
}

///
/// Plan reminder target
///
/// @section    Purpose
///     Distinguish items by owner, Card identifier and creation time
///
struct PlanReminderTarget: Codable, Hashable, Sendable
{
    let ownerID: UUID
    let cardID: Int
    let createdAt: Date?

    ///
    /// @fcn        PlanReminderTarget.key
    /// @brief      Resolve key for PlanReminderTarget
    /// @details    Qualifies the Card identifier with its owner and creation time when available
    ///
    /// @return     (String) key
    ///
    var key: String { "\(ownerID.uuidString):\(cardID):\(createdAt?.timeIntervalSinceReferenceDate.description ?? "legacy")" }

    ///
    /// @fcn        PlanReminderTarget.matches(_:)
    /// @brief      Check whether PlanReminderTarget matches
    /// @details    Evaluates `item.collectionID == ownerID && item.card.id == cardID &&
    ///             item.card.createdAt == createdAt`
    ///
    /// @param[in]  item  Item (PlanningSearchResult)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func matches(_ item: PlanningSearchResult) -> Bool
    {
        item.collectionID == ownerID && item.card.id == cardID && item.card.createdAt == createdAt
    }
}

///
/// Plan reminder event
///
/// @section    Purpose
///     Associate a reminder phase and target with a delivery time
///
struct PlanReminderEvent: Codable, Equatable
{
    ///
    /// Phase for PlanReminderEvent
    ///
    /// @section    Purpose
    ///     Identify which part of the reminder sequence is due
    ///
    enum Phase: String, Codable { case upcoming, scheduled, followUp, snoozed, recurring }
    let target: PlanReminderTarget
    let date: Date
    let anchor: Date
    let phase: Phase
    var title: String
    let body: String
    let usesAlarm: Bool
    var finishDate: Date? = nil
    var reminderOffsetMinutes: Int? = nil
    var responseSeries: UUID? = nil

    ///
    /// @fcn        PlanReminderEvent.id
    /// @brief      Identify PlanReminderEvent values
    /// @details    Uses `reminderOffsetMinutes.map`
    ///
    /// @return     (String) id
    ///
    var id: String { "plan.item.\(target.key).\(Int(anchor.timeIntervalSince1970 * 1000)).\(finishDate?.timeIntervalSince1970.description ?? "none").\(phase.rawValue)" + (reminderOffsetMinutes.map { ".before.\($0)" } ?? "") }
}

///
/// Plan reminder item
///
/// @section    Purpose
///     Provide the item state needed to evaluate reminder eligibility
///
struct PlanReminderItem
{
    let source: PlanningSearchResult
    let day: Date?
}

///
/// Plan reminder planner
///
/// @section    Purpose
///     Derive reminder events from item schedules and user preferences
///
enum PlanReminderPlanner
{
    ///
    /// @fcn        PlanReminderPlanner.items(document:library:)
    /// @brief      Resolve items for PlanReminderPlanner
    /// @details    Uses `week.collection.isActive`, `list.isArchived` and `week.dayListIDs.first`
    ///
    /// @param[in]  document  Document (PlanningCalendarDocument?)
    /// @param[in]  library   Library ([PersonalCollection])
    ///
    /// @return     ([PlanReminderItem]) items
    ///
    static func items(document: PlanningCalendarDocument?, library: [PersonalCollection]) -> [PlanReminderItem]
    {
        var result: [PlanReminderItem] = []
        for week in document?.weeks ?? [] where week.collection.isActive
        {
            for list in week.collection.lists where !list.isArchived
            {
                let dayKey = week.dayListIDs.first { $0.value == list.id }?.key
                let day = dayKey.flatMap { PlanningDate.date($0, calendar: document?.calendar ?? .current) }
                for card in list.cards where !card.isSectionDivider && !card.isOutsideActivePlan
                {
                    result.append(PlanReminderItem(source: PlanningSearchResult(
                        weekKey: week.startKey, collectionID: week.id, collectionTitle: week.rangeTitle,
                        listID: list.id, listTitle: list.title, card: card), day: day))
                }
            }
        }
        for owner in library where owner.isActive && !owner.isBrew
        {
            for list in owner.lists where !list.isArchived
            {
                for card in list.cards where !card.isSectionDivider && !card.isOutsideActivePlan
                {
                    result.append(PlanReminderItem(source: PlanningSearchResult(
                        weekKey: nil, collectionID: owner.id, collectionTitle: owner.title,
                        listID: list.id, listTitle: list.title, card: card), day: nil))
                }
            }
        }
        return result
    }


    ///
    /// @fcn        PlanReminderPlanner.timedDate(_:kind:day:calendar:)
    /// @brief      Resolve timed date for PlanReminderPlanner
    /// @details    Uses `calendar.dateComponents` and `calendar.date`
    ///
    /// @param[in]  date      Date used for the operation
    /// @param[in]  kind      Kind (CardDateKind)
    /// @param[in]  day       Planning day to use
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Date?) timed date when available
    ///
    static func timedDate(_ date: Date?, kind: CardDateKind, day: Date?, calendar: Calendar) -> Date?
    {
        guard let date, kind.includesTime else { return nil }
        guard kind == .time else { return date }
        // A time-only value needs an owning dated Day; a library item must also choose its date
        guard let day else { return nil }
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                             second: parts.second ?? 0, of: day)
    }


    ///
    /// @fcn        PlanReminderPlanner.events(items:preferences:now:calendar:)
    /// @brief      Resolve events for PlanReminderPlanner
    /// @details    Requires `preferences.enabled` before continuing
    ///
    /// @param[in]  items        Items ([PlanReminderItem])
    /// @param[in]  preferences  Preferences (PlanReminderPreferences)
    /// @param[in]  now          Reference time for comparisons
    /// @param[in]  calendar     Calendar used for local date calculations
    ///
    /// @return     ([PlanReminderEvent]) events
    ///
    static func events(items: [PlanReminderItem], preferences: PlanReminderPreferences,
                       now: Date = .now, calendar: Calendar = .current) -> [PlanReminderEvent]
    {
        guard preferences.enabled else { return [] }
        var events: [PlanReminderEvent] = []
        for item in items
        {
            let card = item.source.card
            let override = card.planReminder ?? PlanItemReminder()
            guard !card.isTitleChecked, !card.isSectionDivider, !card.isOutsideActivePlan, override.mode != .off,
                  preferences.includesNotes || card.presentation != .note else { continue }
            if let rule = override.recurrence, rule.frequency != .once {
                let target = PlanReminderTarget(ownerID: item.source.collectionID, cardID: card.id, createdAt: card.createdAt)
                let title = card.word.trimmingCharacters(in: .whitespacesAndNewlines)
                for date in rule.upcoming(after: now, calendar: calendar) {
                    events.append(PlanReminderEvent(target: target, date: date, anchor: date,
                        phase: .recurring, title: title.isEmpty ? "Your reminder" : title,
                        body: "Recurring reminder · \(item.source.listTitle)", usesAlarm: false,
                        responseSeries: rule.recordsResponses == true ? rule.responseID : nil))
                }
                continue
            }
            let start: Date?
            if override.startReminderMinutes != nil
            { start = StartReminderRules.anchor(date: card.startSchedule.intent.isFlexible ? override.timeOnlyDay : card.startDate, kind: card.startDateKind,
                reminder: override, owningDay: item.day, calendar: calendar) }
            else { start = timedDate(card.startDate, kind: card.startDateKind, day: item.day, calendar: calendar) }
            // Older saved items can retain Start offsets after removal. Finish has its own timing.
            let finish = timedDate(card.dueDate, kind: card.dueDateKind, day: item.day, calendar: calendar)
            guard let anchor = start ?? finish, anchor > .distantPast, anchor < .distantFuture else { continue }
            let target = PlanReminderTarget(ownerID: item.source.collectionID, cardID: card.id, createdAt: card.createdAt)
            let lead = override.leadMinutes ?? preferences.leadMinutes
            let followUp = override.followUpMinutes ?? preferences.followUpMinutes
            let alarm = override.mode == .alarm || (override.mode == .automatic && preferences.defaultAlarm)
            let title = card.word.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = title.isEmpty ? (card.presentation == .note ? "Your Note" : "Your next step") : title

            ///
            /// @fcn        PlanReminderPlanner.events.append(_:_:_:alarm:offset:)
            /// @brief      Append for events
            /// @details    Requires `date > now, date.timeIntervalSince1970.isFinite` before
            ///             continuing
            ///
            /// @param[in]  phase   Phase (PlanReminderEvent.Phase)
            /// @param[in]  date    Date used for the operation
            /// @param[in]  body    Body (String)
            /// @param[in]  alarm   Alarm (Bool)
            /// @param[in]  offset  Offset (Int?)
            ///
            /// @return     (Void) No return value
            ///
            func append(_ phase: PlanReminderEvent.Phase, _ date: Date, _ body: String, alarm: Bool = false, offset: Int? = nil)
            {
                guard date > now, date.timeIntervalSince1970.isFinite else { return }
                events.append(PlanReminderEvent(target: target, date: date, anchor: anchor, phase: phase,
                    title: name, body: body, usesAlarm: alarm, finishDate: finish, reminderOffsetMinutes: offset))
            }


            if start != nil, let offsets = override.startReminderMinutes
            {
                for offset in Set(offsets).sorted(by: >) where offset >= 0
                {
                    append(offset == 0 ? .scheduled : .upcoming,
                        anchor.addingTimeInterval(-Double(offset) * 60),
                        offset == 0 ? "It’s time for your next step · \(item.source.listTitle)"
                            : "Coming up in \(offset) minutes · \(item.source.listTitle)",
                        alarm: offset == 0 && alarm, offset: offset)
                }
            }
            else
            {
            if lead > 0
            {
                append(.upcoming, anchor.addingTimeInterval(-Double(min(lead, 1440)) * 60),
                       "Coming up in \(lead) minutes · \(item.source.listTitle)")
            }
            append(.scheduled, anchor,
                   start == nil ? "This item is due now · Open your plan and choose your next step"
                                : "It’s time for your next step · \(item.source.listTitle)", alarm: alarm)
            }
            if followUp > 0
            {
                let end = max(anchor, finish ?? anchor)
                append(.followUp, end.addingTimeInterval(Double(min(followUp, 1440)) * 60),
                       "Not marked complete yet · Continue, reschedule, or leave it for later")
            }
        }
        return events.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    }
}

///
/// Resolve explicit Start reminders without inventing a clock or a calendar day.
///
/// @section    Purpose
///     Evaluate start reminders against the available schedule
///
enum StartReminderRules
{
    ///
    /// @fcn        StartReminderRules.anchor(date:kind:reminder:owningDay:calendar:)
    /// @brief      Resolve anchor for StartReminderRules
    /// @details    Uses `calendar.date` and `PlanReminderPlanner.timedDate`
    ///
    /// @param[in]  date       Date used for the operation
    /// @param[in]  kind       Kind (CardDateKind)
    /// @param[in]  reminder   Reminder (PlanItemReminder)
    /// @param[in]  owningDay  Owning day (Date?)
    /// @param[in]  calendar   Calendar used for local date calculations
    ///
    /// @return     (Date?) anchor when available
    ///
    static func anchor(date: Date?, kind: CardDateKind, reminder: PlanItemReminder,
                       owningDay: Date?, calendar: Calendar) -> Date?
    {
        guard let date else { return nil }
        switch kind
        {
        case .dateAndTime: return date
        case .date:
            guard let minutes = reminder.dateOnlyTimeMinutes, (0..<1440).contains(minutes) else { return nil }
            return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date)
        case .time:
            return PlanReminderPlanner.timedDate(date, kind: .time,
                day: owningDay ?? reminder.timeOnlyDay, calendar: calendar)
        }
    }


    ///
    /// @fcn        StartReminderRules.isValid(_:kind:owningDay:flexible:)
    /// @brief      Check whether StartReminderRules is valid
    /// @details    Uses `offsets.allSatisfy` and `reminder.dateOnlyTimeMinutes.map`
    ///
    /// @param[in]  reminder   Reminder (PlanItemReminder?)
    /// @param[in]  kind       Kind (CardDateKind)
    /// @param[in]  owningDay  Owning day (Date?)
    /// @param[in]  flexible   Flexible (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isValid(_ reminder: PlanItemReminder?, kind: CardDateKind, owningDay: Date?, flexible: Bool = false) -> Bool
    {
        if let rule = reminder?.recurrence, rule.frequency != .once { return rule.valid }
        guard let reminder, let offsets = reminder.startReminderMinutes, !offsets.isEmpty, reminder.mode != .off else { return true }
        guard offsets.allSatisfy({ $0 >= 0 }), Set(offsets).count == offsets.count else { return false }
        if flexible && reminder.timeOnlyDay == nil { return false }
        if kind == .date { return reminder.dateOnlyTimeMinutes.map { (0..<1440).contains($0) } == true }
        if kind == .time { return owningDay != nil || reminder.timeOnlyDay != nil }
        return true
    }
}
