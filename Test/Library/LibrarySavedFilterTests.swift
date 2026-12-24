// -------------------------------------------------------------------------------------------------
// @file       LibrarySavedFilterTests.swift
// @brief      Query membership, owner identity, checked definitions and native editor rendering
// @details    Exercises label matching, visible moves and ordering in filtered lists
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import XCTest
import SwiftUI

///
/// Library saved filter tests
///
/// @section    Purpose
///     Exercise library saved filter with `testBrewFiltersKeepListOrderAndMapVisibleMoves` and
///     `testAnyEveryAndKindsRespectStableLabels`
///
@MainActor
final class LibrarySavedFilterTests: XCTestCase
{
    ///
    /// @fcn        LibrarySavedFilterTests.filter
    /// @brief      Filter for LibrarySavedFilterTests
    /// @details    Sets `f`, `f.name` and `f.labelIDs` before returning
    ///
    /// @return     (LibrarySavedFilter) filter
    ///
    private func filter() -> LibrarySavedFilter
    { var f = LibrarySavedFilter(); f.name = "Plenact"; f.labelIDs = ["plenact"]; return f }


    ///
    /// @fcn        LibrarySavedFilterTests.card(_:labels:note:)
    /// @brief      Resolve card for LibrarySavedFilterTests
    /// @details    Uses `KanbanCard`
    ///
    /// @param[in]  id      Identifier of the target
    /// @param[in]  labels  Labels ([String])
    /// @param[in]  note    Note (Bool)
    ///
    /// @return     (KanbanCard) card
    ///
    private func card(_ id: Int = 1, labels: [String] = ["plenact"], note: Bool = false) -> KanbanCard
    { KanbanCard(id: id, word: "A useful idea", listTitle: "Ideas", labelIDs: labels, presentation: note ? .note : .card) }


    ///
    /// @fcn        LibrarySavedFilterTests.owner(_:)
    /// @brief      Resolve owner for LibrarySavedFilterTests
    /// @details    Sets `result` and `result.lists` before returning
    ///
    /// @param[in]  cards  Cards ([KanbanCard])
    ///
    /// @return     (PersonalCollection) owner
    ///
    private func owner(_ cards: [KanbanCard]) -> PersonalCollection
    {
        var result = PersonalCollection(title: "Development", kind: .board, icon: .project, color: .teal)
        result.lists = [KanbanList(id: 1, title: "Ideas", cards: cards)]
        return result
    }


    ///
    /// @fcn        LibrarySavedFilterTests.defaults
    /// @brief      Resolve defaults for LibrarySavedFilterTests
    /// @details    Uses `UserDefaults` and `UUID`
    ///
    /// @return     (UserDefaults) defaults
    ///
    private func defaults() -> UserDefaults { UserDefaults(suiteName: "Plenact.SavedFilterTests." + UUID().uuidString)! }


    ///
    /// @fcn        LibrarySavedFilterTests.testBrewFiltersKeepListOrderAndMapVisibleMoves
    /// @brief      Verify brew filters keep list order and map visible moves
    /// @details    Checks `labels.count`, `library.brewMatches` and `rows.map` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testBrewFiltersKeepListOrderAndMapVisibleMoves() throws
    {
        let library = LabelLibrary.starter
        let labels = library.brewCategories
        XCTAssertEqual(labels.count, 6)
        for label in labels
        {
            let items = [card(1, labels: []), card(2, labels: [label.id]),
                         card(3, labels: []), card(4, labels: [label.id], note: true)]
            XCTAssertEqual(library.brewMatches(items, categoryID: nil, saved: nil), items)
            let rows = library.brewMatches(items, categoryID: label.id, saved: nil)
            XCTAssertEqual(rows.map(\.id), [2, 4])
            let move = try XCTUnwrap(DaySections.visibleMove(items, sourceOffsets: IndexSet(integer: 1),
                destinationOffset: 0, visibleRows: rows))
            XCTAssertEqual(move.id, 4)
            XCTAssertEqual(move.index, 1)
            var rule = LibrarySavedFilter()
            rule.labelIDs = [label.id]
            rule.kind = .notes
            XCTAssertEqual(library.brewMatches(items, categoryID: nil, saved: rule).map(\.id), [4])
            XCTAssertTrue(library.brewMatches([], categoryID: label.id, saved: nil).isEmpty)
        }
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testAnyEveryAndKindsRespectStableLabels
    /// @brief      Verify any every and kinds respect stable labels
    /// @details    Checks `f.includes` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testAnyEveryAndKindsRespectStableLabels()
    {
        var f = filter(); f.labelIDs.append("bug")
        let available: Set<String> = ["plenact", "bug"]
        XCTAssertTrue(f.includes(card(), availableLabelIDs: available))
        f.match = .every
        XCTAssertFalse(f.includes(card(), availableLabelIDs: available))
        XCTAssertTrue(f.includes(card(labels: ["plenact", "bug"]), availableLabelIDs: available))
        f.kind = .notes
        XCTAssertFalse(f.includes(card(labels: ["plenact", "bug"]), availableLabelIDs: available))
        XCTAssertTrue(f.includes(card(labels: ["plenact", "bug"], note: true), availableLabelIDs: available))
        f.kind = .cards
        XCTAssertFalse(f.includes(card(labels: ["plenact", "bug"], note: true), availableLabelIDs: available))
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testMissingLabelsNeverBroadenEveryRuleOrMatchStaleAssignments
    /// @brief      Verify missing labels never broaden every rule or match stale assignments
    /// @details    Checks `f.includes` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testMissingLabelsNeverBroadenEveryRuleOrMatchStaleAssignments()
    {
        var f = filter(); f.labelIDs = ["plenact", "removed"]
        let stale = card(labels: ["plenact", "removed"])
        XCTAssertTrue(f.includes(stale, availableLabelIDs: ["plenact"]))
        f.match = .every
        XCTAssertFalse(f.includes(stale, availableLabelIDs: ["plenact"]))
        f.labelIDs = ["removed"]; f.match = .any
        XCTAssertFalse(f.includes(stale, availableLabelIDs: ["plenact"]))
        f.labelIDs = []
        XCTAssertFalse(f.includes(stale, availableLabelIDs: ["plenact"]))
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testResultsRetainOwnersAndExcludeArchivesAndDividers
    /// @brief      Verify results retain owners and exclude archives and dividers
    /// @details    Checks `results.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testResultsRetainOwnersAndExcludeArchivesAndDividers()
    {
        let f = filter(); let a = owner([card()]); let b = owner([card()])
        var archived = owner([card()]); archived.isArchived = true
        var archivedList = owner([card()]); archivedList.lists[0].isArchived = true
        var divider = card(); divider.isDivider = true
        let results = f.results(in: [a, b, a, archived, archivedList, owner([divider])], availableLabelIDs: ["plenact"])
        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(Set(results.map(\.collectionID)), [a.id, b.id])
        XCTAssertEqual(Set(results.map(\.id)).count, 2)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testQueryNarrowingAndLiveMembershipDoNotChangeSource
    /// @brief      Verify query narrowing and live membership do not change source
    /// @details    Checks `f.results` and `source` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testQueryNarrowingAndLiveMembershipDoNotChangeSource()
    {
        let f = filter(); var source = owner([card(), card(2, labels: ["other"], note: true)])
        let snapshot = source
        XCTAssertEqual(f.results(in: [source], availableLabelIDs: ["plenact"], query: "development").count, 1)
        XCTAssertTrue(f.results(in: [source], availableLabelIDs: ["plenact"], query: "unrelated").isEmpty)
        XCTAssertEqual(source, snapshot)
        source.lists[0].cards[1].labelIDs = ["plenact"]
        XCTAssertEqual(f.results(in: [source], availableLabelIDs: ["plenact"]).count, 2)
        source.lists[0].cards[0].labelIDs = []
        XCTAssertEqual(f.results(in: [source], availableLabelIDs: ["plenact"]).count, 1)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testDefinitionsRoundTripOrderAndRemovalWithoutSourceChanges
    /// @brief      Verify definitions round trip order and removal without source changes
    /// @details    Checks `d.object`, `saved` and `LibrarySavedFilterStore.load` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDefinitionsRoundTripOrderAndRemovalWithoutSourceChanges() throws
    {
        let d = defaults(); let original = try LibrarySavedFilterStore.load(from: d)
        XCTAssertNil(d.object(forKey: LibrarySavedFilterStore.key))
        var next = original; var second = filter(); second.id = UUID(); second.name = "Stories"
        next.filters = [filter(), second]
        try LibrarySavedFilterStore.save(next, replacing: original, to: d)
        let saved = try LibrarySavedFilterStore.load(from: d)
        XCTAssertEqual(saved, next)
        var reordered = saved; reordered.filters.reverse()
        try LibrarySavedFilterStore.save(reordered, replacing: saved, to: d)
        var removed = reordered; removed.filters.removeFirst()
        try LibrarySavedFilterStore.save(removed, replacing: reordered, to: d)
        XCTAssertEqual(try LibrarySavedFilterStore.load(from: d).filters, [next.filters[0]])
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testInvalidDuplicateAndFutureDefinitionsAreRejectedWithoutOverwriting
    /// @brief      Verify invalid duplicate and future definitions are rejected without overwriting
    /// @details    Checks `LibrarySavedFilterStore.save`, `d.data` and
    ///             `LibrarySavedFilterStore.load` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInvalidDuplicateAndFutureDefinitionsAreRejectedWithoutOverwriting() throws
    {
        let d = defaults(); let empty = try LibrarySavedFilterStore.load(from: d)
        var doc = empty; doc.filters = [filter()]
        try LibrarySavedFilterStore.save(doc, replacing: empty, to: d)
        let before = d.data(forKey: LibrarySavedFilterStore.key)
        var duplicate = filter(); duplicate.id = UUID(); duplicate.name = " plenact "
        var invalid = doc; invalid.filters.append(duplicate)
        XCTAssertThrowsError(try LibrarySavedFilterStore.save(invalid, replacing: doc, to: d))
        invalid = doc; invalid.filters[0].labelIDs = []
        XCTAssertThrowsError(try LibrarySavedFilterStore.save(invalid, replacing: doc, to: d))
        XCTAssertThrowsError(try LibrarySavedFilterStore.save(empty, replacing: empty, to: d))
        XCTAssertEqual(d.data(forKey: LibrarySavedFilterStore.key), before)
        invalid = doc; invalid.version = 20
        let future = try JSONEncoder().encode(invalid); d.set(future, forKey: LibrarySavedFilterStore.key)
        XCTAssertThrowsError(try LibrarySavedFilterStore.load(from: d))
        XCTAssertEqual(d.data(forKey: LibrarySavedFilterStore.key), future)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.result(_:index:)
    /// @brief      Resolve result for LibrarySavedFilterTests
    /// @details    Builds a search result for the test owner without assigning a Week key
    ///
    /// @param[in]  owner  Owner (PersonalCollection)
    /// @param[in]  index  Position in the collection
    ///
    /// @return     (PlanningSearchResult) result
    ///
    private func result(_ owner: PersonalCollection, index: Int = 0) -> PlanningSearchResult
    { .init(weekKey: nil, collectionID: owner.id, collectionTitle: owner.title, listID: owner.lists[0].id,
            listTitle: owner.lists[0].title, card: owner.lists[0].cards[index]) }


    ///
    /// @fcn        LibrarySavedFilterTests.testCompletionPreservesOwnerAndRecordsCompleteAndReopen
    /// @brief      Verify completion preserves owner and records complete and reopen
    /// @details    Checks `checked.lists`, `again` and `reopened.lists` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionPreservesOwnerAndRecordsCompleteAndReopen() throws
    {
        let original = owner([card(), card(2, note: true)])
        let checked = try XCTUnwrap(LibrarySavedFilterCompletion.updatedOwner(for: result(original), in: original, completed: true))
        XCTAssertTrue(checked.lists[0].cards[0].isTitleChecked)
        XCTAssertNotNil(checked.lists[0].cards[0].currentCompletion)
        XCTAssertEqual(checked.lists[0].cards[1], original.lists[0].cards[1])
        let again = try XCTUnwrap(LibrarySavedFilterCompletion.updatedOwner(for: result(checked), in: checked, completed: true))
        XCTAssertEqual(again, checked, "Repeating the same intent must not append another completion")
        let reopened = try XCTUnwrap(LibrarySavedFilterCompletion.updatedOwner(for: result(checked), in: checked, completed: false))
        XCTAssertFalse(reopened.lists[0].cards[0].isTitleChecked)
        XCTAssertNotNil(reopened.lists[0].cards[0].completionEvents?.last?.reopenedAt)
        XCTAssertFalse(original.lists[0].cards[0].isTitleChecked)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testCompletionRejectsLockedNotesArchivedAndReusedIdentity
    /// @brief      Verify completion rejects locked notes archived and reused identity
    /// @details    Checks `LibrarySavedFilterCompletion.updatedOwner` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testCompletionRejectsLockedNotesArchivedAndReusedIdentity()
    {
        let original = owner([card()]); let source = result(original)
        XCTAssertNil(LibrarySavedFilterCompletion.updatedOwner(for: source, in: owner([card()]), completed: true))
        var changed = original; changed.lists[0].cards[0] = KanbanCard(id: source.card.id, word: "Replacement", listTitle: "Ideas", createdAt: Date())
        XCTAssertNil(LibrarySavedFilterCompletion.updatedOwner(for: source, in: changed, completed: true))
        changed = original; changed.lists[0].cards[0].isEditingLocked = true
        XCTAssertNil(LibrarySavedFilterCompletion.updatedOwner(for: source, in: changed, completed: true))
        changed = original; changed.lists[0].cards[0].presentation = .note
        XCTAssertNil(LibrarySavedFilterCompletion.updatedOwner(for: source, in: changed, completed: true))
        changed = original; changed.lists[0].isArchived = true
        XCTAssertNil(LibrarySavedFilterCompletion.updatedOwner(for: source, in: changed, completed: true))
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testCompletionUsesCheckedLibrarySaveAndSharedReflection
    /// @brief      Verify completion uses checked library save and shared reflection
    /// @details    Checks that `state.completionSuggestion` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionUsesCheckedLibrarySaveAndSharedReflection() throws
    {
        let original = owner([card()]); let source = result(original)
        let week = DatedPlanningWeek.make(for: .now, calendar: .current)
        var savedOwner = original
        var permitsSave = false
        var access = PlanningCalendarAccess(document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: [original], saveWeek: { _ in XCTFail("Wrong owner boundary"); return false },
            openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { updated in if permitsSave { savedOwner = updated }; return permitsSave })
        let state = LibrarySavedFilterState()
        state.toggleCompletion(source, access: access)
        XCTAssertEqual(savedOwner, original); XCTAssertNil(state.completionSuggestion)
        permitsSave = true
        state.toggleCompletion(source, access: access)
        XCTAssertTrue(savedOwner.lists[0].cards[0].isTitleChecked)
        let request = try XCTUnwrap(state.completionSuggestion)
        access.library = [savedOwner]
        XCTAssertTrue(state.saveReflection(request, eventID: request.id, rating: 5, text: "A useful step", access: access))
        XCTAssertEqual(savedOwner.lists[0].cards[0].currentCompletion?.rating, 5)
        access.library = [savedOwner]
        state.toggleCompletion(result(savedOwner), access: access)
        XCTAssertFalse(savedOwner.lists[0].cards[0].isTitleChecked)
        XCTAssertNil(state.completionSuggestion)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testDatedCompletionConfirmsPastDayAndSavesOnlyItsWeek
    /// @brief      Verify dated completion confirms past day and saves only its week
    /// @details    Checks that `state.pastCompletion` is present
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDatedCompletionConfirmsPastDayAndSavesOnlyItsWeek() throws
    {
        var week = DatedPlanningWeek.make(for: Date().addingTimeInterval(-7 * 86400), calendar: .current)
        week.collection.lists[0].cards = [card()]
        let original = week; var published = week; var saves = 0
        let source = PlanningSearchResult(weekKey: week.startKey, collectionID: week.id,
            collectionTitle: week.rangeTitle, listID: week.collection.lists[0].id,
            listTitle: week.collection.lists[0].title, card: week.collection.lists[0].cards[0])
        let access = PlanningCalendarAccess(document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: [], saveWeek: { updated in published = updated; saves += 1; return true },
            openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in XCTFail("Must use the dated Week save"); return false },
            resolveWeek: { id in id == published.id ? published : nil })
        let state = LibrarySavedFilterState()
        state.toggleCompletion(source, access: access)
        XCTAssertNotNil(state.pastCompletion); XCTAssertEqual(saves, 0); XCTAssertEqual(published, original)
        state.pastCompletion = nil
        state.toggleCompletion(source, access: access, confirmsPastDay: true)
        XCTAssertEqual(saves, 1); XCTAssertTrue(published.collection.lists[0].cards[0].isTitleChecked)
        state.toggleCompletion(source, access: access, confirmsPastDay: true)
        XCTAssertEqual(saves, 1, "A stale confirmation must not undo or repeat completion")
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testFilteredCardAndNoteDeletionUseSharedUndoAndRestoreBookmarks
    /// @brief      Verify filtered card and note deletion use shared undo and restore bookmarks
    /// @details    Checks that `history.deletions.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFilteredCardAndNoteDeletionUseSharedUndoAndRestoreBookmarks() throws
    {
        for note in [false, true]
        {
            var original = owner([card(note: note), card(2)])
            original.savedCardIDs = [1]
            let item = try XCTUnwrap(LibrarySavedFilterDeletion.item(result(original), in: original))
            let next = try XCTUnwrap(LibraryPlateLifecycle.deleting(item, from: original))
            var published = original; var history = ListSwipeUndo()
            history.delete(item.card, from: item.list, bookmarks: original.savedCardIDs,
                reduceMotion: true, cleanMedia: nil, ownerID: original.id, save: { _ in published = next; return true })
            XCTAssertEqual(published.lists[0].cards.map(\.id), [2])
            XCTAssertFalse(published.savedCardIDs.contains(1))
            let deletion = try XCTUnwrap(history.deletions.first)
            XCTAssertEqual(deletion.ownerID, original.id)
            history.undo(deletion)
            { retained in
                guard let restored = retained.restoring(in: published.lists, bookmarks: published.savedCardIDs) else { return false }
                published.lists = restored.0; published.savedCardIDs = restored.1; return true
            }
            XCTAssertEqual(published, original)
            XCTAssertTrue(history.deletions.isEmpty)
        }
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testFilteredDeletionRejectsStaleLockedAndArchivedTargetsAndFailedSave
    /// @brief      Verify filtered deletion rejects stale locked and archived targets and failed
    ///             save
    /// @details    Checks that `history.deletions.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFilteredDeletionRejectsStaleLockedAndArchivedTargetsAndFailedSave() throws
    {
        let original = owner([card()]); let source = result(original)
        XCTAssertNil(LibrarySavedFilterDeletion.item(source, in: owner([card()])))
        var changed = original; changed.lists[0].cards[0].isEditingLocked = true
        XCTAssertNil(LibrarySavedFilterDeletion.item(source, in: changed))
        changed = original; changed.lists[0].isArchived = true
        XCTAssertNil(LibrarySavedFilterDeletion.item(source, in: changed))
        changed = original; changed.lists[0].cards[0] = KanbanCard(id: 1, word: "Replacement", listTitle: "Ideas", createdAt: Date())
        XCTAssertNil(LibrarySavedFilterDeletion.item(source, in: changed))
        let item = try XCTUnwrap(LibrarySavedFilterDeletion.item(source, in: original))
        var history = ListSwipeUndo()
        history.delete(item.card, from: item.list, bookmarks: original.savedCardIDs,
            reduceMotion: true, cleanMedia: nil, ownerID: original.id, save: { _ in false })
        XCTAssertTrue(history.deletions.isEmpty, "A rejected save must not offer an Undo for a deletion that never happened")
        XCTAssertEqual(original.lists[0].cards.count, 1)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testResultPresentationIsRetainedOutsideLazyListRows
    /// @brief      Verify result presentation is retained outside lazy list rows
    /// @details    Checks that `controller.presentedViewController` is present and
    ///             `controller.presentedViewController` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testResultPresentationIsRetainedOutsideLazyListRows() async throws
    {
        let state = LibrarySavedFilterState()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let controller = UIHostingController(rootView: List { Text("Library") }
            .modifier(LibrarySavedFilterPresentation(saved: state, onSelected: {})))
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        try await Task.sleep(for: .milliseconds(200))
        state.openedItem = PlanningSearchResult(weekKey: nil, collectionID: UUID(),
            collectionTitle: "Development", listID: 1, listTitle: "Ideas", card: card())
        for _ in 0 ..< 20 where controller.presentedViewController == nil
        { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertNotNil(controller.presentedViewController, "The Library presenter must open even without a visible result row")
        // Let the system finish its entrance before requesting dismissal
        try await Task.sleep(for: .milliseconds(600))
        state.openedItem = nil
        for _ in 0 ..< 25 where controller.presentedViewController != nil
        { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertNil(controller.presentedViewController)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testNativeMenuManagerAndEditorRenderWithoutWrites
    /// @brief      Verify native menu manager and editor render without writes
    /// @details    Checks `writes`, `UserDefaults.standard.data` and `LabelLibraryStore.load`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNativeMenuManagerAndEditorRenderWithoutWrites() async throws
    {
        let labelsBefore = LabelLibraryStore.load()
        let before = UserDefaults.standard.data(forKey: LibrarySavedFilterStore.key)
        let state = LibrarySavedFilterState(); state.document.filters = [filter()]
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow); let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var writes = 0
        let views = [AnyView(LibraryFilterPicker(selection: .all, saved: state) { _ in }),
                     AnyView(LibraryFilterPicker(selection: .all, saved: state,
                         brewLabels: LabelLibrary.starter.brewCategories, brewSelection: .constant("brew-idea")) { _ in }),
                     AnyView(LibrarySavedFilterManager(saved: state)),
                     AnyView(LibrarySavedFilterEditor(initial: filter()) { _ in writes += 1; return true })]
        for (index, view) in views.enumerated()
        {
            window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
            window.rootViewController = UIHostingController(rootView: view); window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            let attachment = XCTAttachment(image: image); attachment.name = "Saved Library filter \(index)"; attachment.lifetime = .keepAlways; add(attachment)
        }
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(UserDefaults.standard.data(forKey: LibrarySavedFilterStore.key), before)
        XCTAssertEqual(LabelLibraryStore.load(), labelsBefore, "Rendering filter creation must not save a label")
    }

}


extension LibrarySavedFilterTests
{
    ///
    /// @fcn        LibrarySavedFilterTests.testFilterLabelCreationKeepsExistingCatalogAndCreatesReusableIdentity
    /// @brief      Verify filter label creation keeps existing catalog and creates reusable
    ///             identity
    /// @details    Checks `created.name`, `created.categoryID` and `created.color` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFilterLabelCreationKeepsExistingCatalogAndCreatesReusableIdentity() throws
    {
        var catalog = LabelLibrary.starter
        let original = catalog
        let category = try XCTUnwrap(catalog.categories.last)
        let created = try LibraryFilterLabelCreation.create(name: "  Synthetic recipes \n", color: .blue,
            categoryID: category.id, in: &catalog)
        XCTAssertEqual(created.name, "Synthetic recipes")
        XCTAssertEqual(created.categoryID, category.id)
        XCTAssertEqual(created.color, .blue)
        XCTAssertEqual(catalog.labels.count, original.labels.count + 1)
        XCTAssertEqual(Array(catalog.labels.dropLast()), original.labels)
        XCTAssertEqual(catalog.categories, original.categories)
        var query = LibrarySavedFilter()
        query.name = "Recipes"
        query.labelIDs = [created.id]
        let item = KanbanCard(id: 19, word: "A recipe", listTitle: "Ideas", labelIDs: [created.id])
        XCTAssertTrue(query.includes(item, availableLabelIDs: Set(catalog.labels.map(\.id))))
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testFilterLabelCreationReusesCaseInsensitiveNameWithoutChangingColorOrIdentity
    /// @brief      Verify filter label creation reuses case insensitive name without changing color
    ///             or identity
    /// @details    Checks `selected` and `catalog` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFilterLabelCreationReusesCaseInsensitiveNameWithoutChangingColorOrIdentity() throws
    {
        var catalog = LabelLibrary.starter
        let existing = try XCTUnwrap(catalog.labels.first)
        let baseline = catalog
        let selected = try LibraryFilterLabelCreation.create(name: " \(existing.name.uppercased()) ",
            color: .blue, categoryID: nil, in: &catalog)
        XCTAssertEqual(selected, existing)
        XCTAssertEqual(catalog, baseline)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testFilterLabelCreationValidatesBeforeChangingCatalogAndSupportsEmptyCatalog
    /// @brief      Verify filter label creation validates before changing catalog and supports
    ///             empty catalog
    /// @details    Checks `LibraryFilterLabelCreation.create`, `catalog` and
    ///             `empty.categories.first?.name` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFilterLabelCreationValidatesBeforeChangingCatalogAndSupportsEmptyCatalog() throws
    {
        var catalog = LabelLibrary.starter
        let baseline = catalog
        XCTAssertThrowsError(try LibraryFilterLabelCreation.create(name: " \n ", color: .blue, categoryID: nil, in: &catalog))
        XCTAssertEqual(catalog, baseline)
        XCTAssertThrowsError(try LibraryFilterLabelCreation.create(name: "Synthetic", color: .blue,
            categoryID: "missing-category", in: &catalog))
        XCTAssertEqual(catalog, baseline)
        var empty = LabelLibrary(categories: [], labels: [])
        let created = try LibraryFilterLabelCreation.create(name: "First label", color: .blue, categoryID: nil, in: &empty)
        XCTAssertEqual(empty.categories.first?.name, "Custom")
        XCTAssertEqual(empty.categories.first?.id, created.categoryID)
        XCTAssertEqual(empty.labels, [created])
    }
}

extension LibrarySavedFilterTests
{
    ///
    /// @fcn        LibrarySavedFilterTests.testSublabelsKeepIndependentIdentityAndGroupWithoutDuplicates
    /// @brief      Verify sublabels keep independent identity and group without duplicates
    /// @details    Checks `children.map`, `catalog.sublabel` and `restored` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSublabelsKeepIndependentIdentityAndGroupWithoutDuplicates() throws
    {
        var catalog = LabelLibrary.starter
        let roots = try ["Plenact", "Finance", "Spirituality"].map {
            try LibraryFilterLabelCreation.create(name: $0, color: .mint, categoryID: nil, in: &catalog)
        }
        let children = try roots.map {
            try LibraryFilterLabelCreation.create(name: " Idea ", color: .blue, categoryID: nil, parentID: $0.id, in: &catalog)
        }
        XCTAssertEqual(children.map(\.name), ["Plenact.Idea", "Finance.Idea", "Spirituality.Idea"])
        XCTAssertEqual(Set(children.map(\.id)).count, 3)
        XCTAssertEqual(try catalog.sublabel(named: "IDEA", under: roots[0].id, color: .red), children[0])
        let feature = try catalog.sublabel(named: "Feature", under: roots[0].id, color: .orange)
        let restored = try JSONDecoder().decode(LabelLibrary.self, from: JSONEncoder().encode(catalog))
        XCTAssertEqual(restored, catalog)
        let assigned = [children[0].id, feature.id, roots[0].id]
        let cards = [card(1, labels: assigned), card(2, labels: [children[1].id], note: true),
                     card(3, labels: [feature.id], note: true), card(4, labels: [roots[0].id])]
        let owners = [owner(cards)]
        let usages = WorkspaceBrowseIndex.labels(in: owners, catalog: restored)
        XCTAssertEqual(usages.first { $0.id == roots[0].id }?.matches.map(\.card.id), [1, 3, 4])
        XCTAssertEqual(usages.first { $0.id == children[0].id }?.matches.map(\.card.id), [1])
        let membership = LabelMembership(restored)
        var query = filter()

        ///
        /// @fcn        LibrarySavedFilterTests.testSublabelsKeepIndependentIdentityAndGroupWithoutDuplicates.ids
        /// @brief      Resolve ids
        /// @details    Uses `query.results`
        ///
        /// @return     ([Int]) ids
        ///
        func ids() -> [Int] {
            query.results(in: owners, availableLabelIDs: membership.ids, parents: membership.parents).map(\.card.id)
        }


        query.labelIDs = [roots[0].id]
        XCTAssertEqual(ids(), [1, 3, 4])
        query.labelIDs = [children[1].id]
        XCTAssertEqual(ids(), [2])
        query.labelIDs = [feature.id, roots[0].id]
        query.match = .every
        XCTAssertEqual(ids(), [1, 3])
        XCTAssertEqual(restored.brewMatches(cards, categoryID: nil, saved: query).map(\.id), [1, 3])
        XCTAssertEqual(cards[0].labelIDs, assigned)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testSublabelsLeaveLegacyDottedNamesIndependentAndRejectInvalidParents
    /// @brief      Verify sublabels leave legacy dotted names independent and reject invalid
    ///             parents
    /// @details    Checks `LabelMembership`, `catalog.sublabel` and `catalog` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSublabelsLeaveLegacyDottedNamesIndependentAndRejectInvalidParents() throws
    {
        let data = Data(#"{"categories":[{"id":"x","name":"Work"}],"labels":[{"id":"p","name":"Plenact","categoryID":"x","color":"blue"},{"id":"i","name":"Plenact.Idea","categoryID":"x","color":"red"}]}"#.utf8)
        var catalog = try JSONDecoder().decode(LabelLibrary.self, from: data)
        XCTAssertTrue(LabelMembership(catalog).parents.isEmpty)
        XCTAssertThrowsError(try catalog.sublabel(named: "Idea", under: "p", color: .blue))
        let bug = try catalog.sublabel(named: "Bug", under: "p", color: .red)
        let original = catalog
        for (name, id) in [("Detail", bug.id), ("Issue", "missing"), ("  ", "p"), ("Bug.Child", "p")] {
            XCTAssertThrowsError(try catalog.sublabel(named: name, under: id, color: .red))
        }
        XCTAssertEqual(catalog, original)
        XCTAssertEqual(catalog.groupedLabels.map(\.id), ["p", bug.id, "i"])
    }
}

extension LibrarySavedFilterTests
{
    ///
    /// @fcn        LibrarySavedFilterTests.testComingSoonHoldCompletesLiveCardAndUndoReturnsItToShelf
    /// @brief      Verify coming soon hold completes live card and undo returns it to shelf
    /// @details    Checks that `tile.canToggleCompletion` is true and `state.completionSuggestion`
    ///             is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testComingSoonHoldCompletesLiveCardAndUndoReturnsItToShelf() throws
    {
        let now = Date()
        var scheduled = card()
        scheduled.startDate = now
        scheduled.startDateKind = .dateAndTime
        var live = owner([scheduled])
        let week = DatedPlanningWeek.make(for: now, calendar: .current)
        var saves = 0
        let access = PlanningCalendarAccess(document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: [live], saveWeek: { _ in XCTFail("Wrong owner"); return false },
            openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { live = $0; saves += 1; return true },
            resolveStepLibrary: { $0 == live.id ? live : nil })

        ///
        /// @fcn        LibrarySavedFilterTests.testComingSoonHoldCompletesLiveCardAndUndoReturnsItToShelf.shelf
        /// @brief      Resolve shelf
        /// @details    Returns `LibraryPlateSelection.items(in: [live], important: [], now: now)`
        ///
        /// @return     ([LibraryPlateItem]) shelf
        ///
        func shelf() -> [LibraryPlateItem] { LibraryPlateSelection.items(in: [live], important: [], now: now) }


        let tile = try XCTUnwrap(shelf().first)
        XCTAssertTrue(tile.canToggleCompletion)
        let state = LibrarySavedFilterState()
        let target = tile.target(weekKey: nil)
        live.lists[0].cards[0].word = "Later edit"
        state.toggleCompletion(target, access: access)
        state.toggleCompletion(target, access: access)
        XCTAssertEqual(saves, 1)
        XCTAssertTrue(shelf().isEmpty)
        let request = try XCTUnwrap(state.completionSuggestion)
        XCTAssertEqual(live.lists[0].cards[0].currentCompletion?.id, request.id)
        state.undoShelfCompletion(request, access: access)
        XCTAssertEqual(saves, 2)
        XCTAssertEqual(shelf().first?.card.word, "Later edit")
        XCTAssertNil(state.completionSuggestion)
        state.toggleCompletion(target, access: access)
        state.undoShelfCompletion(request, access: access)
        XCTAssertEqual(saves, 3, "A previous Undo must never reopen a later completion")
        XCTAssertTrue(shelf().isEmpty)
    }


    ///
    /// @fcn        LibrarySavedFilterTests.testComingSoonHoldExcludesNotesLockedAndInactiveCards
    /// @brief      Verify coming soon hold excludes notes locked and inactive cards
    /// @details    Checks that `tile.canToggleCompletion` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testComingSoonHoldExcludesNotesLockedAndInactiveCards()
    {
        var locked = card(2)
        locked.isEditingLocked = true
        var inactive = card(3)
        inactive.isInactive = true
        for item in [card(note: true), locked, inactive] {
            let source = owner([item])
            let tile = LibraryPlateItem(collection: source, list: source.lists[0], card: item,
                                        reason: "", rank: 0, date: .now)
            XCTAssertFalse(tile.canToggleCompletion)
        }
    }
}

extension LibrarySavedFilterTests
{
    ///
    /// @fcn        LibrarySavedFilterTests.testCustomLabelAndSublabelColorsRoundTrip
    /// @brief      Verify custom label and sublabel colors round trip
    /// @details    Checks `encoder.encode`, `decoder.decode` and `KanbanLabelColor` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCustomLabelAndSublabelColorsRoundTrip() throws
    {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for preset in KanbanLabelColor.allCases {
            XCTAssertEqual(try encoder.encode(preset), try encoder.encode(preset.rawValue))
            XCTAssertEqual(try decoder.decode(KanbanLabelColor.self, from: encoder.encode(preset.rawValue)), preset)
        }
        XCTAssertNil(KanbanLabelColor(rawValue: "#12345Z"))
        XCTAssertNil(KanbanLabelColor(rawValue: "unknown"))
        var catalog = LabelLibrary.starter
        let custom = try XCTUnwrap(KanbanLabelColor(rawValue: "#de410a"))
        XCTAssertEqual(custom.rawValue, "#DE410A")
        XCTAssertEqual(try encoder.encode(custom), try encoder.encode("#DE410A"))
        let root = try LibraryFilterLabelCreation.create(name: "Custom", color: custom, categoryID: nil, in: &catalog)
        let child = try catalog.sublabel(named: "Detail", under: root.id,
            color: KanbanLabelColor(custom: ProfileColor(red: 0, green: 0.5, blue: 1)))
        let restored = try decoder.decode(LabelLibrary.self, from: encoder.encode(catalog))
        XCTAssertEqual(restored, catalog)
        XCTAssertEqual(restored.labels.first { $0.id == child.id }?.color.title, "#0080FF")
        XCTAssertEqual(restored.labels.first { $0.id == root.id }?.color.rgb.hexString, "#DE410A")
    }
}

extension LibrarySavedFilterTests
{
    ///
    /// @fcn        LibrarySavedFilterTests.testCardLabelRowsCollapseIndependentlyAndCountHiddenSelections
    /// @brief      Verify card label rows collapse independently and count hidden selections
    /// @details    Checks that `expanded.hiddenSelections.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCardLabelRowsCollapseIndependentlyAndCountHiddenSelections() throws
    {
        var catalog = LabelLibrary.starter
        let first = try LibraryFilterLabelCreation.create(name: "Plenact", color: .blue, categoryID: nil, in: &catalog)
        let second = try LibraryFilterLabelCreation.create(name: "Finance", color: .green, categoryID: first.categoryID, in: &catalog)
        let idea = try catalog.sublabel(named: "Idea", under: first.id, color: .blue)
        let bug = try catalog.sublabel(named: "Bug", under: first.id, color: .red)
        let other = try catalog.sublabel(named: "Idea", under: second.id, color: .green)
        let selected = [first.id, idea.id, bug.id, other.id]
        let rows = CardLabelRows(library: catalog, collapsed: [first.id], selected: selected)
        XCTAssertTrue(rows.parents.isSuperset(of: [first.id, second.id]))
        XCTAssertFalse(rows.parents.contains(idea.id))
        XCTAssertEqual(rows.hiddenSelections, [first.id: 2])
        let visible = try XCTUnwrap(rows.categories[first.categoryID])
        XCTAssertEqual(visible, catalog.groupedLabels.filter { $0.categoryID == first.categoryID && $0.parentID != first.id })
        XCTAssertTrue(visible.contains(other))
        let expanded = CardLabelRows(library: catalog, collapsed: [], selected: selected)
        XCTAssertEqual(expanded.categories, Dictionary(grouping: catalog.groupedLabels, by: \.categoryID))
        XCTAssertTrue(expanded.hiddenSelections.isEmpty)
    }
}
