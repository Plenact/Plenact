// --------------------------------------------------------------------------------------------------
// @file PlanReminderModels.swift
// @brief Saved reminder choices and deterministic owner-qualified scheduled activity planning
// --------------------------------------------------------------------------------------------------
import Foundation

struct PlanItemReminder: Codable, Hashable, Sendable
{
    enum Mode: String, Codable, CaseIterable, Identifiable, Sendable
    {
        case automatic, off, notification, alarm
        var id: String { rawValue }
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
    var timeOnlyDay: Date? = nil

    init(mode: Mode = .automatic, leadMinutes: Int? = nil, followUpMinutes: Int? = nil)
    {
        self.mode = mode; self.leadMinutes = leadMinutes; self.followUpMinutes = followUpMinutes
    }
    private enum CodingKeys: String, CodingKey { case mode, leadMinutes, followUpMinutes, startReminderMinutes, dateOnlyTimeMinutes, timeOnlyDay }
    init(from decoder: Decoder) throws
    {
        let values = try decoder.container(keyedBy: CodingKeys.self)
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

struct PlanReminderPreferences: Codable, Equatable
{
    static let key = "Plenact.PlanReminders.v1"
    var enabled = false
    var leadMinutes = 10
    var followUpMinutes = 0
    var defaultAlarm = false
    var includesNotes = true

    init() { }
    private enum CodingKeys: String, CodingKey
    { case enabled, leadMinutes, followUpMinutes, defaultAlarm, includesNotes }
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

    static func load(from defaults: UserDefaults = .standard) throws -> Self
    {
        guard let data = defaults.data(forKey: key) else { return Self() }
        return try JSONDecoder().decode(Self.self, from: data)
    }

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

struct PlanReminderTarget: Codable, Hashable, Sendable
{
    let ownerID: UUID
    let cardID: Int
    let createdAt: Date?
    var key: String { "\(ownerID.uuidString):\(cardID):\(createdAt?.timeIntervalSinceReferenceDate.description ?? "legacy")" }

    func matches(_ item: PlanningSearchResult) -> Bool
    {
        item.collectionID == ownerID && item.card.id == cardID && item.card.createdAt == createdAt
    }
}

struct PlanReminderEvent: Codable, Equatable
{
    enum Phase: String, Codable { case upcoming, scheduled, followUp, snoozed }
    let target: PlanReminderTarget
    let date: Date
    let anchor: Date
    let phase: Phase
    var title: String
    let body: String
    let usesAlarm: Bool
    var finishDate: Date? = nil
    var reminderOffsetMinutes: Int? = nil
    var id: String { "plan.item.\(target.key).\(Int(anchor.timeIntervalSince1970 * 1000)).\(finishDate?.timeIntervalSince1970.description ?? "none").\(phase.rawValue)" + (reminderOffsetMinutes.map { ".before.\($0)" } ?? "") }
}

struct PlanReminderItem
{
    let source: PlanningSearchResult
    let day: Date?
}

enum PlanReminderPlanner
{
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

/// Resolve explicit Start reminders without inventing a clock or a calendar day.
enum StartReminderRules
{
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
    static func isValid(_ reminder: PlanItemReminder?, kind: CardDateKind, owningDay: Date?, flexible: Bool = false) -> Bool
    {
        guard let reminder, let offsets = reminder.startReminderMinutes, !offsets.isEmpty, reminder.mode != .off else { return true }
        guard offsets.allSatisfy({ $0 >= 0 }), Set(offsets).count == offsets.count else { return false }
        if flexible && reminder.timeOnlyDay == nil { return false }
        if kind == .date { return reminder.dateOnlyTimeMinutes.map { (0..<1440).contains($0) } == true }
        if kind == .time { return owningDay != nil || reminder.timeOnlyDay != nil }
        return true
    }
}
