// -------------------------------------------------------------------------------------------------
// @file       MetadataSettings.swift
// @brief      Keyword and metadata management in Account
// @details    Builds the keyword catalog and lets the user choose an item to edit
//
// -------------------------------------------------------------------------------------------------

import SwiftUI

///
/// Keyword catalog
///
/// @section    Purpose
///     Collect searchable keywords and their usage across items
///
struct KeywordCatalog {
    ///
    /// Usage for KeywordCatalog
    ///
    /// @section    Purpose
    ///     Associate a keyword with its occurrences
    ///
    struct Usage: Identifiable {
        let name: String
        var count: Int
        var latest: Date?

        ///
        /// @fcn        KeywordCatalog.Usage.id
        /// @brief      Identify Usage values
        /// @details    Returns `CardMetadata.key(name)`
        ///
        /// @return     (String) id
        ///
        var id: String { CardMetadata.key(name) }
    }
    private(set) var words: [String: Usage] = [:]

    ///
    /// @fcn        KeywordCatalog.init(lists:)
    /// @brief      Initialize KeywordCatalog
    /// @details    Uses `list.isArchived`, `card.isSectionDivider` and `Self.additions`
    ///
    /// @param[in]  lists  Lists ([KanbanList])
    ///
    /// @return     (KeywordCatalog) Initialized instance
    ///
    init(lists: [KanbanList]) {
        for list in lists where !list.isArchived {
            for card in list.cards where !card.isSectionDivider {
                guard let saved = card.metadata, !saved.keywords.isEmpty else { continue }
                let added = Self.additions(card)
                for word in saved.keywords {
                    let key = CardMetadata.key(word)
                    var usage = words[key] ?? Usage(name: word, count: 0)
                    usage.count += 1
                    if let date = added[key] ?? card.createdAt, date > (usage.latest ?? .distantPast) {
                        usage.latest = date
                    }
                    words[key] = usage
                }
            }
        }
    }


    ///
    /// @fcn        KeywordCatalog.additions(_:)
    /// @brief      Only a new assignment counts. Editing the title should not promote an old
    ///             keyword
    /// @details    Uses `value.keywords.map` and `card.revisions`
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     ([String: Date]) additions
    ///
    private static func additions(_ card: KanbanCard) -> [String: Date] {
        var dates: [String: Date] = [:]

        ///
        /// @fcn        KeywordCatalog.additions.words(_:)
        /// @brief      Resolve words for additions
        /// @details    Uses `value.keywords.map`
        ///
        /// @param[in]  data  Input bytes
        ///
        /// @return     (Set<String>) words
        ///
        func words(_ data: Data?) -> Set<String> {
            guard let data, let value = try? JSONDecoder().decode(CardMetadata.self, from: data) else { return [] }
            return Set(value.keywords.map(CardMetadata.key))
        }


        for record in card.revisions {
            for change in record.changes where change.field == "metadata" {
                for key in words(change.newValue).subtracting(words(change.previousValue)) {
                    dates[key] = record.timestamp
                }
            }
        }
        return dates
    }


    ///
    /// @fcn        KeywordCatalog.replace(_:with:in:)
    /// @brief      Replace matching keywords across the selected items
    /// @details    Requires `!card.isEditingLocked` before continuing
    ///
    /// @param[in]     word         Word (String)
    /// @param[in]     replacement  Replacement (String?)
    /// @param[in,out] lists        Lists (inout [KanbanList])
    ///
    /// @return     (Int) replace
    ///
    /// @throws     Reports `CardRevisionUndoError.unavailable`
    ///
    static func replace(_ word: String, with replacement: String?, in lists: inout [KanbanList]) throws -> Int {
        var count = 0
        let key = CardMetadata.key(word)
        for i in lists.indices where !lists[i].isArchived {
            for j in lists[i].cards.indices {
                var card = lists[i].cards[j]
                guard !card.isSectionDivider, var value = card.metadata,
                      value.keywords.contains(where: { CardMetadata.key($0) == key }) else { continue }
                guard !card.isEditingLocked else { throw CardRevisionUndoError.unavailable }
                value.keywords = CardMetadata.unique(value.keywords.compactMap {
                    CardMetadata.key($0) == key ? replacement : $0
                })
                card.metadata = value.nonempty
                lists[i].cards[j] = card.recordingEdits(from: lists[i].cards[j])
                count += 1
            }
        }
        return count
    }
}

extension PlanningCalendarAccess {
    ///
    /// @fcn        PlanningCalendarAccess.saveItemMetadata(_:for:approved:)
    /// @brief      Resolve the live owner at Save. Never write the picker's entire snapshot back
    /// @details    Uses `owner.lists.firstIndex`, `CompletedItemEditingPolicy.requiresConfirmation`
    ///             and `card.recordingEdits`
    ///
    /// @param[in]  value     Input value
    /// @param[in]  target    Target (PlanningSearchResult)
    /// @param[in]  approved  Approved (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func saveItemMetadata(_ value: CardMetadata?, for target: PlanningSearchResult,
                          approved: Bool = false) -> Bool {
        ///
        /// @fcn        PlanningCalendarAccess.saveItemMetadata.updating(_:)
        /// @brief      Resolve updating for saveItemMetadata
        /// @details    Uses `owner.lists.firstIndex`,
        ///             `CompletedItemEditingPolicy.requiresConfirmation` and `card.recordingEdits`
        ///
        /// @param[in]  owner  Owner (PersonalCollection)
        ///
        /// @return     (PersonalCollection?) updating when available
        ///
        func updating(_ owner: PersonalCollection) -> PersonalCollection? {
            guard owner.id == target.collectionID, owner.isActive,
                  let list = owner.lists.firstIndex(where: { $0.id == target.listID && !$0.isArchived }),
                  let index = owner.lists[list].cards.firstIndex(where: { $0.id == target.card.id }),
                  owner.lists[list].cards[index] == target.card,
                  !target.card.isEditingLocked, !target.card.isSectionDivider,
                  !CompletedItemEditingPolicy.requiresConfirmation(completed: target.card.isTitleChecked, approved: approved, locked: false),
                  value?.valid != false else { return nil }
            var updated = owner
            var card = target.card
            card.metadata = value
            updated.lists[list].cards[index] = card.recordingEdits(from: target.card)
            return updated
        }


        if let key = target.weekKey {
            guard var week = resolveWeek?(target.collectionID), week.startKey == key,
                  let updated = updating(week.collection) else { return false }
            week.collection = updated
            return saveWeek(week)
        }
        guard let owner = resolveStepLibrary?(target.collectionID), let updated = updating(owner) else { return false }
        return saveLibrary(updated)
    }
}

///
/// Metadata item picker
///
/// @section    Purpose
///     Choose a Card or Note for editing supplemental information
///
private struct MetadataItemPicker: View {
    let scope: MetadataEditor.Scope
    @Environment(\.planningCalendarAccess) private var access
    @State private var query = ""
    @State private var selection: PlanningSearchResult?
    @State private var pending: PlanningSearchResult?

    ///
    /// @fcn        MetadataItemPicker.items
    /// @brief      Resolve items for MetadataItemPicker
    /// @details    Requires `!term.isEmpty` before continuing
    ///
    /// @return     ([PlanningSearchResult]) items
    ///
    private var items: [PlanningSearchResult] {
        let items = access?.searchableItems ?? []
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return items }
        return items.filter { item in
            [item.card.word, item.listTitle, item.collectionTitle, item.card.subtitle,
             PlanRichText.plain(item.card.descriptionOverride ?? "")].contains { $0.localizedStandardContains(term) }
                || item.card.searchContext.contains { $0.localizedStandardContains(term) }
        }
    }

    ///
    /// @fcn        MetadataItemPicker.body
    /// @brief      Build the metadata item picker interface
    /// @details    Includes “Choose an item from an active list in Week or Plans.”, “Locked” and
    ///             “Choose a Card or Note” in the rendered content
    ///
    /// @return     (some View) metadata item picker content
    ///
    var body: some View {
        List {
            let matches = items
            if matches.isEmpty {
                ContentUnavailableView("No Cards or Notes found", systemImage: "magnifyingglass",
                    description: Text("Choose an item from an active list in Week or Plans."))
            }
            ForEach(matches) { item in
                Button {
                    if item.card.isTitleChecked && !item.card.isEditingLocked { pending = item }
                    else { selection = item }
                } label: {
                    HStack {
                        Image(systemName: item.card.presentation == .note ? "note.text" : "rectangle")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(item.card.presentation == .note ? "Note" : "Card")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.card.word.isEmpty ? "Untitled" : item.card.word).lineLimit(2)
                            Text("\(item.listTitle) · \(item.collectionTitle)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if item.card.isEditingLocked { Image(systemName: "lock").accessibilityLabel("Locked") }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .navigationTitle("Choose a Card or Note").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find a Card, Note or list")
        .alert("Edit this completed item?", isPresented: Binding(get: { pending != nil },
            set: { if !$0 { pending = nil } }), presenting: pending) { item in
            Button(scope == .keywords ? "Edit keywords" : "Edit metadata") { selection = item }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $selection) { item in
            NavigationStack {
                MetadataEditor(existing: item.card.metadata, editable: !item.card.isEditingLocked,
                               itemTitle: item.card.word.isEmpty ? "Untitled" : item.card.word, scope: scope) { value in
                    access?.saveItemMetadata(value, for: item, approved: item.card.isTitleChecked) == true
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(item.card.isEditingLocked ? "Done" : "Cancel") { selection = nil }
                    }
                }
            }
        }
    }
}

///
/// Item editing section
///
/// @section    Purpose
///     Provide access to editing an item's keywords or custom fields
///
private struct ItemEditingSection: View {
    let scope: MetadataEditor.Scope
    @Environment(\.planningCalendarAccess) private var access

    ///
    /// @fcn        ItemEditingSection.body
    /// @brief      Build the item editing section interface
    /// @details    Includes “Choose a Card or Note from Week or Plans.” in the rendered content
    ///
    /// @return     (some View) item editing section content
    ///
    var body: some View {
        Section {
            NavigationLink {
                MetadataItemPicker(scope: scope)
            } label: {
                Label(scope == .keywords ? "Add or edit keywords" : "Add or edit custom fields",
                      systemImage: "square.and.pencil")
            }
            .disabled(access == nil)
        } footer: {
            Text("Choose a Card or Note from Week or Plans.")
        }
    }
}

///
/// Metadata settings
///
/// @section    Purpose
///     Configure metadata capture and open existing fields for editing
///
struct MetadataSettings: View {
    @AppStorage(CreationPrecision.key) private var precision = CreationPrecision.off
    @AppStorage(CreationPrecision.editor) private var enabled = false

    ///
    /// @fcn        MetadataSettings.body
    /// @brief      Build the metadata settings interface
    /// @details    Includes “Show Keywords & Metadata in New”, “Creation location” and “Metadata”
    ///             in the rendered content
    ///
    /// @return     (some View) metadata settings content
    ///
    var body: some View {
        List {
            ItemEditingSection(scope: .metadata)
            Section {
                Toggle("Show Keywords & Metadata in New", isOn: $enabled)
                Picker("Creation location", selection: $precision) {
                    ForEach(CreationPrecision.allCases, id: \.self) { Text($0.rawValue) }
                }
            } footer: {
                Text("On this device, New can request your location once when you open the editor. If available before saving, the place is searchable and included in exports. Approximate rounds coordinates to two decimals. Turning this off leaves earlier places intact.")
            }
        }
        .navigationTitle("Metadata").navigationBarTitleDisplayMode(.inline)
    }
}

///
/// Keyword settings
///
/// @section    Purpose
///     Find and manage keywords across active items
///
struct KeywordSettings: View {
    @Environment(\.planningCalendarAccess) private var access
    @State private var term = ""
    @State private var sort = "Most used"
    @State private var query = ""
    @State private var showing = false
    @State private var selected: KeywordCatalog.Usage?
    @State private var replacement = ""
    @State private var failed = false
    @State private var removing = false
    @State private var renaming = false

    @State private var catalog = KeywordCatalog(lists: [])

    ///
    /// @fcn        KeywordSettings.entries
    /// @brief      Resolve entries for KeywordSettings
    /// @details    Uses `catalog.words.values.filter`
    ///
    /// @return     ([KeywordCatalog.Usage]) entries
    ///
    private var entries: [KeywordCatalog.Usage] {
        catalog.words.values.filter {
            term.isEmpty || $0.name.localizedStandardContains(term)
        }.sorted {
            if sort == "Most used", $0.count != $1.count { return $0.count > $1.count }
            if sort == "Recently added", $0.latest != $1.latest { return ($0.latest ?? .distantPast) > ($1.latest ?? .distantPast) }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    ///
    /// @fcn        KeywordSettings.reload
    /// @brief      Refresh the keyword catalog
    /// @details    Uses `access.document.weeks.flatMap` and `access.library.filter`
    ///
    /// @return     (Void) No return value
    ///
    private func reload() {
        guard let access else { catalog = KeywordCatalog(lists: []); return }
        let lists = access.document.weeks.flatMap { $0.collection.lists } + access.library.filter(\.isActive).flatMap(\.lists)
        catalog = KeywordCatalog(lists: lists)
    }


    ///
    /// @fcn        KeywordSettings.change(_:)
    /// @brief      Apply the selected keyword edit
    /// @details    Sets `failed` before returning
    ///
    /// @param[in]  name  Name to use
    ///
    /// @return     (Void) No return value
    ///
    private func change(_ name: String?) {
        guard let selected else { return }
        failed = access?.changeKeyword?(selected.name, name, selected.count) != true
    }


    ///
    /// @fcn        KeywordSettings.body
    /// @brief      Build the keyword settings interface
    /// @details    Includes “Find a keyword”, “Order” and “Rename or merge” in the rendered content
    ///
    /// @return     (some View) keyword settings content
    ///
    var body: some View {
        List {
            ItemEditingSection(scope: .keywords)
            Section {
                TextField("Find a keyword", text: $term)
                Picker("Order", selection: $sort) {
                    ForEach(["Most used", "A–Z", "Recently added"], id: \.self) { Text($0) }
                }
                let matches = entries
                if matches.isEmpty {
                    Text(term.isEmpty ? "Choose a Card or Note above to add your first keyword." : "No matching keywords.")
                        .foregroundStyle(.secondary)
                }
                ForEach(matches) { item in
                    HStack {
                        Button {
                            query = MetadataQuery.token("keyword", item.name)
                            showing = true
                        } label: {
                            HStack { Text(item.name); Spacer(); Text("\(item.count)").foregroundStyle(.secondary) }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Menu {
                            Button("Rename or merge") {
                                selected = item
                                replacement = item.name
                                renaming = true
                            }
                            Button("Remove keyword", role: .destructive) { selected = item; removing = true }
                        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 36) }
                        .accessibilityLabel("Manage \(item.name)")
                    }
                }
            } header: { Text("Your keywords") } footer: {
                Text("Counts include active lists in Week and Plans. Renaming to an existing keyword merges them. Archived content stays unchanged.")
            }
            Section {
                Button("Find items without keywords") { query = "has:no-keywords"; showing = true }
            }
        }
        .onAppear { reload() }
        .onChange(of: showing) { _, open in if !open { reload() } }
        .onChange(of: access?.document) { _, _ in reload() }
        .onChange(of: access?.library) { _, _ in reload() }
        .navigationTitle("Keywords").navigationBarTitleDisplayMode(.inline)
        .modifier(PlanningSharedSearchPresentation(initialMetadataQuery: query, isPresented: $showing))
        .alert("Rename “\(selected?.name ?? "")”?", isPresented: $renaming) {
            TextField("Keyword", text: $replacement)
            Button("Cancel", role: .cancel) {}
            Button("Apply") { change(replacement.trimmingCharacters(in: .whitespacesAndNewlines)) }
                .disabled(CardMetadata.key(replacement).isEmpty || replacement.contains(",") || replacement.contains("\""))
        } message: { Text("Update \(selected?.count ?? 0) items, including completed items. A matching keyword will merge.") }
        .alert("Remove “\(selected?.name ?? "")”?", isPresented: $removing) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { change(nil) }
        } message: { Text("Remove this keyword from \(selected?.count ?? 0) items, including completed items. Your Cards and Notes will stay in place.") }
        .alert("Couldn’t update keywords", isPresented: $failed) {
            Button("OK") {}
        } message: { Text("Check for locked items or changes to the collection and try again.") }
    }
}

extension MetadataQuery {
    ///
    /// @fcn        MetadataQuery.token(_:_:)
    /// @brief      Resolve token for MetadataQuery
    /// @details    Uses `value.contains`
    ///
    /// @param[in]  key    Lookup key
    /// @param[in]  value  Input value
    ///
    /// @return     (String) token
    ///
    static func token(_ key: String, _ value: String) -> String {
        value.contains(where: \.isWhitespace) ? "\(key):\"\(value)\"" : "\(key):\(value)"
    }
}

///
/// Metadata search menu
///
/// @section    Purpose
///     Add a field-specific search term to the current query
///
struct MetadataSearchMenu: View {
    @Binding var query: String
    @Binding var scope: TodaySearchScope
    @State private var key = ""
    @State private var value = ""
    @State private var editing = false

    ///
    /// @fcn        MetadataSearchMenu.add(_:_:)
    /// @brief      Add a metadata search criterion
    /// @details    Uses `MetadataQuery.token`
    ///
    /// @param[in]  field  Field (String)
    /// @param[in]  text   Text to process
    ///
    /// @return     (Void) No return value
    ///
    private func add(_ field: String, _ text: String) {
        scope = .all
        query = [query, MetadataQuery.token(field, text)].filter { !$0.isEmpty }.joined(separator: " ")
    }


    ///
    /// @fcn        MetadataSearchMenu.body
    /// @brief      Build the metadata search menu interface
    /// @details    Includes “Filter by metadata”, “Cancel” and “Add” in the rendered content
    ///
    /// @return     (some View) metadata search menu content
    ///
    var body: some View {
        Menu {
            ForEach(["created", "updated"], id: \.self) { field in
                Menu(field == "created" ? "Created" : "Last edited") {
                    ForEach(["today", "yesterday", "this-week", "last-week", "this-month", "last-month"], id: \.self) { period in
                        Button(period.replacingOccurrences(of: "-", with: " ").capitalized) { add(field, period) }
                    }
                }
            }
            ForEach(["keyword", "author", "editor", "location", "captured", "origin", "field"], id: \.self) { field in
                Button(field == "captured" ? "Creation location" : field.capitalized) {
                    key = field
                    value = ""
                    editing = true
                }
            }
        } label: { Image(systemName: "line.3.horizontal.decrease.circle").padding(.horizontal, 8) }
        .accessibilityLabel("Filter by metadata")
        .alert("Add search filter", isPresented: $editing) {
            TextField(key.capitalized, text: $value)
            Button("Cancel", role: .cancel) {}
            Button("Add") { add(key, value.trimmingCharacters(in: .whitespacesAndNewlines)) }
                .disabled(CardMetadata.key(value).isEmpty || value.contains("\""))
        }
    }
}
