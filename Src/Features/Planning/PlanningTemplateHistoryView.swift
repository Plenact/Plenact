import SwiftUI

/// Browsing is read-only; restoring uses the same conflict-checked save as editing.
struct PlanningTemplateHistoryView: View
{
    let templateID: UUID
    var defaults: UserDefaults = .standard
    @Environment(\.dismiss) private var dismiss
    @State private var library: PlanningRoutineLibrary?
    @State private var message: String?

    private func reload()
    {
        do { library = try PlanningRoutineStore.load(from: defaults) }
        catch { message = "Version history couldn’t be read. Your saved data has been kept" }
    }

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

private struct PlanningTemplateRevisionDetail: View
{
    let revision: PlanningTemplateRevision
    let current: PlanningRoutineTemplate
    let onRestore: () -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsRestore = false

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

/// A snapshot preview never exposes editable bindings or applies content to a live plan.
struct PlanningTemplateVersionPreview: View
{
    let template: PlanningRoutineTemplate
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
