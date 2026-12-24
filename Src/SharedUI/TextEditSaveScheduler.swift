// -------------------------------------------------------------------------------------------------
// @file       TextEditSaveScheduler.swift
// @brief      Checked, deferred text saves shared by writing interfaces
// @details    Coalesces typing, bounds the unsaved interval, and retains rejected writes for retry.
//             The weak registry lets explicit workspace lifecycle boundaries flush live editors
//
// -------------------------------------------------------------------------------------------------
import Combine
import Foundation


///
/// Text edit save scheduler
///
/// @section    Purpose
///     Keeps typing local, saves after a pause, and bounds the unsaved interval during continuous
///     edits
///
@MainActor
final class TextEditSaveScheduler: ObservableObject
{
    ///
    /// Weak entry for TextEditSaveScheduler
    ///
    /// @section    Purpose
    ///     Track an active text-save scheduler without extending its editor lifetime
    ///
    private final class WeakEntry
    {
        weak var value: TextEditSaveScheduler?

        ///
        /// @fcn        TextEditSaveScheduler.WeakEntry.init(_:)
        /// @brief      Retain a weak scheduler reference without keeping its editor alive
        /// @details    Sets `value` during construction
        ///
        /// @param[in]  value  Scheduler observed through a weak reference
        ///
        /// @return     (WeakEntry) Initialized WeakEntry
        ///
        init(_ value: TextEditSaveScheduler) { self.value = value }
    }


    private static var active: [UUID: WeakEntry] = [:]
    private let id = UUID()
    private let quietDelay: Duration
    private let maximumDelay: Duration
    private var quietTask: Task<Void, Never>?
    private var checkpointTask: Task<Void, Never>?
    private var pending: (() -> Bool)?
    private var generation = 0
    @Published private(set) var hasPending = false

    ///
    /// @fcn        TextEditSaveScheduler.init(quietDelay:maximumDelay:)
    /// @brief      Configure quiet-period and continuous-typing checkpoint delays without starting
    ///             a save
    /// @details    Sets `quietDelay` and `maximumDelay` during construction
    ///
    /// @param[in]  quietDelay    Delay after the most recent keystroke before saving
    /// @param[in]  maximumDelay  Maximum typing interval before attempting a checkpoint
    ///
    /// @return     (TextEditSaveScheduler) Initialized TextEditSaveScheduler
    ///
    init(quietDelay: Duration = .milliseconds(650), maximumDelay: Duration = .seconds(2))
    {
        self.quietDelay = quietDelay
        self.maximumDelay = maximumDelay
    }


    ///
    /// @fcn        TextEditSaveScheduler.schedule(_:)
    /// @brief      Replace the pending text save and arm quiet-period and maximum-delay checkpoints
    /// @details    Uses `quietTask?.cancel` and `Task.sleep`
    ///
    /// @param[in]  save  Checked save callback; false retains the pending writing for retry
    ///
    /// @return     (Void) No return value
    ///
    func schedule(_ save: @escaping () -> Bool)
    {
        generation += 1
        pending = save
        hasPending = true
        Self.active[id] = WeakEntry(self)
        quietTask?.cancel()
        let version = generation
        quietTask = Task { [weak self, quietDelay] in
            do { try await Task.sleep(for: quietDelay) } catch { return }
            guard let self, self.generation == version else { return }
            _ = self.flush()
        }
        if checkpointTask == nil
        {
            checkpointTask = Task { [weak self, maximumDelay] in
                do { try await Task.sleep(for: maximumDelay) } catch { return }
                guard !Task.isCancelled, let self else { return }
                _ = self.flush()
            }
        }
    }


    ///
    /// @fcn        TextEditSaveScheduler.flush
    /// @brief      Attempt the latest pending save, retaining a rejected callback for an explicit
    ///             retry
    /// @details    Requires a value from `pending` before continuing
    ///
    /// @return     (Bool) True when there is no pending save or the pending save succeeds
    ///
    @discardableResult
    func flush() -> Bool
    {
        quietTask?.cancel(); quietTask = nil
        checkpointTask?.cancel(); checkpointTask = nil
        guard let save = pending else { return true }
        let version = generation
        guard save() else { return false }
        if generation == version { cancel() }
        return true
    }


    ///
    /// @fcn        TextEditSaveScheduler.cancel
    /// @brief      Cancel delayed tasks and discard this scheduler's pending callback and registry
    ///             entry
    /// @details    Uses `quietTask?.cancel`, `checkpointTask?.cancel` and `Self.active.removeValue`
    ///
    /// @return     (Void) No return value
    ///
    func cancel()
    {
        generation += 1
        quietTask?.cancel(); quietTask = nil
        checkpointTask?.cancel(); checkpointTask = nil
        pending = nil
        hasPending = false
        Self.active.removeValue(forKey: id)
    }


    ///
    /// @fcn        TextEditSaveScheduler.flushAll
    /// @brief      Flush all live text schedulers and report whether every pending save was
    ///             accepted
    /// @details    Uses `active.values.compactMap`, `scheduler.flush` and `active.filter`
    ///
    /// @return     (Bool) True when every live scheduler accepts its pending save
    ///
    @discardableResult
    static func flushAll() -> Bool
    {
        let schedulers = active.values.compactMap(\.value)
        var accepted = true
        for scheduler in schedulers
        {
            if !scheduler.flush() { accepted = false }
        }
        active = active.filter { $0.value.value != nil }
        return accepted
    }
}
