// -------------------------------------------------------------------------------------------------
// @file       RoutineContinuity.swift
// @brief      Continuity between a routine and its dated activities
// @details    Tracks routine origins and responses so earlier activity can inform later suggestions
//
// -------------------------------------------------------------------------------------------------

import SwiftUI

///
/// Immutable provenance on a dated activity. The source ID is local to this template, never a live
/// Card reference. Initial templates can predate the first revision.
///
/// @section    Purpose
///     Identify the routine activity from which a dated item originated
///
struct RoutineOrigin: Codable, Hashable, Sendable {
    let templateID: UUID
    let activityID: Int
    let revisionID: UUID?
    let routineName: String
    let activityName: String
    let day: String
    let start: PlenactSchedule
    let finish: PlenactSchedule
}

///
/// Routine origin section
///
/// @section    Purpose
///     Show how a dated activity relates to its routine
///
struct RoutineOriginSection: View {
    let origin: RoutineOrigin
    let card: KanbanCard

    ///
    /// @fcn        RoutineOriginSection.label(_:)
    /// @brief      Resolve label for RoutineOriginSection
    /// @details    Uses `value.date.map` and `value.kind.label`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (String) label
    ///
    private func label(_ value: PlenactSchedule) -> String {
        value.intent.when?.expression.title ?? value.date.map { value.kind.label(for: $0) } ?? "Flexible"
    }


    ///
    /// @fcn        RoutineOriginSection.body
    /// @brief      Build the routine origin section interface
    /// @details    Includes “From your routine” and “Changes to this plan leave your routine
    ///             intact.” in the rendered content
    ///
    /// @return     (some View) routine origin section content
    ///
    var body: some View {
        Section("From your routine") {
            LabeledContent("Routine", value: origin.routineName)
            if card.word != origin.activityName { LabeledContent("Activity", value: origin.activityName) }
            LabeledContent("Originally planned", value: PlanningDate.date(origin.day)?.formatted(
                .dateTime.weekday(.wide).month().day().year()) ?? origin.day)
            if origin.start.isSet { LabeledContent("Original start", value: label(origin.start)) }
            if origin.finish.isSet { LabeledContent("Original finish", value: label(origin.finish)) }
            Text("Changes to this plan leave your routine intact.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

///
/// Routine response
///
/// @section    Purpose
///     Record a decision about a suggested routine adjustment
///
struct RoutineResponse: Codable, Equatable {
    ///
    /// Choice for RoutineResponse
    ///
    /// @section    Purpose
    ///     Represent the available responses to a suggestion
    ///
    enum Choice: String, Codable { case keep, later }
    let templateID: UUID
    let activityID: Int
    let choice: Choice
}

///
/// A local observation, never a write. Require the same change in at least three distinct weeks,
/// with one unambiguous live occurrence per source day.
///
/// @section    Purpose
///     Explain a recurring pattern and propose an adjustment to the routine
///
struct RoutineSuggestion: Identifiable {
    let templateID: UUID
    let sourceID: Int
    let destinationID: Int
    let activity: KanbanCard
    let from: String
    let to: String
    let count: Int
    let minutes: Int?

    ///
    /// @fcn        RoutineSuggestion.id
    /// @brief      Identify RoutineSuggestion values
    /// @details    Returns `activity.id`
    ///
    /// @return     (Int) id
    ///
    var id: Int { activity.id }

    ///
    /// @fcn        RoutineSuggestion.proposedTime
    /// @brief      Resolve proposed time for RoutineSuggestion
    /// @details    Uses `parts.date?.formatted`
    ///
    /// @return     (String?) proposed time when available
    ///
    private var proposedTime: String? {
        guard let minutes else { return nil }
        var parts = DateComponents()
        parts.calendar = Calendar(identifier: .gregorian)
        parts.timeZone = .current
        parts.year = 2001
        parts.month = 1
        parts.day = 15
        parts.hour = minutes / 60
        parts.minute = minutes % 60
        return parts.date?.formatted(date: .omitted, time: .shortened)
    }

    ///
    /// @fcn        RoutineSuggestion.proposal
    /// @brief      Resolve proposal for RoutineSuggestion
    /// @details    Includes the proposed start time when the suggestion concerns timing
    ///
    /// @return     (String) proposal
    ///
    var proposal: String {
        if let proposedTime { return "Start \(activity.word) at \(proposedTime) on \(from)" }
        return "Move \(activity.word) from \(from) to \(to)"
    }

    ///
    /// @fcn        RoutineSuggestion.observation
    /// @brief      Resolve observation for RoutineSuggestion
    /// @details    Relates the suggested change to the number of recent weeks showing the pattern
    ///
    /// @return     (String) observation
    ///
    var observation: String {
        if let proposedTime {
            return "In \(count) recent weeks, you moved the start of \(activity.word) to \(proposedTime) on \(from). Would that time suit you better?"
        }
        return "In \(count) recent weeks, \(activity.word) moved from \(from) to \(to). Would \(to) give you more room?"
    }

    ///
    /// @fcn        RoutineSuggestion.preview(in:)
    /// @brief      Resolve preview for RoutineSuggestion
    /// @details    Requires `source != target, template.routineMatches(activity, on:
    ///             target).isEmpty` before continuing
    ///
    /// @param[in]  template  Template (PlanningRoutineTemplate)
    ///
    /// @return     (PlanningRoutineTemplate?) preview when available
    ///
    func preview(in template: PlanningRoutineTemplate) -> PlanningRoutineTemplate? {
        guard template.id == templateID,
              let source = template.collection.lists.firstIndex(where: { $0.id == sourceID }),
              let target = template.collection.lists.firstIndex(where: { $0.id == destinationID }),
              let index = template.collection.lists[source].cards.firstIndex(of: activity) else { return nil }
        var result = template
        if let minutes {
            var schedule = activity.startSchedule
            guard let date = schedule.date,
                  let start = template.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60,
                                                     second: 0, of: date) else { return nil }
            schedule.date = start
            result.collection.lists[source].cards[index] = template.rescheduled(activity, start: schedule)
        } else {
            guard source != target, template.routineMatches(activity, on: target).isEmpty else { return nil }
            var moved = result.collection.lists[source].cards.remove(at: index)
            moved.listTitle = template.collection.lists[target].title
            moved.startSchedule = template.shiftedRoutineSchedule(activity.startSchedule, from: source, to: target)
            moved.finishSchedule = template.shiftedRoutineSchedule(activity.finishSchedule, from: source, to: target)
            result.collection.lists[target].cards.append(moved)
        }
        return result
    }
}

///
/// Routine look back
///
/// @section    Purpose
///     Review earlier activity for recurring changes to the plan
///
struct RoutineLookBack {
    var planned = 0
    var completed = 0
    var adjusted = 0
    var suggestion: RoutineSuggestion?

    ///
    /// Observation for RoutineLookBack
    ///
    /// @section    Purpose
    ///     Record how a dated activity differed from its routine
    ///
    private struct Observation {
        let origin: RoutineOrigin
        let card: KanbanCard
        let day: String
    }

    ///
    /// Change for RoutineLookBack
    ///
    /// @section    Purpose
    ///     Describe a possible adjustment inferred from the observations
    ///
    private struct Change: Hashable {
        let day: Int
        let minutes: Int?
    }

    ///
    /// @fcn        RoutineLookBack.clock(_:calendar:)
    /// @brief      Resolve clock for RoutineLookBack
    /// @details    Uses `calendar.component`
    ///
    /// @param[in]  schedule  Schedule (PlenactSchedule)
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Int?) clock when available
    ///
    private static func clock(_ schedule: PlenactSchedule, calendar: Calendar) -> Int? {
        guard schedule.kind.includesTime, let date = schedule.date else { return nil }
        return calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }


    ///
    /// @fcn        RoutineLookBack.read(_:week:library:calendar:now:)
    /// @brief      Read past activity for the routine review
    /// @details    Uses `library.templates.first`, `PlanningDate.date` and `calendar.date`
    ///
    /// @param[in]  document  Document (PlanningCalendarDocument)
    /// @param[in]  week      Week (String)
    /// @param[in]  library   Library (PlanningRoutineLibrary)
    /// @param[in]  calendar  Calendar used for local date calculations
    /// @param[in]  now       Reference time for comparisons
    ///
    /// @return     (Self) read
    ///
    static func read(_ document: PlanningCalendarDocument, week: String, library: PlanningRoutineLibrary,
                     calendar: Calendar, now: Date = .now) -> Self {
        var result = Self()
        guard let template = library.templates.first(where: { $0.id == library.defaultWeekID }),
              let start = PlanningDate.date(week, calendar: calendar),
              let first = calendar.date(byAdding: .day, value: -21, to: start),
              let end = calendar.date(byAdding: .day, value: 7, to: start) else { return result }
        let lower = PlanningDate.key(first, calendar: calendar)
        let upper = PlanningDate.key(end, calendar: calendar)
        let today = PlanningDate.key(now, calendar: calendar)
        let revision = library.history(for: template.id).first?.id
        var samples: [Int: [String: [Observation]]] = [:]
        for saved in document.weeks where saved.collection.isActive {
            guard saved.dayListIDs.keys.contains(where: { $0 >= lower && $0 < upper }) else { continue }
            for list in saved.collection.lists where !list.isArchived {
                guard let day = saved.dayListIDs.first(where: { $0.value == list.id })?.key else { continue }
                for card in list.cards where !card.isOutsideActivePlan && !card.isSectionDivider {
                    guard let origin = card.routineOrigin, origin.templateID == template.id,
                          origin.day >= lower, origin.day < upper, origin.day <= today else { continue }
                    if origin.day >= week {
                        result.planned += 1
                        if card.isTitleChecked { result.completed += 1 }
                        if day != origin.day || origin.start != card.startSchedule || origin.finish != card.finishSchedule {
                            result.adjusted += 1
                        }
                    }
                    guard origin.revisionID == revision else { continue }
                    samples[origin.activityID, default: [:]][origin.day, default: []].append(
                        Observation(origin: origin, card: card, day: day))
                }
            }
        }

        for list in template.collection.lists {
            guard let weekday = template.weekdays.first(where: { $0.value == list.id })?.key else { continue }
            for item in list.cards {
                guard let days = samples[item.id], days.count >= 3 else { continue }
                var votes: [Change: Set<String>] = [:]
                for occurrences in days.values where occurrences.count == 1 {
                    let event = occurrences[0]
                    guard event.origin.activityName == item.word,
                          let expected = PlanningDate.date(event.origin.day, calendar: calendar),
                          calendar.component(.weekday, from: expected) == weekday,
                          let actual = PlanningDate.date(event.day, calendar: calendar),
                          PlanningDate.weekKey(expected, calendar: calendar) == PlanningDate.weekKey(actual, calendar: calendar)
                    else { continue }
                    let target = calendar.component(.weekday, from: actual)
                    let minute: Int?
                    if target != weekday {
                        minute = nil
                    } else {
                        guard let old = clock(event.origin.start, calendar: calendar),
                              let changed = clock(event.card.startSchedule, calendar: calendar), old != changed,
                              old == clock(item.startSchedule, calendar: template.calendar) else { continue }
                        minute = changed
                    }
                    votes[Change(day: target, minutes: minute), default: []].insert(PlanningDate.weekKey(expected, calendar: calendar))
                }
                guard let match = votes.first(where: { $0.value.count >= 3 }),
                      let targetID = template.weekdays[match.key.day],
                      let destination = template.collection.lists.first(where: { $0.id == targetID }) else { continue }
                let suggestion = RoutineSuggestion(templateID: template.id, sourceID: list.id, destinationID: targetID,
                    activity: item, from: list.title, to: destination.title, count: match.value.count, minutes: match.key.minutes)
                if suggestion.preview(in: template) != nil {
                    result.suggestion = suggestion
                    return result
                }
            }
        }
        return result
    }
}


///
/// Routine reflection
///
/// @section    Purpose
///     Present patterns from previous weeks for the user to consider
///
struct RoutineReflection: View {
    let document: PlanningCalendarDocument
    let week: String
    let calendar: Calendar
    let defaults: UserDefaults
    @Binding var response: RoutineResponse?
    @State private var report = RoutineLookBack()
    @State private var preview: RoutineSuggestion?

    ///
    /// @fcn        RoutineReflection.refresh
    /// @brief      Refresh for RoutineReflection
    /// @details    Uses `PlanningRoutineStore.load` and `RoutineLookBack.read`
    ///
    /// @return     (Void) No return value
    ///
    private func refresh() {
        guard let library = try? PlanningRoutineStore.load(from: defaults) else {
            report = RoutineLookBack()
            return
        }
        report = RoutineLookBack.read(document, week: week, library: library, calendar: calendar)
    }


    ///
    /// @fcn        RoutineReflection.body
    /// @brief      Build the routine reflection interface
    /// @details    Includes “Revisit suggestion”, “Preview adjustment” and “Keep my routine” in the
    ///             rendered content
    ///
    /// @return     (some View) routine reflection content
    ///
    var body: some View {
        Section {
            if report.planned > 0 {
                Text("\(report.planned) routine activities so far · \(report.completed) completed · \(report.adjusted) adjusted")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            if let suggestion = report.suggestion {
                if let response, response.templateID == suggestion.templateID, response.activityID == suggestion.id {
                    Text(response.choice == .keep ? "Keeping your routine as it is." : "Leave this for another review.")
                    Button("Revisit suggestion") { self.response = nil }
                } else {
                    Text(suggestion.observation)
                    Button("Preview adjustment", systemImage: "calendar.badge.clock") { preview = suggestion }
                    Button("Keep my routine") {
                        response = RoutineResponse(templateID: suggestion.templateID, activityID: suggestion.id, choice: .keep)
                    }
                    Button("Leave for later") {
                        response = RoutineResponse(templateID: suggestion.templateID, activityID: suggestion.id, choice: .later)
                    }
                }
            } else {
                Text("What fit your life this week? What could use a little more room?")
                YourRoutineButton(defaults: defaults, onClose: refresh)
            }
        } header: {
            Text("How did your routine fit?")
        } footer: {
            Text("Adjustments are part of planning. Your existing weeks stay as they are.")
            if report.suggestion != nil {
                Text("Based on the last four weeks. Save this review to remember your response.")
            }
        }
        .task(id: week) { refresh() }
        .sheet(item: $preview, onDismiss: refresh) { suggestion in
            YourRoutineView(suggestion: suggestion, defaults: defaults)
        }
    }
}
