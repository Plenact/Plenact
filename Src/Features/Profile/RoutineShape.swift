// -------------------------------------------------------------------------------------------------
// @file       RoutineShape.swift
// @brief      Guided weekly routine setup
// @details    Collects activity preferences and uses them to shape a proposed week
//
// -------------------------------------------------------------------------------------------------

// Guided weekly planning. Suggestions stay in setup until explicitly accepted.
import SwiftUI

///
/// Routine shape
///
/// @section    Purpose
///     Build the proposed routine from the user's setup choices
///
struct RoutineShape: Codable, Equatable
{
    ///
    /// Activity for RoutineShape
    ///
    /// @section    Purpose
    ///     Represent one activity proposed during guided setup
    ///
    struct Activity: Identifiable, Codable, Equatable
    {
        var id = UUID()
        var title = ""
        var days: Set<Int> = [2, 3, 4, 5, 6]
        // Local wall-clock minutes, independent of the date the user opens setup.
        var minutes: Int?

        ///
        /// @fcn        RoutineShape.Activity.name
        /// @brief      Resolve name for Activity
        /// @details    Returns `title.trimmingCharacters(in: .whitespacesAndNewlines)`
        ///
        /// @return     (String) name
        ///
        var name: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    var page = 0
    var wake = Activity(days: Set(1...7))
    var commitments = [Activity()]
    var focus = Activity(days: [2, 4, 6])
    var habit = Activity(days: Set(1...7))
    var rest = Activity(days: [1, 7])
    var goal: Activity

    ///
    /// @fcn        RoutineShape.init(calendar:)
    /// @brief      Initialize RoutineShape
    /// @details    Sets `goal` before returning
    ///
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (RoutineShape) Initialized instance
    ///
    init(calendar: Calendar)
    {
        goal = Activity(days: [calendar.firstWeekday == 1 ? 7 : calendar.firstWeekday - 1])
    }


    ///
    /// @fcn        RoutineShape.weekdays(_:)
    /// @brief      Resolve weekdays for RoutineShape
    /// @details    Rotates the seven weekday numbers to begin at the calendar's first weekday
    ///
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     ([Int]) weekdays
    ///
    static func weekdays(_ calendar: Calendar) -> [Int]
    {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }


    ///
    /// @fcn        RoutineShape.activities
    /// @brief      Resolve activities for RoutineShape
    /// @details    Combines wake, commitments, focus, habit, rest and goal entries and omits blank
    ///             names
    ///
    /// @return     ([Activity]) activities
    ///
    private var activities: [Activity]
    {
        ([wake] + commitments + [focus, habit, rest, goal]).filter { !$0.name.isEmpty }
    }

    ///
    /// @fcn        RoutineShape.problem
    /// @brief      Resolve problem for RoutineShape
    /// @details    Uses `activities.isEmpty`, `item.days.isSubset` and `KanbanCard.isDividerTitle`
    ///
    /// @return     (String?) problem when available
    ///
    var problem: String?
    {
        if activities.isEmpty { return "Add one activity to begin. Everything else is optional" }
        for item in activities
        {
            if item.days.isEmpty || !item.days.isSubset(of: Set(1...7))
            { return "Choose at least one day for \(item.name)" }
            if let time = item.minutes, !(0..<1440).contains(time)
            { return "Check the time for \(item.name)" }
            if KanbanCard.isDividerTitle(item.name)
            { return "Give \(item.name) an activity name instead of a divider" }
        }
        return nil
    }

    ///
    /// @fcn        RoutineShape.items(on:)
    /// @brief      Resolve items for RoutineShape
    /// @details    Uses `activities.filter`
    ///
    /// @param[in]  day  Planning day to use
    ///
    /// @return     ([Activity]) items
    ///
    func items(on day: Int) -> [Activity]
    {
        activities.filter { $0.days.contains(day) }
            .sorted { ($0.minutes ?? 1440) < ($1.minutes ?? 1440) }
    }


    ///
    /// @fcn        RoutineShape.count
    /// @brief      Resolve count for RoutineShape
    /// @details    Uses `activities.reduce`
    ///
    /// @return     (Int) count
    ///
    var count: Int { activities.reduce(0) { $0 + $1.days.count } }

    ///
    /// @fcn        RoutineShape.makeTemplate(name:date:calendar:root:)
    /// @brief      Only reserve durable identities once the user accepts the preview
    /// @details    Uses `name.trimmingCharacters`, `draft.begin` and `Self.weekdays`
    ///
    /// @param[in]  name      Name to use
    /// @param[in]  date      Date used for the operation
    /// @param[in]  calendar  Calendar used for local date calculations
    /// @param[in]  root      Root (URL)
    ///
    /// @return     (PlanningRoutineTemplate) make template
    ///
    /// @throws     Reports `CocoaError`
    ///
    @MainActor
    func makeTemplate(name: String, date: Date, calendar: Calendar,
                      root: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)) throws -> PlanningRoutineTemplate
    {
        guard problem == nil else { throw CocoaError(.validationMissingMandatoryProperty) }
        var draft = GuidedRoutineDraft()
        draft.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try draft.begin(on: date, calendar: calendar)
        guard var template = draft.template else { throw CocoaError(.validationMissingMandatoryProperty) }
        for day in Self.weekdays(calendar)
        {
            guard let id = template.weekdays[day],
                  let index = template.collection.lists.firstIndex(where: { $0.id == id })
            else { throw CocoaError(.validationMissingMandatoryProperty) }
            let anchor = GuidedRoutineDraft.anchor(for: id, in: template)
            var list = template.collection.lists[index]
            for item in items(on: day)
            {
                var start: Date?
                if let time = item.minutes
                {
                    guard let local = calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0,
                                                    of: anchor, matchingPolicy: .strict),
                          calendar.isDate(local, inSameDayAs: anchor)
                    else { throw CocoaError(.validationMissingMandatoryProperty) }
                    start = local
                }
                try PlanningTemplateItemCreation.append(.card, to: &list,
                    allLists: template.collection.lists, root: root, title: item.name, start: start)
            }
            template.collection.lists[index] = list
        }
        guard template.itemCount == count, GuidedRoutineDraft.canPublish(template)
        else { throw CocoaError(.validationMissingMandatoryProperty) }
        return template
    }
}

///
/// Routine activity fields
///
/// @section    Purpose
///     Edit the activity information used to construct the routine
///
private struct RoutineActivityFields: View
{
    @Binding var item: RoutineShape.Activity
    let placeholder: String
    let hour: Int
    var editableTitle = true
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var size

    ///
    /// @fcn        RoutineActivityFields.body
    /// @brief      Build the routine activity fields interface
    /// @details    Includes “Repeat on”, “Every day” and “Weekdays” in the rendered content
    ///
    /// @return     (some View) routine activity fields content
    ///
    var body: some View
    {
        if editableTitle
        {
            TextField(placeholder, text: $item.title)
                .textInputAutocapitalization(.sentences)
        }
        if !item.name.isEmpty
        {
            VStack(alignment: .leading, spacing: 8)
            {
                HStack {
                    Text("Repeat on").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Menu("Quick picks") {
                        Button("Every day") { item.days = Set(1...7) }
                        Button("Weekdays") { item.days = Set(2...6) }
                        Button("Weekends") { item.days = [1, 7] }
                    }
                    .font(.subheadline)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2),
                                         count: size.isAccessibilitySize ? 3 : 7), spacing: 4)
                {
                    ForEach(RoutineShape.weekdays(calendar), id: \.self)
                    { day in
                        let active = item.days.contains(day)
                        Button
                        {
                            if active { item.days.remove(day) } else { item.days.insert(day) }
                        } label: {
                            Text(calendar.shortStandaloneWeekdaySymbols[day - 1])
                                .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(active ? Color.primary : Color.secondary)
                                .background(.tint.opacity(active ? 0.20 : 0), in: RoundedRectangle(cornerRadius: 10))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(calendar.standaloneWeekdaySymbols[day - 1])
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
                if item.days.isEmpty { Text("Choose at least one day").font(.footnote).foregroundStyle(.red) }
            }
            Toggle("Set a start time", isOn: Binding(get: { item.minutes != nil },
                set: { item.minutes = $0 ? hour * 60 : nil }))
            if let minutes = item.minutes
            {
                PlenactScheduleValueField(title: "Start time", date: Binding(
                    get: { calendar.date(bySettingHour: minutes / 60, minute: minutes % 60,
                                         second: 0, of: .now) ?? .now },
                    set: { item.minutes = calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0) }),
                    kind: .constant(.time), allowsPrecisionSelection: false)
            }
        }
    }
}

///
/// Routine shape questions
///
/// @section    Purpose
///     Collect the user's preferences for a starting week
///
struct RoutineShapeQuestions: View
{
    @Binding var shape: RoutineShape
    @Binding var name: String
    let profile: LocalProfile?
    let calendar: Calendar
    let accept: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var showHints = false
    @State private var showsPreview = false

    ///
    /// @fcn        RoutineShapeQuestions.accent
    /// @brief      Resolve accent for RoutineShapeQuestions
    /// @details    Returns `PlanningFormPalette.accent(for: scheme)`
    ///
    /// @return     (Color) accent
    ///
    private var accent: Color { PlanningFormPalette.accent(for: scheme) }

    ///
    /// @fcn        RoutineShapeQuestions.panel
    /// @brief      Resolve panel for RoutineShapeQuestions
    /// @details    Returns `PlanningFormPalette.panel(for: scheme)`
    ///
    /// @return     (Color) panel
    ///
    private var panel: Color { PlanningFormPalette.panel(for: scheme) }

    ///
    /// @fcn        RoutineShapeQuestions.heading
    /// @brief      Present heading in RoutineShapeQuestions
    /// @details    Composes `VStack`, `PlanningWelcomeHeading` and `TodayVisionSunrise` for
    ///             RoutineShapeQuestions
    ///
    /// @return     (some View) heading view
    ///
    private var heading: some View
    {
        let titles = ["Start with your day", "Make room for what matters", "Leave room to recharge", "Your week at a glance"]
        let details = [
            "Start with what’s already on your calendar. Skip anything that doesn’t fit",
            "Choose something you want time for and a habit you’d like to build",
            "Think about what restores you and one thing that would make this week feel successful",
            "Check the days and times. You can still edit every Card before saving"
        ]
        let index = min(3, max(0, shape.page))
        return VStack(spacing: 16)
        {
            PlanningWelcomeHeading(caption: "Step \(index + 1) of 4", title: titles[index], subtitle: details[index])
            {
                if index == 0 { TodayVisionSunrise() }
                else { Image(systemName: ["sunrise", "star.fill", "leaf.fill", "calendar"][index]) }
            }
            ProgressView(value: Double(index + 1), total: 4).accessibilityHidden(true)
        }
        .padding(.vertical, 16)
        .listRowInsets(EdgeInsets(top: 0, leading: 6, bottom: 0, trailing: 6))
        .listRowBackground(Color.clear)
    }

    ///
    /// @fcn        RoutineShapeQuestions.anchors
    /// @brief      Present anchors in RoutineShapeQuestions
    /// @details    Includes “Name your week”, “Routine name” and “When does your day begin?” in the
    ///             rendered content
    ///
    /// @return     (some View) anchors view
    ///
    @ViewBuilder private var anchors: some View
    {
        Section("Name your week")
        {
            TextField("Routine name", text: $name)
        }.listRowBackground(panel)
        Section("When does your day begin?")
        {
            Toggle("Include a wake-up Card", isOn: Binding(get: { !shape.wake.name.isEmpty },
                set: { shape.wake.title = $0 ? "Wake" : ""; shape.wake.minutes = $0 ? 420 : nil }))
            if !shape.wake.name.isEmpty
            {
                RoutineActivityFields(item: $shape.wake, placeholder: "Wake", hour: 7, editableTitle: false)
            }
        }.listRowBackground(panel)
        ForEach($shape.commitments)
        { $activity in
            Section("A regular commitment")
            {
                RoutineActivityFields(item: $activity, placeholder: "Work, class or school pickup", hour: 9)
                if shape.commitments.count > 1
                {
                    Button("Remove commitment", role: .destructive)
                    { shape.commitments.removeAll { $0.id == activity.id } }
                }
            }.listRowBackground(panel)
        }
        Button("Add another commitment", systemImage: "plus.circle") { shape.commitments.append(.init()) }
            .listRowBackground(panel)
    }

    ///
    /// @fcn        RoutineShapeQuestions.priorities
    /// @brief      Present priorities in RoutineShapeQuestions
    /// @details    Includes “What would you like more time for?”, “Morning · 10 AM” and “Afternoon
    ///             · 2 PM” in the rendered content
    ///
    /// @return     (some View) priorities view
    ///
    @ViewBuilder private var priorities: some View
    {
        if let profile, !profile.context.isEmpty || profile.personalDirection?.becoming.isEmpty == false || profile.personalDirection?.values.isEmpty == false
        {
            Section
            {
                DisclosureGroup("Inspiration from my profile", isExpanded: $showHints)
                {
                    Text("Use these ideas for inspiration. Only what you choose to add becomes part of your week")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !profile.context.isEmpty { Text(profile.context) }
                    if let direction = profile.personalDirection
                    {
                        if !direction.becoming.isEmpty { Text(direction.becoming).italic() }
                        ForEach(direction.values, id: \.self)
                        { value in
                            Button("Make time for \(value)") { shape.focus.title = "Make time for \(value)" }
                                .disabled(!shape.focus.name.isEmpty)
                        }
                    }
                }
            }.listRowBackground(panel)
        }
        Section("What would you like more time for?")
        {
            RoutineActivityFields(item: $shape.focus, placeholder: "Work on a project, read or study", hour: 10)
            if !shape.focus.name.isEmpty
            {
                Menu("When do you feel most productive?")
                {
                    Button("Morning · 10 AM") { shape.focus.minutes = 600 }
                    Button("Afternoon · 2 PM") { shape.focus.minutes = 840 }
                    Button("Evening · 7 PM") { shape.focus.minutes = 1140 }
                    Button("Keep it flexible") { shape.focus.minutes = nil }
                }
            }
        }.listRowBackground(panel)
        Section("What habit would you like to build?")
        {
            RoutineActivityFields(item: $shape.habit, placeholder: "Walk the dog or write a little", hour: 8)
        }.listRowBackground(panel)
    }

    ///
    /// @fcn        RoutineShapeQuestions.recovery
    /// @brief      Present recovery in RoutineShapeQuestions
    /// @details    Includes “What helps you recharge?” and “What would make this a good week?” in
    ///             the rendered content
    ///
    /// @return     (some View) recovery view
    ///
    @ViewBuilder private var recovery: some View
    {
        Section("What helps you recharge?")
        {
            RoutineActivityFields(item: $shape.rest, placeholder: "See friends or get outside", hour: 17)
        }.listRowBackground(panel)
        Section("What would make this a good week?")
        {
            RoutineActivityFields(item: $shape.goal, placeholder: "Finish a chapter or call someone I miss", hour: 16)
        }.listRowBackground(panel)
    }

    ///
    /// @fcn        RoutineShapeQuestions.preview
    /// @brief      Present preview in RoutineShapeQuestions
    /// @details    Includes “Open day” and “Flexible” in the rendered content
    ///
    /// @return     (some View) preview
    ///
    @ViewBuilder private var preview: some View
    {
        Section
        {
            Text(name).font(.headline)
            Text("\(shape.count) \(shape.count == 1 ? "Card" : "Cards") · Nothing has been applied")
                .font(.subheadline).foregroundStyle(.secondary)
        }.listRowBackground(panel)
        ForEach(RoutineShape.weekdays(calendar), id: \.self)
        { day in
            let items = shape.items(on: day)
            Section(calendar.standaloneWeekdaySymbols[day - 1])
            {
                if items.isEmpty { Text("Open day").foregroundStyle(.secondary) }
                ForEach(items)
                { item in
                    LabeledContent(item.name)
                    {
                        if let time = item.minutes,
                           let date = calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0, of: .now)
                        {
                            Text(date, style: .time)
                        }
                        else { Text("Flexible") }
                    }
                }
                let times = items.compactMap(\.minutes)
                if Set(times).count < times.count
                {
                    Label("Two activities start together. You can adjust their times", systemImage: "clock")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }.listRowBackground(panel)
        }
    }

    ///
    /// @fcn        RoutineShapeQuestions.body
    /// @brief      Build the routine shape questions interface
    /// @details    Includes “Previous step” in the rendered content
    ///
    /// @return     (some View) routine shape questions content
    ///
    var body: some View
    {
        Group
        {
            Section { heading }
            if shape.page < 3 {
                Section {
                    DisclosureGroup("Your week · \(shape.count) activities", isExpanded: $showsPreview) {
                        ForEach(RoutineShape.weekdays(calendar), id: \.self) { day in
                            let names = shape.items(on: day).map(\.name)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(calendar.standaloneWeekdaySymbols[day - 1]).font(.subheadline.bold())
                                Text(names.isEmpty ? "Open day" : names.joined(separator: " · "))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.listRowBackground(panel)
            }
            switch shape.page
            {
            case 0: anchors
            case 1: priorities
            case 2: recovery
            default: preview
            }
            Section
            {
                if shape.page >= 2, let problem = shape.problem
                {
                    Text(problem).foregroundStyle(.secondary).font(.footnote)
                }
                Button
                {
                    if shape.page == 3 { accept() }
                    else { shape.page += 1 }
                } label: {
                    Text(shape.page == 3 ? "Use this draft" : shape.page == 2 ? "Preview my week" : "Continue")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(PlanningFormPalette.canvas(for: scheme))
                        .background(accent, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          (shape.page >= 2 && shape.problem != nil))
                .accessibilityIdentifier("setup.shape.next")
                if shape.page > 0
                {
                    Button("Previous step", systemImage: "chevron.left") { shape.page -= 1 }
                }
            } footer: {
                Text(shape.page == 3 ? "Use this draft to review or edit your Cards. Confirm saves a template to Library. Applying it is a separate step" : "Leave an activity blank to skip it. Days and times are suggestions you can change")
            }
            .listRowBackground(Color.clear)
        }
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
    }
}
