import SwiftUI

/// Immutable provenance on a dated activity. The source ID is local to this template,
/// never a live Card reference. Initial templates can predate the first revision.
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

struct RoutineOriginSection: View {
    let origin: RoutineOrigin
    let card: KanbanCard

    private func label(_ value: PlenactSchedule) -> String {
        value.intent.when?.expression.title ?? value.date.map { value.kind.label(for: $0) } ?? "Flexible"
    }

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

struct RoutineResponse: Codable, Equatable {
    enum Choice: String, Codable { case keep, later }
    let templateID: UUID
    let activityID: Int
    let choice: Choice
}

/// A local observation, never a write. Require the same change in at least three
/// distinct weeks, with one unambiguous live occurrence per source day.
struct RoutineSuggestion: Identifiable {
    let templateID: UUID
    let sourceID: Int
    let destinationID: Int
    let activity: KanbanCard
    let from: String
    let to: String
    let count: Int
    let minutes: Int?
    var id: Int { activity.id }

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

    var proposal: String {
        if let proposedTime { return "Start \(activity.word) at \(proposedTime) on \(from)" }
        return "Move \(activity.word) from \(from) to \(to)"
    }

    var observation: String {
        if let proposedTime {
            return "In \(count) recent weeks, you moved the start of \(activity.word) to \(proposedTime) on \(from). Would that time suit you better?"
        }
        return "In \(count) recent weeks, \(activity.word) moved from \(from) to \(to). Would \(to) give you more room?"
    }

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

struct RoutineLookBack {
    var planned = 0
    var completed = 0
    var adjusted = 0
    var suggestion: RoutineSuggestion?

    private struct Observation {
        let origin: RoutineOrigin
        let card: KanbanCard
        let day: String
    }

    private struct Change: Hashable {
        let day: Int
        let minutes: Int?
    }

    private static func clock(_ schedule: PlenactSchedule, calendar: Calendar) -> Int? {
        guard schedule.kind.includesTime, let date = schedule.date else { return nil }
        return calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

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


struct RoutineReflection: View {
    let document: PlanningCalendarDocument
    let week: String
    let calendar: Calendar
    let defaults: UserDefaults
    @Binding var response: RoutineResponse?
    @State private var report = RoutineLookBack()
    @State private var preview: RoutineSuggestion?

    private func refresh() {
        guard let library = try? PlanningRoutineStore.load(from: defaults) else {
            report = RoutineLookBack()
            return
        }
        report = RoutineLookBack.read(document, week: week, library: library, calendar: calendar)
    }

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
