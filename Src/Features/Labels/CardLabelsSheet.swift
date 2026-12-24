// -------------------------------------------------------------------------------------------------
// @file       CardLabelsSheet.swift
// @brief      Draft label catalog browsing and Card assignment editing
// @details    Browses labels by category, edits the selected Card's label IDs, and creates catalog
//             entries in a local draft. Returns catalog and assignment changes together on Save;
//             cancellation leaves the owner's retained values unchanged
//
// -------------------------------------------------------------------------------------------------
import SwiftUI


///
/// Collapsing a parent changes only the visible rows, never the draft assignments.
///
/// @section    Purpose
///     Present selectable labels and their collapsible sublabels
///
struct CardLabelRows
{
    var categories: [String: [KanbanLabel]] = [:]
    var parents: Set<String> = []
    var hiddenSelections: [String: Int] = [:]

    ///
    /// @fcn        CardLabelRows.init(library:collapsed:selected:)
    /// @brief      Initialize CardLabelRows
    /// @details    Uses `library.groupedLabels`, `label.parentID` and `parents.insert`
    ///
    /// @param[in]  library    Library (LabelLibrary)
    /// @param[in]  collapsed  Collapsed (Set<String>)
    /// @param[in]  selected   Selected ([String])
    ///
    /// @return     (CardLabelRows) Initialized instance
    ///
    init(library: LabelLibrary, collapsed: Set<String>, selected: [String])
    {
        let selectedIDs = Set(selected)
        for label in library.groupedLabels {
            if let parent = label.parentID {
                parents.insert(parent)
                if collapsed.contains(parent) {
                    if selectedIDs.contains(label.id) { hiddenSelections[parent, default: 0] += 1 }
                    continue
                }
            }
            categories[label.categoryID, default: []].append(label)
        }
    }
}


///
/// Presents the persistent label library and current card label assignments
///
/// @section    Purpose
///     Let users browse labels by category, attach or detach them from a card, and add labels to
///     the shared library
///
/// @note       Cancel dismisses the sheet without applying draft catalog or assignment changes
///
struct CardLabelsSheet: View
{
    let onSave: (LabelLibrary, [String]) -> Void        /* Callback returning the edited catalog and assignments */

    @Environment(\.dismiss) private var dismiss                         /* Dismiss action for sheet */
    @State private var collapsedParents: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var addingUnder: KanbanLabel?
    @State private var library:          LabelLibrary                   /* Draft label library      */
    @State private var selectedLabelIDs: [String]                       /* Currently selected IDs   */
    @State private var labelNameDraft                  = ""             /* Draft name for new label */
    @State private var categorySelection               = ""             /* Currently selected cat   */
    @State private var newCategoryDraft                = ""             /* Draft name for new cat   */
    @State private var selectedColor: KanbanLabelColor = .yellow        /* Currently selected color */

    private let newCategoryID = "__new_category__"      /* Picker sentinel for creating a category */

    ///
    /// @fcn        CardLabelsSheet.trimmedLabelName
    /// @brief      Return the proposed label name without surrounding whitespace
    /// @details    Trims spaces and newline characters before label validation and creation
    ///
    /// @return     (String) normalized label-name draft
    ///
    private var trimmedLabelName: String                                /* Trimmed label name        */
    {                                                                   /* Normalized new-label name */
        labelNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        CardLabelsSheet.trimmedCategoryName
    /// @brief      Return the proposed category name without surrounding whitespace
    /// @details    Trims spaces and newline characters before category creation
    ///
    /// @return     (String) normalized category-name draft
    ///
    private var trimmedCategoryName: String                                     /* Trimmed category name        */
    {                                                                           /* Normalized new-category name */
        newCategoryDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    ///
    /// @fcn        CardLabelsSheet.canCreateLabel
    /// @brief      Determine whether the current label draft is valid to create
    /// @details    Requires a non-empty label name and either an existing category or a non-empty
    ///             new category name
    ///
    /// @return     (Bool) true when the current form can create a label
    ///
    private var canCreateLabel: Bool            /* Create Label availability        */
    {                                           /* Form validity for label creation */
        guard !trimmedLabelName.isEmpty else
        {
            return false
        }


        if categorySelection == newCategoryID
        {
            return !trimmedCategoryName.isEmpty
        }


        return library.categories.contains(where:
            {
                $0.id == categorySelection
            })
    }


    ///
    /// @fcn        CardLabelsSheet.init(library:selectedLabelIDs:onSave:)
    /// @brief      Initialize the card label editor
    /// @details    Creates local drafts from the shared catalog and this card's current label
    ///             assignments
    ///
    /// @param[in]  library           Shared category and label definitions
    /// @param[in]  selectedLabelIDs  Stable IDs currently assigned to the card
    /// @param[in]  onSave            Callback receiving the edited library and assignments
    ///
    /// @return     (CardLabelsSheet) configured label browser and assignment editor
    ///
    /// @pre        library contains the definitions available to this card
    /// @post       The sheet's draft state starts with the provided catalog and assignments
    ///
    init(library: LabelLibrary, selectedLabelIDs: [String], onSave: @escaping (LabelLibrary, [String]) -> Void)
    {
        self.onSave = onSave
        _library = State(initialValue: library)
        _selectedLabelIDs = State(initialValue: selectedLabelIDs)
        _categorySelection = State(initialValue: library.categories.first?.id ?? "__new_category__")
    }


    ///
    /// @fcn        CardLabelsSheet.toggleLabel(_:)
    /// @brief      Toggle one label's assignment to the current card
    /// @details    Adds the stable label ID when unselected or removes it when already selected
    ///
    /// @param[in]  labelID  Stable identifier of the label being toggled
    ///
    /// @return     (Void) updates the sheet's local selected-label draft
    ///
    /// @pre        labelID identifies a label displayed by the current catalog
    /// @post       The label's selected state is inverted in the local draft
    ///
    private func toggleLabel(_ labelID: String)
    {
        if selectedLabelIDs.contains(labelID)
        {
            selectedLabelIDs.removeAll
            {
                $0 == labelID
            }
        }
        else
        {
            selectedLabelIDs.append(labelID)
        }
    }


    ///
    /// @fcn        CardLabelsSheet.createLabel
    /// @brief      Create a reusable label and assign it to the current card
    /// @details    Validates the drafts, reuses a case-insensitive matching category or creates
    ///             one, then appends the label and selects its stable ID
    ///
    /// @return     (Void) updates the local catalog and card-assignment drafts
    ///
    /// @pre        canCreateLabel is true for the current form state
    /// @post       The new label appears in the catalog and is selected for this card
    ///
    /// @note       The shared catalog is committed only when Save invokes onSave
    ///
    private func createLabel()
    {
        guard canCreateLabel else
        {
            return
        }


        if let existing = library.labels.first(where: { $0.name.caseInsensitiveCompare(trimmedLabelName) == .orderedSame })
        {
            if let parent = existing.parentID { collapsedParents.remove(parent) }
            if !selectedLabelIDs.contains(existing.id) { selectedLabelIDs.append(existing.id) }
            labelNameDraft = ""
            return
        }
        let categoryID: String          /* Category assigned to the new label */

        if categorySelection == newCategoryID
        {
            let normalizedName = trimmedCategoryName.lowercased()       /* Case-insensitive category lookup key */

            if let existingCategory = library.categories.first(where:
                {
                    $0.name.lowercased() == normalizedName
                })
            {                                           /* Reuse the category matching the normalized name */
                categoryID = existingCategory.id
            }
            else
            {
                categoryID = UUID().uuidString

                library.categories.append(KanbanLabelCategory(id: categoryID, name: trimmedCategoryName))
            }
        }
        else
        {
            categoryID = categorySelection
        }


        let label = KanbanLabel(        /* New reusable label definition */
            id: UUID().uuidString,
            name: trimmedLabelName,
            categoryID: categoryID,
            color: selectedColor
        )

        library.labels.append(label)
        selectedLabelIDs.append(label.id)

        labelNameDraft = ""
        newCategoryDraft = ""
    }


    ///
    /// @fcn        CardLabelsSheet.labelRow(_:rows:)
    /// @brief      Present label row in CardLabelsSheet
    /// @details    Includes “Add sublabel to ” in the rendered content
    ///
    /// @param[in]  label  Label (KanbanLabel)
    /// @param[in]  rows   Rows (CardLabelRows)
    ///
    /// @return     (some View) label row view
    ///
    private func labelRow(_ label: KanbanLabel, rows: CardLabelRows) -> some View
    {
        let selected = selectedLabelIDs.contains(label.id)
        return HStack(spacing: 8) {
            Button { toggleLabel(label.id) } label: {
                HStack(spacing: 10) {
                    if label.parentID != nil {
                        Image(systemName: "arrow.turn.down.right").font(.caption).foregroundStyle(.secondary)
                    }
                    Circle().fill(label.color.color).frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(.secondary.opacity(0.35)))
                    Text(label.name).foregroundStyle(.primary)
                    Spacer()
                    if selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
                .frame(minHeight: 40).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label.name)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if label.parentID == nil {
                if rows.parents.contains(label.id) {
                    let collapsed = collapsedParents.contains(label.id)
                    let count = rows.hiddenSelections[label.id, default: 0]
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            if collapsed { collapsedParents.remove(label.id) }
                            else { collapsedParents.insert(label.id) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if count > 0 {
                                Text("\(count)").font(.caption.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(.tint)
                            }
                            Image(systemName: collapsed ? "chevron.forward" : "chevron.down")
                                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel((collapsed ? "Expand sublabels for " : "Collapse sublabels for ") + label.name)
                    .accessibilityValue(count > 0 ? "\(count) selected" : "")
                }
                Button { addingUnder = label } label: {
                    Image(systemName: "plus.circle").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Add sublabel to " + label.name)
            }
        }
    }


    ///
    /// @fcn        CardLabelsSheet.body
    /// @brief      Build the categorized label assignment interface
    /// @details    Lists labels by category, indicates current selections, and provides
    ///             label/category creation fields
    ///
    /// @return     (some View) card label editor with Save and Cancel actions
    ///
    /// @pre        The catalog and selected label IDs have been initialized
    /// @post       Save returns the edited catalog and assignments; Cancel discards them
    ///
    var body: some View         /* Card Labels layout                   */
    {                           /* Categorized label browser and editor */
        NavigationStack
        {
            let rows = CardLabelRows(library: library, collapsed: collapsedParents, selected: selectedLabelIDs)
            List
            {
                ForEach(library.categories)
                {
                    category in

                    Section(category.name)
                    {
                        let categoryLabels = rows.categories[category.id] ?? []
                        if categoryLabels.isEmpty { Text("No labels yet").foregroundStyle(.secondary) }
                        ForEach(categoryLabels) { label in labelRow(label, rows: rows) }
                    }
                }


                Section("Create label")
                {
                    TextField("Label name", text: $labelNameDraft)
                    .textInputAutocapitalization(.words)

                    Picker("Category", selection: $categorySelection)
                    {
                        ForEach(library.categories)
                        {
                            category in
                            Text(category.name).tag(category.id)
                        }


                        Text("New category...").tag(newCategoryID)
                    }


                    if categorySelection == newCategoryID
                    {
                        TextField("New category name", text: $newCategoryDraft)
                        .textInputAutocapitalization(.words)
                    }


                    LabelColorMenu(selection: $selectedColor)

                    Button(action: createLabel)
                    {
                        Label("Create and add label", systemImage: "plus")
                    }

                    .disabled(!canCreateLabel)
                    Text("Tap the plus beside a label to add a sublabel.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            .navigationTitle("Card labels")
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
                        onSave(library, selectedLabelIDs)
                        dismiss()
                    }
                }
            }
        }

        .sheet(item: $addingUnder) { parent in
            NewSublabelSheet(parent: parent) { name, color in
                let child = try library.sublabel(named: name, under: parent.id, color: color)
                collapsedParents.remove(parent.id)
                if !selectedLabelIDs.contains(child.id) { selectedLabelIDs.append(child.id) }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

///
/// New sublabel sheet
///
/// @section    Purpose
///     Add a child label under the selected parent
///
private struct NewSublabelSheet: View
{
    let parent: KanbanLabel
    let add: (String, KanbanLabelColor) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color: KanbanLabelColor
    @State private var errorMessage: String?

    ///
    /// @fcn        NewSublabelSheet.init(parent:add:)
    /// @brief      Initialize NewSublabelSheet
    /// @details    Sets `parent` and `add` during construction
    ///
    /// @param[in]  parent  Parent (KanbanLabel)
    /// @param[in]  add     Callback for add
    ///
    /// @return     (NewSublabelSheet) Initialized instance
    ///
    init(parent: KanbanLabel, add: @escaping (String, KanbanLabelColor) throws -> Void)
    {
        self.parent = parent
        self.add = add
        _color = State(initialValue: parent.color)
    }


    ///
    /// @fcn        NewSublabelSheet.body
    /// @brief      Build the new sublabel sheet interface
    /// @details    Includes “Sublabel name”, “Under ” and “New sublabel” in the rendered content
    ///
    /// @return     (some View) new sublabel sheet content
    ///
    var body: some View
    {
        NavigationStack {
            Form {
                Section {
                    TextField("Sublabel name", text: $name).textInputAutocapitalization(.words)
                    LabelColorMenu(selection: $color)
                    let leaf = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !leaf.isEmpty {
                        Label { Text(parent.name + "." + leaf) } icon: { Image(systemName: "tag.fill").foregroundStyle(color.color) }
                    }
                } header: { Text("Under " + parent.name) }
                footer: { Text("Filtering by \(parent.name) also finds its sublabels. Save your labels to keep this change.") }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("New sublabel").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        do { try add(name, color); dismiss() }
                        catch { errorMessage = error.localizedDescription }
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }.presentationDetents([.medium, .large])
    }
}

///
/// Shared by Card labels, sublabels and Library filter creation.
///
/// @section    Purpose
///     Choose the color associated with a label
///
struct LabelColorMenu: View
{
    @Binding var selection: KanbanLabelColor
    @State private var showsEditor = false

    ///
    /// @fcn        LabelColorMenu.body
    /// @brief      Build the label color menu interface
    /// @details    Includes “Custom color…” and “Color” in the rendered content
    ///
    /// @return     (some View) label color menu content
    ///
    var body: some View
    {
        Menu {
            Button("Custom color…", systemImage: "paintpalette") { showsEditor = true }
            Divider()
            ForEach(KanbanLabelColor.allCases) { preset in
                Button { selection = preset } label: {
                    Label(preset.title, systemImage: selection == preset ? "checkmark" : "tag.fill")
                        .foregroundStyle(preset.color)
                }
            }
        } label: {
            HStack {
                Text("Color").foregroundStyle(Color.primary)
                Spacer()
                Circle().fill(selection.color).frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(.secondary.opacity(0.4)))
                Text(selection.title)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .contentShape(Rectangle())
        }
        .sheet(isPresented: $showsEditor) {
            NavigationStack {
                PlenactColorEditor(title: "Label color", selection: Binding(
                    get: { selection.rgb },
                    set: { selection = KanbanLabelColor(custom: $0) }
                ))
            }
        }
    }
}
