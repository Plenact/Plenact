// -------------------------------------------------------------------------------------------------
// @file       CalendarStore.swift
// @brief      Validated dated workspace persistence
// @details    Loads versioned calendar documents and saves complete owner snapshots through
//             explicit checked operations
//
// -------------------------------------------------------------------------------------------------
import CryptoKit
import SwiftUI


///
/// Persists validated dated calendar documents
///
/// @section    Purpose
///     Checks document versions and owner uniqueness on load and uses checked writes for retained
///     Week snapshots
///
enum PlanningCalendarStore
{
    static let key = "Plenact.CalendarWeeks.v1"         /* Persistence lookup key */


    ///
    /// @fcn        PlanningCalendarStore.load(from:)
    /// @brief      Read and validate the retained planning calendar
    /// @details    Returns nil for absent storage and rejects malformed encoding, unsupported
    ///             versions, duplicate week identities, or a missing current week
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (PlanningCalendarDocument?) validated document, or nil when no saved value
    ///             exists
    ///
    /// @throws     Explicit failures include `CocoaError(.coderReadCorrupt)`. Errors from throwing
    ///             dependencies propagate unless handled within this operation
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> PlanningCalendarDocument?
    {
        guard let data = try WorkspacePayload.read(key, in: defaults) else
        {
            return nil
        }

        let result =                                                            /* Calendar for date calculations */
            try JSONDecoder().decode(PlanningCalendarDocument.self, from: data)

        guard result.version == 1, (1 ... 7).contains(result.firstWeekday),
        Set(result.weeks.map(\.startKey)).count == result.weeks.count,
        Set(result.weeks.map(\.id)).count == result.weeks.count,
        result.weeks.contains(where:
            {
                $0.startKey == result.currentWeekKey
            })
        else
        {
            throw CocoaError(.coderReadCorrupt)
        }

        return result
    }


    ///
    /// @fcn        PlanningCalendarStore.save(_:to:)
    /// @brief      Save a calendar without overwriting unreadable retained data
    /// @details    Loads the existing value first so corruption or unsupported data is surfaced
    ///             before the encoded replacement is written
    ///
    /// @param[in]  document  Retained document containing the operation's current workspace records
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func save(_ document: PlanningCalendarDocument, to defaults: UserDefaults = .standard) throws
    {
        // Retained corrupt or unsupported data must not be silently overwritten
        #if DEBUG
        PerformanceStack.sample("save")
        #endif
        let previous = try load(from: defaults)
        if previous == document { return }
        let data = try JSONEncoder().encode(document)
        let history = try DayListHistoryStore.recording(from: previous, to: document, defaults: defaults)
        try WorkspacePayload.write(data, key: key, history: history, in: defaults)
        ActivitySavedOrderStore.record(previous: previous?.weeks.map(\.collection) ?? [],
            current: document.weeks.map(\.collection), defaults: defaults)
        if defaults === UserDefaults.standard
        { NotificationCenter.default.post(name: .planReminderContentChanged, object: nil) }
    }
}
