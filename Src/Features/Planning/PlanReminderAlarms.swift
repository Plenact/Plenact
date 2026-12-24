// -------------------------------------------------------------------------------------------------
// @file       PlanReminderAlarms.swift
// @brief      Optional system alarms on iOS 26 and later, with separately requested authorization
// @details    Connects scheduled alarms to metadata and the intent that opens a reminder target
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI
import CryptoKit
#if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
import AlarmKit
import AppIntents
#endif

///
/// Plan alarm service
///
/// @section    Purpose
///     Coordinate system alarms for planning reminders
///
@MainActor
enum PlanAlarmService
{
    ///
    /// @fcn        PlanAlarmService.isSupported
    /// @brief      Check whether PlanAlarmService is supported
    /// @details    Uses `canImport`, `targetEnvironment` and `available`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static var isSupported: Bool
    {
        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst) && !targetEnvironment(simulator)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    ///
    /// @fcn        PlanAlarmService.isAuthorized
    /// @brief      Check whether PlanAlarmService is authorized
    /// @details    Uses `canImport`, `targetEnvironment` and `available`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static var isAuthorized: Bool
    {
        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) { return AlarmManager.shared.authorizationState == .authorized }
        #endif
        return false
    }

    ///
    /// @fcn        PlanAlarmService.authorize
    /// @brief      Handle authorize for PlanAlarmService
    /// @details    Requires `isSupported` before continuing
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in authorize
    ///
    static func authorize() async throws
    {
        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
        guard isSupported else { return }
        if #available(iOS 26.0, *), AlarmManager.shared.authorizationState == .notDetermined
        { _ = try await AlarmManager.shared.requestAuthorization() }
        #endif
    }


    ///
    /// @fcn        PlanAlarmService.synchronize(events:)
    /// @brief      Handle synchronize for PlanAlarmService
    /// @details    Uses `canImport`, `targetEnvironment` and `available`
    ///
    /// @param[in]  events  Events ([PlanReminderEvent])
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in synchronize
    ///
    static func synchronize(events: [PlanReminderEvent]) async throws
    {
        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *), AlarmManager.shared.authorizationState == .authorized
        {
            try await synchronizeAvailable(events: events)
        }
        #endif
    }


    #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)

    ///
    /// @fcn        PlanAlarmService.synchronizeAvailable(events:)
    /// @brief      Handle synchronize available for PlanAlarmService
    /// @details    Uses `events.map`, `UserDefaults.standard.dictionary` and `manager.cancel`
    ///
    /// @param[in]  events  Events ([PlanReminderEvent])
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in synchronizeAvailable
    ///
    @available(iOS 26.0, *)
    private static func synchronizeAvailable(events: [PlanReminderEvent]) async throws
    {
        let manager = AlarmManager.shared
        let existing = try manager.alarms
        let desired = Dictionary(events.map { (alarmID($0), $0) }, uniquingKeysWith: { first, _ in first })
        let key = "Plenact.PlanAlarmSignatures.v1"
        let previous = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        var signatures: [String: String] = [:]
        for alarm in existing where desired[alarm.id] == nil { try manager.cancel(id: alarm.id) }
        for (id, event) in desired.sorted(by: { $0.value.date < $1.value.date })
        {
            let signature = "\(event.date.timeIntervalSince1970):\(event.title)"
            if existing.contains(where: { $0.id == id }), previous[id.uuidString] == signature
            {
                signatures[id.uuidString] = signature
                continue
            }
            if existing.contains(where: { $0.id == id }) { try manager.cancel(id: id) }
            let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: event.title),
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
                secondaryButton: AlarmButton(text: "Open Plenact", textColor: .white, systemImageName: "arrow.up.right"),
                secondaryButtonBehavior: .custom)
            let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                metadata: PlanAlarmMetadata(target: event.target), tintColor: .teal)
            let configuration = AlarmManager.AlarmConfiguration.alarm(schedule: .fixed(event.date),
                attributes: attributes, secondaryIntent: OpenPlanReminderIntent(target: event.target))
            _ = try await manager.schedule(id: id, configuration: configuration)
            signatures[id.uuidString] = signature
        }
        if signatures != previous { UserDefaults.standard.set(signatures, forKey: key) }
    }


    ///
    /// @fcn        PlanAlarmService.alarmID(_:)
    /// @brief      Resolve alarm ID for PlanAlarmService
    /// @details    Uses `SHA256.hash`
    ///
    /// @param[in]  event  Event (PlanReminderEvent)
    ///
    /// @return     (UUID) alarm ID
    ///
    private static func alarmID(_ event: PlanReminderEvent) -> UUID
    {
        let bytes = Array(SHA256.hash(data: Data(event.id.utf8)).prefix(16))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
    #endif
}

#if canImport(AlarmKit) && !targetEnvironment(macCatalyst)

///
/// Plan alarm metadata
///
/// @section    Purpose
///     Identify the planning target associated with a system alarm
///
@available(iOS 26.0, *)
struct PlanAlarmMetadata: AlarmMetadata
{
    let target: PlanReminderTarget
}

///
/// Open plan reminder intent
///
/// @section    Purpose
///     Route a system alarm action back to the intended item
///
@available(iOS 26.0, *)
struct OpenPlanReminderIntent: LiveActivityIntent
{
    static var title: LocalizedStringResource = "Open Plan item"
    static var openAppWhenRun: Bool = true
    @Parameter(title: "Plan item") var payload: String

    ///
    /// @fcn        OpenPlanReminderIntent.init
    /// @brief      Initialize OpenPlanReminderIntent
    /// @details    Sets `payload` before returning
    ///
    /// @return     (OpenPlanReminderIntent) Initialized instance
    ///
    init() { payload = "" }


    ///
    /// @fcn        OpenPlanReminderIntent.init(target:)
    /// @brief      Initialize OpenPlanReminderIntent
    /// @details    Sets `payload` before returning
    ///
    /// @param[in]  target  Target (PlanReminderTarget)
    ///
    /// @return     (OpenPlanReminderIntent) Initialized instance
    ///
    init(target: PlanReminderTarget)
    {
        payload = (try? JSONEncoder().encode(target).base64EncodedString()) ?? ""
    }


    ///
    /// @fcn        OpenPlanReminderIntent.perform
    /// @brief      Open the planning item associated with the reminder
    /// @details    Uses `MainActor.run`
    ///
    /// @return     (some IntentResult) perform
    ///
    /// @throws     Propagates errors from the throwing calls in perform
    ///
    func perform() async throws -> some IntentResult
    {
        if let data = Data(base64Encoded: payload), let target = try? JSONDecoder().decode(PlanReminderTarget.self, from: data)
        {
            await MainActor.run
            {
                PlanReminderNotifications.shared.pending = PlanReminderResponse(target: target, completes: false)
            }
        }
        return .result()
    }
}
#endif
