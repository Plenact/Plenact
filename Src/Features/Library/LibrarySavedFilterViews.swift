// -------------------------------------------------------------------------------------------------
// @file       LibrarySavedFilterViews.swift
// @brief      Personal filter menu, live result rows, management and isolated rule drafts
// @details    Presents label selection, saved queries and the filter controls used by the Library
//
// -------------------------------------------------------------------------------------------------
import SwiftUI

///
/// Library filter picker
///
/// @section    Purpose
///     Switch between Library categories and saved filters
///
struct LibraryFilterPicker: View
{
    let selection: LibraryBrowseFilter
    @ObservedObject var saved: LibrarySavedFilterState
    var brewLabels: [KanbanLabel]? = nil
    var brewSelection: Binding<String?> = .constant(nil)
    let onSelect: (LibraryBrowseFilter) -> Void
    @Environment(\.dismiss) private var dismiss

    ///
    /// @fcn        LibraryFilterPicker.body
    /// @brief      Build the library filter picker interface
    /// @details    Includes “MY FILTERS” in the rendered content
    ///
    /// @return     (some View) library filter picker content
    ///
    var body: some View
    {
        ScrollView
        {
            VStack(alignment: .leading, spacing: 0)
            {
                if let brewLabels
                {
                    Button { saved.selectedID = nil; brewSelection.wrappedValue = nil; dismiss() } label: {
                        row("All", symbol: "tray", selected: saved.selected == nil && brewSelection.wrappedValue == nil)
                    }.buttonStyle(.plain)
                    ForEach(brewLabels) { label in
                        Button { saved.selectedID = nil; brewSelection.wrappedValue = label.id; dismiss() } label: {
                            row(label.name, symbol: "tag.fill", selected: brewSelection.wrappedValue == label.id,
                                tint: label.color.color)
                        }.buttonStyle(.plain)
                    }
                }
                else
                {
                    ForEach([LibraryBrowseFilter.all, .lists, .boards, .labels]) { builtin($0) }
                }
                Divider().padding(.vertical, 6)
                Text("MY FILTERS").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.vertical, 8)
                ForEach(saved.document.filters)
                { filter in
                    Button { saved.selectedID = filter.id; onSelect(.labels); dismiss() } label: {
                        row(filter.name, symbol: "line.3.horizontal.decrease.circle", selected: saved.selectedID == filter.id)
                    }.buttonStyle(.plain)
                }
                if let error = saved.error { Text(error).font(.footnote).padding(16) }
                Button {
                    dismiss()
                    // Present from the Library after this popover has completed dismissal
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(350))
                        saved.showsManager = true
                    }
                } label: { row(saved.document.filters.isEmpty ? "Create a filter" : "Manage filters", symbol: "plus.circle", selected: false) }
                .buttonStyle(.plain)
                if brewLabels == nil
                {
                    Divider().padding(.vertical, 6)
                    ForEach([LibraryBrowseFilter.examples, .templates, .help]) { builtin($0) }
                }
            }.padding(.vertical, 8)
        }
        .frame(width: 280).frame(maxHeight: 510)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }

    ///
    /// @fcn        LibraryFilterPicker.builtin(_:)
    /// @brief      Present builtin in LibraryFilterPicker
    /// @details    Composes `Button` for LibraryFilterPicker
    ///
    /// @param[in]  filter  Filter (LibraryBrowseFilter)
    ///
    /// @return     (some View) builtin view
    ///
    private func builtin(_ filter: LibraryBrowseFilter) -> some View
    {
        Button { saved.selectedID = nil; onSelect(filter); dismiss() } label: {
            row(filter.rawValue, symbol: filter.symbol, selected: saved.selectedID == nil && selection == filter)
        }.buttonStyle(.plain)
    }


    ///
    /// @fcn        LibraryFilterPicker.row(_:symbol:selected:tint:)
    /// @brief      Present row in LibraryFilterPicker
    /// @details    Composes `HStack`, `Image` and `Text` for LibraryFilterPicker
    ///
    /// @param[in]  title     Text to display as the title
    /// @param[in]  symbol    Symbol (String)
    /// @param[in]  selected  Selected (Bool)
    /// @param[in]  tint      Tint (Color)
    ///
    /// @return     (some View) row view
    ///
    private func row(_ title: String, symbol: String, selected: Bool, tint: Color = .primary) -> some View
    {
        HStack(spacing: 12)
        {
            Image(systemName: symbol).foregroundStyle(tint).frame(width: 22)
            Text(title).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            if selected { Image(systemName: "checkmark").fontWeight(.semibold) }
        }.foregroundStyle(.primary).padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 44)
            .contentShape(Rectangle()).accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

///
/// Share Library definitions, but keep the active choice local to this Brew visit.
///
/// @section    Purpose
///     Expose filtering directly from Up for Brew
///
struct BrewFilterButton: View
{
    @ObservedObject var saved: LibrarySavedFilterState
    @Binding var categoryID: String?
    @Binding var library: LabelLibrary
    @State private var showing = false

    ///
    /// @fcn        BrewFilterButton.body
    /// @brief      Build the brew filter button interface
    /// @details    Includes “Filter Up for Brew” in the rendered content
    ///
    /// @return     (some View) brew filter button content
    ///
    var body: some View
    {
        let labels = library.brewCategories
        let name = saved.selected?.name ?? labels.first { $0.id == categoryID }?.name
        Button {
            saved.reload()
            showing = true
        } label: {
            PlenactTeapot(steaming: false, tint: .white)
                .frame(width: 25, height: 25)
                .frame(width: 40, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filter Up for Brew")
        .accessibilityValue(name ?? "All")
        .accessibilityIdentifier("brew.filters")
        .popover(isPresented: $showing, arrowEdge: .top)
        {
            LibraryFilterPicker(selection: .all, saved: saved, brewLabels: labels, brewSelection: $categoryID)
            { _ in categoryID = nil }
                .presentationCompactAdaptation(.popover)
                .presentationBackground(.clear)
        }
        .sheet(isPresented: $saved.showsManager, onDismiss: {
            saved.reload()
            if saved.selected != nil { categoryID = nil }
            let latest = LabelLibraryStore.load()
            if latest != library { library = latest }
        }) {
            LibrarySavedFilterManager(includesBrewLabels: true, saved: saved)
        }
    }
}

///
/// Library saved filter manager
///
/// @section    Purpose
///     Present saved filters for selection and maintenance
///
struct LibrarySavedFilterManager: View
{
    var includesBrewLabels = false
    @ObservedObject var saved: LibrarySavedFilterState
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LibrarySavedFilter?
    @State private var original: LibrarySavedFilter?
    @State private var deletion: LibrarySavedFilter?

    ///
    /// @fcn        LibrarySavedFilterManager.body
    /// @brief      Build the library saved filter manager interface
    /// @details    Includes “Remove”, “Create filter” and “My Library filters” in the rendered
    ///             content
    ///
    /// @return     (some View) library saved filter manager content
    ///
    var body: some View
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    ForEach(saved.document.filters)
                    { filter in
                        Button { original = filter; draft = filter } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(filter.name).font(.headline)
                                Text(filter.kind.rawValue + " · " + filter.match.rawValue).font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 4)
                        }.buttonStyle(.plain)
                        .swipeActions { Button("Remove", role: .destructive) { deletion = filter } }
                    }
                    .onMove { indices, offset in
                        var next = saved.document; next.filters.move(fromOffsets: indices, toOffset: offset)
                        saved.commit(next)
                    }
                    Button("Create filter", systemImage: "plus.circle") { original = nil; draft = LibrarySavedFilter() }
                }
                footer: { Text("Filters are live views of your Cards and Notes. Removing a filter does not remove any items or labels. Use Edit to reorder") }
                if let error = saved.error { Section { Text(error) } }
            }
            .navigationTitle("My Library filters")
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { EditButton() }
            }
            .sheet(item: $draft)
            { filter in
                LibrarySavedFilterEditor(initial: filter, includesBrewLabels: includesBrewLabels)
                { updated in
                    guard saved.document.filters.first(where: { $0.id == updated.id }) == original
                    else { saved.error = LibrarySavedFilterStore.Failure.conflict.localizedDescription; return false }
                    var next = saved.document
                    if let index = next.filters.firstIndex(where: { $0.id == updated.id }) { next.filters[index] = updated }
                    else { next.filters.append(updated) }
                    guard saved.commit(next) else { return false }
                    saved.selectedID = updated.id
                    return true
                }
                errorMessage: { saved.error }
            }
            .alert("Remove this filter?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }))
            {
                Button("Remove filter", role: .destructive)
                {
                    guard let deletion else { return }
                    var next = saved.document; next.filters.removeAll { $0.id == deletion.id }
                    saved.commit(next); self.deletion = nil
                }
                Button("Cancel", role: .cancel) { deletion = nil }
            } message: { Text("Your Cards, Notes, and labels will stay where they are") }
        }
    }
}

///
/// Library saved filter editor
///
/// @section    Purpose
///     Edit match rules, label selections and item kinds
///
struct LibrarySavedFilterEditor: View
{
    let initial: LibrarySavedFilter
    let onSave: (LibrarySavedFilter) -> Bool
    var errorMessage: () -> String? = { nil }
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LibrarySavedFilter
    @State private var catalog: LabelLibrary
    private let includesBrewLabels: Bool
    @State private var error: String?
    @State private var confirmsDiscard = false
    @State private var labelQuery = ""
    @State private var newLabelName = ""
    @State private var newLabelColor: KanbanLabelColor = .blue
    @State private var newLabelCategoryID = ""
    @State private var newLabelParentID = ""

    ///
    /// @fcn        LibrarySavedFilterEditor.init(initial:includesBrewLabels:onSave:errorMessage:)
    /// @brief      Initialize LibrarySavedFilterEditor
    /// @details    Sets `initial`, `onSave`, `errorMessage` and `includesBrewLabels` during
    ///             construction
    ///
    /// @param[in]  initial             Initial (LibrarySavedFilter)
    /// @param[in]  includesBrewLabels  Includes brew labels (Bool)
    /// @param[in]  onSave              Callback for on save
    /// @param[in]  errorMessage        Callback for error message
    ///
    /// @return     (LibrarySavedFilterEditor) Initialized instance
    ///
    init(initial: LibrarySavedFilter, includesBrewLabels: Bool = false, onSave: @escaping (LibrarySavedFilter) -> Bool, errorMessage: @escaping () -> String? = { nil })
    {
        self.initial = initial
        self.onSave = onSave
        self.errorMessage = errorMessage
        _draft = State(initialValue: initial)
        let showBrew = includesBrewLabels || LabelLibrary.brewLabels.contains { initial.labelIDs.contains($0.id) }
        self.includesBrewLabels = showBrew
        let library = LabelLibraryStore.load()
        _catalog = State(initialValue: showBrew ? library.includingBrew : library)
    }


    ///
    /// @fcn        LibrarySavedFilterEditor.createLabel
    /// @brief      Create label for LibrarySavedFilterEditor
    /// @details    Uses `LabelLibraryStore.load`, `LibraryFilterLabelCreation.create` and
    ///             `LabelLibraryStore.save`
    ///
    /// @return     (Void) No return value
    ///
    private func createLabel()
    {
        do
        {
            var latest = LabelLibraryStore.load()
            if includesBrewLabels { latest = latest.includingBrew }
            let label = try LibraryFilterLabelCreation.create(name: newLabelName, color: newLabelColor,
                categoryID: newLabelCategoryID.isEmpty ? nil : newLabelCategoryID,
                parentID: newLabelParentID.isEmpty ? nil : newLabelParentID, in: &latest)
            LabelLibraryStore.save(latest)
            let saved = LabelLibraryStore.load()
            guard saved.labels.contains(label) else
            { error = "Could not save this label. Your filter is still open"; return }
            catalog = saved
            if !draft.labelIDs.contains(label.id) { draft.labelIDs.append(label.id) }
            newLabelName = ""
            labelQuery = ""
            error = nil
        }
        catch { self.error = error.localizedDescription }
    }


    ///
    /// @fcn        LibrarySavedFilterEditor.dirty
    /// @brief      Check the dirty condition for LibrarySavedFilterEditor
    /// @details    Evaluates `draft != initial`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var dirty: Bool { draft != initial }

    ///
    /// @fcn        LibrarySavedFilterEditor.body
    /// @brief      Build the library saved filter editor interface
    /// @details    Includes “Your shortcut”, “Name, such as Plenact or Recipes” and “Include” in
    ///             the rendered content
    ///
    /// @return     (some View) library saved filter editor content
    ///
    var body: some View
    {
        NavigationStack
        {
            Form
            {
                Section("Your shortcut")
                {
                    TextField("Name, such as Plenact or Recipes", text: $draft.name)
                        .accessibilityIdentifier("library.filter.name")
                    Picker("Include", selection: $draft.kind) { ForEach(LibrarySavedFilter.Kind.allCases) { Text($0.rawValue).tag($0) } }
                    Picker("Match", selection: $draft.match) { ForEach(LibrarySavedFilter.Match.allCases) { Text($0.rawValue).tag($0) } }
                }
                Section
                {
                    TextField("New label name", text: $newLabelName)
                        .textInputAutocapitalization(.words)
                        .accessibilityIdentifier("library.filter.newLabel.name")
                    LabelColorMenu(selection: $newLabelColor)
                    Picker("Parent label", selection: $newLabelParentID) {
                        Text("None").tag("")
                        ForEach(catalog.labels.filter { $0.parentID == nil }) { parent in
                            Text(parent.name).tag(parent.id)
                        }
                    }
                    if newLabelParentID.isEmpty && !catalog.categories.isEmpty
                    {
                        Picker("Category", selection: $newLabelCategoryID)
                        {
                            Text("Default category").tag("")
                            ForEach(catalog.categories) { category in Text(category.name).tag(category.id) }
                        }
                    }
                    Button("Create and select label", systemImage: "plus.circle", action: createLabel)
                        .disabled(newLabelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("library.filter.newLabel.create")
                }
                header: { Text("Create a label") }
                footer:
                {
                    Text("Created labels are saved to your shared label library, even if you cancel this filter. An existing name selects that label instead of creating a duplicate")
                }
                Section
                {
                    if catalog.labels.isEmpty { Text("Create your first label below, then use it in this filter") }
                    TextField("Find a label", text: $labelQuery).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .searchHelp(labelQuery, inline: true)
                    ForEach(catalog.labels.filter { labelQuery.isEmpty || $0.name.localizedStandardContains(labelQuery) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
                    { label in
                        Toggle(isOn: Binding(get: { draft.labelIDs.contains(label.id) }, set: { include in
                            draft.labelIDs.removeAll { $0 == label.id }
                            if include { draft.labelIDs.append(label.id) }
                        })) {
                            HStack { Image(systemName: "tag.fill").foregroundStyle(label.color.color); Text(label.name) }
                        }
                    }
                    ForEach(draft.labelIDs.filter { id in !catalog.labels.contains(where: { $0.id == id }) }, id: \.self)
                    { id in
                        Button("Remove unavailable label") { draft.labelIDs.removeAll { $0 == id } }
                    }
                }
                header: { Text("Choose labels") }
                footer: { Text("Choose a parent to include all its sublabels, or a sublabel for just that group.") }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(initial.name.isEmpty ? "New Library filter" : "Edit filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { if dirty { confirmsDiscard = true } else { dismiss() } } }
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Save")
                    {
                        var value = draft; value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines); value.updatedAt = .now
                        if onSave(value) { dismiss() }
                        else { error = errorMessage() ?? "Could not save this filter. Try a different name and check its labels" }
                    }.disabled(draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.labelIDs.isEmpty)
                }
            }
        }
        .interactiveDismissDisabled(dirty)
        .confirmationDialog("Discard unsaved filter changes?", isPresented: $confirmsDiscard, titleVisibility: .visible)
        { Button("Discard changes", role: .destructive) { dismiss() }; Button("Keep editing", role: .cancel) {} }
    }
}

///
/// Library saved filter rows
///
/// @section    Purpose
///     Present matching items while preserving their original owners
///
struct LibrarySavedFilterRows: View
{
    @State private var completing = Set<String>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var completion = CompletionAppearance()
    @AppStorage(CompletedCardDisplay.hideCardsKey) private var hidesCompletedCards = false

    let filter: LibrarySavedFilter
    let collections: [PersonalCollection]
    let query: String
    let onOpen: (PlanningSearchResult) -> Void
    let onToggle: (PlanningSearchResult) -> Void
    let onOutcome: (PlanningSearchResult, CardOutcome, String?) -> Void
    let onDelete: (PlanningSearchResult) -> Void
    @Environment(\.planningCalendarAccess) private var access

    ///
    /// @fcn        LibrarySavedFilterRows.body
    /// @brief      Build the library saved filter rows interface
    /// @details    Composes `LabelMembership`, `Section` and `Set` for LibrarySavedFilterRows
    ///
    /// @return     (some View) library saved filter rows content
    ///
    var body: some View
    {
        let membership = LabelMembership(LabelLibraryStore.load())
        let catalogIDs = membership.ids
        let matches = filter.results(in: WorkspaceBrowseIndex.owners(document: access?.document, library: collections), availableLabelIDs: catalogIDs, parents: membership.parents, query: query)
            .filter { completing.contains($0.id) || !CompletedCardDisplay.hides($0.card, enabled: hidesCompletedCards) }
        Section
        {
            if !Set(filter.labelIDs).isSubset(of: catalogIDs)
            { Text("Some labels are unavailable. Edit this filter to update its choices").font(.subheadline).foregroundStyle(.secondary) }
            if matches.isEmpty
            { Text("No matching items yet. Assign the selected labels to a Card or Note, or adjust your search").foregroundStyle(.secondary) }
            ForEach(matches)
            { result in
                HStack(spacing: 8)
                {
                    if result.card.presentation != .note
                    {
                        CompletedItemMutationButton(card: result.card, action: {
                            if hidesCompletedCards && !result.card.isTitleChecked {
                                holdCompletionRow(result.id, in: $completing, reduceMotion: reduceMotion)
                            }
                            onToggle(result)
                        }, onOutcome: { onOutcome(result, $0, $1) }) {
                            CompletionMark(checked: result.card.isTitleChecked, openColor: .accentColor)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(result.card.isEditingLocked)
                        .accessibilityLabel(result.card.isTitleChecked ? "Mark Card incomplete" : "Mark Card complete")
                        .accessibilityValue(result.card.isEditingLocked ? "Editing locked" : result.card.word)
                        .accessibilityIdentifier("library.filter.completion." + result.id)
                    }
                    Button { onOpen(result) } label: {
                        HStack(spacing: 12)
                        {
                            if result.card.presentation == .note { Image(systemName: "note.text").foregroundStyle(.tint) }
                            VStack(alignment: .leading, spacing: 4) {
                                if result.card.closedWithoutCompletion {
                                    Text(result.card.outcome.title).font(.caption).foregroundStyle(.secondary)
                                }
                                Text(result.card.word).completedItemTitle(result.card.isTitleChecked, font: .headline, color: .primary)
                                Text(result.collectionTitle + " · " + result.listTitle).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.padding(.vertical, 4)
                .background { completion.wash(for: result.card).clipShape(RoundedRectangle(cornerRadius: 10)) }
                .overlay(alignment: .leading) { completion.rail(for: result.card) }
                .modifier(CompletionMotion(checked: result.card.isTitleChecked))
                .modifier(ListItemSwipeDelete(enabled: !result.card.isEditingLocked && access != nil,
                    onRequest: { onDelete(result) }))
            }
        }
    }
}

///
/// Library saved filter destination
///
/// @section    Purpose
///     Identify the item to open from a saved search
///
private struct LibrarySavedFilterDestination: View
{
    let item: PlanningSearchResult
    let onDone: () -> Void
    @Environment(\.planningCalendarAccess) private var access

    ///
    /// @fcn        LibrarySavedFilterDestination.body
    /// @brief      Build the library saved filter destination interface
    /// @details    Includes “Back to Library” in the rendered content
    ///
    /// @return     (some View) library saved filter destination content
    ///
    var body: some View
    {
        Group
        {
            if let week = access?.document.weeks.first(where: { $0.id == item.collectionID })
            { PlanningCalendarWeekView(week: week, initialDayID: item.listID, initialCardID: item.card.id, onLeaveForHome: onDone) }
            else if let owner = access?.library.first(where: { $0.id == item.collectionID && $0.isActive })
            { PlanningSearchLibraryView(collection: owner, initialListID: item.listID, initialCardID: item.card.id, onLeaveForHome: onDone) }
            else { VStack(spacing: 20) { ContentUnavailableView("Item unavailable", systemImage: "rectangle.slash"); Button("Back to Library", action: onDone) } }
        }
    }
}

///
/// Library saved filter presentation
///
/// @section    Purpose
///     Present the selected result in its original context
///
struct LibrarySavedFilterPresentation: ViewModifier
{
    @ObservedObject var saved: LibrarySavedFilterState
    let onSelected: () -> Void
    @Environment(\.planningCalendarAccess) private var access

    ///
    /// @fcn        LibrarySavedFilterPresentation.body(content:)
    /// @brief      Apply the library saved filter presentation modifier
    /// @details    Includes “Mark Complete” and “Cancel” in the rendered content
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) library saved filter presentation content
    ///
    func body(content: Content) -> some View
    {
        content.onChange(of: saved.selectedID) { _, id in if id != nil { onSelected() } }
        .sheet(isPresented: $saved.showsManager, onDismiss: { saved.reload() })
        { LibrarySavedFilterManager(saved: saved) }
        .fullScreenCover(item: $saved.openedItem)
        { item in LibrarySavedFilterDestination(item: item) { saved.openedItem = nil } }
        .modifier(CompletionReflectionSuggestion(request: $saved.completionSuggestion,
            currentCard: { saved.reflectionCard($0, access: access) },
            onSave: { saved.saveReflection($0, eventID: $1, rating: $2, text: $3, access: access) },
            onDelete: { saved.deleteEarlierCompletion($0, event: $1, access: access) },
            onUndo: saved.selected == nil ? { saved.undoShelfCompletion($0, access: access) } : nil))
        .alert("Mark this past-day task complete?", isPresented: Binding(
            get: { saved.pastCompletion != nil }, set: { if !$0 { saved.pastCompletion = nil } }), presenting: saved.pastCompletion)
        { result in
            Button("Mark Complete") { saved.pastCompletion = nil; saved.toggleCompletion(result, access: access, confirmsPastDay: true) }
            Button("Cancel", role: .cancel) { saved.pastCompletion = nil }
        } message: { result in
            if let access, let day = saved.representedDay(result, access: access)
            { Text(PastDayCompletion.message(day: day, calendar: access.document.calendar)) }
        }
    }
}
