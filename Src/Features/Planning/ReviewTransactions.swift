// -------------------------------------------------------------------------------------------------
// @file       ReviewTransactions.swift
// @brief      Recovery boundary for multi-store review mutations
// @details    Retains original preference bytes before changing source content or review progress
//             and restores interrupted operations before normal use
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Protects multi-store review decisions with recovery state
///
/// @section    Purpose
///     Records original preferences before mutation and clears the transaction only after source
///     content and review progress have both saved
///
@MainActor
enum DailyReviewTransaction
{
    ///
    /// Save failure for DailyReviewTransaction
    ///
    /// @section    Purpose
    ///     Identify the failed persistence or recovery stage without exposing saved user content
    ///
    enum SaveFailure: String, LocalizedError
    {
        case pendingRecovery, prepareRecovery, restoreContent, finishRecovery
        case saveChanges, finishSave

        ///
        /// @fcn        DailyReviewTransaction.SaveFailure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `pendingRecovery`,
        ///             `prepareRecovery` and `restoreContent`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String?
        {
            switch self
            {
            case .pendingRecovery:
                """
                A previous save needs recovery before this change can be saved. \
                [save: pending-recovery]
                """
            case .prepareRecovery:
                "The recovery copy could not be saved. [save: prepare-recovery]"
            case .restoreContent:
                "The previous content could not be restored to storage. [save: restore-content]"
            case .finishRecovery:
                "Recovery could not be finalized. [save: finish-recovery]"
            case .saveChanges:
                "The changes could not be committed to storage. [save: commit-changes]"
            case .finishSave:
                "The save could not be finalized. [save: finish-save]"
            }
        }
    }

    static let key  = "Plenact.DailyReviewTransaction.v1"       /* Lookup or persistence key   */
    static let keys = [                                         /* Keys used by this operation */
        PlanningCalendarStore.key, "Plenact.Board.v1", "Plenact.PersonalCollections.v1",
            "Plenact.SavedCardIDs.v1", ActivitySavedOrderStore.key,
        DailyPlanStore.key, WeeklyReviewStore.key, DayListHistoryStore.key
    ]


    ///
    /// @fcn        DailyReviewTransaction.begin(in:additionalKeys:)
    /// @brief      Capture preferences before a checked review transaction
    /// @details    Snapshots the core keys and explicitly allowed additional keys into a recovery
    ///             journal before mutation begins
    ///
    /// @param[in]  defaults        Preferences store used for this operation
    /// @param[in]  additionalKeys  Additional explicitly allowed preference keys to include in the
    ///                             recovery journal
    ///
    /// @return     (Data) encoded recovery journal capturing the allowed preference keys and their
    ///             prior values
    ///
    /// @throws     SaveFailure identifies the failed save stage. Errors from throwing dependencies
    ///             propagate unless handled within this operation
    ///
    static func begin(in defaults: UserDefaults = .standard, additionalKeys: [String] = []) throws -> Data
    {
        guard defaults.object(forKey: key) == nil else
        {
            throw SaveFailure.pendingRecovery
        }

        var previous: [String: Any] = [:]       /* Previous value for comparison */

        guard Set(additionalKeys).isSubset(of: ["Plenact.LibraryImportant.v1", PlanningRoutineStore.key]) else
        {
            throw SaveFailure.prepareRecovery
        }

        let capturedKeys = Array(Set(keys + additionalKeys))    /* Captured keys */

        for name in capturedKeys
        {
            previous[name] = defaults.object(forKey: name)
        }

        let data = try PropertyListSerialization.data(          /* Encoded or loaded bytes */
            fromPropertyList: ["version": 1, "previous": try WorkspacePayload.decodeDomain(previous, in: defaults), "keys": capturedKeys], format: .binary, options: 0)

        // Keep a pending journal on uncertain synchronization so retries must recover first.
        guard let stored = try? WorkspacePayload.prepare(data, key: key, in: defaults) else
        {
            throw SaveFailure.prepareRecovery
        }
        defaults.set(stored, forKey: key)
        guard defaults.synchronize(), defaults.data(forKey: key) == stored else
        {
            throw SaveFailure.prepareRecovery
        }

        return data
    }


    ///
    /// @fcn        DailyReviewTransaction.recover(in:)
    /// @brief      Restore a retained review transaction snapshot
    /// @details    Validates journal keys and restores their captured values; legacy journals use
    ///             the original key set so uncaptured preferences are preserved
    ///
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Explicit failures include `CocoaError(.fileReadCorruptFile)`,
    ///             `CocoaError(.fileWriteUnknown)`. Errors from throwing dependencies propagate
    ///             unless handled within this operation
    ///
    static func recover(in defaults: UserDefaults = .standard) throws
    {
        guard defaults.object(forKey: key) != nil else
        {
            return
        }

        guard let data = try WorkspacePayload.read(key, in: defaults),
        let snapshot = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
        snapshot["version"] as? Int == 1,
        let previous = snapshot["previous"] as? [String: Any]
        else
        {
            throw CocoaError(.fileReadCorruptFile)
        }

        let capturedKeys = snapshot["keys"] as? [String] ?? keys        /* Captured keys */

        guard Set(keys.filter { $0 != DayListHistoryStore.key && $0 != ActivitySavedOrderStore.key }).isSubset(of: Set(capturedKeys)),
        Set(capturedKeys).isSubset(of: Set(keys + ["Plenact.LibraryImportant.v1", PlanningRoutineStore.key])),
        Set(previous.keys).isSubset(of: Set(capturedKeys))
        else
        {
            throw CocoaError(.fileReadCorruptFile)
        }

        let restored = try WorkspacePayload.encodeDomain(previous, in: defaults)
        for name in capturedKeys
        {
            if let value = restored[name]
            {
                defaults.set(value, forKey: name)
            }
            else
            {
                defaults.removeObject(forKey: name)
            }
        }

        guard defaults.synchronize(), capturedKeys.allSatisfy({
            let actual = defaults.object(forKey: $0)
            guard let expected = restored[$0] as? NSObject else { return actual == nil }
            return expected.isEqual(actual)
        }) else
        {
            throw SaveFailure.restoreContent
        }

        defaults.removeObject(forKey: key)
        guard defaults.synchronize() else
        {
            try WorkspacePayload.write(data, key: key, in: defaults)
            throw SaveFailure.finishRecovery
        }
    }


    ///
    /// @fcn        DailyReviewTransaction.perform(in:additionalKeys:_:)
    /// @brief      Execute a review update with recoverable preferences
    /// @details    Begins a journal, runs the throwing action, and completes the journal on
    ///             success; a failure attempts restoration before being propagated
    ///
    /// @param[in]  defaults        Preferences store used for this operation
    /// @param[in]  additionalKeys  Additional explicitly allowed preference keys to include in the
    ///                             recovery journal
    /// @param[in]  action          Throwing transaction body whose result is returned after a
    ///                             successful commit
    ///
    /// @return     (T) value returned by the successfully completed transaction action
    ///
    /// @throws     SaveFailure identifies the failed save stage. Errors from throwing dependencies
    ///             propagate unless handled within this operation
    ///
    static func perform<T>(
        in defaults:    UserDefaults = .standard,
        additionalKeys: [String]     = [],
        _ action:       () throws -> T
    ) throws -> T
    {
        let snapshot =                                                  /* Working state snapshot */
            try begin(in: defaults, additionalKeys: additionalKeys)

        do
        {
            let result = try action()           /* Result being assembled */

            guard defaults.synchronize() else
            {
                throw SaveFailure.saveChanges
            }

            defaults.removeObject(forKey: key)
            guard defaults.synchronize() else
            {
                throw SaveFailure.finishSave
            }

            return result
        }
        catch
        {
            try WorkspacePayload.write(snapshot, key: key, in: defaults)
            try recover(in: defaults)
            throw error
        }
    }
}
