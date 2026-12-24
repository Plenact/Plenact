// -------------------------------------------------------------------------------------------------
// @file       YourRoutine.swift
// @brief      Weekly routine editing
// @details    Presents routine items and their checklists separately from dated Week activity
//
// -------------------------------------------------------------------------------------------------

// A routine is the default Week template. Never write to dated weeks from the editor.
import SwiftUI

extension PlanningRoutineTemplate {
    ///
    /// @fcn        PlanningRoutineTemplate.dayAnchor(_:)
    /// @brief      Resolve day anchor for PlanningRoutineTemplate
    /// @details    Returns `GuidedRoutineDraft.anchor(for: collection.lists[index].id, in: self)`
    ///
    /// @param[in]  index  Position in the collection
    ///
    /// @return     (Date) day anchor
    ///
    func dayAnchor(_ index: Int) -> Date {
        GuidedRoutineDraft.anchor(for: collection.lists[index].id, in: self)
    }


    ///
    /// @fcn        PlanningRoutineTemplate.shiftedRoutineSchedule(_:from:to:)
    /// @brief      Move calendar days, not elapsed hours. Time-only values already follow their
    ///             list
    /// @details    Requires `source != target` before continuing
    ///
    /// @param[in]  schedule  Schedule (PlenactSchedule)
    /// @param[in]  source    Source (Int)
    /// @param[in]  target    Target (Int)
    ///
    /// @return     (PlenactSchedule) shifted routine schedule
    ///
    func shiftedRoutineSchedule(_ schedule: PlenactSchedule, from source: Int, to target: Int) -> PlenactSchedule {
        guard source != target else { return schedule }
        let days = calendar.dateComponents([.day], from: dayAnchor(source), to: dayAnchor(target)).day ?? 0
        var result = schedule
        if let date = schedule.date, schedule.kind != .time {
            result.date = calendar.date(byAdding: .day, value: days, to: date) ?? date
        }
        if let timing = schedule.intent.when, let key = timing.anchor,
           let day = PlanningDate.date(key, calendar: calendar),
           let shifted = calendar.date(byAdding: .day, value: days, to: day) {
            result.intent.when = .resolve(timing.expression, on: shifted, calendar: calendar)
        }
        return result
    }


    ///
    /// @fcn        PlanningRoutineTemplate.routineMatches(_:on:)
    /// @brief      Resolve routine matches for PlanningRoutineTemplate
    /// @details    Searches the specified day for matching activities while excluding dividers
    ///
    /// @param[in]  card  Card to process
    /// @param[in]  day   Planning day to use
    ///
    /// @return     ([KanbanCard]) routine matches
    ///
    func routineMatches(_ card: KanbanCard, on day: Int) -> [KanbanCard] {
        collection.lists[day].cards.filter {
            !$0.isSectionDivider && $0.word == card.word && $0.presentation == card.presentation
        }
    }


    ///
    /// @fcn        PlanningRoutineTemplate.rescheduled(_:start:)
    /// @brief      A quick clock change moves a timed block as a unit, including overnight
    ///             activities
    /// @details    Uses `new.addingTimeInterval` and `end.timeIntervalSince`
    ///
    /// @param[in]  card   Card to process
    /// @param[in]  start  Start (PlenactSchedule)
    ///
    /// @return     (KanbanCard) rescheduled
    ///
    func rescheduled(_ card: KanbanCard, start: PlenactSchedule) -> KanbanCard {
        var result = card
        result.startSchedule = start
        if let old = card.startDate, let new = start.date, let end = card.dueDate,
           start.kind == card.startDateKind, start.kind.includesTime, card.dueDateKind == start.kind,
           end > old {
            result.dueDate = new.addingTimeInterval(end.timeIntervalSince(old))
        }
        return result
    }


    ///
    /// @fcn        PlanningRoutineTemplate.transferRoutineItems(_:from:to:copy:root:)
    /// @brief      Handle transfer routine items for PlanningRoutineTemplate
    /// @details    Requires `source != target` before continuing
    ///
    /// @param[in]  items   Items ([KanbanCard])
    /// @param[in]  source  Source (Int)
    /// @param[in]  target  Target (Int)
    /// @param[in]  copy    Copy (Bool)
    /// @param[in]  root    Root (URL)
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in transferRoutineItems
    ///
    @MainActor
    mutating func transferRoutineItems(_ items: [KanbanCard], from source: Int, to target: Int,
                                       copy: Bool, root: URL = URL(fileURLWithPath: NSHomeDirectory())) throws {
        var destination = collection.lists[target]
        let firstCopy = destination.cards.count
        var copies: [Int: Int] = [:]
        for item in items {
            var card = item
            if copy {
                try PlanningTemplateItemCreation.append(item.presentation, to: &destination,
                                                        allLists: collection.lists, root: root)
                let reserved = destination.cards.removeLast()
                copies[item.id] = reserved.id
                card = item.replacingLocation(id: reserved.id, listTitle: destination.title, creationDate: .now)
            }
            card.listTitle = destination.title
            card.startSchedule = shiftedRoutineSchedule(item.startSchedule, from: source, to: target)
            card.finishSchedule = shiftedRoutineSchedule(item.finishSchedule, from: source, to: target)
            destination.cards.append(card)
        }
        if copy {
            // Remap before insertion so a fresh copy does not acquire an artificial edit.
            var inserted = Array(destination.cards.dropFirst(firstCopy))
            destination.cards.removeLast(inserted.count)
            let batch = RoutineChecklistCopy(owner: collection.id, cardIDs: copies)
            for index in inserted.indices {
                inserted[index].checklists = inserted[index].checklists.map(batch.checklist)
                inserted[index].descriptionOverride = DescriptionLink.remap(
                    inserted[index].descriptionOverride, from: collection.id, to: collection.id, ids: copies)
            }
            destination.cards.append(contentsOf: inserted)
        } else {
            guard source != target else { return }
            let ids = Set(items.map(\.id))
            collection.lists[source].cards.removeAll { ids.contains($0.id) }
        }
        collection.lists[target] = destination
    }
}

///
/// Copying keeps the draft's settings and progress. Only targets included in this batch change
/// identity. An outside link still points to its original.
///
/// @section    Purpose
///     Prepare an independent checklist for a routine copy
///
private struct RoutineChecklistCopy {
    let owner: UUID
    let cardIDs: [Int: Int]

    ///
    /// @fcn        RoutineChecklistCopy.checklist(_:)
    /// @brief      Resolve checklist for RoutineChecklistCopy
    /// @details    Uses `source.items.map`
    ///
    /// @param[in]  source  Source (KanbanChecklist)
    ///
    /// @return     (KanbanChecklist) checklist
    ///
    func checklist(_ source: KanbanChecklist) -> KanbanChecklist {
        KanbanChecklist(title: source.title, subtitle: source.subtitle, style: source.style,
                        showsCompletedCount: source.showsCompletedCount, items: source.items.map(item))
    }


    ///
    /// @fcn        RoutineChecklistCopy.item(_:)
    /// @brief      Resolve item for RoutineChecklistCopy
    /// @details    Requires `source.linkedCollectionID == nil || source.linkedCollectionID ==
    ///             owner` before continuing
    ///
    /// @param[in]  source  Source (KanbanChecklistItem)
    ///
    /// @return     (KanbanChecklistItem) item
    ///
    private func item(_ source: KanbanChecklistItem) -> KanbanChecklistItem {
        ///
        /// @fcn        RoutineChecklistCopy.item.target(_:)
        /// @brief      Resolve target for item
        /// @details    Requires `source.linkedCollectionID == nil || source.linkedCollectionID ==
        ///             owner` before continuing
        ///
        /// @param[in]  id  Identifier of the target
        ///
        /// @return     (Int) target
        ///
        func target(_ id: Int) -> Int {
            guard source.linkedCollectionID == nil || source.linkedCollectionID == owner else { return id }
            return cardIDs[id] ?? id
        }


        var copy = KanbanChecklistItem(title: source.title, isCompleted: source.isCompleted)
        copy.linkedCollectionID = source.linkedCollectionID
        copy.retainedCardID = source.retainedCardID.map(target)
        copy.retainedURL = source.retainedURL

        // Setting active content also updates its retained value. Copy a detail only once.
        if case .actionDetail(let active) = source.content {
            copy.content = .actionDetail(detail(active))
        } else {
            copy.retainedDetail = source.retainedDetail.map(detail)
            if case .linkedCard(let id) = source.content {
                copy.content = .linkedCard(cardID: target(id))
            } else {
                copy.content = source.content
            }
        }
        return copy
    }


    ///
    /// @fcn        RoutineChecklistCopy.detail(_:)
    /// @brief      Resolve detail for RoutineChecklistCopy
    /// @details    Uses `source.checklists.map` and `source.comments.map`
    ///
    /// @param[in]  source  Source (KanbanChecklistActionDetail)
    ///
    /// @return     (KanbanChecklistActionDetail) detail
    ///
    private func detail(_ source: KanbanChecklistActionDetail) -> KanbanChecklistActionDetail {
        KanbanChecklistActionDetail(description: source.description, checklists: source.checklists.map(checklist),
            comments: source.comments.map { KanbanComment(author: $0.author, body: $0.body, createdAt: $0.createdAt) })
    }
}


///
/// Your routine button
///
/// @section    Purpose
///     Open the routine editor from the current planning surface
///
struct YourRoutineButton: View {
    var defaults: UserDefaults = .standard
    var onClose: (() -> Void)?
    @State private var showing = false

    ///
    /// @fcn        YourRoutineButton.body
    /// @brief      Build the your routine button interface
    /// @details    Includes “Your routine” in the rendered content
    ///
    /// @return     (some View) your routine button content
    ///
    var body: some View {
        Button { showing = true } label: {
            Label("Your routine", systemImage: "calendar.badge.clock")
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .sheet(isPresented: $showing, onDismiss: onClose) { YourRoutineView(defaults: defaults) }
    }
}

///
/// Your routine view
///
/// @section    Purpose
///     Edit the weekly template separately from the dated plan
///
struct YourRoutineView: View {
    var suggestion: RoutineSuggestion? = nil
    var defaults: UserDefaults = .standard
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.planningCalendarAccess) private var access
    @State private var library: PlanningRoutineLibrary?
    @State private var draft: PlanningRoutineTemplate?
    @State private var expanded = Set<Int>()
    @State private var message: String?
    @State private var review = false
    @State private var discard = false
    @State private var history: PlanningRoutineTemplate?
    @State private var applying: PlanningRoutineTemplate?
    @State private var building = false
    @State private var savedDraft: GuidedRoutineDraft?
    @State private var created: PlanningRoutineTemplate?
    @State private var previewCreated = false
    @State private var editing: ActivityEdit?
    @State private var repeatEdit: ActivityEdit?
    @State private var chosen = Set<Int>()
    @State private var copySource: Int?
    @State private var saved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var reordering = EditMode.inactive

    ///
    /// Activity edit for YourRoutineView
    ///
    /// @section    Purpose
    ///     Identify the day and Card being added or revised
    ///
    private struct ActivityEdit: Identifiable {
        let day: Int
        var card: KanbanCard
        var timeOnly = false
        var adding = false

        ///
        /// @fcn        YourRoutineView.ActivityEdit.id
        /// @brief      Identify ActivityEdit values
        /// @details    Returns `card.id`
        ///
        /// @return     (Int) id
        ///
        var id: Int { card.id }
    }

    ///
    /// @fcn        YourRoutineView.original
    /// @brief      Resolve original for YourRoutineView
    /// @details    Uses `library?.templates.first`
    ///
    /// @return     (PlanningRoutineTemplate?) original when available
    ///
    private var original: PlanningRoutineTemplate? {
        library?.templates.first { $0.id == library?.defaultWeekID }
    }

    ///
    /// @fcn        YourRoutineView.changed
    /// @brief      Check the changed condition for YourRoutineView
    /// @details    Evaluates `draft != original`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var changed: Bool { draft != original }

    ///
    /// @fcn        YourRoutineView.accent
    /// @brief      Resolve accent for YourRoutineView
    /// @details    Returns `PlanningFormPalette.accent(for: scheme)`
    ///
    /// @return     (Color) accent
    ///
    private var accent: Color { PlanningFormPalette.accent(for: scheme) }

    ///
    /// @fcn        YourRoutineView.panel
    /// @brief      Resolve panel for YourRoutineView
    /// @details    Returns `PlanningFormPalette.panel(for: scheme)`
    ///
    /// @return     (Color) panel
    ///
    private var panel: Color { PlanningFormPalette.panel(for: scheme) }

    ///
    /// @fcn        YourRoutineView.calendar
    /// @brief      Resolve calendar for YourRoutineView
    /// @details    Returns `access?.document.calendar ?? .current`
    ///
    /// @return     (Calendar) calendar
    ///
    private var calendar: Calendar { access?.document.calendar ?? .current }
    private let draftKey = "Plenact.WeekBuilderDraft.v1"

    ///
    /// @fcn        YourRoutineView.select(_:)
    /// @brief      Select for YourRoutineView
    /// @details    Uses `calendar.component`
    ///
    /// @param[in]  template  Template (PlanningRoutineTemplate?)
    ///
    /// @return     (Void) No return value
    ///
    private func select(_ template: PlanningRoutineTemplate?) {
        reordering = .inactive
        draft = template
        let day = calendar.component(.weekday, from: .now)
        expanded = Set([template?.weekdays[day] ?? template?.collection.lists.first?.id].compactMap { $0 })
    }


    ///
    /// @fcn        YourRoutineView.load
    /// @brief      Load the current routine into the editor
    /// @details    Uses `PlanningRoutineStore.load` and `defaults.data`
    ///
    /// @return     (Void) No return value
    ///
    private func load() {
        do {
            library = try PlanningRoutineStore.load(from: defaults)
            select(original)
            savedDraft = try defaults.data(forKey: draftKey).map { try JSONDecoder().decode(GuidedRoutineDraft.self, from: $0) }
        } catch { message = "Your routine couldn’t be read. Your saved data is unchanged." }
    }


    ///
    /// @fcn        YourRoutineView.retain(_:)
    /// @brief      Check the retain condition for YourRoutineView
    /// @details    Uses `value.map` and `defaults.set`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func retain(_ value: GuidedRoutineDraft?) -> Bool {
        do {
            let data = try value.map { try JSONEncoder().encode($0) }
            defaults.set(data, forKey: draftKey)
            savedDraft = value
            return true
        } catch { return false }
    }


    ///
    /// @fcn        YourRoutineView.save
    /// @brief      Save the edited weekly routine
    /// @details    Uses `draft.collection.lists`, `list.cards.first` and
    ///             `CardScheduleRules.isValid`
    ///
    /// @return     (Void) No return value
    ///
    private func save() {
        guard let library else { return }
        var next = library
        if let draft {
            for list in draft.collection.lists {
                if let invalid = list.cards.first(where: { !CardScheduleRules.isValid($0, calendar: draft.calendar) }) {
                    expanded.insert(list.id)
                    message = "Check the start and finish of “\(invalid.word)” on \(list.title). Finish must come after start."
                    return
                }
            }
            guard let index = next.templates.firstIndex(where: { $0.id == draft.id }),
                  GuidedRoutineDraft.canPublish(draft) else {
                message = "Check the name, activity titles and times. Keep at least one activity or choose Empty week."
                return
            }
            next.templates[index] = draft
        }
        next.defaultWeekID = draft?.id
        do {
            self.library = try PlanningRoutineStore.save(next, baseline: library, to: defaults)
            draft = original
            reordering = .inactive
            saved = true
        } catch {
            message = "The library may have changed. Your edits are still here. Close and reopen to reload the latest version."
        }
    }


    ///
    /// @fcn        YourRoutineView.body
    /// @brief      Build the your routine view interface
    /// @details    Includes “Your routine”, “Review” and “Discard changes” in the rendered content
    ///
    /// @return     (some View) your routine view content
    ///
    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                routineList(reader)
            }
            .navigationTitle("Your routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(changed ? "Cancel" : "Done") { if changed { discard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if draft != nil {
                        Button {
                            withAnimation { reordering = reordering.isEditing ? .inactive : .active }
                        } label: { Image(systemName: reordering.isEditing ? "checkmark.circle" : "arrow.up.arrow.down") }
                        .accessibilityLabel(reordering.isEditing ? "Finish reordering" : "Reorder activities")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if changed { Button("Review") { review = true } }
                }
            }
            .confirmationDialog("Discard your routine changes?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { select(original) }
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Save your routine?", isPresented: $review) {
                Button("Save routine", action: save)
                Button("Keep editing", role: .cancel) {}
            } message: { Text(summary + "\n\nOnly newly created weeks will use this choice. Existing plans stay as they are.") }
            .alert("Your routine", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
        }
        .interactiveDismissDisabled(changed)
        .tint(accent)
        .onAppear {
            if library == nil {
                load()
                if let suggestion {
                    if let original, let preview = suggestion.preview(in: original) {
                        draft = preview
                        expanded = [suggestion.destinationID]
                    } else {
                        message = "Your routine has changed. Review it here before making an adjustment."
                    }
                }
            }
        }
        .onChange(of: changed) { _, dirty in if dirty { saved = false } }
        .sheet(item: $history, onDismiss: load) { template in
            PlanningTemplateHistoryView(templateID: template.id, defaults: defaults)
        }
        .sheet(item: $applying) { template in
            PlanningTemplateApplyView(routineOnly: true, template: template)
        }
        .sheet(isPresented: $building, onDismiss: finishBuilding) {
            GuidedRoutineCreationView(initial: savedDraft ?? .shapedWeek(calendar: calendar),
                calendar: calendar, examples: PlanningRoutineLibrary.seeded.templates,
                onDraft: { retain($0.stage == .saved ? nil : $0) }, onSaved: { value in
                    created = value.publishedTemplate
                    return retain(nil)
                }, onApply: { template in created = template; previewCreated = true; building = false },
                onDiscard: { retain(nil) }, defaults: defaults, profile: LocalProfileStore.load(from: defaults))
        }
        .sheet(item: $editing, onDismiss: { showRepeat = repeatEdit != nil }) { edit in
            activityEditor(edit)
        }
        .sheet(isPresented: $showRepeat, onDismiss: { repeatEdit = nil }) { if let repeatEdit, let draft { repetition(repeatEdit, draft) } }
        .confirmationDialog("Copy activities into another day", isPresented: Binding(
            get: { copySource != nil }, set: { if !$0 { copySource = nil } }), presenting: copySource) { day in
            if let draft {
                destinations(draft, day, draft.collection.lists[day].cards, copy: true)
            }
        } message: { _ in Text("Copies are added after existing activities.") }
    }

    @State private var showRepeat = false

    ///
    /// @fcn        YourRoutineView.finishBuilding
    /// @brief      Finish building for YourRoutineView
    /// @details    Uses `library?.templates.first`
    ///
    /// @return     (Void) No return value
    ///
    private func finishBuilding() {
        load()
        if let created {
            self.created = nil
            if let stored = library?.templates.first(where: { $0.id == created.id }) {
                if previewCreated, access != nil { applying = stored }
                else { select(stored) }
            }
            previewCreated = false
        }
    }


    ///
    /// @fcn        YourRoutineView.summary
    /// @brief      Resolve summary for YourRoutineView
    /// @details    Uses `library?.templates.first` and `PlanningRoutineLibrary.changeSummary`
    ///
    /// @return     (String) summary
    ///
    private var summary: String {
        guard let draft else { return "Start new weeks empty. Your saved routines remain in Library." }
        let previous = library?.templates.first { $0.id == draft.id }
        let changes = previous == draft ? "" : "\n" + PlanningRoutineLibrary.changeSummary(from: previous, to: draft)
        return "Use \(draft.name) for new weeks." + changes
    }


    ///
    /// @fcn        YourRoutineView.routineList(_:)
    /// @brief      Present routine list in YourRoutineView
    /// @details    Includes “Version history”, “Preview adding to a week” and “Reload routine” in
    ///             the rendered content
    ///
    /// @param[in]  reader  Reader (ScrollViewProxy)
    ///
    /// @return     (some View) routine list view
    ///
    private func routineList(_ reader: ScrollViewProxy) -> some View {
        List {
            if let library {
                overview(library, reader)
                if let draft {
                    ForEach(draft.collection.lists.indices, id: \.self) { index in
                        daySection(draft, index)
                    }
                }
                if !changed {
                    Section {
                        Button(savedDraft == nil ? "Shape a new routine" : "Resume my draft",
                               systemImage: "sparkles") { building = true }
                        if let draft {
                            Button("Version history", systemImage: "clock.arrow.circlepath") { history = draft }
                            if access != nil {
                                Button("Preview adding to a week", systemImage: "calendar.badge.plus") { applying = draft }
                            }
                        }
                    }.listRowBackground(panel)
                }
            } else { Button("Reload routine", action: load) }
        }
        .environment(\.editMode, $reordering)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(PlanningFormPalette.canvas(for: scheme))
    }


    ///
    /// @fcn        YourRoutineView.overview(_:_:)
    /// @brief      Present overview in YourRoutineView
    /// @details    Includes “Saved for new weeks”, “Empty week” and “Routine name” in the rendered
    ///             content
    ///
    /// @param[in]  library  Library (PlanningRoutineLibrary)
    /// @param[in]  reader   Reader (ScrollViewProxy)
    ///
    /// @return     (some View) overview
    ///
    @ViewBuilder private func overview(_ library: PlanningRoutineLibrary, _ reader: ScrollViewProxy) -> some View {
        Section {
            PlanningWelcomeHeading(caption: changed ? "Review your changes" : "For new weeks",
                title: draft?.name ?? "An open week",
                subtitle: draft.map { "\($0.itemCount) activities · Tap a day to see what’s planned" }
                    ?? "Choose a routine or shape one at your own pace") {
                Image(systemName: "calendar.badge.clock")
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            if changed, let suggestion {
                Label(suggestion.proposal, systemImage: "pencil").font(.subheadline)
            }
            if saved { Label("Saved for new weeks", systemImage: "checkmark.circle.fill").foregroundStyle(accent) }
            if let draft {
                HStack(spacing: 2) {
                    ForEach(RoutineShape.weekdays(draft.calendar), id: \.self) { weekday in
                        let list = draft.collection.lists.first { $0.id == draft.weekdays[weekday] }
                        let count = list?.cards.filter { !$0.isSectionDivider }.count ?? 0
                        let active = list.map { expanded.contains($0.id) } ?? false
                        Button {
                            guard let list else { return }
                            expanded.insert(list.id)
                            Task { @MainActor in
                                await Task.yield()
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                                    reader.scrollTo("routine-day-\(list.id)", anchor: .top)
                                }
                            }
                        } label: {
                            VStack(spacing: 6) {
                                Text(calendar.veryShortStandaloneWeekdaySymbols[weekday - 1]).font(.caption)
                                Text("\(count)").font(.subheadline.bold())
                            }
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .background(active ? Color(red: 0.13, green: 0.40, blue: 0.39) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(list == nil)
                        .accessibilityLabel(calendar.standaloneWeekdaySymbols[weekday - 1])
                        .accessibilityValue("\(count) activities")
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }
            }
            if !changed {
                Menu {
                    ForEach(library.templates.filter { $0.kind == .week }) { template in
                        Button(template.name, systemImage: template.id == draft?.id ? "checkmark" : "calendar") {
                            select(template)
                        }
                    }
                    Button("Empty week", systemImage: "calendar") { select(nil) }
                } label: {
                    Label(draft == nil ? "Choose a routine" : "Change routine", systemImage: "arrow.triangle.2.circlepath")
                }
            }
            if draft != nil {
                LabeledContent("Name") {
                    TextField("Routine name", text: Binding(get: { draft?.name ?? "" }, set: { draft?.name = $0 }))
                        .multilineTextAlignment(.trailing).accessibilityLabel("Routine name")
                }
            }
        } footer: {
            Text(changed ? "Review to save. Existing weeks won’t change." : "Your routine should grow with you. Changes apply to new weeks only.")
        }
        .listRowBackground(panel)
    }


    ///
    /// @fcn        YourRoutineView.toggle(_:)
    /// @brief      Expand or collapse the selected routine entry
    /// @details    Uses `expanded.insert` and `expanded.remove`
    ///
    /// @param[in]  id  Identifier of the target
    ///
    /// @return     (Void) No return value
    ///
    private func toggle(_ id: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            if !expanded.insert(id).inserted { expanded.remove(id) }
        }
    }


    ///
    /// @fcn        YourRoutineView.daySection(_:_:)
    /// @brief      Present day section in YourRoutineView
    /// @details    Includes “Card”, “Note” and “Copy day” in the rendered content
    ///
    /// @param[in]  value  Input value
    /// @param[in]  day    Planning day to use
    ///
    /// @return     (some View) day section view
    ///
    private func daySection(_ value: PlanningRoutineTemplate, _ day: Int) -> some View {
        let list = value.collection.lists[day]
        return Section {
            DisclosureGroup(isExpanded: Binding(get: { expanded.contains(list.id) }, set: { open in
                if open { expanded.insert(list.id) } else { expanded.remove(list.id) }
            })) {
                ForEach(list.cards) { card in
                    if card.isSectionDivider { Divider() }
                    else { row(value, day, card) }
                }
                .onMove { offsets, end in draft?.collection.lists[day].cards.move(fromOffsets: offsets, toOffset: end) }
                .onDelete { offsets in draft?.collection.lists[day].cards.remove(atOffsets: offsets) }
                HStack {
                    Menu("Add activity", systemImage: "plus") {
                        Button("Card") { add(.card, day, value) }
                        Button("Note") { add(.note, day, value) }
                    }
                    Spacer()
                    if !list.cards.isEmpty {
                        Button { copySource = day } label: { Image(systemName: "doc.on.doc").frame(width: 44,height: 44) }
                            .buttonStyle(.borderless).accessibilityLabel("Copy day")
                    }
                }
            } label: {
                HStack {
                    Text(list.title).font(.headline)
                    Spacer()
                    Text("\(list.cards.filter { !$0.isSectionDivider }.count)").foregroundStyle(.secondary)
                }.contentShape(Rectangle()).onTapGesture { toggle(list.id) }
            }
            .id("routine-day-\(list.id)")
        }.listRowBackground(panel)
    }


    ///
    /// @fcn        YourRoutineView.row(_:_:_:)
    /// @brief      Present row in YourRoutineView
    /// @details    Includes “Duplicate” and “Remove from routine” in the rendered content
    ///
    /// @param[in]  value  Input value
    /// @param[in]  day    Planning day to use
    /// @param[in]  card   Card to process
    ///
    /// @return     (some View) row view
    ///
    private func row(_ value: PlanningRoutineTemplate, _ day: Int, _ card: KanbanCard) -> some View {
        let start = card.startSchedule
        let time = start.date.map { date in
            var style = Date.FormatStyle(date: .omitted, time: .shortened)
            if start.kind.includesDate { style.timeZone = value.calendar.timeZone }
            return start.kind.includesTime ? date.formatted(style) : "All day"
        }
        return HStack {
            Button { editing = ActivityEdit(day: day, card: card) } label: {
                Text(card.word).foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            Button(start.intent.when?.expression.title ?? time ?? "Set start") {
                editing = ActivityEdit(day: day, card: card, timeOnly: true)
            }.font(.subheadline).frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .contextMenu {
            Button("Duplicate", systemImage: "plus.square.on.square") { transfer([card], day, day, true) }
            Menu("Move to") { destinations(value, day, [card], copy: false) }
            Menu("Copy to") { destinations(value, day, [card], copy: true) }
            Button("Remove from routine", role: .destructive) {
                draft?.collection.lists[day].cards.removeAll { $0.id == card.id }
            }
        }
    }


    ///
    /// @fcn        YourRoutineView.destinations(_:_:_:copy:)
    /// @brief      Present destinations in YourRoutineView
    /// @details    Composes `ForEach` and `Button` for YourRoutineView
    ///
    /// @param[in]  value  Input value
    /// @param[in]  day    Planning day to use
    /// @param[in]  items  Items ([KanbanCard])
    /// @param[in]  copy   Copy (Bool)
    ///
    /// @return     (some View) destinations view
    ///
    private func destinations(_ value: PlanningRoutineTemplate, _ day: Int, _ items: [KanbanCard], copy: Bool) -> some View {
        ForEach(value.collection.lists.indices, id: \.self) { index in
            if index != day {
                Button(value.collection.lists[index].title) { transfer(items, day, index, copy) }
            }
        }
    }


    ///
    /// @fcn        YourRoutineView.transfer(_:_:_:_:)
    /// @brief      Handle transfer for YourRoutineView
    /// @details    Uses `draft?.transferRoutineItems` and `expanded.insert`
    ///
    /// @param[in]  items   Items ([KanbanCard])
    /// @param[in]  day     Planning day to use
    /// @param[in]  target  Target (Int)
    /// @param[in]  copy    Copy (Bool)
    ///
    /// @return     (Void) No return value
    ///
    private func transfer(_ items: [KanbanCard], _ day: Int, _ target: Int, _ copy: Bool) {
        do {
            try draft?.transferRoutineItems(items, from: day, to: target, copy: copy)
            if let draft { expanded.insert(draft.collection.lists[target].id) }
        } catch { message = "Couldn’t copy these activities. Your routine is unchanged." }
    }


    ///
    /// @fcn        YourRoutineView.add(_:_:_:)
    /// @brief      Add a routine entry
    /// @details    Uses `PlanningTemplateItemCreation.append` and `list.cards.last`
    ///
    /// @param[in]  type   Type (ItemPresentation)
    /// @param[in]  day    Planning day to use
    /// @param[in]  value  Input value
    ///
    /// @return     (Void) No return value
    ///
    private func add(_ type: ItemPresentation, _ day: Int, _ value: PlanningRoutineTemplate) {
        var list = value.collection.lists[day]
        do {
            try PlanningTemplateItemCreation.append(type, to: &list, allLists: value.collection.lists)
            if let card = list.cards.last { editing = ActivityEdit(day: day, card: card, adding: true) }
        } catch { message = "Couldn’t create the activity. Please try again." }
    }


    ///
    /// @fcn        YourRoutineView.activityEditor(_:)
    /// @brief      Present activity editor in YourRoutineView
    /// @details    Composes `CardDateEditorSheet` and `RoutineItemSheet` for YourRoutineView
    ///
    /// @param[in]  edit  Edit (ActivityEdit)
    ///
    /// @return     (some View) activity editor view
    ///
    @ViewBuilder private func activityEditor(_ edit: ActivityEdit) -> some View {
        if let draft {
            let anchor = draft.dayAnchor(edit.day)
            if edit.timeOnly {
                let start = edit.card.startSchedule
                CardDateEditorSheet(title: "Start", date: start.date ?? (start.isSet ? nil : anchor),
                    kind: start.isSet ? start.kind : .time, allowsRemoval: start.isSet,
                    intent: start.intent, templateAnchor: anchor, onSchedule: { schedule, _ in
                        var result = edit
                        result.card = draft.rescheduled(edit.card, start: schedule)
                        if schedule != start && draft.collection.lists.indices.contains(where: {
                            $0 != edit.day && matches(draft, edit, $0).count == 1
                        }) {
                            chosen = [edit.day]
                            repeatEdit = result
                        } else { update(result) }
                        return true
                    })
            } else {
                RoutineItemSheet(card: edit.card, anchor: anchor) { card in
                    var result = edit
                    result.card = card
                    update(result)
                }
            }
        }
    }


    ///
    /// @fcn        YourRoutineView.update(_:)
    /// @brief      Apply an edit to the selected routine item
    /// @details    Uses `edit.adding`
    ///
    /// @param[in]  edit  Edit (ActivityEdit)
    ///
    /// @return     (Void) No return value
    ///
    private func update(_ edit: ActivityEdit) {
        if edit.adding { draft?.collection.lists[edit.day].cards.append(edit.card) }
        else if let index = draft?.collection.lists[edit.day].cards.firstIndex(where: { $0.id == edit.id }) {
            draft?.collection.lists[edit.day].cards[index] = edit.card
        }
    }


    ///
    /// @fcn        YourRoutineView.matches(_:_:_:)
    /// @brief      Resolve matches for YourRoutineView
    /// @details    Returns `value.routineMatches(edit.card, on: day)`
    ///
    /// @param[in]  value  Input value
    /// @param[in]  edit   Edit (ActivityEdit)
    /// @param[in]  day    Planning day to use
    ///
    /// @return     ([KanbanCard]) matches
    ///
    private func matches(_ value: PlanningRoutineTemplate, _ edit: ActivityEdit, _ day: Int) -> [KanbanCard] {
        value.routineMatches(edit.card, on: day)
    }


    ///
    /// @fcn        YourRoutineView.repetition(_:_:)
    /// @brief      Present repetition in YourRoutineView
    /// @details    Includes “Every matching day”, “Matching weekdays” and “Which days?” in the
    ///             rendered content
    ///
    /// @param[in]  edit   Edit (ActivityEdit)
    /// @param[in]  value  Input value
    ///
    /// @return     (some View) repetition view
    ///
    private func repetition(_ edit: ActivityEdit, _ value: PlanningRoutineTemplate) -> some View {
        let days = value.collection.lists.indices.filter { $0 == edit.day || matches(value, edit, $0).count == 1 }
        return NavigationStack {
            List {
                Section {
                    Button("Every matching day") { chosen = Set(days) }
                    Button("Matching weekdays") {
                        chosen = Set(days.filter { (2...6).contains(value.calendar.component(.weekday, from: value.dayAnchor($0))) })
                        chosen.insert(edit.day)
                    }
                } footer: {
                    Text("Timed blocks keep their duration when you change the clock. Days with multiple matches are skipped.")
                }
                Section(edit.card.word) {
                    ForEach(days, id: \.self) { index in
                        Toggle(value.collection.lists[index].title, isOn: Binding(get: { chosen.contains(index) },
                            set: { if $0 { chosen.insert(index) } else { chosen.remove(index) } }))
                            .disabled(index == edit.day)
                    }
                }
            }
            .navigationTitle("Which days?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showRepeat = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        update(edit)
                        for day in chosen where day != edit.day {
                            if var card = matches(value, edit, day).first {
                                var schedule = value.shiftedRoutineSchedule(edit.card.startSchedule, from: edit.day, to: day)
                                if schedule.isSet {
                                    schedule.intent.context = card.startSchedule.intent.context
                                    schedule.intent.importance = card.startSchedule.intent.importance
                                }
                                card = value.rescheduled(card, start: schedule)
                                update(ActivityEdit(day: day, card: card))
                            }
                        }
                        showRepeat = false
                    }
                }
            }
        }
    }
}

///
/// Routine item sheet
///
/// @section    Purpose
///     Edit one activity in the routine draft
///
private struct RoutineItemSheet: View {
    @State var card: KanbanCard
    let anchor: Date
    let save: (KanbanCard) -> Void
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        RoutineItemSheet.body
    /// @brief      Build the routine item sheet interface
    /// @details    Includes “Activity”, “Cancel” and “Done” in the rendered content
    ///
    /// @return     (some View) routine item sheet content
    ///
    var body: some View {
        NavigationStack {
            PlanningTemplateCardEditor(card: $card, anchor: anchor, isRoutine: true)
                .navigationTitle("Activity")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { save(card); dismiss() }
                            .disabled(card.word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
        }
    }
}
