// -------------------------------------------------------------------------------------------------
// @file       PlanningTemplateHistoryView.swift
// @brief      Routine history and revision previews
// @details    Lets the user inspect a saved version before requesting a restore
//
// -------------------------------------------------------------------------------------------------

import SwiftUI

///
/// Browsing is read-only; restoring uses the same conflict-checked save as editing.
///
/// @section    Purpose
///     Browse the saved versions of a routine
///
struct PlanningTemplateHistoryView: View
{
    let templateID: UUID
    var defaults: UserDefaults = .standard
    @Environment(\.dismiss) private var dismiss
    @State private var library: PlanningRoutineLibrary?
    @State private var message: String?

    ///
    /// @fcn        PlanningTemplateHistoryView.reload
    /// @brief      Refresh the available routine revisions
    /// @details    Uses `PlanningRoutineStore.load`
    ///
    /// @return     (Void) No return value
    ///
    private func reload()
    {
        do { library = try PlanningRoutineStore.load(from: defaults) }
        catch { message = "Version history couldn’t be read. Your saved data has been kept" }
    }


    ///
    /// @fcn        PlanningTemplateHistoryView.body
    /// @brief      Build the planning template history view interface
    /// @details    Includes “Your current template is safe”, “Current” and “Version history” in the
    ///             rendered content
    ///
    /// @return     (some View) planning template history view content
    ///
    var body: some View
    {
        NavigationStack
        {
            List
            {
                if let library, let current = library.templates.first(where: { $0.id == templateID })
                {
                    Section
                    {
                        Text(current.name).font(.headline)
                        Text("Preview a saved version or bring it back. Restoring adds a new version and keeps your history. Existing plans stay as they are")
                            .font(.subheadline).foregroundStyle(.secondary)
                        NavigationLink("Preview current template") { PlanningTemplateVersionPreview(template: current) }
                    }
                    let history = library.history(for: templateID)
                    if history.isEmpty
                    {
                        Section
                        {
                            Text("Your current template is safe")
                            Text("History begins with your next saved change. That save will also keep a copy of the template as it is now")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(history)
                    {
                        revision in
                        NavigationLink
                        {
                            PlanningTemplateRevisionDetail(revision: revision, current: current)
                            {
                                do
                                {
                                    self.library = try PlanningRoutineStore.restore(templateID: templateID,
                                        revisionID: revision.id, baseline: library, to: defaults)
                                    return true
                                }
                                catch
                                {
                                    message = "The version wasn’t restored. Your template is unchanged. Close history and reopen it to load the latest saved versions"
                                    return false
                                }
                            }
                        }
                        label:
                        {
                            VStack(alignment: .leading, spacing: 5)
                            {
                                HStack
                                {
                                    Text(revision.savedAt?.formatted(date: .abbreviated, time: .standard)
                                        ?? "Original saved template")
                                        .font(.headline)
                                    if revision.id == history.first?.id && revision.template == current
                                    { Text("Current").font(.caption).foregroundStyle(.tint) }
                                }
                                Text(revision.summary).font(.subheadline).foregroundStyle(.secondary)
                                Text("\(revision.template.kind.rawValue) · \(revision.template.itemCount) items")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Version history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { reload() }
            .alert("Template history", isPresented: Binding(get: { message != nil },
                set: { if !$0 { message = nil } }))
            { Button("OK", role: .cancel) {} }
            message: { Text(message ?? "") }
        }
        .presentationDetents([.large])
    }
}

///
/// Planning template revision detail
///
/// @section    Purpose
///     Inspect one version before choosing to restore it
///
private struct PlanningTemplateRevisionDetail: View
{
    let revision: PlanningTemplateRevision
    let current: PlanningRoutineTemplate
    let onRestore: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRestore = false

    ///
    /// @fcn        PlanningTemplateRevisionDetail.body
    /// @brief      Build the planning template revision detail interface
    /// @details    Includes “Restore this version”, “Restore version” and “Cancel” in the rendered
    ///             content
    ///
    /// @return     (some View) planning template revision detail content
    ///
    var body: some View
    {
        PlanningTemplateVersionPreview(template: revision.template)
            .safeAreaInset(edge: .bottom)
            {
                Button("Restore this version", systemImage: "arrow.uturn.backward") { confirmsRestore = true }
                    .buttonStyle(.borderedProminent).padding()
                    .disabled(revision.template == current)
                    .frame(maxWidth: .infinity).background(.regularMaterial)
            }
            .confirmationDialog("Restore this version?", isPresented: $confirmsRestore, titleVisibility: .visible)
            {
                Button("Restore version") { if onRestore() { dismiss() } }
                Button("Cancel", role: .cancel) {}
            }
            message: { Text("Your current version stays in history. This changes only the template, not existing plans") }
    }
}

///
/// A snapshot preview never exposes editable bindings or applies content to a live plan.
///
/// @section    Purpose
///     Show the contents of a saved template without applying it
///
struct PlanningTemplateVersionPreview: View
{
    let template: PlanningRoutineTemplate

    ///
    /// @fcn        PlanningTemplateVersionPreview.body
    /// @brief      Build the planning template version preview interface
    /// @details    Includes “Template” and “Version preview” in the rendered content
    ///
    /// @return     (some View) planning template version preview content
    ///
    var body: some View
    {
        List
        {
            Section("Template")
            {
                Text(template.name).font(.headline)
                LabeledContent("Kind", value: template.kind.rawValue)
                LabeledContent("Time zone", value: template.timeZoneID)
                LabeledContent("Week starts on", value: template.firstWeekday == 1 ? "Sunday" :
                    template.calendar.weekdaySymbols[template.firstWeekday - 1])
            }
            ForEach(template.collection.lists)
            {
                list in
                Section(list.title)
                {
                    ForEach(list.cards)
                    {
                        card in
                        VStack(alignment: .leading, spacing: 8)
                        {
                            Label(card.word, systemImage: card.presentation == .note ? "note.text" : "square")
                                .font(.headline)
                            if !card.subtitle.isEmpty { Text(card.subtitle).foregroundStyle(.secondary) }
                            if !card.descriptionText.isEmpty { Text(card.descriptionText).font(.subheadline) }
                            if let cover = card.coverAttachment
                            {
                                CardAttachmentThumbnail(attachment: cover)
                                    .frame(width: 100, height: 100).clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            if let location = card.location, !location.isEmpty
                            { Label(location, systemImage: "mappin.and.ellipse").font(.subheadline) }
                            if let start = card.startDate
                            { LabeledContent("Start", value: start.formatted(date: .abbreviated, time: .shortened)) }
                            if let due = card.dueDate
                            { LabeledContent("Finish", value: due.formatted(date: .abbreviated, time: .shortened)) }
                            ForEach(card.checklists)
                            {
                                checklist in
                                Text(checklist.title).font(.subheadline.bold())
                                ForEach(checklist.items) { item in Label(item.title, systemImage: "circle").font(.subheadline) }
                            }
                            if let attachments = card.attachments, !attachments.isEmpty
                            { Text("\(attachments.count) attachments retained").font(.caption).foregroundStyle(.secondary) }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Version preview")
        .navigationBarTitleDisplayMode(.inline)
    }
}
