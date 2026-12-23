// --------------------------------------------------------------------------------------------------
// @file LibrarySavedFilters.swift
// @brief Stable label-based personal Library queries and checked local persistence
// --------------------------------------------------------------------------------------------------
import Foundation
import SwiftUI

extension LabelLibrary
{
    var brewCategories: [KanbanLabel]
    {
        Self.brewLabels.map { standard in labels.first { $0.id == standard.id } ?? standard }
    }

    /// Filter a single List by stable identity. Never substitute Library-wide search results.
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

struct LibrarySavedFilter: Codable, Equatable, Identifiable
{
    enum Match: String, Codable, CaseIterable, Identifiable
    { case any = "Any selected label", every = "Every selected label"; var id: String { rawValue } }
    enum Kind: String, Codable, CaseIterable, Identifiable
    { case both = "Cards & Notes", cards = "Cards", notes = "Notes"; var id: String { rawValue } }
    var id = UUID()
    var name = ""
    var labelIDs: [String] = []
    var match: Match = .any
    var kind: Kind = .both
    var createdAt = Date()
    var updatedAt = Date()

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

struct LibrarySavedFilterDocument: Codable, Equatable
{
    var version = 1
    var filters: [LibrarySavedFilter] = []
    func validate() throws
    {
        guard version == 1, Set(filters.map(\.id)).count == filters.count,
              Set(filters.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }).count == filters.count,
              filters.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  && !$0.labelIDs.isEmpty && Set($0.labelIDs).count == $0.labelIDs.count
                  && $0.labelIDs.allSatisfy { !$0.isEmpty } }) else { throw LibrarySavedFilterStore.Failure.invalid }
    }
}

enum LibrarySavedFilterStore
{
    static let key = "Plenact.LibrarySavedFilters.v1"
    enum Failure: LocalizedError
    {
        case invalid, conflict, write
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
    static func load(from defaults: UserDefaults = .standard) throws -> LibrarySavedFilterDocument
    {
        guard let raw = defaults.object(forKey: key) else { return .init() }
        guard let data = raw as? Data else { throw Failure.invalid }
        let result = try JSONDecoder().decode(LibrarySavedFilterDocument.self, from: data)
        try result.validate(); return result
    }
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
    var selected: LibrarySavedFilter? { document.filters.first { $0.id == selectedID } }
    func reload()
    {
        do
        {
            document = try LibrarySavedFilterStore.load(); error = nil
            if selected == nil { selectedID = nil }
        }
        catch { self.error = error.localizedDescription }
    }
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

/// Merge a row's intent into its exact live owner without altering another Card with a reused ID
struct LibrarySavedFilterCompletion
{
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
    private func saveOwner(_ owner: PersonalCollection, access: PlanningCalendarAccess) -> Bool
    {
        if let snapshot = access.document.weeks.first(where: { $0.id == owner.id })
        {
            guard var week = access.resolveWeek?(owner.id) ?? (access.resolveWeek == nil ? snapshot : nil) else { return false }
            week.collection = owner; return access.saveWeek(week)
        }
        return access.saveLibrary(owner)
    }
    func representedDay(_ result: PlanningSearchResult, access: PlanningCalendarAccess) -> Date?
    {
        guard let week = access.resolveWeek?(result.collectionID)
            ?? access.document.weeks.first(where: { $0.id == result.collectionID }),
              let key = week.dayListIDs.first(where: { $0.value == result.listID })?.key else { return nil }
        return PlanningDate.date(key, calendar: access.document.calendar)
    }
    func setOutcome(_ outcome: CardOutcome, note: String?, for result: PlanningSearchResult,
                    access: PlanningCalendarAccess?)
    {
        guard let access, var owner = liveOwner(result.collectionID, access: access),
              let list = owner.lists.firstIndex(where: { $0.id == result.listID && !$0.isArchived }),
              let index = owner.lists[list].cards.firstIndex(of: result.card) else { return }
        owner.lists[list].cards[index].setOutcome(outcome, note: note)
        if !saveOwner(owner, access: access) { DatabaseActivity.shared.report("Could not save the outcome") }
    }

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
    /// The shelf hides completed Cards, so offer the reverse action on its live invitation.
    func undoShelfCompletion(_ request: CompletionReflectionRequest, access: PlanningCalendarAccess?)
    {
        guard let source = completionSource, completionSuggestion == request,
              let card = reflectionCard(request, access: access), card.currentCompletion?.id == request.id else { return }
        let completed = PlanningSearchResult(weekKey: source.weekKey, collectionID: source.collectionID,
            collectionTitle: source.collectionTitle, listID: source.listID, listTitle: source.listTitle, card: card)
        toggleCompletion(completed, access: access)
    }

    func reflectionCard(_ request: CompletionReflectionRequest, access: PlanningCalendarAccess?) -> KanbanCard?
    {
        guard let access, let source = completionSource, source.listID == request.listID,
              source.card.id == request.cardID, let owner = liveOwner(source.collectionID, access: access),
              let card = request.card(in: owner.lists), card.createdAt == source.card.createdAt else { return nil }
        return card
    }
    func deleteEarlierCompletion(_ request: CompletionReflectionRequest, event: ItemCompletionEvent,
                                 access: PlanningCalendarAccess?) -> Bool
    {
        guard let access, let source = completionSource,
              reflectionCard(request, access: access)?.isEditingLocked == false,
              var owner = liveOwner(source.collectionID, access: access),
              request.deleteEarlier(in: &owner.lists, event: event) else { return false }
        return saveOwner(owner, access: access)
    }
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

/// Resolve a filtered result into the existing checked deletion and Undo workflow
struct LibrarySavedFilterDeletion
{
    static func item(_ result: PlanningSearchResult, in owner: PersonalCollection) -> LibraryPlateItem?
    {
        guard owner.id == result.collectionID, owner.isActive,
              let list = owner.lists.first(where: { $0.id == result.listID && !$0.isArchived }),
              let card = list.cards.first(where: { $0.id == result.card.id && $0.createdAt == result.card.createdAt }),
              !card.isEditingLocked, !card.isSectionDivider else { return nil }
        return LibraryPlateItem(collection: owner, list: list, card: card, reason: "", rank: 0, date: .now)
    }
}


/// Create from the latest catalog without replacing concurrent edits or duplicating label identities.
enum LibraryFilterLabelCreation
{
    enum Failure: LocalizedError
    {
        case emptyName, missingCategory
        var errorDescription: String?
        {
            switch self
            {
            case .emptyName: "Enter a name for the label"
            case .missingCategory: "That category is no longer available. Choose another category"
            }
        }
    }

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
