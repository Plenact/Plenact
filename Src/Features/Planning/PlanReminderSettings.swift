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
                    Text("For a one-time alert, choose a date and time or place a timed item in a dated Day. Recurring notifications use their own days and times, even in an undated List.")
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
                    Picker("Schedule", selection: Binding(get: { draft.recurrence?.frequency ?? .once }, set: { value in
                        if draft.recurrence == nil { draft.recurrence = PlanRecurrence() }
                        draft.recurrence?.frequency = value
                    })) {
                        Text("Once").tag(PlanRecurrence.Frequency.once)
                        Text("At specific times").tag(PlanRecurrence.Frequency.times)
                        Text("At intervals").tag(PlanRecurrence.Frequency.interval)
                    }
                }
                if let rule = draft.recurrence, rule.frequency != .once {
                    RecurringReminderFields(rule: Binding(get: { draft.recurrence ?? rule }, set: { draft.recurrence = $0 }))
                    Section {
                        Toggle("Send notifications", isOn: Binding(get: { draft.mode != .off },
                            set: { draft.mode = $0 ? .notification : .off }))
                        Text("Repeats use local notifications instead of Start and Finish alerts. Completing the whole item stops the series. Open Plenact regularly to refill the upcoming schedule.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("Use a separate reliable reminder for time-critical medication.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if (try? PlanReminderPreferences.load().enabled) != true {
                            Text("Turn on Plan reminders below to receive notifications.")
                        }
                    }
                } else {
                    Section {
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
                }
                if let series = card.planReminder?.recurrence?.responseID {
                    Section {
                        NavigationLink {
                            ReminderHistoryReport(series: series, title: card.word)
                        } label: { Label("Response history", systemImage: "clock.arrow.circlepath") }
                    }
                }
                if let rule = draft.recurrence, !rule.completed.isEmpty {
                    Section {
                        DisclosureGroup("Completed times") {
                            ForEach(rule.completed.sorted(by: >), id: \.self) { key in Text(key) }
                        }
                    }
                }
                Section
                {
                    Button("Plan reminder settings", systemImage: "bell") { showsSettings = true }
                    if (draft.recurrence?.frequency ?? .once) == .once {
                        Text("The global Plan reminders switch must be on. Choose a start or finish time for this item; removing its schedule or marking it complete cancels future alerts. Stop on an alarm does not mark the item complete")
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
            .navigationTitle("Reminder & Alarm")
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || (draft.recurrence?.frequency != .once && draft.recurrence?.valid == false))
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
        let repeating = (draft.recurrence?.frequency ?? .once) != .once
        if draft.recurrence?.valid == false {
            if repeating { message = "Check your reminder times and dates before saving"; return }
            var retained = PlanRecurrence()
            retained.completed = draft.recurrence?.completed ?? []
            retained.responseID = draft.recurrence?.responseID
            draft.recurrence = retained
        }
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
                    alarms: !repeating && (draft.mode == .alarm || (draft.mode == .automatic && preferences.defaultAlarm)))
            }
            await PlanReminderNotifications.shared.refresh()
            let settings = try PlanReminderPreferences.load()
            let wantsAlarm = !repeating && (draft.mode == .alarm || (draft.mode == .automatic && settings.defaultAlarm))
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

///
/// Recurring reminder setup
///
/// @section    Purpose
///     Edit wall times, weekdays and the optional final day in the existing reminder draft
///
private struct RecurringReminderFields: View
{
    @Binding var rule: PlanRecurrence
    @State private var nextTime = 720

    ///
    /// @fcn        RecurringReminderFields.clock(_:)
    /// @brief      Bridge a clock minute to a time picker
    /// @details    Use a fixed reference day so no schedule date changes when editing the clock
    ///
    /// @param[in]  minute  Draft minute binding
    ///
    /// @return     (Binding<Date>) Local picker value
    ///
    private func clock(_ minute: Binding<Int>) -> Binding<Date>
    {
        Binding(get: {
            let day = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
            return Calendar.current.date(bySettingHour: minute.wrappedValue / 60,
                minute: minute.wrappedValue % 60, second: 0, of: day) ?? day
        }, set: { date in
            minute.wrappedValue = Calendar.current.component(.hour, from: date) * 60
                + Calendar.current.component(.minute, from: date)
        })
    }


    ///
    /// @fcn        RecurringReminderFields.body
    /// @brief      Present recurrence choices and daily tracking
    /// @details    Keep interval windows within a single day and prevent duplicate entries
    ///
    /// @return     (some View) Draft-only controls
    ///
    var body: some View
    {
        Section("Reminder times") {
            if rule.frequency == .times {
                ForEach(rule.times.sorted(), id: \.self) { minute in
                    HStack {
                        Text(clock(.constant(minute)).wrappedValue, style: .time)
                        Spacer()
                        Button(role: .destructive) { rule.times.removeAll { $0 == minute } }
                        label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove \(clock(.constant(minute)).wrappedValue.formatted(date: .omitted, time: .shortened))")
                    }
                }
                DatePicker("New time", selection: clock($nextTime), displayedComponents: .hourAndMinute)
                Button("Add time", systemImage: "plus.circle") { rule.times.append(nextTime) }
                    .disabled(rule.times.contains(nextTime))
                if rule.times.isEmpty { Text("Add at least one time.").foregroundStyle(.secondary) }
            } else {
                DatePicker("From", selection: clock($rule.first), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: clock($rule.last), displayedComponents: .hourAndMinute)
                Stepper(rule.hours == 1 ? "Every hour" : "Every \(rule.hours) hours", value: $rule.hours, in: 1...24)
                if rule.first > rule.last { Text("Choose an end time later the same day.") }
                else { Text(rule.minutes.map { clock(.constant($0)).wrappedValue.formatted(date: .omitted, time: .shortened) }.joined(separator: " · ")).font(.footnote) }
            }
        }
        Section("Repeat") {
            DisclosureGroup(rule.weekdays.count == 7 ? "Every day" : "\(rule.weekdays.count) days a week") {
                ForEach(0..<7, id: \.self) { index in
                    let day = (Calendar.current.firstWeekday - 1 + index) % 7 + 1
                    Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(get: {
                        rule.weekdays.contains(day)
                    }, set: { selected in
                        if selected { rule.weekdays.insert(day) } else { rule.weekdays.remove(day) }
                    }))
                    .disabled(rule.weekdays == [day])
                }
            }
            DatePicker("Starts", selection: Binding(get: { PlanningDate.date(rule.start) ?? .now }, set: {
                rule.start = PlanningDate.key($0)
                if let end = rule.end, end < rule.start { rule.end = rule.start }
            }), displayedComponents: .date)
            Toggle("Set end date", isOn: Binding(get: { rule.end != nil }, set: {
                rule.end = $0 ? max(rule.start, PlanningDate.key(.now)) : nil
            }))
            if let end = rule.end {
                DatePicker("Last day", selection: Binding(get: { PlanningDate.date(end) ?? .now },
                    set: { rule.end = PlanningDate.key($0) }),
                    in: Calendar.current.startOfDay(for: PlanningDate.date(rule.start) ?? .now)...,
                    displayedComponents: .date)
            }
            Toggle("Track each occurrence", isOn: $rule.track)
        }
        Section {
            Toggle("Record responses", isOn: Binding(get: { rule.recordsResponses == true }, set: { enabled in
                if enabled && rule.responseID == nil { rule.responseID = UUID() }
                rule.recordsResponses = enabled
                if !enabled { rule.responseDelay = nil }
            }))
            if rule.recordsResponses == true {
                Picker("If no response", selection: $rule.responseDelay) {
                    Text("No follow-up").tag(Optional<Int>.none)
                    ForEach([5, 10, 15, 30], id: \.self) { delay in
                        Text("After \(delay) minutes").tag(Optional(delay))
                    }
                }
                Text("One additional notification can sound if no response is recorded. Opening, acknowledging, dismissing or checking off that time stops the follow-up. Silent Mode and Focus still apply.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } header: { Text("Response history") }
        footer: {
            Text("Save, then reopen Reminder & Alarm to review up to 90 days on this iPhone. Only recorded actions appear. Acknowledging an alert leaves the time unchecked. Nothing is sent automatically.")
        }
    }
}

///
/// Today's recurring reminder progress
///
/// @section    Purpose
///     Save individual check-offs without changing the outcome of the whole Card
///
struct RecurringReminderProgress: View
{
    let rule: PlanRecurrence
    let save: (PlanRecurrence) -> Bool
    @State private var failed = false
    @State private var historyFailed = false

    ///
    /// @fcn        RecurringReminderProgress.body
    /// @brief      Show only the current day's slots and their saved state
    /// @details    Refresh across midnight and report failed writes without assuming completion
    ///
    /// @return     (some View) Individually accessible time buttons
    ///
    var body: some View
    {
        TimelineView(.everyMinute) { context in
            let calendar = Calendar.current
            let slots = rule.slots(on: context.date, calendar: calendar)
            let keys = slots.map { PlanRecurrence.key($0, calendar: calendar) }
            VStack(alignment: .leading, spacing: 4) {
                Text("Today’s reminders · \(rule.completed.intersection(keys).count) of \(slots.count)")
                    .font(.subheadline.weight(.semibold))
                ForEach(slots, id: \.self) { date in
                    let key = PlanRecurrence.key(date, calendar: calendar)
                    let done = rule.completed.contains(key)
                    Button {
                        var updated = rule
                        if done { updated.completed.remove(key) } else { updated.completed.insert(key) }
                        failed = !save(updated)
                        if !failed {
                            if rule.recordsResponses == true, let series = rule.responseID {
                                do {
                                    try ReminderHistoryStore.update {
                                        $0.record(done ? .reopened : .checked, series: series, anchor: date)
                                    }
                                    historyFailed = false
                                } catch { historyFailed = true }
                            }
                            PlanReminderNotifications.shared.requestRefresh()
                        }
                    } label: {
                        Label(date.formatted(date: .omitted, time: .shortened),
                              systemImage: done ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityValue(done ? "Completed" : "Open")
                }
                Text("Check a time here. Completing the whole item stops future reminders.")
                    .font(.footnote).foregroundStyle(.secondary)
                if failed { Text("Couldn’t save this change. Try again.").foregroundStyle(.red) }
                if historyFailed { Text("The item was saved, but response history could not be updated.").foregroundStyle(.red) }
            }
        }
    }
}

///
/// Preview the exact text that will be shared
///
/// @section    Purpose
///     Let the user choose a single recurring item and reporting period before sharing
///
struct ReminderHistoryReport: View
{
    let series: UUID
    let title: String
    @State private var days = 7
    @State private var journal: ReminderJournal?
    @State private var failed = false
    @State private var confirming = false
    @Environment(\.scenePhase) private var phase

    ///
    /// @fcn        ReminderHistoryReport.body
    /// @brief      Review local history and share only by explicit action
    /// @details    Hide sharing when the file cannot be read or the chosen period has no records
    ///
    /// @return     (some View) Response history and sharing controls
    ///
    var body: some View
    {
        Form {
            Picker("Period", selection: $days) {
                ForEach([7, 30, 90], id: \.self) { Text("\($0) days").tag($0) }
            }.pickerStyle(.segmented)
            if failed { Text("Couldn’t access the response history on this iPhone.") }
            else if let journal {
                if let report = journal.report(series: series, title: title, days: days) {
                    Section {
                        Text(report).textSelection(.enabled)
                    } header: { Text("Report preview") }
                    Section {
                        ShareLink(item: report) { Label("Share report", systemImage: "square.and.arrow.up") }
                    } footer: { Text("The report includes the item name and times shown above. Choose who can see it.") }
                } else {
                    Text("No recorded activity in this period.")
                }
                Button("Clear response history", role: .destructive) { confirming = true }
                    .confirmationDialog("Clear all recorded responses for this item?", isPresented: $confirming) {
                        Button("Clear history", role: .destructive) {
                            do {
                                try ReminderHistoryStore.update { log in
                                    log.entries.removeAll { $0.series == series && $0.anchor <= .now }
                                    for index in log.entries.indices where log.entries[index].series == series {
                                        log.entries[index].responses = []
                                    }
                                }
                                self.journal = try ReminderHistoryStore.load()
                                PlanReminderNotifications.shared.requestRefresh()
                            } catch { failed = true }
                        }
                    } message: { Text("This leaves the item’s checkmarks and future reminder schedule in place.") }
            }
        }
        .navigationTitle("Response history")
        .task(id: phase) {
            guard phase == .active else { return }
            do { journal = try ReminderHistoryStore.load(); failed = false }
            catch { failed = true }
        }
    }
}
