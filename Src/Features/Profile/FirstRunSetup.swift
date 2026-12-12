// -------------------------------------------------------------------------------------------------
// @file       FirstRunSetup.swift
// @brief      Resumable, device-local first-run personalization state
// @details    Detects fresh workspaces without clearing existing data and records explicit setup
//             progress independently of profiles, online authentication, and template application
// -------------------------------------------------------------------------------------------------
import SwiftUI


/// @section Purpose
///     Keep first-run navigation separate from user content and online account creation
enum FirstRunSetup
{
    static let key = "Plenact.FirstRun.v1"

    /// @section Purpose
    ///     Identify the small, skippable setup stages and the persisted completion marker
    enum Step: Int, Codable, CaseIterable
    {
        case welcome, profile, preferences, startingPoint, finished
    }

    /// @section Purpose
    ///     Retain setup progress and an explicitly applied template across app restarts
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

    /// @fcn FirstRunSetup.pending
    /// @brief Offer setup only for a fresh workspace or an explicitly unfinished session
    /// @param[in] defaults Preference domain to inspect without changing any stored values
    /// @return Resumable setup state, or nil for completed setup or an existing workspace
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

    /// @fcn FirstRunSetup.save
    /// @brief Store only setup navigation and explicit template-selection metadata
    /// @param[in] progress Setup state to retain; no workspace data is removed or replaced
    /// @param[in] defaults Preference domain receiving the record
    /// @throws Encoding fails before the preference value is replaced
    static func save(_ progress: Progress, to defaults: UserDefaults = .standard) throws
    {
        defaults.set(try JSONEncoder().encode(progress), forKey: key)
    }

    /// @fcn FirstRunSetup.skip
    /// @brief End setup without applying a routine or committing its optional default choice
    /// @param[in] progress Current setup state, including any retained routine draft
    /// @param[in] defaults Preference domain receiving only the setup completion marker
    /// @throws Setup state cannot be encoded
    static func skip(_ progress: Progress, in defaults: UserDefaults = .standard) throws
    {
        var completed = progress
        completed.useAsDefault = false
        completed.step = .finished
        try save(completed, to: defaults)
    }

    /// @fcn FirstRunSetup.finish
    /// @brief Complete setup and commit the selected Week template’s future-Week preference
    /// @param[in] progress Last accepted setup state
    /// @param[in] defaults Preference domain containing the template library and setup record
    /// @throws The selected template is unavailable, template saving fails, or encoding fails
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


/// @section Purpose
///     Expose optional personalization re-entry without introducing a destructive reset action
struct OpenFirstRunSetupKey: EnvironmentKey
{
    static let defaultValue: (() -> Void)? = nil
}


/// @section Purpose
///     Let Account settings reopen the same setup experience through its workspace owner
extension EnvironmentValues
{
    var openFirstRunSetup: (() -> Void)?
    {
        get { self[OpenFirstRunSetupKey.self] }
        set { self[OpenFirstRunSetupKey.self] = newValue }
    }
}
