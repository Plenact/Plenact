// -------------------------------------------------------------------------------------------------
// @file       PlanReminderSettings.swift
// @brief      Explicit Plan notification and alarm choices, plus a short delivery test
// @details    Combines reminder preferences with per-item schedule and alarm editing
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UserNotifications

///
/// Plan reminder settings hub
///
/// @section    Purpose
///     Provide access to the available reminder settings
///
struct PlanReminderSettingsHub: View
{
    @Environment(\.dismiss) private var dismiss
    @State private var showsActivities = false
    @State private var showsReviews = false

    ///
    /// @fcn        PlanReminderSettingsHub.body
    /// @brief      Build the plan reminder settings hub interface
    /// @details    Includes “Scheduled Plan items”, “Review invitations & reminders” and “Reminders
    ///             & Alarms” in the rendered content
    ///
    /// @return     (some View) plan reminder settings hub content
    ///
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

///
/// Plan reminder settings view
///
/// @section    Purpose
///     Edit shared choices for future reminders
///
struct PlanReminderSettingsView: View
{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject private var reminders = PlanReminderNotifications.shared
    @State private var draft = PlanReminderPreferences()
    @State private var loaded = false
    @State private var saving = false
    @State private var message: String?

    ///
    /// @fcn        PlanReminderSettingsView.body
    /// @brief      Build the plan reminder settings view interface
    /// @details    Includes “Remind me about my Plan”, “Scheduled activities” and “Before the
    ///             activity” in the rendered content
    ///
    /// @return     (some View) plan reminder settings view content
    ///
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

    ///
    /// @fcn        PlanReminderSettingsView.save
    /// @brief      Save the edited reminder settings
    /// @details    Uses `draft.save`, `draft.enabled` and `PlanReminderNotifications.loadItems`
    ///
    /// @return     (Void) No return value
    ///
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


    ///
    /// @fcn        PlanReminderSettingsView.sendTest
    /// @brief      Handle send test for PlanReminderSettingsView
    /// @details    Uses `reminders.authorize` and `UNUserNotificationCenter.current`
    ///
    /// @return     (Void) No return value
    ///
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

///
/// Plan item reminder editor
///
/// @section    Purpose
///     Configure reminder overrides for one item
///
struct PlanItemReminderEditor: View
{
    let card: KanbanCard
    let onSave: (PlanItemReminder?) -> Bool
    var owningDay: Date?
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlanItemReminder
    @State private var message: String?
    @State private var saving = false
    @State private var showsSettings = false

    ///
    /// @fcn        PlanItemReminderEditor.init(card:owningDay:onSave:)
    /// @brief      Initialize PlanItemReminderEditor
    /// @details    Sets `card`, `owningDay` and `onSave` during construction
    ///
    /// @param[in]  card       Card to process
    /// @param[in]  owningDay  Owning day (Date?)
    /// @param[in]  onSave     Callback for on save
    ///
    /// @return     (PlanItemReminderEditor) Initialized instance
    ///
    init(card: KanbanCard, owningDay: Date? = nil, onSave: @escaping (PlanItemReminder?) -> Bool)
    {
        self.card = card
        self.owningDay = owningDay
        self.onSave = onSave
        _draft = State(initialValue: card.planReminder ?? PlanItemReminder())
    }


    ///
    /// @fcn        PlanItemReminderEditor.body
    /// @brief      Build the plan item reminder editor interface
    /// @details    Includes “Alert style”, “Start reminder times” and “Early reminder” in the
    ///             rendered content
    ///
    /// @return     (some View) plan item reminder editor content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    Text(card.word).font(.headline)
                    if card.listTitle == BrewSpace.title
                    {
                        Label("Alerts are paused in Up for Brew. These settings apply again when you move it out.",
                              systemImage: "cup.and.saucer.fill").font(.footnote)
                    }
                    Picker("Alert style", selection: $draft.mode)
                    {
                        ForEach(PlanItemReminder.Mode.allCases) { mode in
                            Text(mode.title).tag(mode).disabled(mode == .alarm && !PlanAlarmService.isSupported)
                        }
                    }
                }
                Section("Start reminder times")
                { StartReminderChoices(reminder: $draft, kind: card.startDateKind, owningDay: owningDay, flexible: card.startSchedule.intent.isFlexible) }
                Section
                {
                    Picker("Early reminder", selection: $draft.leadMinutes)
                    {
                        Text("Use Plan settings").tag(Optional<Int>.none)
                        ForEach(PlanReminderPreferences.leadChoices, id: \.self) { value in
                            Text(value == 0 ? "None" : "\(value) minutes before").tag(Optional(value))
                        }
                    }
                    .disabled(draft.startReminderMinutes != nil)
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

    ///
    /// @fcn        PlanItemReminderEditor.save
    /// @brief      Apply reminder choices to the item
    /// @details    Uses `StartReminderRules.isValid`, `PlanReminderPreferences.load` and
    ///             `PlanReminderNotifications.shared.authorize`
    ///
    /// @return     (Void) No return value
    ///
    private func save() async
    {
        saving = true
        defer { saving = false }
        guard StartReminderRules.isValid(draft, kind: card.startDateKind, owningDay: owningDay, flexible: card.startSchedule.intent.isFlexible)
        else { message = "Choose the reminder clock time or day before saving"; return }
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

///
/// Shared draft-only Start reminder controls used by item-backed scheduling editors.
///
/// @section    Purpose
///     Choose how far ahead of an activity to send a reminder
///
struct StartReminderChoices: View
{
    @Binding var reminder: PlanItemReminder
    let kind: CardDateKind
    var owningDay: Date? = nil
    var flexible = false
    @Environment(\.calendar) private var calendar
    @State private var customMinutes = ""
    @State private var showsSettings = false

    ///
    /// @fcn        StartReminderChoices.offsets
    /// @brief      Resolve offsets for StartReminderChoices
    /// @details    Returns `reminder.startReminderMinutes ?? []`
    ///
    /// @return     ([Int]) offsets
    ///
    private var offsets: [Int] { reminder.startReminderMinutes ?? [] }

    ///
    /// @fcn        StartReminderChoices.clock
    /// @brief      Resolve clock for StartReminderChoices
    /// @details    Uses `calendar.date` and `calendar.dateComponents`
    ///
    /// @return     (Binding<Date>) clock
    ///
    private var clock: Binding<Date>
    {
        Binding(get: {
            let minutes = reminder.dateOnlyTimeMinutes ?? 540
            return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        }, set: { value in
            let parts = calendar.dateComponents([.hour, .minute], from: value)
            reminder.dateOnlyTimeMinutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        })
    }

    ///
    /// @fcn        StartReminderChoices.add(_:)
    /// @brief      Add a start reminder option
    /// @details    Requires `minutes >= 0, !offsets.contains(minutes)` before continuing
    ///
    /// @param[in]  minutes  Minutes (Int)
    ///
    /// @return     (Void) No return value
    ///
    private func add(_ minutes: Int)
    {
        guard minutes >= 0, !offsets.contains(minutes) else { return }
        reminder.startReminderMinutes = (offsets + [minutes]).sorted(by: >)
        if reminder.mode == .off { reminder.mode = .notification }
    }


    ///
    /// @fcn        StartReminderChoices.body
    /// @brief      Build the start reminder choices interface
    /// @details    Includes “Start reminders”, “Remove ” and “Custom minutes before” in the
    ///             rendered content
    ///
    /// @return     (some View) start reminder choices content
    ///
    var body: some View
    {
        VStack(alignment: .leading, spacing: 14)
        {
            Label("Start reminders", systemImage: "bell.badge").font(.headline)
            if reminder.startReminderMinutes == nil
            { Text(flexible ? "Add a reminder and choose its day and time." : "Using your Reminder & Alarm settings").font(.caption).foregroundStyle(.secondary) }
            ForEach(offsets, id: \.self)
            { minutes in
                HStack
                {
                    Text(minutes == 0 ? (flexible ? "At the chosen time" : "At the event") : "\(minutes) minutes before")
                    Spacer()
                    Button(role: .destructive)
                    { reminder.startReminderMinutes = offsets.filter { $0 != minutes } }
                    label: { Image(systemName: "trash") }
                        .accessibilityLabel("Remove " + (minutes == 0 ? "at-event reminder" : "\(minutes)-minute reminder"))
                }
            }
            Menu("Add reminder", systemImage: "plus.circle")
            {
                ForEach([0, 5, 10, 15, 30, 60, 1440], id: \.self)
                { value in
                    Button(value == 0 ? (flexible ? "At the chosen time" : "At the event") : "\(value) minutes before") { add(value) }
                        .disabled(offsets.contains(value))
                }
            }
            HStack
            {
                TextField("Custom minutes before", text: $customMinutes).keyboardType(.numberPad)
                    .accessibilityLabel("Custom reminder minutes before Start")
                Button("Add")
                { if let value = Int(customMinutes) { add(value); customMinutes = "" } }
                    .disabled(Int(customMinutes).map { $0 < 0 || offsets.contains($0) } ?? true)
            }
            if !offsets.isEmpty
            {
                Picker("Alert style", selection: $reminder.mode)
                {
                    ForEach(PlanItemReminder.Mode.allCases)
                    { mode in Text(mode.title).tag(mode).disabled(mode == .alarm && !PlanAlarmService.isSupported) }
                }
                if kind == .date
                {
                    Text(flexible ? "Choose a clock time for this reminder." : "Choose a clock time for this date-only event").font(.caption).foregroundStyle(.secondary)
                    Toggle("Set a reminder time", isOn: Binding(
                        get: { reminder.dateOnlyTimeMinutes != nil },
                        set: { reminder.dateOnlyTimeMinutes = $0 ? 540 : nil }))
                    if reminder.dateOnlyTimeMinutes != nil
                    { PlenactScheduleValueField(title: "Reminder time", date: clock, kind: .constant(.time), allowsPrecisionSelection: false) }
                }
                if flexible || (kind == .time && owningDay == nil)
                {
                    Text(flexible ? "Pick a reminder day independently of your flexible timing." : "This time-only item needs a day for its reminders").font(.caption).foregroundStyle(.secondary)
                    Toggle("Choose a reminder day", isOn: Binding(
                        get: { reminder.timeOnlyDay != nil },
                        set: { reminder.timeOnlyDay = $0 ? calendar.startOfDay(for: .now) : nil }))
                    if reminder.timeOnlyDay != nil
                    {
                        PlenactCalendarDateField(title: "Reminder day", selection: Binding(
                            get: { reminder.timeOnlyDay ?? .now }, set: { reminder.timeOnlyDay = $0 }))
                    }
                }
                Text("Early reminders use notifications. An at-event alarm follows your alert style. Past alerts are not scheduled")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if reminder.startReminderMinutes != nil
            {
                Button("Use default reminder times") { reminder.startReminderMinutes = nil; reminder.dateOnlyTimeMinutes = nil; reminder.timeOnlyDay = nil }
                Text("Your custom list replaces the default early and at-event alerts; follow-ups remain separate")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button("Reminder settings & permissions", systemImage: "bell") { showsSettings = true }
            if (try? PlanReminderPreferences.load().enabled) != true
            { Text("Plan reminders are off. Enable them in Reminder settings to receive these alerts").font(.caption).foregroundStyle(.secondary) }
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $showsSettings) { PlanReminderSettingsView() }
    }
}
