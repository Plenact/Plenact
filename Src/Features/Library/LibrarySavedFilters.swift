// -------------------------------------------------------------------------------------------------
// @file       LibrarySavedFilters.swift
// @brief      Stable label-based personal Library queries and checked local persistence
// @details    Resolves label membership and persists named filters for use in Library lists
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI

extension LabelLibrary
{
    ///
    /// @fcn        LabelLibrary.brewCategories
    /// @brief      Resolve brew categories for LabelLibrary
    /// @details    Preserves the standard category order and substitutes a matching user label by
    ///             identifier
    ///
    /// @return     ([KanbanLabel]) brew categories
    ///
    var brewCategories: [KanbanLabel]
    {
        Self.brewLabels.map { standard in labels.first { $0.id == standard.id } ?? standard }
    }

    ///
    /// @fcn        LabelLibrary.brewMatches(_:categoryID:saved:)
    /// @brief      Filter a single List by stable identity. Never substitute Library-wide search
    ///             results
    /// @details    Applies the saved filter when present. With no category selected, returns all
    ///             supplied Cards
    ///
    /// @param[in]  cards       Cards ([KanbanCard])
    /// @param[in]  categoryID  Category ID (String?)
    /// @param[in]  saved       Saved (LibrarySavedFilter?)
    ///
    /// @return     ([KanbanCard]) brew matches
    ///
    func brewMatches(_ cards: [KanbanCard], categoryID: String?, saved: LibrarySavedFilter?) -> [KanbanCard]
    {
        let membership = LabelMembership(includingBrew)
        if let saved
        {
            return cards.filter { saved.includes($0, availableLabelIDs: membership.ids, parents: membership.parents) }
        }
        guard let categoryID else { return cards }
        return cards.filter { !$0.isSectionDivider && membership.matches($0.labelIDs, labelID: categoryID) }
    }
}

///
/// Library saved filter
///
/// @section    Purpose
///     Store the label choices and matching rules of a reusable query
///
struct LibrarySavedFilter: Codable, Equatable, Identifiable
{
    ///
    /// Match for LibrarySavedFilter
    ///
    /// @section    Purpose
    ///     Select whether any or every selected label must match
    ///
    enum Match: String, Codable, CaseIterable, Identifiable
    { case any = "Any selected label", every = "Every selected label";
        ///
        /// @fcn        LibrarySavedFilter.Match.id
        /// @brief      Identify Match values
        /// @details    Returns `rawValue`
        ///
        /// @return     (String) id
        ///
        var id: String { rawValue } }

    ///
    /// Kind for LibrarySavedFilter
    ///
    /// @section    Purpose
    ///     Limit results to Cards, Notes or both
    ///
    enum Kind: String, Codable, CaseIterable, Identifiable
    { case both = "Cards & Notes", cards = "Cards", notes = "Notes";
        ///
        /// @fcn        LibrarySavedFilter.Kind.id
        /// @brief      Identify Kind values
        /// @details    Returns `rawValue`
        ///
        /// @return     (String) id
        ///
        var id: String { rawValue } }
    var id = UUID()
    var name = ""
    var labelIDs: [String] = []
    var match: Match = .any
    var kind: Kind = .both
    var createdAt = Date()
    var updatedAt = Date()

    ///
    /// @fcn        LibrarySavedFilter.includes(_:availableLabelIDs:parents:)
    /// @brief      Check the includes condition for LibrarySavedFilter
    /// @details    Uses `assigned.formUnion`, `assigned.compactMap` and
    ///             `availableLabelIDs.contains`
    ///
    /// @param[in]  card               Card to process
    /// @param[in]  availableLabelIDs  Available label I ds (Set<String>)
    /// @param[in]  parents            Parents ([String: String])
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func includes(_ card: KanbanCard, availableLabelIDs: Set<String>, parents: [String: String] = [:]) -> Bool
    {
        guard !card.isSectionDivider, !labelIDs.isEmpty,
              kind == .both || (kind == .notes ? card.presentation == .note : card.presentation != .note)
        else { return false }
        var assigned = Set(card.labelIDs).intersection(availableLabelIDs)
        assigned.formUnion(assigned.compactMap { parents[$0] }.filter { availableLabelIDs.contains($0) })
        let wanted = Set(labelIDs)
        return match == .any ? !assigned.isDisjoint(with: wanted) : wanted.isSubset(of: assigned)
    }


    ///
    /// @fcn        LibrarySavedFilter.results(in:availableLabelIDs:parents:query:)
    /// @brief      Resolve results for LibrarySavedFilter
    /// @details    Requires `seen.insert(result.id).inserted` before continuing
    ///
    /// @param[in]  owners             Owners ([PersonalCollection])
    /// @param[in]  availableLabelIDs  Available label I ds (Set<String>)
    /// @param[in]  parents            Parents ([String: String])
    /// @param[in]  query              Search text to match
    ///
    /// @return     ([PlanningSearchResult]) results
    ///
    func results(in owners: [PersonalCollection], availableLabelIDs: Set<String>, parents: [String: String] = [:], query: String = "") -> [PlanningSearchResult]
    {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        return WorkspaceBrowseIndex.lists(in: owners).flatMap { destination in
            destination.list.cards.compactMap { card -> PlanningSearchResult? in
                guard includes(card, availableLabelIDs: availableLabelIDs, parents: parents),
                      search.isEmpty || card.word.localizedStandardContains(search)
                        || card.searchContext.contains(where: { $0.localizedStandardContains(search) })
                        || card.subtitle.localizedStandardContains(search)
                        || PlanRichText.plain(card.descriptionOverride ?? "").localizedStandardContains(search)
                        || destination.owner.title.localizedStandardContains(search)
                        || destination.list.title.localizedStandardContains(search) else { return nil }
                let result = PlanningSearchResult(weekKey: nil, collectionID: destination.owner.id,
                    collectionTitle: destination.owner.title, listID: destination.list.id,
                    listTitle: destination.list.title, card: card)
                guard seen.insert(result.id).inserted else { return nil }
                return result
            }
        }
    }
}

///
/// Library saved filter document
///
/// @section    Purpose
///     Keep saved queries together for validation and persistence
///
struct LibrarySavedFilterDocument: Codable, Equatable
{
    var version = 1
    var filters: [LibrarySavedFilter] = []

    ///
    /// @fcn        LibrarySavedFilterDocument.validate
    /// @brief      Check the saved filters for inconsistent entries
    /// @details    Uses `filters.map` and `filters.allSatisfy`
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `LibrarySavedFilterStore.Failure.invalid`
    ///
    func validate() throws
    {
        guard version == 1, Set(filters.map(\.id)).count == filters.count,
              Set(filters.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }).count == filters.count,
              filters.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  && !$0.labelIDs.isEmpty && Set($0.labelIDs).count == $0.labelIDs.count
                  && $0.labelIDs.allSatisfy { !$0.isEmpty } }) else { throw LibrarySavedFilterStore.Failure.invalid }
    }
}

///
/// Library saved filter store
///
/// @section    Purpose
///     Load and save the filter document with validation
///
enum LibrarySavedFilterStore
{
    static let key = "Plenact.LibrarySavedFilters.v1"

    ///
    /// Failure for LibrarySavedFilterStore
    ///
    /// @section    Purpose
    ///     Distinguish errors that prevent reading or committing a filter document
    ///
    enum Failure: LocalizedError
    {
        case invalid, conflict, write

        ///
        /// @fcn        LibrarySavedFilterStore.Failure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `invalid`, `conflict` and
        ///             `write`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String?
        {
            switch self
            {
            case .invalid: "Filters need a unique name and at least one label. Unsupported saved data is retained"
            case .conflict: "Your filters changed in another view. Close and reopen this editor before saving"
            case .write: "Your filter could not be saved. Please try again"
            }
        }
    }

    ///
    /// @fcn        LibrarySavedFilterStore.load(from:)
    /// @brief      Read the saved Library filters
    /// @details    Requires a value from `defaults.object(forKey: key)` before continuing
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (LibrarySavedFilterDocument) load
    ///
    /// @throws     Reports `Failure.invalid`
    ///
    static func load(from defaults: UserDefaults = .standard) throws -> LibrarySavedFilterDocument
    {
        guard let raw = defaults.object(forKey: key) else { return .init() }
        guard let data = raw as? Data else { throw Failure.invalid }
        let result = try JSONDecoder().decode(LibrarySavedFilterDocument.self, from: data)
        try result.validate(); return result
    }


    ///
    /// @fcn        LibrarySavedFilterStore.save(_:replacing:to:)
    /// @brief      Persist the Library filter document
    /// @details    Requires `try load(from: defaults) == previous` before continuing
    ///
    /// @param[in]  value     Input value
    /// @param[in]  previous  Previous (LibrarySavedFilterDocument)
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Reports `Failure.conflict` and `Failure.write`
    ///
    static func save(_ value: LibrarySavedFilterDocument, replacing previous: LibrarySavedFilterDocument,
                     to defaults: UserDefaults = .standard) throws
    {
        guard try load(from: defaults) == previous else { throw Failure.conflict }
        try value.validate()
        guard value != previous else { return }
        guard VerifiedPreferenceWrite.save(try JSONEncoder().encode(value), forKey: key, to: defaults)
        else { throw Failure.write }
    }
}

///
/// Library saved filter state
///
/// @section    Purpose
///     Keep displayed filters and selection in sync with saved changes
///
@MainActor
final class LibrarySavedFilterState: ObservableObject
{
    @Published var document = LibrarySavedFilterDocument()
    @Published var selectedID: UUID?
    @Published var error: String?
    @Published var showsManager = false
    @Published var openedItem: PlanningSearchResult?
    @Published var completionSuggestion: CompletionReflectionRequest?
    @Published var pastCompletion: PlanningSearchResult?
    var completionSource: PlanningSearchResult?

    ///
    /// @fcn        LibrarySavedFilterState.selected
    /// @brief      Resolve selected for LibrarySavedFilterState
    /// @details    Uses `document.filters.first`
    ///
    /// @return     (LibrarySavedFilter?) selected when available
    ///
    var selected: LibrarySavedFilter? { document.filters.first { $0.id == selectedID } }

    ///
    /// @fcn        LibrarySavedFilterState.reload
    /// @brief      Refresh the available saved filters
    /// @details    Uses `LibrarySavedFilterStore.load`
    ///
    /// @return     (Void) No return value
    ///
    func reload()
    {
        do
        {
            document = try LibrarySavedFilterStore.load(); error = nil
            if selected == nil { selectedID = nil }
        }
        catch { self.error = error.localizedDescription }
    }


    ///
    /// @fcn        LibrarySavedFilterState.commit(_:)
    /// @brief      Apply changes to the saved filters
    /// @details    Uses `LibrarySavedFilterStore.save`
    ///
    /// @param[in]  next  Next (LibrarySavedFilterDocument)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @discardableResult
    func commit(_ next: LibrarySavedFilterDocument) -> Bool
    {
        do
        {
            try LibrarySavedFilterStore.save(next, replacing: document)
            document = next; error = nil
            if selected == nil { selectedID = nil }
            return true
        }
        catch { self.error = error.localizedDescription; return false }
    }
}


///
/// Merge a row's intent into its exact live owner without altering another Card with a reused ID
///
/// @section    Purpose
///     Apply completion changes to the original item from a filtered result
///
struct LibrarySavedFilterCompletion
{
    ///
    /// @fcn        LibrarySavedFilterCompletion.updatedOwner(for:in:completed:)
    /// @brief      Resolve updated owner for LibrarySavedFilterCompletion
    /// @details    Uses `owner.lists.firstIndex`
    ///
    /// @param[in]  result     Result (PlanningSearchResult)
    /// @param[in]  owner      Owner (PersonalCollection)
    /// @param[in]  completed  Completed (Bool)
    ///
    /// @return     (PersonalCollection?) updated owner when available
    ///
    static func updatedOwner(for result: PlanningSearchResult, in owner: PersonalCollection,
                             completed: Bool) -> PersonalCollection?
    {
        guard owner.id == result.collectionID, owner.isActive,
              let list = owner.lists.firstIndex(where: { $0.id == result.listID && !$0.isArchived }),
              let card = owner.lists[list].cards.firstIndex(where: {
                  $0.id == result.card.id && $0.createdAt == result.card.createdAt
              }), !owner.lists[list].cards[card].isEditingLocked,
              !owner.lists[list].cards[card].isSectionDivider,
              owner.lists[list].cards[card].presentation != .note else { return nil }
        var next = owner
        if next.lists[list].cards[card].isTitleChecked != completed
        { next.lists[list].cards[card].isTitleChecked = completed }
        return next
    }
}

extension LibrarySavedFilterState
{
    ///
    /// @fcn        LibrarySavedFilterState.liveOwner(_:access:)
    /// @brief      Resolve live owner for LibrarySavedFilterState
    /// @details    Uses `access.document.weeks.contains`, `access.resolveWeek` and
    ///             `access.document.weeks.first`
    ///
    /// @param[in]  id      Identifier of the target
    /// @param[in]  access  Access (PlanningCalendarAccess)
    ///
    /// @return     (PersonalCollection?) live owner when available
    ///
    private func liveOwner(_ id: UUID, access: PlanningCalendarAccess) -> PersonalCollection?
    {
        if access.document.weeks.contains(where: { $0.id == id })
        {
            if let resolve = access.resolveWeek { return resolve(id)?.collection }
            return access.document.weeks.first(where: { $0.id == id })?.collection
        }
        if let resolve = access.resolveStepLibrary { return resolve(id) }
        return access.library.first { $0.id == id && $0.isActive }
    }


    ///
    /// @fcn        LibrarySavedFilterState.saveOwner(_:access:)
    /// @brief      Save owner for LibrarySavedFilterState
    /// @details    Uses `access.document.weeks.first`, `access.saveWeek` and `access.saveLibrary`
    ///
    /// @param[in]  owner   Owner (PersonalCollection)
    /// @param[in]  access  Access (PlanningCalendarAccess)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func saveOwner(_ owner: PersonalCollection, access: PlanningCalendarAccess) -> Bool
    {
        if let snapshot = access.document.weeks.first(where: { $0.id == owner.id })
        {
            guard var week = access.resolveWeek?(owner.id) ?? (access.resolveWeek == nil ? snapshot : nil) else { return false }
            week.collection = owner; return access.saveWeek(week)
        }
        return access.saveLibrary(owner)
    }


    ///
    /// @fcn        LibrarySavedFilterState.representedDay(_:access:)
    /// @brief      Resolve represented day for LibrarySavedFilterState
    /// @details    Uses `access.document.weeks.first`, `week.dayListIDs.first` and
    ///             `PlanningDate.date`
    ///
    /// @param[in]  result  Result (PlanningSearchResult)
    /// @param[in]  access  Access (PlanningCalendarAccess)
    ///
    /// @return     (Date?) represented day when available
    ///
    func representedDay(_ result: PlanningSearchResult, access: PlanningCalendarAccess) -> Date?
    {
        guard let week = access.resolveWeek?(result.collectionID)
            ?? access.document.weeks.first(where: { $0.id == result.collectionID }),
              let key = week.dayListIDs.first(where: { $0.value == result.listID })?.key else { return nil }
        return PlanningDate.date(key, calendar: access.document.calendar)
    }


    ///
    /// @fcn        LibrarySavedFilterState.setOutcome(_:note:for:access:)
    /// @brief      Set outcome for LibrarySavedFilterState
    /// @details    Uses `owner.lists.firstIndex` and `DatabaseActivity.shared.report`
    ///
    /// @param[in]  outcome  Outcome (CardOutcome)
    /// @param[in]  note     Note (String?)
    /// @param[in]  result   Result (PlanningSearchResult)
    /// @param[in]  access   Access (PlanningCalendarAccess?)
    ///
    /// @return     (Void) No return value
    ///
    func setOutcome(_ outcome: CardOutcome, note: String?, for result: PlanningSearchResult,
                    access: PlanningCalendarAccess?)
    {
        guard let access, var owner = liveOwner(result.collectionID, access: access),
              let list = owner.lists.firstIndex(where: { $0.id == result.listID && !$0.isArchived }),
              let index = owner.lists[list].cards.firstIndex(of: result.card) else { return }
        owner.lists[list].cards[index].setOutcome(outcome, note: note)
        if !saveOwner(owner, access: access) { DatabaseActivity.shared.report("Could not save the outcome") }
    }


    ///
    /// @fcn        LibrarySavedFilterState.toggleCompletion(_:access:confirmsPastDay:)
    /// @brief      Toggle completion for LibrarySavedFilterState
    /// @details    Uses `owner.lists.first`, `PastDayCompletion.needsConfirmation` and
    ///             `LibrarySavedFilterCompletion.updatedOwner`
    ///
    /// @param[in]  result           Result (PlanningSearchResult)
    /// @param[in]  access           Access (PlanningCalendarAccess?)
    /// @param[in]  confirmsPastDay  Confirms past day (Bool)
    ///
    /// @return     (Void) No return value
    ///
    func toggleCompletion(_ result: PlanningSearchResult, access: PlanningCalendarAccess?, confirmsPastDay: Bool = false)
    {
        guard let access, let owner = liveOwner(result.collectionID, access: access),
              let before = owner.lists.first(where: { $0.id == result.listID })?.cards.first(where: {
                  $0.id == result.card.id && $0.createdAt == result.card.createdAt
              }), !before.isEditingLocked, before.presentation != .note, !before.isSectionDivider else { return }
        let desired = !result.card.isTitleChecked
        guard before.isTitleChecked != desired, before.isInactive == result.card.isInactive,
              before.missedNote == result.card.missedNote, before.outcome == result.card.outcome,
              desired || before.currentCompletion?.id == result.card.currentCompletion?.id else { return }
        if !confirmsPastDay, PastDayCompletion.needsConfirmation(day: representedDay(result, access: access),
            completed: before.isTitleChecked, now: .now, calendar: access.document.calendar)
        { pastCompletion = result; return }
        guard let updated = LibrarySavedFilterCompletion.updatedOwner(for: result, in: owner, completed: desired),
              saveOwner(updated, access: access),
              let after = updated.lists.first(where: { $0.id == result.listID })?.cards.first(where: { $0.id == result.card.id }) else
        { DatabaseActivity.shared.report("Could not update completion. Your saved item has been retained"); return }
        completionSource = result
        completionSuggestion = CompletionReflectionRequest(before: before, after: after, listID: result.listID)
    }


    ///
    /// @fcn        LibrarySavedFilterState.undoShelfCompletion(_:access:)
    /// @brief      The shelf hides completed Cards, so offer the reverse action on its live
    ///             invitation
    /// @details    Sets `source`, `card` and `completed` before returning
    ///
    /// @param[in]  request  Request (CompletionReflectionRequest)
    /// @param[in]  access   Access (PlanningCalendarAccess?)
    ///
    /// @return     (Void) No return value
    ///
    func undoShelfCompletion(_ request: CompletionReflectionRequest, access: PlanningCalendarAccess?)
    {
        guard let source = completionSource, completionSuggestion == request,
              let card = reflectionCard(request, access: access), card.currentCompletion?.id == request.id else { return }
        let completed = PlanningSearchResult(weekKey: source.weekKey, collectionID: source.collectionID,
            collectionTitle: source.collectionTitle, listID: source.listID, listTitle: source.listTitle, card: card)
        toggleCompletion(completed, access: access)
    }


    ///
    /// @fcn        LibrarySavedFilterState.reflectionCard(_:access:)
    /// @brief      Resolve reflection card for LibrarySavedFilterState
    /// @details    Uses `request.card`
    ///
    /// @param[in]  request  Request (CompletionReflectionRequest)
    /// @param[in]  access   Access (PlanningCalendarAccess?)
    ///
    /// @return     (KanbanCard?) reflection card when available
    ///
    func reflectionCard(_ request: CompletionReflectionRequest, access: PlanningCalendarAccess?) -> KanbanCard?
    {
        guard let access, let source = completionSource, source.listID == request.listID,
              source.card.id == request.cardID, let owner = liveOwner(source.collectionID, access: access),
              let card = request.card(in: owner.lists), card.createdAt == source.card.createdAt else { return nil }
        return card
    }


    ///
    /// @fcn        LibrarySavedFilterState.deleteEarlierCompletion(_:event:access:)
    /// @brief      Delete earlier completion
    /// @details    Uses `request.deleteEarlier`
    ///
    /// @param[in]  request  Request (CompletionReflectionRequest)
    /// @param[in]  event    Event (ItemCompletionEvent)
    /// @param[in]  access   Access (PlanningCalendarAccess?)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func deleteEarlierCompletion(_ request: CompletionReflectionRequest, event: ItemCompletionEvent,
                                 access: PlanningCalendarAccess?) -> Bool
    {
        guard let access, let source = completionSource,
              reflectionCard(request, access: access)?.isEditingLocked == false,
              var owner = liveOwner(source.collectionID, access: access),
              request.deleteEarlier(in: &owner.lists, event: event) else { return false }
        return saveOwner(owner, access: access)
    }


    ///
    /// @fcn        LibrarySavedFilterState.saveReflection(_:eventID:rating:text:access:)
    /// @brief      Save reflection for LibrarySavedFilterState
    /// @details    Uses `request.save`
    ///
    /// @param[in]  request  Request (CompletionReflectionRequest)
    /// @param[in]  eventID  Event ID (UUID?)
    /// @param[in]  rating   Rating (Int?)
    /// @param[in]  text     Text to process
    /// @param[in]  access   Access (PlanningCalendarAccess?)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func saveReflection(_ request: CompletionReflectionRequest, eventID: UUID?, rating: Int?, text: String,
                        access: PlanningCalendarAccess?) -> Bool
    {
        guard let access, let source = completionSource,
              reflectionCard(request, access: access)?.isEditingLocked == false,
              var owner = liveOwner(source.collectionID, access: access),
              request.save(in: &owner.lists, eventID: eventID, rating: rating, text: text) else { return false }
        return saveOwner(owner, access: access)
    }
}

///
/// Resolve a filtered result into the existing checked deletion and Undo workflow
///
/// @section    Purpose
///     Remove a matched item through its owning collection
///
struct LibrarySavedFilterDeletion
{
    ///
    /// @fcn        LibrarySavedFilterDeletion.item(_:in:)
    /// @brief      Resolve item for LibrarySavedFilterDeletion
    /// @details    Uses `owner.lists.first` and `list.cards.first`
    ///
    /// @param[in]  result  Result (PlanningSearchResult)
    /// @param[in]  owner   Owner (PersonalCollection)
    ///
    /// @return     (LibraryPlateItem?) item when available
    ///
    static func item(_ result: PlanningSearchResult, in owner: PersonalCollection) -> LibraryPlateItem?
    {
        guard owner.id == result.collectionID, owner.isActive,
              let list = owner.lists.first(where: { $0.id == result.listID && !$0.isArchived }),
              let card = list.cards.first(where: { $0.id == result.card.id && $0.createdAt == result.card.createdAt }),
              !card.isEditingLocked, !card.isSectionDivider else { return nil }
        return LibraryPlateItem(collection: owner, list: list, card: card, reason: "", rank: 0, date: .now)
    }
}


///
/// Create from the latest catalog without replacing concurrent edits or duplicating label
/// identities.
///
/// @section    Purpose
///     Create a label while configuring a filter
///
enum LibraryFilterLabelCreation
{
    ///
    /// Failure for LibraryFilterLabelCreation
    ///
    /// @section    Purpose
    ///     Describe failures when adding a label during filter editing
    ///
    enum Failure: LocalizedError
    {
        case emptyName, missingCategory

        ///
        /// @fcn        LibraryFilterLabelCreation.Failure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `emptyName` and
        ///             `missingCategory`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String?
        {
            switch self
            {
            case .emptyName: "Enter a name for the label"
            case .missingCategory: "That category is no longer available. Choose another category"
            }
        }
    }

    ///
    /// @fcn        LibraryFilterLabelCreation.create(name:color:categoryID:parentID:in:)
    /// @brief      Create a label for use in a Library filter
    /// @details    Requires `!name.isEmpty` before continuing
    ///
    /// @param[in]     name        Name to use
    /// @param[in]     color       Color to apply
    /// @param[in]     categoryID  Category ID (String?)
    /// @param[in]     parentID    Parent ID (String?)
    /// @param[in,out] catalog     Catalog (inout LabelLibrary)
    ///
    /// @return     (KanbanLabel) create
    ///
    /// @throws     Reports `Failure.emptyName` and `Failure.missingCategory`
    ///
    static func create(name: String, color: KanbanLabelColor, categoryID: String?, parentID: String? = nil,
                       in catalog: inout LabelLibrary) throws -> KanbanLabel
    {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Failure.emptyName }
        if let parentID { return try catalog.sublabel(named: name, under: parentID, color: color) }
        if let existing = catalog.labels.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
        { return existing }
        let category: String
        if let categoryID
        {
            guard catalog.categories.contains(where: { $0.id == categoryID }) else { throw Failure.missingCategory }
            category = categoryID
        }
        else if let first = catalog.categories.first { category = first.id }
        else
        {
            category = UUID().uuidString
            catalog.categories.append(KanbanLabelCategory(id: category, name: "Custom"))
        }
        let label = KanbanLabel(id: UUID().uuidString, name: name, categoryID: category, color: color)
        catalog.labels.append(label)
        return label
    }
}
