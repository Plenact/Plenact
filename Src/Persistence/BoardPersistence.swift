// --------------------------------------------------------------------------------------------------
// @file       BoardPersistence.swift
// @brief      Checked local Board snapshot storage
// @details    Loads compatible retained content and coordinates save boundaries without embedding
//             presentation preferences in the Board document
//
// --------------------------------------------------------------------------------------------------
import Foundation


///
/// Persists and restores Board snapshots in local user defaults
///
/// @section    Purpose
///     Keep Board data available across launches without requiring a remote service
///
/// @details    Background operations report load and save failures through DatabaseActivity
///
enum KanbanBoardPersistence
{
    /// Versioned storage key for the serialized Board snapshot
    private static let storageKey = "Plenact.Board.v1"          /* Versioned local Board snapshot key */

    /// Serial queue used for Board snapshot I/O
    private static let queue = DispatchQueue(                           /* Queue operation value */
        label: "Plenact.Board.persistence", qos: .userInitiated)        /* Serial worker for ordered Board persistence */


    private static let batches = BoardSaveBatcher()

    ///
    /// @fcn        KanbanBoardPersistence.waitForPendingSaves
    /// @brief      Establish a read-only source-export boundary behind earlier Board writes
    /// @details    Supports User Data Model 1.0 migration preparation. Must run on the main actor,
    ///             outside the persistence queue; it neither enqueues a save nor supplies examples
    /// @return     Void after all previously queued persistence work finishes
    ///
    @MainActor
    static func waitForPendingSaves()
    {
        let pending = batches.beginBarrier()
        defer { if batches.endBarrier() { scheduleDrain() } }
        queue.sync
        {
            for batch in pending { write(batch) }
        }
    }


    ///
    /// @fcn        KanbanBoardPersistence.saveListsChecked(_:suiteName:)
    /// @brief      Save a destructive snapshot before changing visible state
    /// @details    Encodes first, then waits behind earlier queued writes to preserve save ordering
    ///
    /// @param[in]  lists      Complete Week snapshot
    /// @param[in]  suiteName  Optional isolated preference suite
    ///
    /// @return     (Void) save a destructive snapshot before changing visible state
    ///
    /// @throws     Encoding or preference-suite errors; no write occurs on encoding failure
    ///
    static func saveListsChecked(_ lists: [KanbanList], suiteName: String? = nil) throws
    {
        let data = try JSONEncoder().encode(lists)      /* Encoded Board snapshot for the checked save */

        let pending = batches.beginBarrier()
        defer { if batches.endBarrier() { scheduleDrain() } }
        try queue.sync
        {
            for batch in pending { write(batch) }
            let defaults = try persistenceDefaults(     /* Preference storage domain */
                suiteName: suiteName)                   /* Validated preferences store receiving the Board document */

            defaults.set(data, forKey: storageKey)
        }
    }


    ///
    /// @fcn        KanbanBoardPersistence.loadListsInBackground(suiteName:)
    /// @brief      Load Board lists using the persistence queue
    /// @details    Reports load failures and displays deterministic sample data without deleting
    ///             the unreadable saved snapshot
    ///
    /// @param[in]  suiteName  Optional defaults suite; nil selects standard defaults
    ///
    /// @return     ([KanbanList]) decoded lists or the starter Board on failure
    ///
    /// @post       Saved data is not modified by loading
    ///
    @MainActor
    static func loadListsInBackground(suiteName: String? = nil) async -> [KanbanList]
    {
        let activity  = DatabaseActivity.shared                 /* Shared persistence progress and failure reporter */
        let operation = activity.begin("Loading Board...")      /* Progress identity for the pending Board load     */

        defer
        {
            activity.end(operation)
        }


        let result: Result<[KanbanList], Error> =       /* Decoded list records */
            await withCheckedContinuation
        {
        continuation in         /* Background load outcome delivered to the caller */
            queue.async
            {
                continuation.resume(
                    returning: Result
                    {
                        let defaults = try persistenceDefaults(         /* Preference storage domain */
                            suiteName: suiteName)               /* Validated preferences store supplying the Board document */

                        guard let data = defaults.data(forKey: storageKey)
                        else
                        {                               /* Stored Board document awaiting decoding */
                            return SampleData.lists
                        }

                        return try JSONDecoder().decode([KanbanList].self, from: data)
                    })
            }
        }


        switch result
        {
        case .success(let lists):       /* Decoded Board snapshot */
            return lists
        case .failure(let error):       /* Persistence or decoding failure reported to the caller */

            activity.report(
                """
                Could not load the saved Board: \(error.localizedDescription) The starter Board is \
                displayed; saved data has not been removed.
                """
            )

            return SampleData.lists
        }
    }


    ///
    /// @fcn        KanbanBoardPersistence.saveListsInBackground(_:)
    /// @brief      Request a background save of Board lists
    /// @details    Enqueues the supplied snapshot for serialized persistence
    ///
    /// @param[in]  lists  Board lists to save
    ///
    /// @return     (Void) forwards the snapshot to the save queue
    ///
    @MainActor
    static func saveListsInBackground(_ lists: [KanbanList])
    {
        enqueueSave(lists)
    }


    ///
    /// @fcn        KanbanBoardPersistence.enqueueSave(_:suiteName:onSuccess:)
    /// @brief      Queue a Board snapshot for asynchronous persistence
    /// @details    Performs the write on the serial persistence queue and reports write errors
    ///
    /// @param[in]  lists      Board lists to save
    /// @param[in]  suiteName  Optional defaults suite; nil selects standard defaults
    /// @param[in]  onSuccess  Optional main-actor cleanup invoked only after a successful write
    ///
    /// @return     (Void) schedules the save operation
    ///
    @MainActor
    static func enqueueSave(
        _ lists:   [KanbanList],
        suiteName: String? = nil,
        onSuccess: (@MainActor () -> Void)? = nil
    )
    {
        let activity = DatabaseActivity.shared
        let operation = activity.begin("Saving Board...")
        guard batches.enqueue(lists, suiteName: suiteName, operation: operation,
                              onSuccess: onSuccess) else { return }
        scheduleDrain()
    }

    /// @fcn        KanbanBoardPersistence.scheduleDrain
    /// @brief      Drain pending Board snapshots on the serial persistence queue.
    ///
    /// @return     (Void) No return value.
    private static func scheduleDrain()
    {
        queue.async
        {
            while let batch = batches.take() { write(batch) }
        }
    }

    /// @fcn        KanbanBoardPersistence.write
    /// @brief      Persist one Board batch and deliver success callbacks and activity completion on
    ///             the main actor.
    ///
    /// @param[in] batch Latest Board snapshot and its retained completion boundaries.
    ///
    /// @return     (Void) No return value.
    private static func write(_ batch: BoardSaveBatcher.Batch)
    {
        let result = Result
        {
            let defaults = try persistenceDefaults(suiteName: batch.suiteName)
            let data = try JSONEncoder().encode(batch.lists)
            defaults.set(data, forKey: storageKey)
        }
        Task { @MainActor in
            let activity = DatabaseActivity.shared
            if case .failure(let error) = result
            {
                activity.report("Could not save the Board: \(error.localizedDescription)")
            }
            else
            {
                for callback in batch.callbacks { callback() }
            }
            for operation in batch.operations { activity.end(operation) }
        }
    }


    ///
    /// @fcn        KanbanBoardPersistence.persistenceDefaults(suiteName:)
    /// @brief      Resolve the defaults store for a persistence operation
    /// @details    Uses standard defaults when no suite name is supplied
    ///
    /// @param[in]  suiteName  Optional defaults suite name
    ///
    /// @return     (UserDefaults) selected defaults store
    ///
    /// @throws     CocoaError when the named defaults suite cannot be created
    ///
    private static func persistenceDefaults(suiteName: String?) throws -> UserDefaults
    {
        guard let suiteName else
        {                               /* Named preferences domain requested by the caller */
            return .standard
        }


        guard let defaults = UserDefaults(suiteName: suiteName)
        else
        {                                       /* Preferences store opened for the requested domain */
            throw CocoaError(.fileReadUnknown)
        }


        return defaults
    }


    ///
    /// @fcn        KanbanBoardPersistence.loadLists()
    /// @brief      Load the saved board lists
    /// @details    Decodes the locally stored JSON snapshot and returns sample data if no valid
    ///             snapshot exists
    ///
    /// @return     ([KanbanList]) restored board lists or the deterministic starter board
    ///
    /// @pre        UserDefaults may contain data encoded by this persistence format
    /// @post       Stored data is unchanged; callers receive a usable board list value
    ///
    static func loadLists() -> [KanbanList]
    {
        guard let data = UserDefaults.standard.data(forKey: storageKey),        /* Encoded local Board data */

        let lists = try? JSONDecoder().decode([KanbanList].self, from: data)
        else
        {                               /* Successfully decoded lists */
            return SampleData.lists
        }


        return lists
    }


    ///
    /// @fcn        KanbanBoardPersistence.saveLists(_:)
    /// @brief      Save the current board lists
    /// @details    Encodes the supplied list and card state as JSON and writes it to the versioned
    ///             user-defaults key
    ///
    /// @param[in]  lists  Board lists and their current card state
    ///
    /// @return     (Void) stores the encoded board snapshot when encoding succeeds
    ///
    /// @pre        lists contains the current in-memory board state
    /// @post       A valid encoded snapshot is stored locally; encoding failure leaves prior stored
    ///             data unchanged
    ///
    static func saveLists(_ lists: [KanbanList])
    {
        guard let data = try? JSONEncoder().encode(lists)
        else
        {               /* Encoded Board snapshot for legacy synchronous storage */
            return
        }


        UserDefaults.standard.set(data, forKey: storageKey)
    }
}


/// @section Purpose
///     Pending snapshots are replaceable; in-flight writes and checked save barriers stay ordered.
final class BoardSaveBatcher: @unchecked Sendable
{
    /// @section Purpose
    ///     Carry one domain's latest Board snapshot with every retained activity and success
    ///     callback.
    struct Batch: @unchecked Sendable
    {
        var lists: [KanbanList]
        let suiteName: String?
        var operations: [UUID]
        var callbacks: [@MainActor () -> Void]
    }
    private let lock = NSLock()
    private var pending: [String: Batch] = [:]
    private var order: [String] = []
    private var draining = false
    private var barriers = 0

    /// @fcn        BoardSaveBatcher.enqueue
    /// @brief      Replace the pending snapshot for a preference domain while retaining all
    ///             completion boundaries.
    ///
    /// @param[in] lists Latest Board snapshot to retain for the preference domain.
    /// @param[in] suiteName Optional isolated preference-suite name.
    /// @param[in] operation Database activity identifier awaiting completion.
    /// @param[in] onSuccess Callback invoked only after persistence succeeds.
    ///
    /// @return     (Bool) True when the caller must start the asynchronous drain.
    func enqueue(_ lists: [KanbanList], suiteName: String?, operation: UUID,
                 onSuccess: (@MainActor () -> Void)?) -> Bool
    {
        lock.lock(); defer { lock.unlock() }
        let key = suiteName.map { "suite:" + $0 } ?? "standard"
        if var batch = pending[key]
        {
            batch.lists = lists
            batch.operations.append(operation)
            if let onSuccess { batch.callbacks.append(onSuccess) }
            pending[key] = batch
        }
        else
        {
            pending[key] = Batch(lists: lists, suiteName: suiteName, operations: [operation],
                                 callbacks: onSuccess.map { [$0] } ?? [])
            order.append(key)
        }
        guard !draining, barriers == 0 else { return false }
        draining = true
        return true
    }

    /// @fcn        BoardSaveBatcher.take
    /// @brief      Claim the next queued domain unless a checked-save barrier is active.
    ///
    /// @return     (Batch?) Next pending batch, or nil when paused or empty.
    func take() -> Batch?
    {
        lock.lock(); defer { lock.unlock() }
        guard barriers == 0, !order.isEmpty else { draining = false; return nil }
        return pending.removeValue(forKey: order.removeFirst())
    }

    /// @fcn        BoardSaveBatcher.beginBarrier
    /// @brief      Pause asynchronous claiming and take pending batches for ordered synchronous
    ///             persistence.
    ///
    /// @return     ([Batch]) Previously pending batches to persist before the checked save.
    func beginBarrier() -> [Batch]
    {
        lock.lock(); defer { lock.unlock() }
        barriers += 1
        let captured = order.compactMap { pending.removeValue(forKey: $0) }
        order.removeAll()
        return captured
    }

    /// @fcn        BoardSaveBatcher.endBarrier
    /// @brief      Release one barrier and request a drain only when queued work can resume.
    ///
    /// @return     (Bool) True when the caller must resume the asynchronous drain.
    func endBarrier() -> Bool
    {
        lock.lock(); defer { lock.unlock() }
        barriers -= 1
        guard barriers == 0, !order.isEmpty, !draining else { return false }
        draining = true
        return true
    }

}
