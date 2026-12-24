// -------------------------------------------------------------------------------------------------
// @file       FirstRunSetup.swift
// @brief      Resumable, device-local first-run personalization state
// @details    Detects fresh workspaces without clearing existing data and records explicit setup
//             progress independently of profiles, online authentication, and template application
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// First run setup
///
/// @section    Purpose
///     Keep first-run navigation separate from user content and online account creation
///
enum FirstRunSetup
{
    static let key = "Plenact.FirstRun.v1"

    ///
    /// Step for FirstRunSetup
    ///
    /// @section    Purpose
    ///     Identify the small, skippable setup stages and the persisted completion marker
    ///
    enum Step: Int, Codable, CaseIterable
    {
        case welcome, profile, preferences, startingPoint, finished
    }

    ///
    /// Progress for FirstRunSetup
    ///
    /// @section    Purpose
    ///     Retain setup progress and an explicitly applied template across app restarts
    ///
    struct Progress: Codable, Equatable
    {
        var version = 1
        var step: Step = .welcome
        var freshWorkspace: Bool
        var appliedTemplateID: UUID?
        var appliedTemplateName: String?
        var appliedWeekTemplate = false
        var useAsDefault = true
        var routineDraft: GuidedRoutineDraft?
        var savedTemplateID: UUID?
        var savedTemplateName: String?
        var defaultTemplateID: UUID?
    }

    ///
    /// @fcn        FirstRunSetup.pending(in:)
    /// @brief      Offer setup only for a fresh workspace or an explicitly unfinished session
    /// @details    Uses `defaults.data`, `existingKeys.allSatisfy` and `defaults.object`
    ///
    /// @param[in]  defaults  Preference domain to inspect without changing any stored values
    ///
    /// @return     (Progress?) Resumable setup state, or nil for completed setup or an existing
    ///             workspace
    ///
    static func pending(in defaults: UserDefaults = .standard) -> Progress?
    {
        if let data = defaults.data(forKey: key)
        {
            guard let saved = try? JSONDecoder().decode(Progress.self, from: data),
                  saved.version == 1
            else { return Progress(freshWorkspace: false) }
            return saved.step == .finished ? nil : saved
        }
        let existingKeys = [PlanningCalendarStore.key, "Plenact.Board.v1",
                            "Plenact.PersonalCollections.v1", LocalProfileStore.storageKey,
                            PlanningRoutineStore.key, PlanPreferencesStore.key]
        guard existingKeys.allSatisfy({ defaults.object(forKey: $0) == nil }) else { return nil }
        return Progress(freshWorkspace: true)
    }


    ///
    /// @fcn        FirstRunSetup.save(_:to:)
    /// @brief      Store only setup navigation and explicit template-selection metadata
    /// @details    Uses `defaults.set(try JSONEncoder().encode(progress), forKey: key)`
    ///
    /// @param[in]  progress  Setup state to retain; no workspace data is removed or replaced
    /// @param[in]  defaults  Preference domain receiving the record
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Encoding fails before the preference value is replaced
    ///
    static func save(_ progress: Progress, to defaults: UserDefaults = .standard) throws
    {
        defaults.set(try JSONEncoder().encode(progress), forKey: key)
    }


    ///
    /// @fcn        FirstRunSetup.skip(_:in:)
    /// @brief      End setup without applying a routine or committing its optional default choice
    /// @details    Sets `completed`, `completed.useAsDefault` and `completed.step` before returning
    ///
    /// @param[in]  progress  Current setup state, including any retained routine draft
    /// @param[in]  defaults  Preference domain receiving only the setup completion marker
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Setup state cannot be encoded
    ///
    static func skip(_ progress: Progress, in defaults: UserDefaults = .standard) throws
    {
        var completed = progress
        completed.useAsDefault = false
        completed.step = .finished
        try save(completed, to: defaults)
    }


    ///
    /// @fcn        FirstRunSetup.finish(_:in:)
    /// @brief      Complete setup and commit the selected Week template’s future-Week preference
    /// @details    Uses `PlanningRoutineStore.load`, `baseline.templates.first` and
    ///             `progress.useAsDefault`
    ///
    /// @param[in]  progress  Last accepted setup state
    /// @param[in]  defaults  Preference domain containing the template library and setup record
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     The selected template is unavailable, template saving fails, or encoding fails
    ///
    static func finish(_ progress: Progress, in defaults: UserDefaults = .standard) throws
    {
        if let id = progress.defaultTemplateID ?? progress.appliedTemplateID ?? progress.savedTemplateID,
           progress.useAsDefault || progress.appliedWeekTemplate || progress.savedTemplateID != nil
        {
            let baseline = try PlanningRoutineStore.load(from: defaults)
            let selected = baseline.templates.first { $0.id == id }
            var library = baseline
            if progress.useAsDefault
            {
                guard selected?.kind == .week else { throw CocoaError(.validationMissingMandatoryProperty) }
                library.defaultWeekID = id
            }
            else if progress.appliedWeekTemplate || selected?.kind == .week
            {
                // Turning this off must also clear an earlier default, so future Weeks really are blank.
                library.defaultWeekID = nil
            }
            if library != baseline { try PlanningRoutineStore.save(library, baseline: baseline, to: defaults) }
        }
        var completed = progress
        completed.step = .finished
        try save(completed, to: defaults)
    }
}


///
/// Open first run setup key
///
/// @section    Purpose
///     Expose optional personalization re-entry without introducing a destructive reset action
///
struct OpenFirstRunSetupKey: EnvironmentKey
{
    static let defaultValue: (() -> Void)? = nil
}


/// @section Purpose
///     Let Account settings reopen the same setup experience through its workspace owner
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.openFirstRunSetup
    /// @brief      Open first run setup
    /// @details    Uses `OpenFirstRunSetupKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     ((() -> Void)?) open first run setup when available
    ///
    var openFirstRunSetup: (() -> Void)?
    {
        get { self[OpenFirstRunSetupKey.self] }
        set { self[OpenFirstRunSetupKey.self] = newValue }
    }
}
