// -------------------------------------------------------------------------------------------------
// @file       CardEditors.swift
// @brief      Explicit Card metadata editing drafts
// @details    Edits titles, members, dates, layout, and action destinations through the owner's
//             accepted save callbacks. Presents retained edit history as a read-only timeline
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Presents the names assigned to a card and lets the user maintain that list
///
/// @section    Purpose
///     Provide one interface for viewing, editing, adding, and removing users assigned to a card
///
/// @note       Member entries are stored as names or email strings; no separate user directory is
///             required
///
struct CardMembersSheet: View
{
    let onSave:       ([CardAssignee]) -> Void          /* Save typed card assignments                        */
    let memberColors: [String: Color]                   /* Shared icon colors keyed by normalized member name */

    @Environment(\.dismiss) private var dismiss         /* Dismiss action for the sheet               */
    @State private var members: [CardAssignee]          /* Local typed assignments being edited       */
    @State private var memberDraft = ""                 /* Current text input for adding a new member */

    ///
    /// @fcn        CardMembersSheet.trimmedMemberDraft
    /// @brief      Normalize a proposed manual assignment name
    /// @details    Trims outer whitespace/newlines without editing the input field
    ///
    /// @return     (String) normalized member draft, potentially empty
    ///
    /// @post       Draft text and existing assignments remain unchanged
    ///
    private var trimmedMemberDraft: String                              /* Trimmed member draft             */
    {                                                                   /* Normalized manual-assignee input */
        memberDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        CardMembersSheet.canAddMember
    /// @brief      Validate whether the manual-assignment draft can be added
    /// @details    Requires a nonblank normalized draft that does not match any current display
    ///             name by localized case-insensitive comparison, regardless of assignment kind
    ///
    /// @return     (Bool) whether Add or implicit draft inclusion on Save is permitted
    ///
    /// @post       No assignment is added by validation
    ///
    private var canAddMember: Bool      /* Add Member availability                     */
    {                                   /* Draft is non-empty and not already assigned */
        !trimmedMemberDraft.isEmpty
        && !members.contains
        {
            $0.displayName.localizedCaseInsensitiveCompare(trimmedMemberDraft) == .orderedSame
        }
    }


    ///
    /// @fcn        CardMembersSheet.normalizedMembers
    /// @brief      Prepare the assignment snapshot for explicit Save
    /// @details    Includes a valid pending manual draft, trims names, omits blanks, and
    ///             deduplicates manual names separately from registered-user IDs (falling back to
    ///             assignment UUID)
    ///
    /// @return     ([CardAssignee]) normalized assignments preserving first-occurrence order and
    ///             identity
    ///
    /// @post       Local drafts remain unchanged; a valid unsubmitted name can be included in the
    ///             result
    ///
    private var normalizedMembers: [CardAssignee]       /* Normalized members                           */
    {                                                   /* Deduplicated assignments prepared for saving */
        var seenAssignments: Set<String> = []           /* Identity keys already emitted */

        let manualDraft =                                                       /* Manual draft                          */
        canAddMember ? [CardAssignee.manual(trimmedMemberDraft)] : []           /* Optional new manual assignment        */
        let membersToSave = members + manualDraft                               /* Existing assignments plus valid draft */

        return membersToSave.compactMap
        {
            assignee in

            let trimmedName = assignee.displayName.trimmingCharacters(          /* Trimmed name              */
                in: .whitespacesAndNewlines)                            /* Normalized display name   */
            let identityKey =                                                   /* Identity key              */
            assignee.kind == .registeredUser                                    /* Stable identity namespace */
            ? "user:\(assignee.userID ?? assignee.id.uuidString)"
            : "manual:\(trimmedName.lowercased())"

            guard !trimmedName.isEmpty, seenAssignments.insert(identityKey).inserted else
            {
                return nil
            }


            return CardAssignee(
                id: assignee.id,
                kind: assignee.kind,
                userID: assignee.userID,
                displayName: trimmedName
            )
        }
    }


    ///
    /// @fcn        CardMembersSheet.init(members:memberColors:onSave:)
    /// @brief      Seed an isolated card-assignment editing draft
    /// @details    Copies typed assignments into local State and retains display colors and
    ///             submission action
    ///
    /// @param[in]  members       Initial manual/registered assignments
    /// @param[in]  memberColors  Shared icon colors keyed by lowercased display name
    /// @param[in]  onSave        Callback receiving normalized assignments
    ///
    /// @return     (CardMembersSheet) configured assignment editor
    ///
    /// @post       No assignment normalization or parent update occurs during initialization
    ///
    init(members: [CardAssignee], memberColors: [String: Color], onSave: @escaping ([CardAssignee]) -> Void)
    {
        self.onSave = onSave
        self.memberColors = memberColors
        _members = State(initialValue: members)
    }


    ///
    /// @fcn        CardMembersSheet.addMember
    /// @brief      Add the current member draft to the assigned-user list
    /// @details    Appends trimmed draft & clears input when non-empty & not already assigned
    ///
    /// @return     (Void) updates the sheet's member draft and local assignment list
    ///
    /// @pre        memberDraft contains the current text entered in the Add user field
    /// @post       A valid unique name is appended and memberDraft is cleared; invalid or duplicate
    ///             drafts are unchanged
    ///
    /// @note       Duplicate detection is case-insensitive
    ///
    private func addMember()
    {
        guard canAddMember else
        {
            return
        }


        members.append(.manual(trimmedMemberDraft))

        memberDraft = ""
    }


    ///
    /// @fcn        CardMembersSheet.body
    /// @brief      Present manual assignment editing and typed-member removal
    /// @details    Registered display names are read-only; manual names are editable. Supports
    ///             swipe removal, validated manual addition, and normalized Save/Cancel
    ///
    /// @return     (some View) member draft navigation list
    ///
    /// @post       Save submits normalizedMembers, including a valid pending draft, then dismisses.
    ///             Cancel discards local changes without invoking onSave
    ///
    var body: some View         /* Card Members layout      */
    {                           /* Member assignment editor */
        NavigationStack
        {
            List
            {
                Section("Assigned users")
                {
                    if members.isEmpty
                    {
                        Text("No users assigned")
                        .foregroundStyle(.secondary)
                    }


                    ForEach(members.indices, id: \.self)
                    {
                        index in

                        HStack(spacing: 10)
                        {
                            Image(
                                systemName: members[index].kind == .registeredUser
                                ? "person.crop.circle.fill" : "person.crop.circle"
                            )
                            .foregroundStyle(memberColors[members[index].displayName.lowercased()] ?? .accentColor)

                            if members[index].kind == .manual
                            {
                                TextField(
                                    "Name or email",
                                    text: Binding(
                                        get:
                                        {
                                            members[index].displayName
                                        },
                                        set:
                                        {
                                            members[index].displayName = $0
                                        }
                                    )
                                ).textInputAutocapitalization(.sentences)
                            }
                            else
                            {
                                Text(members[index].displayName)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        .swipeActions(edge: .trailing, allowsFullSwipe: true)
                        {
                            Button(role: .destructive)
                            {
                                members.remove(at: index)
                            }
                            label:
                            {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                }


                Section("Add user")
                {
                    HStack
                    {
                        TextField("Name or email", text: $memberDraft).textInputAutocapitalization(.sentences)
                        .onSubmit(addMember)

                        Button(action: addMember)
                        {
                            Image(systemName: "plus.circle.fill")
                        }

                        .disabled(!canAddMember)
                        .accessibilityLabel("Add member")
                    }
                }
            }

            .navigationTitle("Card members")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }


                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        onSave(normalizedMembers)
                        dismiss()
                    }
                }
            }
        }

        .presentationDragIndicator(.visible)
    }
}


///
/// Edits the visibility and ordering of Card sections
///
/// @section    Purpose
///     Keeps layout changes in local state and saves through a checked callback without deleting
///     hidden section content
///
struct CardLayoutEditor: View
{
    @State var layout: CardSectionLayout                /* Resolved layout configuration  */
    var title = "Card Layout"                           /* Editor title                   */
    let onSave:        (CardSectionLayout) -> Bool      /* Persist the edited value       */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */

    ///
    /// @fcn        CardLayoutEditor.body
    /// @brief      Build the card layout editor interface
    /// @details    Includes “Cover image”, “Reset layout” and “Cancel” in the rendered content
    ///
    /// @return     (some View) card layout editor content
    ///
    var body: some View         /* Card Layout Editor layout */
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    Toggle("Cover image", isOn: Binding(
                        get: { layout.hidesCover != true },
                        set: { layout.hidesCover = $0 ? nil : true }))
                    .accessibilityIdentifier("card.layout.showCover")
                }
                footer:
                {
                    Text("Hide the cover in this Card view without changing its photo or list preview")
                }

                Section
                {
                    ForEach(layout.order)
                    {
                        section in
                        Toggle(
                            section.title,
                            isOn: Binding(
                                get:
                                {
                                    !layout.hidden.contains(section)
                                },
                                set:
                                {
                                    if $0
                                    {
                                        layout.hidden.remove(section)
                                    }
                                    else
                                    {
                                        layout.hidden.insert(section)
                                    }
                                }
                            ))
                    }
                    .onMove
                    {
                        layout.order.move(fromOffsets: $0, toOffset: $1)
                    }
                }
                footer:
                {
                    Text(
                        """
                        Drag to reorder sections. Turn a section off to hide it. Its content is \
                        kept
                        """
                    )
                }

                Button("Reset layout")
                {
                    layout = CardSectionLayout()
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        if onSave(layout)
                        {
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}


///
/// Changes a civil day while preserving the draft clock, including daylight-saving boundaries.
///
/// @section    Purpose
///     Connect the schedule editor to its selected calendar day
///
enum CardScheduleDaySelection
{
    ///
    /// @fcn        CardScheduleDaySelection.replacingDay(of:with:calendar:)
    /// @brief      Resolve replacing day for CardScheduleDaySelection
    /// @details    Requires `!calendar.isDate(date, inSameDayAs: selected)` before continuing
    ///
    /// @param[in]  date      Date used for the operation
    /// @param[in]  selected  Selected (Date)
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Date) replacing day
    ///
    static func replacingDay(of date: Date, with selected: Date, calendar: Calendar) -> Date
    {
        guard !calendar.isDate(date, inSameDayAs: selected) else { return date }
        let clock = calendar.dateComponents([.hour, .minute, .second], from: date)
        return calendar.nextDate(after: calendar.startOfDay(for: selected).addingTimeInterval(-1),
            matching: clock,
            matchingPolicy: .nextTimePreservingSmallerComponents,
            repeatedTimePolicy: .first, direction: .forward) ?? calendar.startOfDay(for: selected)
    }
}

///
/// Edits scheduling values as an explicit draft
///
/// @section    Purpose
///     Date, clock, and precision edits remain local until an accepted Save
///
struct CardDateEditorSheet: View
{
    let allowsPrecisionSelection: Bool
    let allowsRemoval: Bool
    let oppositeDate: Date?
    let oppositeKind: CardDateKind
    let isStart: Bool
    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme
    @State private var saveFailed = false
    @State private var reminderDraft = PlanItemReminder()
    let reminderDay: Date?
    private let supportsIntent: Bool

    @State private var details: PlenactSchedule.Intent
    @State private var confirmsRemoval = false
    private var referenceDay: Date?

    ///
    /// @fcn        CardDateEditorSheet.templateMode
    /// @brief      Check the template mode condition for CardDateEditorSheet
    /// @details    Evaluates `referenceDay != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var templateMode: Bool { referenceDay != nil }
    private let saveSchedule: (PlenactSchedule, PlanItemReminder?) -> Bool

    ///
    /// @fcn        CardDateEditorSheet.flexible
    /// @brief      Check the flexible condition for CardDateEditorSheet
    /// @details    Evaluates `details.isFlexible`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var flexible: Bool { details.isFlexible }
    private let editsReminders: Bool

    ///
    /// @fcn        CardDateEditorSheet.validSchedule
    /// @brief      Check the valid schedule condition for CardDateEditorSheet
    /// @details    Uses `StartReminderRules.isValid`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var validSchedule: Bool
    {
        validDateRange && (!editsReminders
            || StartReminderRules.isValid(reminderDraft, kind: flexible ? .date : kind, owningDay: reminderDay, flexible: flexible))
    }

    ///
    /// @fcn        CardDateEditorSheet.validDateRange
    /// @brief      Check the valid date range condition for CardDateEditorSheet
    /// @details    Uses `kind.normalized` and `CardScheduleRules.isValid`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var validDateRange: Bool
    {
        if flexible { return true }
        let value = kind.normalized(date, calendar: calendar)
        return CardScheduleRules.isValid(
            start: isStart ? value : oppositeDate,
            startKind: isStart ? kind : oppositeKind,
            finish: isStart ? oppositeDate : value,
            finishKind: isStart ? oppositeKind : kind, calendar: calendar)
    }

    let title:            String                                /* User-facing title              */
    let hasExistingValue: Bool                                  /* Existing Value availability    */
    @Environment(\.dismiss) private var dismiss                 /* Close the current presentation */
    @State private var date: Date                               /* Date used by this operation    */
    @State private var kind: CardDateKind                       /* Content kind discriminator     */


    ///
    /// @fcn        CardDateEditorSheet.init(title:date:kind:oppositeDate:oppositeKind:isStart:allowsPrecisionSelection:allowsRemoval:reminder:reminderDay:onSaveWithReminders:onSave:)
    /// @brief      Initialize an optional schedule-value editor
    /// @details    Tracks whether a value already exists, seeds a missing value with the current
    ///             time, and retains its precision and checked save callback
    ///
    /// @param[in]  title                     Display title or proposed title text
    /// @param[in]  date                      Represented date for the operation
    /// @param[in]  kind                      Date, review, or collection kind selecting this
    ///                                       operation's behavior
    /// @param[in]  oppositeDate              Opposite date (Date?)
    /// @param[in]  oppositeKind              Opposite kind (CardDateKind)
    /// @param[in]  isStart                   Is start (Bool)
    /// @param[in]  allowsPrecisionSelection  Allows precision selection (Bool)
    /// @param[in]  allowsRemoval             Allows removal (Bool)
    /// @param[in]  reminder                  Reminder (PlanItemReminder?)
    /// @param[in]  reminderDay               Reminder day (Date?)
    /// @param[in]  onSaveWithReminders       Callback for on save with reminders
    /// @param[in]  onSave                    Save callback returning true only when the owner
    ///                                       accepts the edited value
    ///
    /// @return     (CardDateEditorSheet) initialized instance
    ///
    init(title: String, date: Date?, kind: CardDateKind,
         oppositeDate: Date? = nil, oppositeKind: CardDateKind = .date, isStart: Bool = true,
         allowsPrecisionSelection: Bool = true, allowsRemoval: Bool = true,
         reminder: PlanItemReminder? = nil, reminderDay: Date? = nil,
         onSaveWithReminders: ((Date?, CardDateKind, PlanItemReminder?) -> Bool)? = nil,
         onSave: @escaping (Date?, CardDateKind) -> Bool)
    {
        self.init(title: title, date: date, kind: kind, oppositeDate: oppositeDate,
                  oppositeKind: oppositeKind, isStart: isStart, allowsPrecisionSelection: allowsPrecisionSelection,
                  allowsRemoval: allowsRemoval, reminder: reminder, reminderDay: reminderDay,
                  intent: .init(), supportsIntent: false, allowsReminders: onSaveWithReminders != nil,
                  onSchedule: { value, settings in
                      onSaveWithReminders?(value.date, value.kind, settings) ?? onSave(value.date, value.kind)
                  })
    }


    ///
    /// @fcn        CardDateEditorSheet.init(title:date:kind:oppositeDate:oppositeKind:isStart:allowsPrecisionSelection:allowsRemoval:reminder:reminderDay:intent:templateAnchor:supportsIntent:allowsReminders:onSchedule:)
    /// @brief      Initialize CardDateEditorSheet
    /// @details    Sets `supportsIntent`, `reminderDay`, `allowsPrecisionSelection` and
    ///             `allowsRemoval` during construction
    ///
    /// @param[in]  title                     Text to display as the title
    /// @param[in]  date                      Date used for the operation
    /// @param[in]  kind                      Kind (CardDateKind)
    /// @param[in]  oppositeDate              Opposite date (Date?)
    /// @param[in]  oppositeKind              Opposite kind (CardDateKind)
    /// @param[in]  isStart                   Is start (Bool)
    /// @param[in]  allowsPrecisionSelection  Allows precision selection (Bool)
    /// @param[in]  allowsRemoval             Allows removal (Bool)
    /// @param[in]  reminder                  Reminder (PlanItemReminder?)
    /// @param[in]  reminderDay               Reminder day (Date?)
    /// @param[in]  intent                    Intent (PlenactSchedule.Intent)
    /// @param[in]  templateAnchor            Template anchor (Date?)
    /// @param[in]  supportsIntent            Supports intent (Bool)
    /// @param[in]  allowsReminders           Allows reminders (Bool)
    /// @param[in]  onSchedule                Callback for on schedule
    ///
    /// @return     (CardDateEditorSheet) Initialized instance
    ///
    init(title: String, date: Date?, kind: CardDateKind,
         oppositeDate: Date? = nil, oppositeKind: CardDateKind = .date, isStart: Bool = true,
         allowsPrecisionSelection: Bool = true, allowsRemoval: Bool = true,
         reminder: PlanItemReminder? = nil, reminderDay: Date? = nil,
         intent: PlenactSchedule.Intent, templateAnchor: Date? = nil,
         supportsIntent: Bool = true, allowsReminders: Bool = true,
         onSchedule: @escaping (PlenactSchedule, PlanItemReminder?) -> Bool) {
        self.supportsIntent = supportsIntent
        saveSchedule = onSchedule
        referenceDay = templateAnchor
        editsReminders = isStart && allowsReminders && templateAnchor == nil
        _details = State(initialValue: intent)
        self.reminderDay = reminderDay
        _reminderDraft = State(initialValue: reminder ?? PlanItemReminder())
        self.allowsPrecisionSelection = allowsPrecisionSelection
        self.allowsRemoval = allowsRemoval
        self.oppositeDate = oppositeDate
        self.oppositeKind = oppositeKind
        self.isStart = isStart
        self.title = title
        self.hasExistingValue = date != nil || intent.isFlexible
        _date = State(initialValue: date ?? .now)
        _kind = State(initialValue: kind)
    }


    ///
    /// @fcn        CardDateEditorSheet.saveValue(_:_:)
    /// @brief      Save value for CardDateEditorSheet
    /// @details    Requires `schedule.intent.valid(date: schedule.date, kind: schedule.kind)`
    ///             before continuing
    ///
    /// @param[in]  value      Input value
    /// @param[in]  precision  Precision (CardDateKind)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func saveValue(_ value: Date?, _ precision: CardDateKind) -> Bool
    {
        var draft = reminderDraft
        if value == nil && isStart {
            draft.clearStartTiming()
        }
        let reminder = draft == PlanItemReminder() ? nil : draft
        var schedule = PlenactSchedule()
        if value != nil {
            schedule.date = flexible ? nil : value
            schedule.kind = flexible ? .date : precision
            var info = details
            if schedule.kind.includesTime { info.period = nil }
            let context = info.context?.trimmingCharacters(in: .whitespacesAndNewlines)
            info.context = context?.isEmpty == true ? nil : context
            schedule.intent = info
        }
        guard schedule.intent.valid(date: schedule.date, kind: schedule.kind) else { return false }
        let saved = saveSchedule(schedule, reminder)
        if saved, editsReminders
        {
            Task { @MainActor in
                if let settings = try? PlanReminderPreferences.load(), settings.enabled
                {
                    try? await PlanReminderNotifications.shared.authorize(alarms:
                        reminderDraft.mode == .alarm || (reminderDraft.mode == .automatic && settings.defaultAlarm))
                }
                await PlanReminderNotifications.shared.refresh()
            }
        }
        return saved
    }


    ///
    /// @fcn        CardDateEditorSheet.selectCalendarDay(_:)
    /// @brief      Select calendar day
    /// @details    Uses `CardScheduleDaySelection.replacingDay`
    ///
    /// @param[in]  selected  Selected (Date)
    ///
    /// @return     (Void) No return value
    ///
    func selectCalendarDay(_ selected: Date) {
        date = CardScheduleDaySelection.replacingDay(of: date, with: selected, calendar: calendar)
    }


    ///
    /// @fcn        CardDateEditorSheet.cancelSelection
    /// @brief      Cancel selection for CardDateEditorSheet
    /// @details    Uses `dismiss()`
    ///
    /// @return     (Void) No return value
    ///
    func cancelSelection() { dismiss() }


    ///
    /// @fcn        CardDateEditorSheet.confirmSelection
    /// @brief      Handle confirm selection for CardDateEditorSheet
    /// @details    Requires `validSchedule` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func confirmSelection() {
        guard validSchedule else { return }
        if saveValue(kind.normalized(date, calendar: calendar), kind) { dismiss() }
        else { saveFailed = true }
    }


    #if DEBUG
    var onCalendarReady: ((CardDateEditorSheet) -> Void)?
    #endif

    ///
    /// @fcn        CardDateEditorSheet.body
    /// @brief      Build the card date editor sheet interface
    /// @details    Includes “Set”, “Time” and “Choose the reminder time or day before saving” in
    ///             the rendered content
    ///
    /// @return     (some View) card date editor sheet content
    ///
    var body: some View         /* Card Date Editor layout */
    {
        NavigationStack
        {
            ScrollView
            {
                VStack(spacing: 16)
                {
                    PlenactCalendarHeading(title: title,
                        subtitle: "Choose when, then Save when you’re ready",
                        systemImage: kind.includesDate ? "calendar" : "clock")
                    if supportsIntent {
                        FlexibleTimingPicker(details: $details, referenceDay: referenceDay)
                    }
                    if !flexible && allowsPrecisionSelection
                    {
                        Picker("Set", selection: $kind)
                        {
                            ForEach(CardDateKind.allCases)
                            {
                                kind in
                                Text(kind.title).tag(kind)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    if !flexible && kind.includesDate
                    {
                        PlenactCalendarMonthView(selectedDate: date, calendar: calendar,
                            selectionHint: "Choose this date; Save applies your changes", onSelect: selectCalendarDay)
                        #if DEBUG
                        .onAppear { onCalendarReady?(self) }
                        #endif
                    }

                    if !flexible && kind.includesTime
                    {
                        HStack
                        {
                            Text("Time")
                            FiveMinuteDatePicker(selection: $date, label: "Time", mode: .time, style: .wheels)
                        }
                        .environment(\.timeZone, calendar.timeZone)
                        .padding(.horizontal, 12)
                        .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 22))
                        .frame(maxHeight: 180)
                    }

                    if supportsIntent {
                        TimingDetails(details: $details, allowsPeriod: flexible || kind == .date, templateMode: templateMode)
                    }
                    if editsReminders, let rule = reminderDraft.recurrence, rule.frequency != .once {
                        Text("Manage recurring times in Reminder & Alarm. Changing Start leaves them in place.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if editsReminders
                    {
                        StartReminderChoices(reminder: $reminderDraft, kind: flexible ? .date : kind, owningDay: reminderDay, flexible: flexible)
                            .padding().background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 22))
                        if !StartReminderRules.isValid(reminderDraft, kind: flexible ? .date : kind, owningDay: reminderDay, flexible: flexible)
                        { Text("Choose the reminder time or day before saving").font(.footnote).foregroundStyle(.red) }
                    }
                    if !validDateRange
                    {
                        Text(
                            """
                            Finish must be after Start when both include times. For date-only \
                            values, Finish can be on the same day as Start or later
                            """
                        )
                            .font(.footnote).foregroundStyle(.red)
                    }

                    if saveFailed
                    {
                        Text("Couldn’t save this date. Your changes are still here")
                            .font(.footnote).foregroundStyle(.red)
                            .accessibilityIdentifier("planning.schedule.saveError")
                    }
                    if hasExistingValue && allowsRemoval
                    {
                        Button("Remove", role: .destructive)
                        {
                            confirmsRemoval = true
                        }
                        .confirmationDialog(isStart ? "Remove Start, its details and custom start reminders?" : "Remove this timing and its details?", isPresented: $confirmsRemoval, titleVisibility: .visible) {
                            Button("Remove", role: .destructive) {
                                if saveValue(nil, .date) { dismiss() }
                                else { saveFailed = true }
                            }
                        }
                    }
                } .padding()
            }
            .background(PlenactCalendarPalette.paper(colorScheme).ignoresSafeArea())
            .onChange(of: date) { _, _ in saveFailed = false }
            .onChange(of: kind) { _, _ in saveFailed = false }
            .navigationTitle("Schedule")
            .toolbarBackground(PlenactCalendarPalette.paper(colorScheme), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel", action: cancelSelection)
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save", action: confirmSelection)
                    .disabled(!validSchedule)
                }
            }
        }
        .tint(PlenactCalendarPalette.teal(colorScheme))
        .presentationBackground(PlenactCalendarPalette.paper(colorScheme))
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
        .accessibilityIdentifier("planning.scheduleCalendar")
    }
}


///
/// Edits a checklist item's action type as a draft
///
/// @section    Purpose
///     Selects plain, linked-Card, or URL behavior from available candidates and publishes the
///     resulting item only through checked saving
///
struct ChecklistItemTypeEditor: View
{
    let item:                   KanbanChecklistItem                     /* Item under consideration   */
    let candidates:             [KanbanCard]                            /* Eligible operation targets */
    let onSave:                 (KanbanChecklistItem) -> Bool           /* Persist the edited value   */
    @State private var type:    ChecklistItemType                       /* Content type discriminator */
    @State private var urlText: String                                  /* URL text                   */

    @State private var cardID:  Int?                    /* Owner-local Card identifier    */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */


    ///
    /// @fcn        ChecklistItemTypeEditor.init(item:initialType:candidates:onSave:)
    /// @brief      Seed checklist type editing without losing retained content
    /// @details    Loads the selected type, retained linked-card identity, and retained URL into
    ///             independent draft state and keeps the available card candidates
    ///
    /// @param[in]  item         Item supplied to this operation
    /// @param[in]  initialType  Checklist presentation initially selected in the editor
    /// @param[in]  candidates   Candidates supplied to this operation
    /// @param[in]  onSave       Save callback returning true only when the owner accepts the edited
    ///                          value
    ///
    /// @return     (ChecklistItemTypeEditor) initialized instance
    ///
    init(
        item:        KanbanChecklistItem,
        initialType: ChecklistItemType,
        candidates:  [KanbanCard],
        onSave:      @escaping (KanbanChecklistItem) -> Bool
    )
    {
        self.item = item;
        self.candidates = candidates;
        self.onSave = onSave
        _type = State(initialValue: initialType)
        _cardID = State(initialValue: item.retainedCardID)
        _urlText = State(initialValue: item.retainedURL?.absoluteString ?? "")
    }


    ///
    /// @fcn        ChecklistItemTypeEditor.url
    /// @brief      Resolve url for ChecklistItemTypeEditor
    /// @details    Uses `urlText.trimmingCharacters` and `url.scheme?.lowercased`
    ///
    /// @return     (URL?) url when available
    ///
    private var url: URL?       /* Resource location */
    {
        let text =                                                      /* Text being processed */
            urlText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
        url.host?.isEmpty == false
        else
        {
            return nil
        }

        return url
    }

    ///
    /// @fcn        ChecklistItemTypeEditor.body
    /// @brief      Build the checklist item type editor interface
    /// @details    Includes “Item type”, “Choose a card from this board” and “Card” in the rendered
    ///             content
    ///
    /// @return     (some View) checklist item type editor content
    ///
    var body: some View         /* Checklist Item Type Editor layout */
    {
        NavigationStack
        {
            Form
            {
                Picker("Item type", selection: $type)
                {
                    ForEach(ChecklistItemType.allCases)
                    {
                        Text($0.title).tag($0)
                    }
                }

                if type == .linkedCard
                {
                    Section("Choose a card from this board")
                    {
                        Picker("Card", selection: $cardID)
                        {
                            Text("Choose a card").tag(Optional<Int>.none)
                            ForEach(candidates.filter
                                {
                                    !$0.isSectionDivider
                                } .sorted
                                {
                                    $0.word < $1.word
                                })
                            {
                                card in
                                Text(card.word + " · " + card.listTitle).completedItemTitle(card.isTitleChecked).tag(Optional(card.id))
                            }
                        }
                    }
                }
                else if type == .webLink
                {
                    TextField("https://example.com", text: $urlText).keyboardType(.URL).textInputAutocapitalization(
                        .never
                    ).autocorrectionDisabled()
                    Text("Enter a complete http or https website address").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Checklist item type").navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        var updated = item      /* Edited value to publish */

                        switch type
                        {
                        case .standard:

                            updated.content = .standard

                        case .linkedCard:
                            if let cardID
                            {
                                if cardID != item.retainedCardID
                                {
                                    updated.linkedCollectionID = nil
                                }
                                ;

                                updated.content = .linkedCard(cardID: cardID)
                            }

                        case .actionDetail:

                            updated.content = .actionDetail(item.retainedDetail ?? KanbanChecklistActionDetail())

                        case .webLink:
                            if let url
                            {
                                updated.content = .webLink(url)
                            }
                        }

                        if onSave(updated)
                        {
                            dismiss()
                        }
                    }
                    .disabled(
                        (type == .linkedCard && !candidates.contains
                            {
                                $0.id == cardID
                            })
                        || (type == .webLink && url == nil))
                }
            }
        }
    }
}


///
/// Presents the full editor for a card's title, board subtitle, and detail description
///
/// @section    Purpose
///     Collect card display text and submit the completed values through the supplied save callback
///
/// @note       The parent card view owns persistence; cancel dismisses without invoking the
///             callback
///
struct CardInfoEditorSheet: View
{
    let onSave:       (String, String, String) -> Void          /* Callback receiving the edited card text       */
    let presentation: ItemPresentation                          /* Item kind used for accessible creation labels */

    @Environment(\.dismiss) private var dismiss         /* Dismiss action for the sheet         */
    private let isTitleChecked: Bool
    @State private var title:       String              /* Draft text for the title field       */
    @State private var subtitle:    String              /* Draft text for the subtitle field    */
    @State private var description: String              /* Draft text for the description field */


    ///
    /// @fcn        CardInfoEditorSheet.trimmedTitle
    /// @brief      Return the title draft without surrounding whitespace
    /// @details    Trims leading and trailing whitespace and newline characters before validation
    ///             or saving
    ///
    /// @return     (String) normalized title draft; may be empty when the input contains only
    ///             whitespace
    ///
    /// @pre        title contains the current text-field value
    /// @post       The stored title draft is unchanged
    ///
    private var trimmedTitle: String                            /* Trimmed title               */
    {                                                           /* Normalized card title draft */
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        CardInfoEditorSheet.init(card:onSave:)
    /// @brief      Initialize the card information editor
    /// @details    Seeds the title, subtitle, and description fields from the selected card and
    ///             stores its save callback
    ///
    /// @param[in]  card    Card whose information will be edited
    /// @param[in]  onSave  Callback that applies the edited title, subtitle, and description
    ///
    /// @return     (CardInfoEditorSheet) configured card information form
    ///
    /// @pre        card contains the current values to present in the form
    /// @post       All editable fields begin with the selected card's current display values
    ///
    init(card: KanbanCard, onSave: @escaping (String, String, String) -> Void)
    {
        self.isTitleChecked = card.isTitleChecked
        self.onSave = onSave
        self.presentation = card.presentation
        _title = State(initialValue: card.word)
        _subtitle = State(initialValue: card.subtitle)
        _description = State(
            initialValue: card.descriptionText)
    }


    ///
    /// @fcn        CardInfoEditorSheet.body
    /// @brief      Build the card information editing form
    /// @details    Presents title, subtitle, and description fields with Cancel and validated Save.
    ///             Only the title is trimmed; subtitle/description are submitted exactly as entered
    ///
    /// @return     (some View) modal form for updating card display information
    ///
    /// @pre        Editor state has been initialized from the selected card
    /// @post       Save invokes onSave with the edited values; Cancel dismisses without applying
    ///             them
    ///
    var body: some View         /* Card Info Editor layout                    */
    {                           /* Card title, subtitle, and description form */
        NavigationStack
        {
            Form
            {
                Section("Card details")
                {
                    TextField("Title", text: $title).textInputAutocapitalization(.sentences)
                        .completedItemTitle(isTitleChecked)

                    TextField("Subtitle", text: $subtitle).textInputAutocapitalization(.sentences)
                }


                Section("Description")
                {
                    RichTextEditor(placeholder: "Description", text: $description)
                }
            }

            .navigationTitle("Update \(presentation.title) Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }


                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        onSave(trimmedTitle, subtitle, description)
                        dismiss()
                    }

                    .disabled(trimmedTitle.isEmpty)
                }
            }
        }

        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}


///
/// Opens an existing preview schedule value without navigating into the Card
///
/// @section    Purpose
///     Reuses the Card date editor for start and due values and forwards an otherwise unchanged
///     record through the owning List's update callback. Locked records remain display-only
///
struct CardPreviewDateEditor: ViewModifier
{
    let card:     KanbanCard                    /* Card under consideration */
    let isStart:  Bool                          /* Start state              */
    let onUpdate: (KanbanCard) -> Void          /* Publish item edits       */
    @Environment(\.planningCalendarAccess) private var reminderAccess
    @Environment(\.cardMovementSource) private var reminderOwner

    ///
    /// @fcn        CardPreviewDateEditor.owningReminderDay
    /// @brief      Resolve owning reminder day for CardPreviewDateEditor
    /// @details    Requires a value from `reminderAccess` before continuing
    ///
    /// @return     (Date?) owning reminder day when available
    ///
    private var owningReminderDay: Date?
    {
        guard let access = reminderAccess else { return nil }
        let matches = PlanReminderPlanner.items(document: access.document, library: access.library).filter
        { $0.source.card == card && (reminderOwner == nil || $0.source.collectionID == reminderOwner) }
        return matches.count == 1 ? matches[0].day : nil
    }
    @State private var confirmsCompletedEdit = false
    @State private var isPresented = false      /* Presentation visibility  */


    ///
    /// @fcn        CardPreviewDateEditor.body(content:)
    /// @brief      Present a date editor from the preview's existing date label
    /// @details    Uses a plain button to consume date taps independently of row navigation. Save
    ///             and Remove change only the selected schedule value and its precision; Cancel
    ///             leaves the record unchanged. Rechecks the read-only lock on save
    ///
    /// @param[in]  content  Existing date label retaining its preview styling
    ///
    /// @return     (some View) date control with a locally presented editor
    ///
    func body(content: Content) -> some View
    {
        Button
        {
            if card.isTitleChecked { confirmsCompletedEdit = true }
            else { isPresented = true }
        }
        label:
        {
            content.contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(card.isEditingLocked)
        .accessibilityLabel(isStart ? "Edit start date" : "Edit due date")
        .accessibilityValue(
            (isStart ? card.startDate : card.dueDate).map
            {
                (isStart ? card.startDateKind : card.dueDateKind).label(for: $0)
            } ?? "Not set"
        )
        .accessibilityIdentifier(isStart ? "card.preview.editStartDate" : "card.preview.editDueDate")
        .alert("Edit completed item?", isPresented: $confirmsCompletedEdit)
        {
            Button("Edit item") { isPresented = true }
            Button("Cancel", role: .cancel) { }
        }
        message: { Text("This item is marked complete. Are you sure you want to change its schedule?") }
        .sheet(isPresented: $isPresented)
        {
            CardDateEditorSheet(
                title: isStart ? "Start date" : "Due date",
                date: isStart ? card.startDate : card.dueDate,
                kind: isStart ? card.startDateKind : card.dueDateKind,
                oppositeDate: isStart ? card.dueDate : card.startDate,
                oppositeKind: isStart ? card.dueDateKind : card.startDateKind, isStart: isStart,
                reminder: card.planReminder, reminderDay: owningReminderDay,
                intent: isStart ? card.startSchedule.intent : card.finishSchedule.intent,
                onSchedule: { schedule, reminder in
                    guard !card.isEditingLocked else { return false }
                    var updated = card
                    if isStart {
                        updated.startSchedule = schedule
                        updated.planReminder = reminder
                    } else { updated.finishSchedule = schedule }
                    if updated.expectedWindow == nil { updated.startSchedule.intent.expected = nil }
                    guard CardScheduleRules.isValid(updated) else { return false }
                    onUpdate(updated)
                    return true
                })
            .presentationDetents([.large])
            .databaseActivityOverlay()
        }
    }
}


///
/// Displays a Card's saved updates without exposing reversal controls
///
/// @section    Purpose
///     Presents creation metadata and newest-first revisions with selective undo
///
struct CardEditHistorySheet: View
{
    @Binding var card: KanbanCard                               /* Latest accepted content         */
    let canUndo: Bool                                           /* Editor can save a reversal      */
    let onUndo: (CardEditRecord, Bool) throws -> Void           /* Confirmed undo callback         */
    let onClear: ()                           -> Bool           /* Save the cleared history        */
    @Environment(\.dismiss) private var dismiss                 /* Close the presentation          */
    var onMetadata: ((CardMetadata?) -> Bool)? = nil
    @State private var pendingConflict: CardEditRecord?         /* Older revision with newer edits */
    @State private var confirmsClear = false                    /* Confirm revision deletion       */
    @State private var showsClearFailure = false                /* Clear could not be saved        */
    @State private var showsUndoFailure = false                 /* Undo could not be applied       */

    ///
    /// @fcn        CardEditHistorySheet.body
    /// @brief      Build the card edit history sheet interface
    /// @details    Includes “Keywords & Metadata”, “Info” and “Completion reflections” in the
    ///             rendered content
    ///
    /// @return     (some View) card edit history sheet content
    ///
    var body: some View
    {
        NavigationStack
        {
            List
            {
                if onMetadata != nil || card.metadata != nil {
                    Section {
                        NavigationLink {
                            MetadataEditor(existing: card.metadata, editable: canUndo && onMetadata != nil) { value in
                                onMetadata?(value) == true
                            }
                        } label: {
                            Label("Keywords & Metadata", systemImage: "number")
                        }
                    }
                }
                Section("Info")
                {
                    if let place = card.metadata?.creationPlace { LabeledContent("Created near", value: place) }
                    LabeledContent("Created by", value: card.creationHistory?.context?.author?.label ??
                        "Unknown"
                    )
                    LabeledContent("Created on", value: timestamp(card.createdAt, fallback:
                        "Unknown"
                    ))
                    LabeledContent("Origin", value: card.creationHistory?.context?.origin?.label ??
                        "Unknown"
                    )

                    if let latest = card.lastEditHistory
                    {
                        LabeledContent("Last edited by", value: latest.context?.author?.label ??
                            "Unknown"
                        )
                        LabeledContent("Last edited on", value: timestamp(latest.timestamp, fallback:
                            "Unknown"
                        ))
                    }
                    else
                    {
                        LabeledContent("Last edit", value: "No edits recorded")
                    }
                }

                if let origin = card.routineOrigin {
                    RoutineOriginSection(origin: origin, card: card)
                }
                if let events = card.completionEvents, !events.isEmpty
                {
                    Section("Completion reflections")
                    {
                        ForEach(Array(events.reversed())) { event in
                            VStack(alignment: .leading, spacing: 6)
                            {
                                Text(event.completedAt?.formatted(
                                    date: .abbreviated, time: .shortened)
                                     ?? "Completion time not recorded").font(.subheadline)
                                if let rating = event.rating { Text("How it went: \(rating)/5") }
                                if let reflection = event.reflection { Text(reflection) }
                                if event.rating == nil && event.reflection == nil
                                {
                                    Text("No reflection added").foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                Section("Revision history")
                {
                    if card.revisions.isEmpty
                    {
                        Text("Saved changes will appear here")
                            .foregroundStyle(.secondary)
                    }
                    else
                    {
                        ForEach(Array(card.revisions.reversed()), content: revisionRow)
                        if canUndo
                        {
                            Button("Clear Revision History", role: .destructive)
                            {
                                confirmsClear = true
                            }
                        }
                    }
                }
            }
            .navigationTitle("Info & History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Replace newer edits?", isPresented: Binding(
                get: { pendingConflict != nil },
                set: { if !$0 { pendingConflict = nil } }), titleVisibility: .visible, presenting: pendingConflict)
            {
                record in
                Button("Replace newer values", role: .destructive)
                {
                    applyUndo(record, replacingConflicts: true)
                }
                Button("Cancel", role: .cancel) {}
            }
            message:
            {
                _ in
                Text(
                    """
                    This revision includes fields changed again later. Undo will restore their \
                    earlier values
                    """
                )
            }
            .confirmationDialog("Clear revision history?", isPresented: $confirmsClear, titleVisibility: .visible)
            {
                Button("Clear Revision History", role: .destructive)
                {
                    showsClearFailure = !onClear()
                }
                Button("Cancel", role: .cancel) {}
            }
            message:
            {
                Text(
                    """
                    This permanently removes saved revisions and their undo actions for this item
                    """
                )
            }
            .alert("Couldn’t clear revision history", isPresented: $showsClearFailure)
            {
                Button("OK", role: .cancel) {}
            }
            .alert("Couldn’t undo this revision", isPresented: $showsUndoFailure)
            {
                Button("OK", role: .cancel) {}
            }
            message:
            {
                Text("The selected changes could not be restored to this item")
            }
        }
    }


    ///
    /// @fcn        CardEditHistorySheet.revisionRow(_:)
    /// @brief      Build a revision entry with its timestamp, changed fields, and Undo action
    /// @details    Shows the revision summary and details with controls for supported recoverable
    ///             fields
    ///
    /// @param[in]  record  Revision record displayed or restored
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    private func revisionRow(_ record: CardEditRecord) -> some View
    {
        VStack(alignment: .leading, spacing: 8)
        {
            Text(record.summary)
            Text(record.context?.author?.label ?? "Unknown author")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(timestamp(record.timestamp, fallback: "Unknown"))
                .font(.caption)
                .foregroundStyle(.secondary)

            if !record.undoableChanges.isEmpty
            {
                DisclosureGroup("Before and after")
                {
                    ForEach(record.undoableChanges, id: \.field)
                    {
                        change in
                        VStack(alignment: .leading, spacing: 4)
                        {
                            Text(fieldLabel(change.field)).font(.subheadline.weight(.semibold))
                            LabeledContent("Before", value: valueLabel(change.previousValue, field: change.field))
                            LabeledContent("After", value: valueLabel(change.newValue, field: change.field))
                        }
                        .padding(.vertical, 4)
                    }
                }
                if canUndo
                {
                    Button(record.undoableChanges.count == record.changes.count
                        ? "Undo this change" : "Undo the changes shown above")
                    {
                        applyUndo(record)
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .padding(.vertical, 4)
    }


    ///
    /// @fcn        CardEditHistorySheet.applyUndo(_:replacingConflicts:)
    /// @brief      Apply revision Undo and present conflicts or failures
    /// @details    Calls the revision callback and retains conflict information for explicit
    ///             confirmation
    ///
    /// @param[in]  record              Revision record displayed or restored
    /// @param[in]  replacingConflicts  Whether confirmed conflicting field values may be replaced
    ///
    /// @return     (Void) no return value
    ///
    private func applyUndo(_ record: CardEditRecord, replacingConflicts: Bool = false)
    {
        do
        {
            try onUndo(record, replacingConflicts)
        }
        catch CardRevisionUndoError.conflict
        {
            pendingConflict = record
        }
        catch
        {
            showsUndoFailure = true
        }
    }


    ///
    /// @fcn        CardEditHistorySheet.timestamp(_:fallback:)
    /// @brief      Format a revision timestamp or return its fallback label
    /// @details    Formats a known date using abbreviated date and short time styles
    ///
    /// @param[in]  date      Date represented by this operation
    /// @param[in]  fallback  Display text used when no timestamp is available
    ///
    /// @return     (String) result produced from the current inputs and state
    ///
    private func timestamp(_ date: Date?, fallback: String) -> String
    {
        date?.formatted(date: .abbreviated, time: .shortened) ?? fallback
    }


    ///
    /// @fcn        CardEditHistorySheet.fieldLabel(_:)
    /// @brief      Resolve the readable name of a revision field
    /// @details    Maps persisted revision field keys to labels shown in the history sheet
    ///
    /// @param[in]  field  Stored field name used to select its representation
    ///
    /// @return     (String) result produced from the current inputs and state
    ///
    private func fieldLabel(_ field: String) -> String
    {
        switch field
        {
        case "metadata": "Keywords & Metadata"
        case "location": "Location"
        case "locationOptions": "Location options"
        case "word": "Title"
        case "subtitleOverride": "Subtitle"
        case "descriptionOverride": "Body"
        case "startDate": "Start date"
        case "startDateKind": "Start date format"
        case "dueDate": "Due date"
        default: "Due date format"
        }
    }


    ///
    /// @fcn        CardEditHistorySheet.valueLabel(_:field:)
    /// @brief      Decode a stored revision field into a readable value
    /// @details    Decodes supported JSON field values for presentation and handles absent values
    ///
    /// @param[in]  value  Value inspected, merged, or formatted
    /// @param[in]  field  Stored field name used to select its representation
    ///
    /// @return     (String) result produced from the current inputs and state
    ///
    private func valueLabel(_ value: Data?, field: String) -> String
    {
        guard let value else { return "None" }

        let decoder = JSONDecoder()

        switch field
        {
        case "metadata":
            guard let metadata = try? decoder.decode(CardMetadata.self, from: value) else { return "Unavailable" }
            return (metadata.keywords + metadata.fields.map { "\($0.name) – \($0.value)" }).joined(separator: ", ")
        case "locationOptions":
            return (try? decoder.decode([String].self, from: value))?.joined(separator: ", ") ?? "Unavailable"
        case "startDate", "dueDate":
            return timestamp(try? decoder.decode(Date.self, from: value), fallback: "None")
        case "startDateKind", "dueDateKind":
            return (try? decoder.decode(CardDateKind.self, from: value))?.title ?? "Unavailable"
        default:
            guard let text = try? decoder.decode(String.self, from: value) else
            {
                return "Unavailable"
            }
            return text.isEmpty ? "Empty" : text
        }
    }
}


///
/// Five minute date picker
///
/// @section    Purpose
///     Native five-minute date/time picker with compact and wheel presentations
///
struct FiveMinuteDatePicker: UIViewRepresentable
{
    @Binding var selection: Date
    let label: String
    var mode: UIDatePicker.Mode = .dateAndTime
    var style: UIDatePickerStyle = .compact
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    ///
    /// @fcn        FiveMinuteDatePicker.makeCoordinator
    /// @brief      Bridge native date-picker changes into the current SwiftUI selection binding
    /// @details    Returns `Coordinator(selection: $selection)`
    ///
    /// @return     (Coordinator) Coordinator retained for this native view bridge
    ///
    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }


    ///
    /// @fcn        FiveMinuteDatePicker.makeUIView(context:)
    /// @brief      Create a native date picker with five-minute increments and the requested
    ///             presentation
    /// @details    Uses `picker.addTarget`, `Coordinator.changed` and
    ///             `picker.setContentHuggingPriority`
    ///
    /// @param[in]  context  SwiftUI bridge context containing the retained coordinator
    ///
    /// @return     (UIDatePicker) Configured native view
    ///
    func makeUIView(context: Context) -> UIDatePicker
    {
        let picker = UIDatePicker()
        picker.datePickerMode = mode
        picker.preferredDatePickerStyle = style
        picker.minuteInterval = 5
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        picker.setContentHuggingPriority(.required, for: .horizontal)
        return picker
    }


    ///
    /// @fcn        FiveMinuteDatePicker.sizeThatFits(_:uiView:context:)
    /// @brief      Provide usable compact or wheel dimensions so native date controls do not
    ///             collapse
    /// @details    Uses `uiView.systemLayoutSizeFitting`
    ///
    /// @param[in]  proposal  Size proposed by the SwiftUI layout
    /// @param[in]  uiView    Existing native view being measured or updated
    /// @param[in]  context   SwiftUI bridge context containing the retained coordinator
    ///
    /// @return     (CGSize?) Usable native picker dimensions for its presentation style
    ///
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIDatePicker, context: Context) -> CGSize?
    {
        if style == .wheels
        {
            return CGSize(width: proposal.width ?? 320, height: 180)
        }
        // Compact UIKit pickers can report no intrinsic width before their first layout.
        // Supply a usable ideal size instead of letting SwiftUI collapse them to a tiny pill
        let fitting = uiView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        return CGSize(width: max(220, fitting.width), height: max(36, fitting.height))
    }


    ///
    /// @fcn        FiveMinuteDatePicker.updateUIView(_:context:)
    /// @brief      Refresh date-picker context and selection without animating programmatic updates
    /// @details    Uses `picker.setDate`
    ///
    /// @param[in]  picker   Native date picker supplying or receiving the current selection
    /// @param[in]  context  SwiftUI bridge context containing the retained coordinator
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ picker: UIDatePicker, context: Context)
    {
        context.coordinator.selection = $selection
        picker.calendar = calendar
        picker.locale = locale
        picker.timeZone = timeZone
        picker.accessibilityLabel = label
        if picker.date != selection { picker.setDate(selection, animated: false) }
    }


    ///
    /// Coordinator for FiveMinuteDatePicker
    ///
    /// @section    Purpose
    ///     Forward native five-minute picker changes to the current SwiftUI date binding
    ///
    final class Coordinator: NSObject
    {
        var selection: Binding<Date>

        ///
        /// @fcn        FiveMinuteDatePicker.Coordinator.init(selection:)
        /// @brief      Retain the selection binding for native date-picker callbacks
        /// @details    Sets `selection` during construction
        ///
        /// @param[in]  selection  SwiftUI date binding retained by the coordinator
        ///
        /// @return     (Coordinator) Initialized Coordinator
        ///
        init(selection: Binding<Date>) { self.selection = selection }


        ///
        /// @fcn        FiveMinuteDatePicker.Coordinator.changed(_:)
        /// @brief      Write the native picker's selected date into its SwiftUI binding
        /// @details    Sets `selection.wrappedValue` before returning
        ///
        /// @param[in]  picker  Native date picker supplying or receiving the current selection
        ///
        /// @return     (Void) No return value
        ///
        @objc func changed(_ picker: UIDatePicker) { selection.wrappedValue = picker.date }
    }
}


///
/// Shared schedule field for template drafts and time-only preferences. Save updates only the
/// supplied binding; the owning screen retains its persistence action.
///
/// @section    Purpose
///     Edit the date or time of one schedule endpoint
///
struct PlenactScheduleValueField: View
{
    let title: String
    @Binding var date: Date
    @Binding var kind: CardDateKind
    var allowsPrecisionSelection = true
    @State private var showsEditor = false
    @Environment(\.calendar) private var calendar

    ///
    /// @fcn        PlenactScheduleValueField.formattedValue
    /// @brief      Resolve formatted value for PlenactScheduleValueField
    /// @details    Uses `Date.FormatStyle` and `date.formatted`
    ///
    /// @return     (String) formatted value
    ///
    private var formattedValue: String
    {
        var style = Date.FormatStyle(date: kind.includesDate ? .abbreviated : .omitted,
            time: kind.includesTime ? .shortened : .omitted)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = calendar.locale ?? .current
        return date.formatted(style)
    }

    ///
    /// @fcn        PlenactScheduleValueField.body
    /// @brief      Build the Plenact schedule value field interface
    /// @details    Composes `Button`, `HStack` and `Text` for PlenactScheduleValueField
    ///
    /// @return     (some View) Plenact schedule value field content
    ///
    var body: some View
    {
        Button { showsEditor = true } label:
        {
            HStack
            {
                Text(title).foregroundStyle(.primary)
                Spacer(minLength: 12)
                Text(formattedValue).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Image(systemName: kind.includesDate ? "calendar" : "clock").foregroundStyle(.tint)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edit this value, then Save to apply your selection")
        .sheet(isPresented: $showsEditor)
        {
            CardDateEditorSheet(title: title, date: date, kind: kind,
                allowsPrecisionSelection: allowsPrecisionSelection, allowsRemoval: false)
            { value, precision in
                guard let value else { return false }
                date = value
                kind = precision
                return true
            }
            .environment(\.calendar, calendar)
            .presentationDetents([.large])
        }
    }
}

///
/// Flexible timing picker
///
/// @section    Purpose
///     Choose how precisely to describe the timing of an activity
///
private struct FlexibleTimingPicker: View {
    @Binding var details: PlenactSchedule.Intent
    let referenceDay: Date?
    @Environment(\.calendar) private var calendar

    ///
    /// @fcn        FlexibleTimingPicker.body
    /// @brief      Build the flexible timing picker interface
    /// @details    Includes “Flexible” and “When” in the rendered content
    ///
    /// @return     (some View) flexible timing picker content
    ///
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { details.isFlexible }, set: { enabled in
                details.when = enabled ? .resolve(.laterToday, on: referenceDay ?? .now, calendar: calendar) : nil
            })) { Label("Flexible", systemImage: "clock.arrow.circlepath") }
            if let timing = details.when {
                HStack {
                    Text("When")
                    Spacer()
                    Menu {
                        ForEach(PlenactSchedule.Expression.allCases, id: \.self) { choice in
                            Button(choice.title) {
                                details.when = .resolve(choice, on: referenceDay ?? .now, calendar: calendar)
                            }
                        }
                    } label: {
                        HStack {
                            Text(timing.label(now: referenceDay ?? .now, calendar: calendar))
                            Image(systemName: "chevron.up.chevron.down")
                        }
                    }
                }
                Text(timing.bounds(calendar) ?? "No deadline. Revisit this when you’re ready.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.padding().background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 22))
    }
}

///
/// Timing details
///
/// @section    Purpose
///     Expose additional scheduling choices for the current endpoint
///
private struct TimingDetails: View {
    @Binding var details: PlenactSchedule.Intent
    let allowsPeriod: Bool
    let templateMode: Bool

    ///
    /// @fcn        TimingDetails.choice(_:_:empty:)
    /// @brief      Present choice in TimingDetails
    /// @details    Composes `HStack`, `Text` and `Spacer` for TimingDetails
    ///
    /// @param[in]  title      Text to display as the title
    /// @param[in]  selection  Selection (Binding<T?>)
    /// @param[in]  empty      Empty (String)
    ///
    /// @return     (some View) choice view
    ///
    private func choice<T: RawRepresentable & CaseIterable & Hashable>(
        _ title: String, _ selection: Binding<T?>, empty: String = "Unspecified"
    ) -> some View where T.RawValue == String {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: selection) {
                Text(empty).tag(T?.none)
                ForEach(Array(T.allCases), id: \.self) { option in
                    Text(option.rawValue.replacingOccurrences(of: "_", with: " ").capitalized).tag(Optional(option))
                }
            }.labelsHidden()
        }
    }


    ///
    /// @fcn        TimingDetails.body
    /// @brief      Build the timing details interface
    /// @details    Includes “Why this timing matters” and “Timing context” in the rendered content
    ///
    /// @return     (some View) timing details content
    ///
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if allowsPeriod { choice("Time of day", $details.period, empty: "Anytime") }
            DisclosureGroup("Additional details") {
                choice("Importance", $details.importance)
                choice("Commitment", $details.commitment)
                choice("Flexibility", $details.flexibility)
                if !templateMode {
                    TextField("Why this timing matters", text: Binding(
                        get: { details.context ?? "" }, set: { details.context = $0 }), axis: .vertical)
                        .lineLimit(2...6).accessibilityLabel("Timing context")
                }
            }
        }.padding().background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 22))
    }
}

///
/// Edit both endpoints in a draft so moving a window past its original finish is one save.
///
/// @section    Purpose
///     Open the editor for an expected arrival interval
///
struct ExpectedWindowButton: View {
    let start: Date
    let finish: Date?
    let expected: Bool
    var onSaved: () -> Void = {}
    let save: (ExpectedWindow, Bool) -> Bool
    @State private var presenting = false
    @State private var saved = false

    ///
    /// @fcn        ExpectedWindowButton.body
    /// @brief      Build the expected window button interface
    /// @details    Composes `Button`, `Label` and `ExpectedWindowEditor` for ExpectedWindowButton
    ///
    /// @return     (some View) expected window button content
    ///
    var body: some View {
        Button {
            saved = false
            presenting = true
        } label: {
            Label(expected ? "Edit expected window" : "Expected window", systemImage: "clock.badge.questionmark")
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $presenting, onDismiss: { if saved { onSaved() } }) {
            ExpectedWindowEditor(start: start, finish: finish, expected: expected) { window, enabled in
                saved = save(window, enabled)
                return saved
            }
        }
    }
}

///
/// Expected window editor
///
/// @section    Purpose
///     Edit the start and finish of the expected window together
///
struct ExpectedWindowEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var finish: Date
    @State private var enabled = true
    @State private var rejected = false
    let expected: Bool
    let save: (ExpectedWindow, Bool) -> Bool

    ///
    /// @fcn        ExpectedWindowEditor.init(start:finish:expected:save:)
    /// @brief      Initialize ExpectedWindowEditor
    /// @details    Sets `expected` and `save` during construction
    ///
    /// @param[in]  start     Start (Date)
    /// @param[in]  finish    Finish (Date?)
    /// @param[in]  expected  Expected (Bool)
    /// @param[in]  save      Callback for save
    ///
    /// @return     (ExpectedWindowEditor) Initialized instance
    ///
    init(start: Date, finish: Date?, expected: Bool, save: @escaping (ExpectedWindow, Bool) -> Bool) {
        let first = Calendar.current.dateInterval(of: .minute, for: start)?.start ?? start
        _start = State(initialValue: first)
        _finish = State(initialValue: finish.flatMap { Calendar.current.dateInterval(of: .minute, for: $0)?.start }
            ?? first.addingTimeInterval(7200))
        self.expected = expected
        self.save = save
    }


    ///
    /// @fcn        ExpectedWindowEditor.body
    /// @brief      Build the expected window editor interface
    /// @details    Includes “From”, “Until” and “Choose an end after the start.” in the rendered
    ///             content
    ///
    /// @return     (some View) expected window editor content
    ///
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("From", selection: $start)
                        .onChange(of: start) { old, new in
                            if new >= finish || !Calendar.current.isDate(old, inSameDayAs: new) {
                                finish = new.addingTimeInterval(max(60, finish.timeIntervalSince(old)))
                            }
                        }
                    DatePicker("Until", selection: $finish)
                    if finish <= start { Text("Choose an end after the start.").foregroundStyle(.red) }
                } footer: {
                    Text("Expect something anytime in this window, like a delivery or a call. Start reminders count back from the opening time.")
                }
                if expected {
                    Toggle("Expected window", isOn: $enabled)
                    if !enabled { Text("Keep these times as a regular start and finish.").font(.footnote) }
                }
                if rejected { Text("Couldn’t save these times. Check the dates and try again.").foregroundStyle(.red) }
            }
            .navigationTitle("Expected window")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let window = ExpectedWindow(start: start, finish: finish) else { return }
                        if save(window, enabled) { dismiss() } else { rejected = true }
                    }.disabled(finish <= start)
                }
            }
        }
    }
}
