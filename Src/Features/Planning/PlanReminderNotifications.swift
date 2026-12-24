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
            status = "Plan reminders are off"
            return
        }
        let (document, items) = try Self.loadItems()
        let now = Date()
        let calendar = document?.calendar ?? .current
        var events = PlanReminderPlanner.events(items: items, preferences: preferences, now: now, calendar: calendar)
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
        let delivered = await center.deliveredNotifications()
        let staleDelivered = delivered.filter { notification in
            guard let event = Self.event(from: notification.request.content.userInfo) else { return false }
            guard let item = items.first(where: { event.target.matches($0.source) }) else { return true }
            if !preferences.enabled || item.source.card.isTitleChecked || item.source.card.planReminder?.mode == .off { return true }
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
        content.categoryIdentifier = category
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
            pending = PlanReminderResponse(target: event.target, completes: action == Self.completeAction)
        }
    }
}
