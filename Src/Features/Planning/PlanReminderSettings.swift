// --------------------------------------------------------------------------------------------------
// @file PlanReminderSettings.swift
// @brief Explicit Plan notification and alarm choices, plus a short delivery test
// --------------------------------------------------------------------------------------------------
import SwiftUI
import UserNotifications

struct PlanReminderSettingsHub: View
{
    @Environment(\.dismiss) private var dismiss
    @State private var showsActivities = false
    @State private var showsReviews = false
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Button("Scheduled Plan items", systemImage: "bell.badge") { showsActivities = true }
                    Button("Review invitations & reminders", systemImage: "arrow.triangle.2.circlepath") { showsReviews = true }
                }
                footer: { Text("Reminders for your next step, and space to pause and reflect") }
            }
            .navigationTitle("Reminders & Alarms")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .sheet(isPresented: $showsActivities) { PlanReminderSettingsView() }
        .sheet(isPresented: $showsReviews) { ReviewRhythmSettingsView() }
    }
}

struct PlanReminderSettingsView: View
{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject private var reminders = PlanReminderNotifications.shared
    @State private var draft = PlanReminderPreferences()
    @State private var loaded = false
    @State private var saving = false
    @State private var message: String?
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Toggle("Remind me about my Plan", isOn: $draft.enabled)
                    Text("A little encouragement to return to the next step you chose")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section("Scheduled activities")
                {
                    Picker("Before the activity", selection: $draft.leadMinutes)
                    {
                        ForEach(PlanReminderPreferences.leadChoices, id: \.self) { value in
                            Text(value == 0 ? "No early reminder" : "\(value) minutes before").tag(value)
                        }
                    }
                    Picker("At the scheduled time", selection: $draft.defaultAlarm)
                    {
                        Text("Notification").tag(false)
                        Text("Alarm").tag(true).disabled(!PlanAlarmService.isSupported)
                    }
                    Toggle("Include timed Notes", isOn: $draft.includesNotes)
                }
                .disabled(!draft.enabled)
                Section
                {
                    Picker("If not marked complete", selection: $draft.followUpMinutes)
                    {
                        ForEach(PlanReminderPreferences.followUpChoices, id: \.self) { value in
                            Text(value == 0 ? "No follow-up" : "One reminder after \(value) minutes").tag(value)
                        }
                    }
                }
                header: { Text("A gentle follow-up") }
                footer: { Text("When a finish time is set, the follow-up waits until after it. Otherwise it follows the start time. Checking an item off cancels its upcoming alerts") }
                .disabled(!draft.enabled)
                Section("On this iPhone")
                {
                    Text(reminders.status).font(.subheadline)
                    Button("Open notification settings", systemImage: "gearshape")
                    {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    Button("Send a test reminder in 10 seconds", systemImage: "bell")
                    {
                        Task { await sendTest() }
                    }.disabled(saving)
                }
                Section
                {
                    Text("Notifications follow your iPhone’s notification and Focus settings. Alarms require iOS 26 or later and separate permission; when allowed, they can sound through Silent Mode and Focus")
                    Text("Reminders use saved dates and times in active Weeks and Lists. Date-only items and undated Lists do not create alarms. Set a date and time on a library item, or place a time-only item in a dated Day")
                    Text("These reminders are scheduled on this iPhone. Open Plenact regularly to refresh the upcoming schedule; unseen changes from another device cannot update local alerts yet")
                }.font(.footnote).foregroundStyle(.secondary)
                if let message { Section { Text(message).foregroundStyle(.secondary) } }
            }
            .navigationTitle("Plan Reminders")
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save") { Task { await save() } }.disabled(!loaded || saving)
                }
            }
            .task
            {
                do { draft = try PlanReminderPreferences.load(); loaded = true }
                catch { message = "Saved reminder settings could not be read. Your saved choices have been retained" }
                await reminders.refresh()
            }
        }
    }
    private func save() async
    {
        saving = true
        defer { saving = false }
        do
        {
            try draft.save()
            if draft.enabled
            {
                let (_, items) = try PlanReminderNotifications.loadItems()
                let wantsAlarms = draft.defaultAlarm || items.contains { $0.source.card.planReminder?.mode == .alarm }
                try await reminders.authorize(alarms: wantsAlarms)
            }
            else { await reminders.refresh() }
            if draft.enabled && (!reminders.notificationAccess || (draft.defaultAlarm && !reminders.alarmAccess))
            { message = reminders.status }
            else { dismiss() }
        }
        catch { message = "Could not finish setting up reminders: \(error.localizedDescription)" }
    }
    private func sendTest() async
    {
        saving = true
        defer { saving = false }
        do
        {
            try await reminders.authorize(alarms: false)
            guard reminders.notificationAccess else { message = "Allow Plenact notifications in iPhone Settings, then try again"; return }
            let content = UNMutableNotificationContent()
            content.title = "Your next useful step"
            content.body = "Your Plenact reminders are ready · This is a test reminder"
            content.sound = .default
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(
                identifier: "plan.test.delivery", content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)))
            message = "Test reminder scheduled · Leave Plenact or lock your iPhone to check delivery"
        }
        catch { message = "Could not schedule the test: \(error.localizedDescription)" }
    }
}

struct PlanItemReminderEditor: View
{
    let card: KanbanCard
    let onSave: (PlanItemReminder?) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlanItemReminder
    @State private var message: String?
    @State private var saving = false
    @State private var showsSettings = false
    init(card: KanbanCard, onSave: @escaping (PlanItemReminder?) -> Bool)
    {
        self.card = card
        self.onSave = onSave
        _draft = State(initialValue: card.planReminder ?? PlanItemReminder())
    }
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Text(card.word).font(.headline)
                    Picker("At the scheduled time", selection: $draft.mode)
                    {
                        ForEach(PlanItemReminder.Mode.allCases) { mode in
                            Text(mode.title).tag(mode).disabled(mode == .alarm && !PlanAlarmService.isSupported)
                        }
                    }
                }
                Section
                {
                    Picker("Early reminder", selection: $draft.leadMinutes)
                    {
                        Text("Use Plan settings").tag(Optional<Int>.none)
                        ForEach(PlanReminderPreferences.leadChoices, id: \.self) { value in
                            Text(value == 0 ? "None" : "\(value) minutes before").tag(Optional(value))
                        }
                    }
                    Picker("Follow-up", selection: $draft.followUpMinutes)
                    {
                        Text("Use Plan settings").tag(Optional<Int>.none)
                        ForEach(PlanReminderPreferences.followUpChoices, id: \.self) { value in
                            Text(value == 0 ? "None" : "After \(value) minutes").tag(Optional(value))
                        }
                    }
                }.disabled(draft.mode == .off)
                Section
                {
                    Button("Plan reminder settings", systemImage: "bell") { showsSettings = true }
                    Text("The global Plan reminders switch must be on. Choose a start or finish time for this item; removing its schedule or marking it complete cancels future alerts. Stop on an alarm does not mark the item complete")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
            .navigationTitle("Reminder & Alarm")
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save") { Task { await save() } }.disabled(saving)
                }
            }
        }
        .sheet(isPresented: $showsSettings) { PlanReminderSettingsView() }
    }
    private func save() async
    {
        saving = true
        defer { saving = false }
        let value: PlanItemReminder? = draft == PlanItemReminder() ? nil : draft
        guard onSave(value) else { message = "Could not save this reminder. Your previous choice is retained"; return }
        do
        {
            if try PlanReminderPreferences.load().enabled, draft.mode != .off
            {
                let preferences = try PlanReminderPreferences.load()
                try await PlanReminderNotifications.shared.authorize(
                    alarms: draft.mode == .alarm || (draft.mode == .automatic && preferences.defaultAlarm))
            }
            await PlanReminderNotifications.shared.refresh()
            let settings = try PlanReminderPreferences.load()
            let wantsAlarm = draft.mode == .alarm || (draft.mode == .automatic && settings.defaultAlarm)
            if settings.enabled && draft.mode != .off,
               !PlanReminderNotifications.shared.notificationAccess
                || (wantsAlarm && !PlanReminderNotifications.shared.alarmAccess)
            { message = "Your choice is saved · " + PlanReminderNotifications.shared.status }
            else { dismiss() }
        }
        catch { message = "Your choice is saved, but reminder access needs attention: \(error.localizedDescription)" }
    }
}
