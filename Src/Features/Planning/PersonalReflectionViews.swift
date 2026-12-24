// -------------------------------------------------------------------------------------------------
// @file       PersonalReflectionViews.swift
// @brief      A quiet invitation, writing space, question collection and editable response history
// @details    Connects the daily prompt to the editor, response history and reflection settings
//
// -------------------------------------------------------------------------------------------------
import SwiftUI

///
/// Personal reflection panel
///
/// @section    Purpose
///     Offer a question and entry points to writing, history and settings
///
struct PersonalReflectionPanel: View
{
    @Environment(\.scenePhase) private var scenePhase
    @State private var document: PersonalReflectionDocument?
    @State private var now = Date()
    @State private var message: String?
    @State private var destination: Destination?
    @State private var writingQuestion = PersonalReflectionQuestion.all[0]

    ///
    /// Destination for PersonalReflectionPanel
    ///
    /// @section    Purpose
    ///     Choose which reflection screen to present
    ///
    private enum Destination: String, Identifiable { case write, history, settings;
        ///
        /// @fcn        PersonalReflectionPanel.Destination.id
        /// @brief      Identify Destination values
        /// @details    Returns `rawValue`
        ///
        /// @return     (String) id
        ///
        var id: String { rawValue } }

    ///
    /// @fcn        PersonalReflectionPanel.body
    /// @brief      Build the personal reflection panel interface
    /// @details    Includes “A question to sit with”, “A sentence is enough. You can also come back
    ///             later” and “A little room to return to your own thoughts” in the rendered
    ///             content
    ///
    /// @return     (some View) personal reflection panel content
    ///
    var body: some View
    {
        VStack(alignment: .leading, spacing: 12)
        {
            Label("A question to sit with", systemImage: "leaf").font(.headline)
            if let document
            {
                if PersonalReflectionStore.shouldInvite(document, at: now)
                {
                    Text(PersonalReflectionStore.question(in: document, at: now).text)
                        .font(.title3).fixedSize(horizontal: false, vertical: true)
                    Text("A sentence is enough. You can also come back later")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ViewThatFits(in: .horizontal)
                    {
                        HStack(spacing: 20) { invitationActions }
                        VStack(alignment: .leading, spacing: 16) { invitationActions }
                    }
                }
                else
                {
                    Text("A little room to return to your own thoughts")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let latest = document.entries.max(by: { $0.createdAt < $1.createdAt }),
                       latest.feedback == nil,
                       PersonalReflectionStore.weekKey(latest.createdAt) == PersonalReflectionStore.weekKey(now)
                    { PersonalReflectionFeedback(entry: latest, onSaved: reload) }
                }
                HStack
                {
                    Button("Reflections & questions") { destination = .history }
                    Spacer()
                    Button { destination = .settings } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Personal reflection settings")
                }.font(.subheadline).frame(minHeight: 44)
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TodayPanelSurface(backgroundOpacity: 0.6))
        .accessibilityIdentifier("today.personalReflection")
        .onAppear(perform: reload)
        .onChange(of: scenePhase) { _, phase in if phase == .active { reload() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in reload() }
        .sheet(item: $destination, onDismiss: reload)
        { value in
            switch value
            {
            case .write: PersonalReflectionEditor(question: writingQuestion)
            case .history: PersonalReflectionHistory()
            case .settings: PersonalReflectionSettings()
            }
        }
    }

    ///
    /// @fcn        PersonalReflectionPanel.invitationActions
    /// @brief      Present invitation actions in PersonalReflectionPanel
    /// @details    Includes “Reflect”, “Another question” and “Not now” in the rendered content
    ///
    /// @return     (some View) invitation actions view
    ///
    @ViewBuilder private var invitationActions: some View
    {
        Button("Reflect") {
            if let document { writingQuestion = PersonalReflectionStore.question(in: document, at: now) }
            destination = .write
        }.fontWeight(.semibold)
        Button("Another question") { change { PersonalReflectionStore.chooseAnother(&$0, at: now) } }
        Button("Not now") { change { $0.dismissedDay = PersonalReflectionStore.dayKey(now) } }
    }

    ///
    /// @fcn        PersonalReflectionPanel.reload
    /// @brief      Refresh the current reflection invitation
    /// @details    Uses `PersonalReflectionStore.load`
    ///
    /// @return     (Void) No return value
    ///
    private func reload()
    {
        now = .now
        do { document = try PersonalReflectionStore.load(); message = nil }
        catch { document = nil; message = error.localizedDescription }
    }


    ///
    /// @fcn        PersonalReflectionPanel.change(_:)
    /// @brief      Apply a change to the reflection document
    /// @details    Uses `PersonalReflectionStore.load` and `PersonalReflectionStore.save`
    ///
    /// @param[in]  update  Edit the reflection document before saving
    ///
    /// @return     (Void) No return value
    ///
    private func change(_ update: (inout PersonalReflectionDocument) -> Void)
    {
        do
        {
            let previous = try PersonalReflectionStore.load()
            var next = previous; update(&next)
            try PersonalReflectionStore.save(next, replacing: previous)
            reload()
        }
        catch { message = error.localizedDescription }
    }
}

///
/// Personal reflection editor
///
/// @section    Purpose
///     Edit an answer while tracking changes against its original text
///
struct PersonalReflectionEditor: View
{
    @Environment(\.dismiss) private var dismiss
    private let question: PersonalReflectionQuestion
    @State private var baseline: PersonalReflectionEntry?
    @State private var entry: PersonalReflectionEntry
    @State private var error: String?
    @State private var confirmsDiscard = false

    ///
    /// @fcn        PersonalReflectionEditor.init(question:entry:)
    /// @brief      Initialize PersonalReflectionEditor
    /// @details    Sets `question` during construction
    ///
    /// @param[in]  question  Question (PersonalReflectionQuestion)
    /// @param[in]  entry     Entry (PersonalReflectionEntry?)
    ///
    /// @return     (PersonalReflectionEditor) Initialized instance
    ///
    init(question: PersonalReflectionQuestion, entry: PersonalReflectionEntry? = nil)
    {
        self.question = question
        _baseline = State(initialValue: entry)
        _entry = State(initialValue: entry ?? PersonalReflectionEntry(id: UUID(), questionID: question.id,
            question: question.text, topic: question.topic, createdAt: .now, updatedAt: .now, response: ""))
    }


    ///
    /// @fcn        PersonalReflectionEditor.dirty
    /// @brief      Check the dirty condition for PersonalReflectionEditor
    /// @details    Compares the response to the saved baseline or an empty response for new writing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var dirty: Bool { entry.response != (baseline?.response ?? "") }

    ///
    /// @fcn        PersonalReflectionEditor.body
    /// @brief      Build the personal reflection editor interface
    /// @details    Includes “A sentence is enough. There is no right answer”, “Your reflection” and
    ///             “Close” in the rendered content
    ///
    /// @return     (some View) personal reflection editor content
    ///
    var body: some View
    {
        NavigationStack
        {
            ScrollView
            {
                VStack(alignment: .leading, spacing: 20)
                {
                    Text(question.topic.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(entry.question).font(.title2.weight(.semibold))
                    Text("A sentence is enough. There is no right answer")
                        .foregroundStyle(.secondary)
                    TextEditor(text: $entry.response).frame(minHeight: 240)
                        .padding(8).scrollContentBackground(.hidden)
                        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("Your reflection")
                    Text("Saved on this device with your Plenact data. Nothing is sent to an AI service")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let error { Text(error).foregroundStyle(.secondary) }
                }.padding(24)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Your reflection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                { Button("Close") { if dirty { confirmsDiscard = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction)
                { Button("Save") { save(feedback: entry.feedback) }.disabled(entry.response.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }
        .interactiveDismissDisabled(dirty)
        .confirmationDialog("Discard unsaved reflection?", isPresented: $confirmsDiscard, titleVisibility: .visible)
        { Button("Discard changes", role: .destructive) { dismiss() }; Button("Keep writing", role: .cancel) {} }
    }

    ///
    /// @fcn        PersonalReflectionEditor.save(feedback:)
    /// @brief      Save the response to the selected question
    /// @details    Uses `PersonalReflectionStore.saveEntry`
    ///
    /// @param[in]  feedback  Feedback (PersonalReflectionEntry.Feedback?)
    ///
    /// @return     (Void) No return value
    ///
    private func save(feedback: PersonalReflectionEntry.Feedback?)
    {
        do
        {
            var value = entry
            value.feedback = feedback
            value = try PersonalReflectionStore.saveEntry(value, replacing: baseline)
            entry = value; baseline = value; error = nil; dismiss()
        }
        catch { self.error = error.localizedDescription }
    }
}

///
/// Personal reflection history
///
/// @section    Purpose
///     Review or remove previous answers
///
struct PersonalReflectionHistory: View
{
    @Environment(\.dismiss) private var dismiss
    @State private var document = PersonalReflectionDocument()
    @State private var loaded = false
    @State private var error: String?
    @State private var selected: PersonalReflectionEntry?
    @State private var question: PersonalReflectionQuestion?
    @State private var deletion: PersonalReflectionEntry?

    ///
    /// @fcn        PersonalReflectionHistory.body
    /// @brief      Build the personal reflection history interface
    /// @details    Includes “Your reflections”, “Your saved words will have a place here” and
    ///             “Delete” in the rendered content
    ///
    /// @return     (some View) personal reflection history content
    ///
    var body: some View
    {
        NavigationStack
        {
            List
            {
                if let error { Section { Text(error) } }
                if loaded
                {
                    Section("Your reflections")
                    {
                        if document.entries.isEmpty { Text("Your saved words will have a place here").foregroundStyle(.secondary) }
                        ForEach(document.entries.sorted { $0.createdAt > $1.createdAt })
                        { entry in
                            VStack(alignment: .leading, spacing: 8)
                            {
                                Button { selected = entry } label: {
                                    VStack(alignment: .leading, spacing: 6)
                                    {
                                        Text(entry.question).font(.headline)
                                        Text(entry.response).lineLimit(3).foregroundStyle(.secondary)
                                        Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                                    }.padding(.vertical, 5)
                                }.buttonStyle(.plain)
                                PersonalReflectionFeedback(entry: entry, onSaved: reload)
                            }
                                .swipeActions { Button("Delete", role: .destructive) { deletion = entry } }
                        }
                    }
                    Section("Questions to explore anytime")
                    {
                        ForEach(PersonalReflectionQuestion.all)
                        { item in
                            Button { question = item } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.topic).font(.caption).foregroundStyle(.secondary)
                                    Text(item.text)
                                }.padding(.vertical, 4)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Personal reflections")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear(perform: reload)
                .sheet(item: $selected, onDismiss: reload) { entry in PersonalReflectionEditor(question: .init(id: entry.questionID, topic: entry.topic, text: entry.question), entry: entry) }
            .sheet(item: $question, onDismiss: reload) { PersonalReflectionEditor(question: $0) }
            .alert("Delete this reflection?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }))
            {
                Button("Delete reflection", role: .destructive) { remove() }
                Button("Cancel", role: .cancel) { deletion = nil }
            } message: { Text("This removes your saved response and feedback. This cannot be undone") }
        }
    }

    ///
    /// @fcn        PersonalReflectionHistory.reload
    /// @brief      Refresh the list of previous responses
    /// @details    Uses `PersonalReflectionStore.load`
    ///
    /// @return     (Void) No return value
    ///
    private func reload()
    {
        do { document = try PersonalReflectionStore.load(); loaded = true; error = nil }
        catch { loaded = false; self.error = error.localizedDescription }
    }


    ///
    /// @fcn        PersonalReflectionHistory.remove
    /// @brief      Remove a response from reflection history
    /// @details    Uses `PersonalReflectionStore.deleteEntry`
    ///
    /// @return     (Void) No return value
    ///
    private func remove()
    {
        guard let deletion else { return }
        do
        {
            try PersonalReflectionStore.deleteEntry(deletion)
            self.deletion = nil; reload()
        }
        catch { self.deletion = nil; self.error = error.localizedDescription }
    }
}

///
/// Feedback is independent of writing so a saved answer needs no extra completion screen
///
/// @section    Purpose
///     Collect feedback about the reflection
///
struct PersonalReflectionFeedback: View
{
    let entry: PersonalReflectionEntry
    let onSaved: () -> Void
    @State private var error: String?

    ///
    /// @fcn        PersonalReflectionFeedback.body
    /// @brief      Build the personal reflection feedback interface
    /// @details    Composes `VStack`, `Menu` and `ForEach` for PersonalReflectionFeedback
    ///
    /// @return     (some View) personal reflection feedback content
    ///
    var body: some View
    {
        VStack(alignment: .leading, spacing: 5)
        {
            Menu
            {
                ForEach(PersonalReflectionEntry.Feedback.allCases)
                { value in
                    Button {
                        do {
                            var updated = entry; updated.feedback = value
                            _ = try PersonalReflectionStore.saveEntry(updated, replacing: entry)
                            error = nil; onSaved()
                        } catch { self.error = error.localizedDescription }
                    } label: {
                        if entry.feedback == value { Label(value.rawValue, systemImage: "checkmark") }
                        else { Text(value.rawValue) }
                    }
                }
            }
            label: { Label(entry.feedback.map { "Question feedback: " + $0.rawValue } ?? "Was this useful?", systemImage: "bubble.left") }
            .font(.subheadline).frame(minHeight: 44)
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}

///
/// Personal reflection settings link
///
/// @section    Purpose
///     Open preferences from the reflection surface
///
struct PersonalReflectionSettingsLink: View
{
    @State private var showsSettings = false

    ///
    /// @fcn        PersonalReflectionSettingsLink.body
    /// @brief      Build the personal reflection settings link interface
    /// @details    Includes “Personal reflections” in the rendered content
    ///
    /// @return     (some View) personal reflection settings link content
    ///
    var body: some View
    {
        Button("Personal reflections", systemImage: "leaf") { showsSettings = true }
            .sheet(isPresented: $showsSettings) { PersonalReflectionSettings() }
    }
}

///
/// Personal reflection settings
///
/// @section    Purpose
///     Adjust how reflection invitations appear
///
struct PersonalReflectionSettings: View
{
    @Environment(\.dismiss) private var dismiss
    @State private var baseline: PersonalReflectionDocument?
    @State private var enabled = true
    @State private var error: String?

    ///
    /// @fcn        PersonalReflectionSettings.body
    /// @brief      Build the personal reflection settings interface
    /// @details    Includes “Weekly reflection invitation”, “Personal reflections” and “Cancel” in
    ///             the rendered content
    ///
    /// @return     (some View) personal reflection settings content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                { Toggle("Weekly reflection invitation", isOn: $enabled) }
                footer: { Text("One optional question in A little perspective each week. Not now sets it aside for the day. Missed weeks do not build up") }
                Section { Text("Your history and question collection remain available when invitations are off. No notification reminders or AI analysis are used") }
                if let error { Text(error) }
            }
            .navigationTitle("Personal reflections")
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(baseline == nil) }
            }
            .onAppear
            {
                do { let value = try PersonalReflectionStore.load(); baseline = value; enabled = value.invitationsEnabled }
                catch { self.error = error.localizedDescription }
            }
        }
    }

    ///
    /// @fcn        PersonalReflectionSettings.save
    /// @brief      Save the reflection preferences
    /// @details    Uses `PersonalReflectionStore.load` and `PersonalReflectionStore.save`
    ///
    /// @return     (Void) No return value
    ///
    private func save()
    {
        guard let baseline else { return }
        do
        {
            let previous = try PersonalReflectionStore.load()
            guard previous.invitationsEnabled == baseline.invitationsEnabled else { throw PersonalReflectionStore.Failure.conflict }
            var next = previous; next.invitationsEnabled = enabled
            try PersonalReflectionStore.save(next, replacing: previous); dismiss()
        }
        catch { self.error = error.localizedDescription }
    }
}
