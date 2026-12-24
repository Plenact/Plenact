// -------------------------------------------------------------------------------------------------
// @file       PlanningTemplateHistory.swift
// @brief      Routine template revisions
// @details    Represents saved versions of a planning template for comparison and restoration
//
// -------------------------------------------------------------------------------------------------

// Saved template snapshots share the library's checked persistence transaction.
import Foundation

///
/// Planning template revision
///
/// @section    Purpose
///     Preserve a previous routine template for comparison and restoration
///
struct PlanningTemplateRevision: Codable, Hashable, Identifiable
{
    var id = UUID()
    var savedAt: Date?
    var summary: String
    var template: PlanningRoutineTemplate
    var restoredFrom: UUID? = nil
}

extension PlanningRoutineLibrary
{
    ///
    /// @fcn        PlanningRoutineLibrary.history(for:)
    /// @brief      Resolve history for PlanningRoutineLibrary
    /// @details    Uses `reversed`
    ///
    /// @param[in]  templateID  Template ID (UUID)
    ///
    /// @return     ([PlanningTemplateRevision]) history
    ///
    func history(for templateID: UUID) -> [PlanningTemplateRevision]
    {
        (revisions ?? []).filter { $0.template.id == templateID }.reversed()
    }


    ///
    /// @fcn        PlanningRoutineLibrary.recordingChanges(from:at:restoring:)
    /// @brief      Preserve old snapshots and append only explicit, changed saves
    /// @details    Uses `templates.map`, `history.removeAll` and `retainedIDs.contains`
    ///
    /// @param[in]  baseline  Baseline (Self)
    /// @param[in]  date      Date used for the operation
    /// @param[in]  revision  Revision (PlanningTemplateRevision?)
    ///
    /// @return     (Self) recording changes
    ///
    func recordingChanges(from baseline: Self, at date: Date,
                          restoring revision: PlanningTemplateRevision? = nil) -> Self
    {
        var result = self
        var history = baseline.revisions ?? []
        let retainedIDs = Set(templates.map(\.id))
        history.removeAll { !retainedIDs.contains($0.template.id) }
        for template in templates
        {
            let previous = baseline.templates.first { $0.id == template.id }
            guard previous != template else { continue }
            if let previous, !history.contains(where: { $0.template.id == template.id })
            {
                history.append(.init(savedAt: nil, summary: "Before version history", template: previous))
            }
            let restored = revision?.template.id == template.id ? revision : nil
            history.append(.init(savedAt: date,
                summary: restored == nil ? Self.changeSummary(from: previous, to: template) : "Restored an earlier version",
                template: template, restoredFrom: restored?.id))
        }
        result.revisions = history.isEmpty ? nil : history
        return result
    }


    ///
    /// @fcn        PlanningRoutineLibrary.changeSummary(from:to:)
    /// @brief      Change summary for PlanningRoutineLibrary
    /// @details    Uses `next.name`, `changes.append` and `previous.collection.lists.map`
    ///
    /// @param[in]  previous  Previous (PlanningRoutineTemplate?)
    /// @param[in]  next      Next (PlanningRoutineTemplate)
    ///
    /// @return     (String) change summary
    ///
    static func changeSummary(from previous: PlanningRoutineTemplate?, to next: PlanningRoutineTemplate) -> String
    {
        guard let previous else { return "Template created" }
        var changes: [String] = []
        if previous.name != next.name { changes.append("Name changed") }
        if previous.collection.lists.map(\.title) != next.collection.lists.map(\.title)
        { changes.append("Lists updated") }
        let old = previous.collection.lists.flatMap(\.allCards)
        let new = next.collection.lists.flatMap(\.allCards)
        let added = new.filter { card in !old.contains { $0.id == card.id } }.count
        let removed = old.filter { card in !new.contains { $0.id == card.id } }.count
        let edited = new.filter { card in old.contains { $0.id == card.id && $0 != card } }.count
        if added > 0 { changes.append("\(added) items added") }
        if removed > 0 { changes.append("\(removed) items removed") }
        if edited > 0 { changes.append("\(edited) items updated") }
        return changes.isEmpty ? "Layout or planning details updated" : changes.joined(separator: " · ")
    }
}

extension PlanningRoutineStore
{
    ///
    /// @fcn        PlanningRoutineStore.restore(templateID:revisionID:baseline:to:)
    /// @brief      Restoration replaces only the reusable template, then saves a fresh revision
    /// @details    Uses `baseline.history` and `baseline.templates.firstIndex`
    ///
    /// @param[in]  templateID  Template ID (UUID)
    /// @param[in]  revisionID  Revision ID (UUID)
    /// @param[in]  baseline    Baseline (PlanningRoutineLibrary)
    /// @param[in]  defaults    Preference store to read or update
    ///
    /// @return     (PlanningRoutineLibrary) restore
    ///
    /// @throws     Reports `CocoaError`
    ///
    @discardableResult
    static func restore(templateID: UUID, revisionID: UUID, baseline: PlanningRoutineLibrary,
                        to defaults: UserDefaults = .standard) throws -> PlanningRoutineLibrary
    {
        guard let revision = baseline.history(for: templateID).first(where: { $0.id == revisionID }),
              let index = baseline.templates.firstIndex(where: { $0.id == templateID })
        else { throw CocoaError(.validationMissingMandatoryProperty) }
        var next = baseline
        next.templates[index] = revision.template
        return try save(next, baseline: baseline, to: defaults, restoring: revision)
    }
}
