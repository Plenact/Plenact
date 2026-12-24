// -------------------------------------------------------------------------------------------------
// @file       App.swift
// @brief      Application entry point and scene recovery
// @details    Installs the shared app scene and starts the workspace through the existing
//             restoration boundary
//
// @author     Justin Reina, Firmware/Systems Engineering
// @created    9/24/26
// @last rev   12/10/26
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import UserNotifications
import PhotosUI
import Speech
import SwiftUI


// -------------------------------------- MARK: - Entry Point ----------------------------------- //


///
/// Application entry point for the Plenact Application
///
/// @section    Purpose
///     Create the app scene and install the primary navigation shell
///
@main
struct Plenact: App
{
    @State private var removing = false
    @State private var removalRunning = false
    @State private var removalFailed = false
    @State private var recoveryError: String?           /* Workspace recovery failure */


    ///
    /// @fcn        Plenact.init
    /// @brief      Install notification handling and recover interrupted storage work
    /// @details    Attempts review-journal and dataset-switch recovery at launch, retaining an
    ///             error for the recovery interface if either operation fails
    ///
    /// @return     (Plenact) initialized instance
    ///
    init()
    {
        #if DEBUG
        let started = ProcessInfo.processInfo.systemUptime
        PerformanceStack.sample("launch")
        defer { PerformanceStack.finishInitialization(started) }
        #endif
        ReviewRhythmNotifications.shared.install()
        do
        {
            if try FullMonthExampleStore.live().removalPending {
                _removing = State(initialValue: true)
                return
            }
            try DailyReviewTransaction.recover()
            try FullMonthExampleStore.live().recoverInterruptedSwitch()
            try ExampleCardLocations.recoverPending(in: .standard)
            try WorkspacePayload.migrateLegacy()
            WorkspacePayload.pruneAtLaunch()

            _recoveryError = State(initialValue: nil)
        }
        catch
        {
            _recoveryError = State(initialValue: error.localizedDescription)
        }
    }


    ///
    /// @fcn        Plenact.body
    /// @brief      Build the application's initial scene
    /// @details    Provides the root window and installs AppRootView as the Today-first surface
    ///
    /// @return     (some Scene) configured application scene
    ///
    /// @post       Each window installs its own AppRootView navigation shell
    ///
    var body: some Scene        /* App scene hierarchy */
    {                           /* Root window scene   */
        WindowGroup
        {
            if removing {
                if removalFailed {
                    VStack(spacing: 16) {
                        Text("Local data removal is incomplete. Unlock this device and retry.")
                        Button("Retry removal") { removalFailed = false }
                    }.padding()
                } else {
                    ProgressView("Removing local data…").task { await finishRemoval() }
                }
            }
            else if let recoveryError
            {
                VStack(spacing: 20)
                {
                    Text("Your saved data needs recovery").font(.headline)
                    Text(recoveryError).foregroundStyle(.secondary)
                    Button("Retry recovery")
                    {
                        do
                        {
                            try DailyReviewTransaction.recover();

                            try FullMonthExampleStore.live().recoverInterruptedSwitch()
                            try ExampleCardLocations.recoverPending(in: .standard)
                            try WorkspacePayload.migrateLegacy()

                            self.recoveryError = nil
                        }
                        catch
                        {
                            self.recoveryError = error.localizedDescription
                        }
                    }
                } .padding()
            }
            else
            {
                AppRootView()
                    .environment(\.removeLocalWorkspace, {
                        guard UIApplication.shared.connectedScenes.count == 1 else {
                            return "Close other Plenact windows before removing local data."
                        }
                        do {
                            let store = try FullMonthExampleStore.live()
                            guard !store.hasUserData, !store.needsRecovery else {
                                return "Restore your personal workspace before removing local data."
                            }
                            try store.beginRemoval()
                            removing = true
                            return nil
                        } catch { return "Couldn’t start removal. Your data has not been changed." }
                    })
            }
        }
    }

    // Run after the old navigation tree leaves, so its editors cannot save into a fresh workspace.

    ///
    /// @fcn        Plenact.finishRemoval
    /// @brief      Finish removal for Plenact
    /// @details    Requires `!removalRunning` before continuing
    ///
    /// @return     (Void) No return value
    ///
    @MainActor
    private func finishRemoval() async {
        guard !removalRunning else { return }
        removalRunning = true
        defer { removalRunning = false }
        do {
            await Task.yield()
            KanbanBoardPersistence.waitForPendingSaves()
            try await PlanReminderNotifications.shared.prepareForRemoval()
            await InspirationStore.shared.prepareForRemoval()
            try await ReviewRhythmNotifications.shared.prepareForRemoval()
            TransferConfirmationPresenter.shared.dismiss()
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
            KanbanBoardPersistence.waitForPendingSaves()
            try FullMonthExampleStore.live().finishRemoval(defaults: .standard, inbox: SharedCapture.inbox)
            removing = false
        } catch { removalFailed = true }
    }
}


///
/// Provides display names for the personal-collection icon choices
///
/// @section    Purpose
///     Keep picker labels alongside the collection icon type
///
extension PersonalCollectionIcon
{
    ///
    /// @fcn        PersonalCollectionIcon.title
    /// @brief      Translate a collection icon into its display name
    /// @details    Maps each icon case to a readable name for the settings picker
    ///
    /// @return     (String) icon display title
    ///
    /// @post       No collection state is changed
    ///
    var title: String           /* User-facing title                       */
    {                           /* User-facing name of the collection icon */
        switch self
        {
        case .notes:
                    "Notes"
        case .tasks:
                    "Tasks"
        case .shopping:
                    "Shopping"
        case .reminders:
                    "Reminders"
        case .project:
                    "Project"
        case .home:
                    "Home"
        case .heart:
                    "Heart"
        case .brew:
                    "Up for Brew"
        case .upcoming:
                    "Upcoming"
        }
    }
}

#if DEBUG
///
/// XCTest-only checkpoints. Measure at the caller before allocating formatting buffers. A simulator
/// can have a much larger stack than the affected iPhone's 1008 KiB.
///
/// @section    Purpose
///     Measure stack depth during debug runs and report peaks for each operation
///
enum PerformanceStack {
    private static let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || NSClassFromString("XCTestCase") != nil

    ///
    /// @fcn        PerformanceStack.finishInitialization(_:)
    /// @brief      Finish initialization for PerformanceStack
    /// @details    Uses `print`
    ///
    /// @param[in]  started  Started (Double)
    ///
    /// @return     (Void) No return value
    ///
    static func finishInitialization(_ started: Double) {
        if testing { print("PLINIT \((ProcessInfo.processInfo.systemUptime - started) * 1000)") }
    }


    ///
    /// @fcn        PerformanceStack.sample(_:)
    /// @brief      Record the current stack depth for the requested performance category
    /// @details    Requires `testing` before continuing
    ///
    /// @param[in]  operation  Operation (StaticString)
    ///
    /// @return     (Void) No return value
    ///
    @inline(__always)
    static func sample(_ operation: StaticString) {
        guard testing else { return }
        var marker: UInt8 = 0
        let thread = pthread_self()
        let used = Int(bitPattern: pthread_get_stackaddr_np(thread))
            - withUnsafePointer(to: &marker) { Int(bitPattern: $0) }
        record(operation, used: used, size: pthread_get_stacksize_np(thread))
    }


    ///
    /// @fcn        PerformanceStack.record(_:used:size:)
    /// @brief      Update the stack usage measurements
    /// @details    Sets `lane`, `key` and `cache` before returning
    ///
    /// @param[in]  operation  Operation (StaticString)
    /// @param[in]  used       Used (Int)
    /// @param[in]  size       Available dimensions
    ///
    /// @return     (Void) No return value
    ///
    @inline(never)
    private static func record(_ operation: StaticString, used: Int, size: Int) {
        let lane = Thread.isMainThread ? "main" : "worker"
        let key = "PLSTACK \(operation) \(lane)"
        let cache = Thread.current.threadDictionary
        if let maximum = cache[key] as? Int, maximum >= used { return }
        cache[key] = used
        print("\(key) \(used) \(size)")
    }
}
#endif
