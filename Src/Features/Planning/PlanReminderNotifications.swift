// -------------------------------------------------------------------------------------------------
// @file       PlanReminderNotifications.swift
// @brief      Reconcile local Plan alerts and handle owner-qualified notification actions
// @details    Coordinates local notification requests and handles responses to delivered reminders
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI
import UserNotifications

extension Notification.Name
{
    static let planReminderContentChanged = Notification.Name("Plenact.PlanReminderContentChanged")
}

///
/// Plan reminder response
///
/// @section    Purpose
///     Represent the user's action on a delivered reminder
///
struct PlanReminderResponse: Equatable
{
    let id = UUID()
    let target: PlanReminderTarget
    let completes: Bool
}

///
/// Plan reminder notifications
///
/// @section    Purpose
///     Coordinate local notification requests and responses
///
@MainActor
final class PlanReminderNotifications: ObservableObject
{
    static let shared = PlanReminderNotifications()
    nonisolated static let trackedCategory = "PLENACT_RECURRING_RESPONSE"
    nonisolated static let acknowledgeAction = "PLENACT_ACKNOWLEDGE"
    nonisolated static let category = "PLENACT_PLAN_ITEM"
    nonisolated static let snoozeAction = "PLENACT_SNOOZE"
    nonisolated static let completeAction = "PLENACT_COMPLETE"
    nonisolated static let payloadKey = "plenactPlanItem"
    nonisolated static let snoozeKey = "Plenact.PlanReminderSnoozes.v1"
    @Published var pending: PlanReminderResponse?
    @Published var status = "Plan reminders are off"
    @Published var notificationAccess = false
    @Published var alarmAccess = false
    private var observer: NSObjectProtocol?
    private var queued: Task<Void, Never>?
    private var running = false
    private var dirty = false

    ///
    /// @fcn        PlanReminderNotifications.install
    /// @brief      Handle install for PlanReminderNotifications
    /// @details    Requires `observer == nil` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func install()
    {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .planReminderContentChanged,
            object: nil, queue: .main) { _ in
                Task { @MainActor in Self.shared.requestRefresh() }
            }
        Task
        {
            let center = UNUserNotificationCenter.current()
            var categories = await center.notificationCategories()
            categories.insert(UNNotificationCategory(identifier: Self.category, actions: [
                UNNotificationAction(identifier: Self.snoozeAction, title: "Remind me in 10 minutes"),
                UNNotificationAction(identifier: Self.completeAction, title: "Mark complete", options: [.foreground])
            ], intentIdentifiers: []))
            categories.insert(UNNotificationCategory(identifier: Self.trackedCategory, actions: [
                UNNotificationAction(identifier: Self.acknowledgeAction, title: "Acknowledge", options: [.authenticationRequired])
            ], intentIdentifiers: [], options: [.customDismissAction]))
            center.setNotificationCategories(categories)
        }
    }


    ///
    /// @fcn        PlanReminderNotifications.prepareForRemoval
    /// @brief      Prepare for removal
    /// @details    Uses `queued?.cancel`, `Task.sleep` and `PlanAlarmService.synchronize`
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in prepareForRemoval
    ///
    func prepareForRemoval() async throws {
        queued?.cancel()
        while running { try await Task.sleep(for: .milliseconds(20)) }
        queued?.cancel()
        pending = nil
        try await PlanAlarmService.synchronize(events: [])
    }


    ///
    /// @fcn        PlanReminderNotifications.requestRefresh
    /// @brief      Handle request refresh for PlanReminderNotifications
    /// @details    Uses `queued?.cancel` and `Task.sleep`
    ///
    /// @return     (Void) No return value
    ///
    func requestRefresh()
    {
        if running { dirty = true; return }
        queued?.cancel()
        queued = Task
        {
            do { try await Task.sleep(for: .milliseconds(250)) }
            catch { return }
            await refresh()
        }
    }


    ///
    /// @fcn        PlanReminderNotifications.loadItems(defaults:)
    /// @brief      Load items for PlanReminderNotifications
    /// @details    Uses `PlanningCalendarStore.load`, `PersonalCollectionStore.loadChecked` and
    ///             `PlanReminderPlanner.items`
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     ((PlanningCalendarDocument?, [PlanReminderItem])) load items
    ///
    /// @throws     Propagates errors from the throwing calls in loadItems
    ///
    static func loadItems(defaults: UserDefaults = .standard) throws -> (PlanningCalendarDocument?, [PlanReminderItem])
    {
        let document = try PlanningCalendarStore.load(from: defaults)
        let library = try PersonalCollectionStore.loadChecked(from: defaults)
        return (document, PlanReminderPlanner.items(document: document, library: library))
    }


    ///
    /// @fcn        PlanReminderNotifications.authorize(alarms:)
    /// @brief      Handle authorize for PlanReminderNotifications
    /// @details    Uses `UNUserNotificationCenter.current`, `center.notificationSettings` and
    ///             `center.requestAuthorization`
    ///
    /// @param[in]  alarms  Alarms (Bool)
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in authorize
    ///
    func authorize(alarms: Bool) async throws
    {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined
        {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
        if alarms { try await PlanAlarmService.authorize() }
        await refresh()
    }


    ///
    /// @fcn        PlanReminderNotifications.refresh
    /// @brief      Re-read persisted owners after every await-driven pass; never schedule unsaved
    ///             editor drafts
    /// @details    Sets `dirty`, `running` and `status` before returning
    ///
    /// @return     (Void) No return value
    ///
    func refresh() async
    {
        if running { dirty = true; return }
        running = true
        defer { running = false }
        repeat
        {
            dirty = false
            do { try await reconcile() }
            catch { status = "Reminders need attention: \(error.localizedDescription)" }
        }
        while dirty
    }


    ///
    /// @fcn        PlanReminderNotifications.pendingChanges(events:identifiers:authorized:)
    /// @brief      Compute the pending changes separately from notification center I/O
    /// @details    Uses `identifiers.filter`, `events.prefix` and `selected.map`
    ///
    /// @param[in]  events       Events ([PlanReminderEvent])
    /// @param[in]  identifiers  Identifiers ([String])
    /// @param[in]  authorized   Authorized (Bool)
    ///
    /// @return     ((selected: [PlanReminderEvent], stale: [String])) pending changes
    ///
    static func pendingChanges(events: [PlanReminderEvent], identifiers: [String], authorized: Bool)
        -> (selected: [PlanReminderEvent], stale: [String])
    {
        let unrelated = identifiers.filter { !$0.hasPrefix("plan.item.") }
        // Reserve room for review reminders and other app notifications.
        let capacity = max(0, 60 - unrelated.count)
        let selected = authorized ? Array(events.prefix(capacity)) : []
        let desired = Set(selected.map(\.id))
        return (selected, identifiers.filter { $0.hasPrefix("plan.item.") && !desired.contains($0) })
    }


    ///
    /// @fcn        PlanReminderNotifications.reconcile
    /// @brief      Handle reconcile for PlanReminderNotifications
    /// @details    Requires a value from `Self.event(from: notification.request.content.userInfo)`
    ///             before continuing
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in reconcile
    ///
    private func reconcile() async throws
    {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        notificationAccess = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        alarmAccess = PlanAlarmService.isAuthorized
        let preferences = try PlanReminderPreferences.load()
        if !preferences.enabled
        {
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers:
                pending.filter { $0.identifier.hasPrefix("plan.item.") }.map(\.identifier))
            let delivered = await center.deliveredNotifications()
            center.removeDeliveredNotifications(withIdentifiers:
                delivered.filter { $0.request.identifier.hasPrefix("plan.item.") }.map { $0.request.identifier })
            try await PlanAlarmService.synchronize(events: [])
            try ReminderHistoryStore.update { $0.reconcile([], now: .now) }
            status = "Plan reminders are off"
            return
        }
        let (document, items) = try Self.loadItems()
        let now = Date()
        let calendar = document?.calendar ?? .current
        var events = PlanReminderPlanner.events(items: items, preferences: preferences, now: now, calendar: calendar)
        // History failures must never block primary notifications.
        let journal = try? ReminderHistoryStore.load()
        if let journal {
            events += journal.followUps(events: events, items: items, preferences: preferences, now: now, calendar: calendar)
        }
        let savedSnoozes = try UserDefaults.standard.data(forKey: Self.snoozeKey).map {
            try JSONDecoder().decode([String: PlanReminderEvent].self, from: $0)
        } ?? [:]
        var snoozes: [String: PlanReminderEvent] = [:]
        if preferences.enabled
        {
            for (key, event) in savedSnoozes
            {
                guard let item = items.first(where: { event.target.matches($0.source) }),
                      !item.source.card.isTitleChecked, item.source.card.planReminder?.mode != .off,
                      preferences.includesNotes || item.source.card.presentation != .note else { continue }
                if let rule = item.source.card.planReminder?.recurrence, rule.frequency != .once { continue }
                let current = PlanReminderPlanner.events(items: [item], preferences: preferences,
                    now: .distantPast, calendar: calendar)
                guard current.contains(where: { $0.anchor == event.anchor && $0.finishDate == event.finishDate }) else { continue }
                var refreshed = event
                refreshed.title = item.source.card.word
                snoozes[key] = refreshed
                events.removeAll { $0.target == event.target && $0.anchor == event.anchor && $0.date <= event.date }
                if refreshed.date > now { events.append(refreshed) }
            }
        }
        if snoozes != savedSnoozes
        {
            UserDefaults.standard.set(try JSONEncoder().encode(snoozes), forKey: Self.snoozeKey)
        }
        events.sort { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        let alarmEvents = events.filter { $0.usesAlarm && alarmAccess }
        var alarmError: String?
        do { try await PlanAlarmService.synchronize(events: alarmEvents) }
        catch { alarmError = error.localizedDescription }
        let notificationEvents = events.filter { !$0.usesAlarm || !alarmAccess }
        let pending = await center.pendingNotificationRequests()
        let (selected, stale) = Self.pendingChanges(events: notificationEvents,
            identifiers: pending.map(\.identifier), authorized: notificationAccess)
        center.removePendingNotificationRequests(withIdentifiers: stale)
        for event in selected
        {
            let request = try Self.request(for: event)
            if let existing = pending.first(where: { $0.identifier == event.id }),
               existing.content == request.content,
               (existing.trigger as? UNCalendarNotificationTrigger)?.dateComponents
                == (request.trigger as? UNCalendarNotificationTrigger)?.dateComponents { continue }
            try await center.add(request)
        }
        var historyUnavailable = false
        do { try ReminderHistoryStore.update { $0.reconcile(selected, now: now) } }
        catch { historyUnavailable = true }
        let delivered = await center.deliveredNotifications()
        let staleDelivered = delivered.filter { notification in
            guard let event = Self.event(from: notification.request.content.userInfo) else { return false }
            guard let item = items.first(where: { event.target.matches($0.source) }) else { return true }
            if !preferences.enabled || item.source.card.isTitleChecked || item.source.card.planReminder?.mode == .off { return true }
            if let rule = item.source.card.planReminder?.recurrence, rule.frequency != .once {
                let series = rule.recordsResponses == true ? rule.responseID : nil
                return event.responseSeries != series || (event.phase != .recurring && !(event.phase == .followUp && series != nil))
                    || !preferences.includesNotes && item.source.card.presentation == .note
                    || !rule.slots(on: event.anchor, calendar: calendar).contains(event.anchor)
                    || rule.completed.contains(PlanRecurrence.key(event.anchor, calendar: calendar))
            }
            if event.phase == .recurring || event.responseSeries != nil { return true }
            return !PlanReminderPlanner.events(items: [item], preferences: preferences,
                now: .distantPast, calendar: calendar).contains { $0.anchor == event.anchor && $0.finishDate == event.finishDate }
        }
        center.removeDeliveredNotifications(withIdentifiers: staleDelivered.map { $0.request.identifier })
        guard preferences.enabled else { status = "Plan reminders are off"; return }
        let confirmedAlarms = alarmError == nil ? alarmEvents : []
        let count = selected.count + confirmedAlarms.count
        if !notificationAccess && confirmedAlarms.isEmpty
        {
            status = "Notifications are not enabled for Plenact · Open iPhone Settings to allow them"
        }
        else if let last = (selected + confirmedAlarms).map(\.date).max()
        {
            status = "\(count) alerts scheduled through \(last.formatted(date: .abbreviated, time: .shortened)) · Open Plenact regularly to refresh upcoming alerts"
        }
        else { status = "No upcoming alerts · Add a Start schedule and reminder times to a Card or Note" }
        if !notificationAccess && !confirmedAlarms.isEmpty
        { status += "\nNotifications are off · Early reminders and follow-ups cannot be delivered" }
        if historyUnavailable { status += "\nResponse history is unavailable. Check your follow-up settings." }
        if let alarmError { status += "\nSome alarms could not be set: \(alarmError). Open this screen to retry" }
        if events.contains(where: \.usesAlarm), !alarmAccess
        {
            status += "\nAlarm access is unavailable · At-time notifications are used instead"
        }
    }


    ///
    /// @fcn        PlanReminderNotifications.request(for:)
    /// @brief      Resolve request for PlanReminderNotifications
    /// @details    Uses `calendar.dateComponents`
    ///
    /// @param[in]  event  Event (PlanReminderEvent)
    ///
    /// @return     (UNNotificationRequest) request
    ///
    /// @throws     Propagates errors from the throwing calls in request
    ///
    static func request(for event: PlanReminderEvent) throws -> UNNotificationRequest
    {
        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = event.body
        content.sound = .default
        // The ordinary completion action closes the entire Card. Open recurring alerts for individual check-offs.
        if event.responseSeries != nil { content.categoryIdentifier = trackedCategory }
        else if event.phase != .recurring { content.categoryIdentifier = category }
        content.threadIdentifier = event.target.key
        content.userInfo = [payloadKey: try JSONEncoder().encode(event)]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: event.date)
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        return UNNotificationRequest(identifier: event.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }


    ///
    /// @fcn        PlanReminderNotifications.event(from:)
    /// @brief      Resolve event for PlanReminderNotifications
    /// @details    Requires a value from `info[payloadKey] as? Data` before continuing
    ///
    /// @param[in]  info  Info ([AnyHashable: Any])
    ///
    /// @return     (PlanReminderEvent?) event when available
    ///
    nonisolated static func event(from info: [AnyHashable: Any]) -> PlanReminderEvent?
    {
        guard let data = info[payloadKey] as? Data else { return nil }
        return try? JSONDecoder().decode(PlanReminderEvent.self, from: data)
    }


    ///
    /// @fcn        PlanReminderNotifications.handle(info:action:)
    /// @brief      Process a response to a plan reminder
    /// @details    Requires a value from `Self.event(from: info)` before continuing
    ///
    /// @param[in]  info    Info ([AnyHashable: Any])
    /// @param[in]  action  Action (String)
    ///
    /// @return     (Void) No return value
    ///
    func handle(info: [AnyHashable: Any], action: String) async
    {
        guard let event = Self.event(from: info) else { return }
        if let series = event.responseSeries {
            let response: ReminderJournal.Action
            switch action {
            case Self.acknowledgeAction: response = .acknowledged
            case UNNotificationDismissActionIdentifier: response = .dismissed
            case UNNotificationDefaultActionIdentifier: response = .opened
            default: return
            }
            let time = Date.now
            do {
                let (_, items) = try Self.loadItems()
                if let rule = items.first(where: { event.target.matches($0.source) })?.source.card.planReminder?.recurrence,
                   rule.frequency != .once, rule.recordsResponses == true, rule.responseID == series {
                    try ReminderHistoryStore.update {
                        $0.record(response, series: series, anchor: event.anchor, time: time, followUp: event.phase == .followUp)
                    }
                    await refresh()
                }
            } catch { status = "Could not save the reminder response" }
            if response == .opened { pending = PlanReminderResponse(target: event.target, completes: false) }
            return
        }
        if action == Self.snoozeAction
        {
            do
            {
                let (_, items) = try Self.loadItems()
                guard let item = items.first(where: { event.target.matches($0.source) }),
                      !item.source.card.isTitleChecked else { return }
                var values = try UserDefaults.standard.data(forKey: Self.snoozeKey).map {
                    try JSONDecoder().decode([String: PlanReminderEvent].self, from: $0)
                } ?? [:]
                values[event.target.key] = PlanReminderEvent(target: event.target, date: .now.addingTimeInterval(600),
                    anchor: event.anchor, phase: .snoozed, title: item.source.card.word,
                    body: "A little reminder · Your next useful step is here when you’re ready", usesAlarm: false, finishDate: event.finishDate)
                UserDefaults.standard.set(try JSONEncoder().encode(values), forKey: Self.snoozeKey)
                await refresh()
            }
            catch { status = "Could not snooze this reminder: \(error.localizedDescription)" }
        }
        else if action != UNNotificationDismissActionIdentifier
        {
            pending = PlanReminderResponse(target: event.target, completes: action == Self.completeAction && event.phase != .recurring)
        }
    }
}


///
/// Local evidence for recurring notifications
///
/// @section    Purpose
///     Keep system responses separate from self-reported checkmarks and delivery assumptions
///
struct ReminderJournal: Codable, Equatable
{
    ///
    /// Observable interactions
    ///
    /// @section    Purpose
    ///     Distinguish notification actions from manual edits
    ///
    enum Action: String, Codable
    {
        case opened = "Opened"
        case dismissed = "Dismissed"
        case acknowledged = "Acknowledged"
        case checked = "Marked complete"
        case reopened = "Reopened"
    }

    ///
    /// Timestamped response
    ///
    /// @section    Purpose
    ///     Preserve corrections and distinguish the follow-up from the original
    ///
    struct Response: Codable, Equatable
    {
        let action: Action
        let time: Date
        let followUp: Bool
    }

    ///
    /// Evidence for one scheduled time
    ///
    /// @section    Purpose
    ///     Store no Card titles or message content on disk
    ///
    struct Entry: Codable, Equatable
    {
        let series: UUID
        let anchor: Date
        var queued = false
        var followAt: Date?
        var responses: [Response] = []
    }

    var entries: [Entry] = []

    ///
    /// @fcn        ReminderJournal.record(_:series:anchor:time:followUp:)
    /// @brief      Append an observed action to its exact occurrence
    /// @details    Keep a manual check-off even when notifications were unavailable
    ///
    /// @param[in]  action    Observed interaction
    /// @param[in]  series    Tracking identifier
    /// @param[in]  anchor    Original scheduled instant
    /// @param[in]  time      Recorded response instant
    /// @param[in]  followUp  Whether the follow-up was acted on
    ///
    /// @return     (Void) Updates the local timeline
    ///
    mutating func record(_ action: Action, series: UUID, anchor: Date, time: Date = .now, followUp: Bool = false)
    {
        let index = entries.firstIndex { $0.series == series && $0.anchor == anchor } ?? entries.count
        if index == entries.count { entries.append(Entry(series: series, anchor: anchor)) }
        let response = Response(action: action, time: time, followUp: followUp)
        if entries[index].responses.last != response { entries[index].responses.append(response) }
    }


    ///
    /// @fcn        ReminderJournal.reconcile(_:now:)
    /// @brief      Reflect the actual notification queue after scheduling
    /// @details    Drop canceled future times and retain at most ninety days of past entries
    ///
    /// @param[in]  requests  Accepted recurring requests
    /// @param[in]  now       Refresh instant
    ///
    /// @return     (Void) Replaces future queue evidence
    ///
    mutating func reconcile(_ requests: [PlanReminderEvent], now: Date)
    {
        entries.removeAll { $0.anchor < now.addingTimeInterval(-90 * 86400) }
        for index in entries.indices {
            if entries[index].anchor > now { entries[index].queued = false }
            if let next = entries[index].followAt, next > now { entries[index].followAt = nil }
        }
        for event in requests {
            guard let series = event.responseSeries else { continue }
            let index = entries.firstIndex { $0.series == series && $0.anchor == event.anchor } ?? entries.count
            if index == entries.count { entries.append(Entry(series: series, anchor: event.anchor)) }
            if event.phase == .recurring { entries[index].queued = true }
            else if event.phase == .followUp { entries[index].followAt = event.date }
        }
        entries.removeAll { !$0.queued && $0.responses.isEmpty && $0.followAt == nil }
    }


    ///
    /// @fcn        ReminderJournal.report(series:title:days:now:calendar:)
    /// @brief      Format the selected item's local activity
    /// @details    Distinguish queued times, observed responses and manually recorded changes
    ///
    /// @param[in]  series    Item tracking identifier
    /// @param[in]  title     Current Card or Note title
    /// @param[in]  days      Number of calendar days including today
    /// @param[in]  now       Report cutoff
    /// @param[in]  calendar  Reporting calendar and time zone
    ///
    /// @return     (String?) Plain text for preview and sharing when entries exist
    ///
    func report(series: UUID, title: String, days: Int, now: Date = .now, calendar: Calendar = .current) -> String?
    {
        guard (1...90).contains(days),
              let start = calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: now)) else { return nil }
        let rows = entries.filter { $0.series == series && $0.anchor >= start && $0.anchor <= now }
            .sorted { $0.anchor > $1.anchor }
        guard !rows.isEmpty else { return nil }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = calendar.timeZone
        stamp.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        let unanswered = rows.filter { $0.responses.isEmpty }.count
        let counts = [Action.opened, .acknowledged, .dismissed].map { action in
            let count = rows.filter { row in row.responses.contains { $0.action == action } }.count
            return "\(action.rawValue) \(count)"
        }.joined(separator: " · ")
        let checked = rows.filter { row in
            row.responses.last(where: { $0.action == .checked || $0.action == .reopened })?.action == .checked
        }.count
        var lines = ["Plenact · Reminder responses", title, "\(stamp.string(from: start)) – \(stamp.string(from: now))",
                     "\(rows.count) recorded times · \(checked) marked complete · \(unanswered) without a recorded response",
                     counts,
                     "Local records may be incomplete. Queuing does not confirm delivery. No response does not mean ignored. Checkmarks are self-reported and cannot confirm medication use."]
        for row in rows {
            lines.append("\n\(stamp.string(from: row.anchor)) · \(row.queued ? "Queued" : "Scheduled time")")
            if let next = row.followAt, next <= now { lines.append("Follow-up queued for \(stamp.string(from: next))") }
            if row.responses.isEmpty { lines.append("No response recorded") }
            for response in row.responses {
                lines.append("\(response.action.rawValue)\(response.followUp ? " (follow-up)" : "") · \(stamp.string(from: response.time))")
            }
        }
        return lines.joined(separator: "\n")
    }


    ///
    /// @fcn        ReminderJournal.followUps(events:items:preferences:now:calendar:)
    /// @brief      Prepare one optional follow-up for each unanswered time
    /// @details    Recheck eligibility and keep pending follow-ups across a foreground refresh
    ///
    /// @param[in]  events       Upcoming primary notifications
    /// @param[in]  items        Active records
    /// @param[in]  preferences  Plan notification preferences
    /// @param[in]  now          Reconciliation instant
    /// @param[in]  calendar     Local calendar
    ///
    /// @return     ([PlanReminderEvent]) Follow-ups eligible for the shared notification queue
    ///
    func followUps(events: [PlanReminderEvent], items: [PlanReminderItem], preferences: PlanReminderPreferences,
                   now: Date, calendar: Calendar) -> [PlanReminderEvent]
    {
        guard preferences.enabled else { return [] }
        var result: [PlanReminderEvent] = []
        for item in items {
            let card = item.source.card
            guard let reminder = card.planReminder, let rule = reminder.recurrence,
                  let series = rule.responseID, rule.recordsResponses == true, rule.frequency != .once,
                  let minutes = rule.responseDelay, [5, 10, 15, 30].contains(minutes),
                  !card.isTitleChecked, !card.isOutsideActivePlan, !card.isSectionDivider,
                  reminder.mode != .off, preferences.includesNotes || card.presentation != .note else { continue }
            let target = PlanReminderTarget(ownerID: item.source.collectionID, cardID: card.id, createdAt: card.createdAt)
            let delay = Double(minutes * 60)
            let recent = entries.filter { $0.series == series && $0.anchor > now.addingTimeInterval(-delay) }
            var anchors = Set(events.filter { $0.responseSeries == series && $0.target == target && $0.phase == .recurring }.map(\.anchor))
            for row in recent where row.queued && row.anchor <= now {
                if rule.slots(on: row.anchor, calendar: calendar).contains(row.anchor) { anchors.insert(row.anchor) }
            }
            for anchor in anchors.sorted() {
                let date = anchor.addingTimeInterval(delay)
                guard date > now, !rule.completed.contains(PlanRecurrence.key(anchor, calendar: calendar)),
                      !recent.contains(where: { $0.anchor == anchor && !$0.responses.isEmpty }),
                      !anchors.contains(where: { $0 > anchor && $0 <= date }) else { continue }
                result.append(PlanReminderEvent(target: target, date: date, anchor: anchor, phase: .followUp,
                    title: "Reminder follow-up", body: "Open Plenact to review your earlier reminder.",
                    usesAlarm: false, responseSeries: series))
            }
        }
        return result
    }
}

///
/// Protected local response storage
///
/// @section    Purpose
///     Keep notification activity outside shared Card data and portable exports
///
@MainActor
enum ReminderHistoryStore
{
    nonisolated static let folder = URL.applicationSupportDirectory.appending(path: "ReminderHistory", directoryHint: .isDirectory)

    ///
    /// @fcn        ReminderHistoryStore.load(in:)
    /// @brief      Read recorded responses for this installation
    /// @details    Only a missing file represents an empty journal
    ///
    /// @param[in]  directory  Private installation folder or isolated test directory
    ///
    /// @return     (ReminderJournal) Stored records
    ///
    /// @throws     The existing file is inaccessible or malformed
    ///
    static func load(in directory: URL = folder) throws -> ReminderJournal
    {
        let file = directory.appending(path: "responses.json")
        do { return try JSONDecoder().decode(ReminderJournal.self, from: Data(contentsOf: file)) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return ReminderJournal() }
    }


    ///
    /// @fcn        ReminderHistoryStore.update(in:_:)
    /// @brief      Commit one synchronous read-modify-write on the main actor
    /// @details    Protect the journal after first unlock and exclude it from device backups
    ///
    /// @param[in]  location  Private installation folder or isolated test directory
    /// @param[in]  edit      Changes to apply
    ///
    /// @return     (Void) Persists changed entries atomically
    ///
    /// @throws     Loading, protection or writing fails
    ///
    static func update(in location: URL = folder, _ edit: (inout ReminderJournal) -> Void) throws
    {
        let previous = try load(in: location)
        var journal = previous
        edit(&journal)
        guard journal != previous else { return }
        let file = location.appending(path: "responses.json")
        var directory = location
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        try JSONEncoder().encode(journal).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
