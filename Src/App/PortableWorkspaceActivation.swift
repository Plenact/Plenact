// -------------------------------------------------------------------------------------------------
// @file       PortableWorkspaceActivation.swift
// @brief      User-confirmed Simulator activation of a reconstructed editable portable workspace
// @details    Supported User Data Model versions: 1.0 base and working 1.1. Retains complete
//             pre-import recovery and canonical evidence. Cloud sync stays off; edited export has
//             an explicit limited scope
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Routes explicit import/undo requests through root navigation teardown
///
/// @section    Purpose
///     Prevent old editors from saving into the reconstructed workspace during activation
///
struct PortableWorkspaceImportAccess
{
    let install: (ReviewedPortablePackage) -> Void      /* Install callback       */
    let undo:    ()                        -> Void      /* Restore the prior edit */
}


///
/// Optional root-owned import routing; absence disables activation controls
///
/// @section    Purpose
///     Keep views from installing native stores directly
///
private struct PortableWorkspaceImportKey: EnvironmentKey
{
    static let defaultValue: PortableWorkspaceImportAccess? = nil       /* Fallback environment value */
}


/// @section Purpose
///     Expose root-owned portable workspace activation requests through the view environment
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.portableWorkspaceImport
    /// @brief      Access the root's explicit Simulator import boundary
    /// @details    Uses `PortableWorkspaceImportKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (PortableWorkspaceImportAccess?) Optional import and undo actions
    ///
    var portableWorkspaceImport: PortableWorkspaceImportAccess?         /* Portable workspace import */
    {
        get
        {
            self[PortableWorkspaceImportKey.self]
        }
        set
        {
            self[PortableWorkspaceImportKey.self] = newValue
        }
    }
}


/// @section Purpose
///     Coordinate portable workspace activation after the previous navigation tree is removed
extension AppRootView
{
    ///
    /// @fcn        AppRootView.performPortableWorkspaceImport
    /// @brief      Activate or undo portable data after old navigation/editor state has been
    ///             removed
    /// @details    Uses `KanbanBoardPersistence.waitForPendingSaves`, `FullMonthExampleStore.live`
    ///             and `store.undoPortableWorkspace`
    ///
    /// @return     (Void) Void after reload or protected recovery, without enabling synchronization
    ///
    @MainActor
    func performPortableWorkspaceImport()
    {
        defer
        {
            pendingPortableImport = nil
            undoingPortableImport = false
            isSwitchingWorkspace = false
        }
        do
        {
            #if targetEnvironment(simulator)
            KanbanBoardPersistence.waitForPendingSaves()

            let store = try FullMonthExampleStore.live()        /* Persistence boundary */

            if undoingPortableImport
            {
                try store.undoPortableWorkspace()
                try reloadWorkspaceFromStorage()

                workspaceNotice =
                    "Your workspace from before the editable portable import is restored"
            }
            else if let package = pendingPortableImport, let domain = Bundle.main.bundleIdentifier
            {
                let candidate    =                                                      /* Candidate under validation   */
                    try PortableWorkspaceCandidate.prepare(package)
                let aliases      =                                                      /* Local-to-portable identities */
                    ["GMT": "Etc/UTC", "UTC": "Etc/UTC", "Etc/GMT": "Etc/UTC"]
                let deviceZone   =                                                      /* Device zone                  */
                    aliases[TimeZone.current.identifier] ?? TimeZone.current.identifier
                let originalZone =                                                      /* Original zone                */
                    aliases[candidate.timeZoneID] ?? candidate.timeZoneID

                guard originalZone == deviceZone else
                {
                    throw PortableEditableContent.Failure.dateContextRequired
                }

                let staging =           /* Isolated staging workspace */
                    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

                defer
                {
                    try? FileManager.default.removeItem(at: staging)
                }
                try candidate.stage(at: staging)
                try store.installPortableWorkspace
                {
                    try candidate.install(from: staging, root: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
                        defaults: .standard, domain: domain)
                    try reloadWorkspaceFromStorage()
                }

                workspaceNotice =
                    """
                    Portable data loaded into your editable Simulator workspace. The previous \
                    workspace is retained for undo. Cloud synchronization is off
                    """
            }
            else
            {
                throw PortableEditableContent.Failure.invalid
            }
            #endif
        }
        catch
        {
            if (try? FullMonthExampleStore.live().needsRecovery) == true
            {
                workspaceRecoveryError = error.localizedDescription
            }
            else
            {
                try? reloadWorkspaceFromStorage()
            }

            workspaceNotice =
                """
                The editable portable switch did not finish. The original package is unchanged, \
                and recovery files are retained when needed.\u{20}
                """
             + error.localizedDescription
        }
    }
}
