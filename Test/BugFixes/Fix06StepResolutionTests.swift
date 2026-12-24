// -------------------------------------------------------------------------------------------------
// @file       Fix06StepResolutionTests.swift
// @brief      Step resolution tests
// @details    Checks links after renumbering, completion and reopening
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

///
/// Fix06 step resolution tests
///
/// @section    Purpose
///     Exercise fix06 step resolution with
///     `testWeekStepFollowsRenumberedChildThroughCompletionAndReopen` and
///     `testLegacyAndOverriddenLinksAgreeAndDuplicatesStayUnavailable`
///
final class Fix06StepResolutionTests: XCTestCase {
    ///
    /// @fcn        Fix06StepResolutionTests.testWeekStepFollowsRenumberedChildThroughCompletionAndReopen
    /// @brief      Verify week step follows renumbered child through completion and reopen
    /// @details    Checks that `target.card.isTitleChecked` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWeekStepFollowsRenumberedChildThroughCompletionAndReopen() throws {
        let day = Date(timeIntervalSince1970: 1793016000)
        let child = KanbanCard(id: 1, word: "Original", listTitle: "Monday", checklists: [])
        let step = KanbanChecklistItem(title: "Step", content: .linkedCard(cardID: 1))
        let parent = KanbanCard(id: 2, word: "Parent", listTitle: "Monday",
            checklists: [KanbanChecklist(title: "Steps", style: .steps, items: [step])])
        var week = DatedPlanningWeek.make(for: day, lists: [
            KanbanList(id: 1, title: "Monday", cards: [parent, child])], calendar: .current)
        var destination = PersonalCollection(title: "Ideas", kind: .list)
        destination.lists = [KanbanList(id: 20, title: "Ideas", cards: [
            KanbanCard(id: 1, word: "Unrelated", listTitle: "Ideas", checklists: [])])]
        var library = [destination]
        var saved = Set<Int>()
        let moved = try CrossBoardCardMovement.move(child, from: nil,
            to: CardMoveDestination(collectionID: destination.id, listID: 20, title: "Ideas", group: "Plans"),
            week: &week.collection.lists, collections: &library, saved: &saved)
        XCTAssertNotEqual(moved.id, child.id)
        var overrides: [UUID: UUID] = [:]
        let owner = week.id
        StepRelocation.redirect(in: &week.collection.lists, owner: owner, source: owner, oldID: child.id,
            destination: destination.id, newID: moved.id, overrides: &overrides)
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        let index = try XCTUnwrap(library[0].lists[0].cards.firstIndex { $0.id == moved.id })
        library[0].lists[0].cards[index].isTitleChecked = true
        let restored = try JSONDecoder().decode(PlanningCalendarDocument.self, from: JSONEncoder().encode(document))
        let reopened = try JSONDecoder().decode([PersonalCollection].self, from: JSONEncoder().encode(library))
        var access = PlanningCalendarAccess(document: restored, library: reopened, saveWeek: { _ in false },
            openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in }, saveLibrary: { _ in false })
        let card = try XCTUnwrap(restored.weeks.first?.collection.lists.flatMap(\.cards).first { $0.id == parent.id })
        let link = try XCTUnwrap(card.checklists.first?.items.first)
        let target = try XCTUnwrap(access.stepGraph(owner: owner, cardID: parent.id).target(link))
        XCTAssertEqual(target.collectionID, destination.id)
        XCTAssertEqual(target.card.id, moved.id)
        XCTAssertEqual(target.card.word, child.word)
        XCTAssertTrue(target.card.isTitleChecked)
        XCTAssertEqual(card.stepCompletionCount(using: access, owner: owner), 1)
        access.library[0].lists[0].cards[index].isTitleChecked = false
        XCTAssertEqual(access.stepGraph(owner: owner, cardID: parent.id).target(link)?.card.isTitleChecked, false)
        XCTAssertEqual(card.stepCompletionCount(using: access, owner: owner), 0)
    }


    ///
    /// @fcn        Fix06StepResolutionTests.testLegacyAndOverriddenLinksAgreeAndDuplicatesStayUnavailable
    /// @brief      Verify legacy and overridden links agree and duplicates stay unavailable
    /// @details    Checks `graph.target` and `parent.stepCompletionCount` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testLegacyAndOverriddenLinksAgreeAndDuplicatesStayUnavailable() {
        var home = PersonalCollection(title: "Home", kind: .list)
        var away = PersonalCollection(title: "Other", kind: .list)
        var child = KanbanCard(id: 1, word: "Child", listTitle: "Home")
        away.lists = [KanbanList(id: 2, title: "Other", cards: [child])]
        child.isTitleChecked = true
        let item = KanbanChecklistItem(title: "Step", content: .linkedCard(cardID: 1))
        let steps = KanbanChecklist(title: "Steps", style: .steps, items: [item])
        let parent = KanbanCard(id: 2, word: "Parent", listTitle: "Home", checklists: [steps])
        home.lists = [KanbanList(id: 3, title: "Home", cards: [child, parent])]
        var access = PlanningCalendarAccess(document: PlanningCalendarDocument(
            currentWeekKey: "2026-12-14", firstWeekday: 2, weeks: []), library: [home, away],
            saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in false })

        ///
        /// @fcn        Fix06StepResolutionTests.testLegacyAndOverriddenLinksAgreeAndDuplicatesStayUnavailable.check(_:)
        /// @brief      Check
        /// @details    Uses `access.stepGraph`, `graph.target` and `parent.stepCompletionCount`
        ///
        /// @param[in]  expected  Expected (Bool?)
        ///
        /// @return     (Void) No return value
        ///
        func check(_ expected: Bool?) {
            let graph = access.stepGraph(owner: home.id, cardID: 2)
            XCTAssertEqual(graph.target(item)?.card.isTitleChecked, expected)
            XCTAssertEqual(parent.stepCompletionCount(using: access, owner: home.id), expected == true ? 1 : 0)
        }


        check(true)
        access.document.checklistLinkWeeks = [item.id: away.id]
        check(false)
        access.document.checklistLinkWeeks = nil
        access.library[0].lists[0].cards.append(child)
        check(nil)
    }


    ///
    /// @fcn        Fix06StepResolutionTests.testMovingParentKeepsNestedLegacyChildOwner
    /// @brief      Verify moving parent keeps nested legacy child owner
    /// @details    Checks `graph.parents.map`, `graph.excluded.contains` and `lists` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testMovingParentKeepsNestedLegacyChildOwner() {
        let from = UUID(), to = UUID()
        let child = KanbanChecklistItem(title: "Nested", content: .linkedCard(cardID: 4))
        let detail = KanbanChecklistActionDetail(description: "", checklists: [
            KanbanChecklist(title: "Steps", style: .steps, items: [child])])
        let group = KanbanChecklist(title: "Group", items: [
            KanbanChecklistItem(title: "Parent", content: .actionDetail(detail))])
        let card = KanbanCard(id: 8, word: "Moved", listTitle: "Day", checklists: [group])
        let source = PlanningSearchResult(weekKey: nil, collectionID: from, collectionTitle: "Source",
                                          listID: 1, listTitle: "Day", card: card)
        let graph = StepWorkspace(owner: from, cardID: 4, sources: [source])
        XCTAssertEqual(graph.parents.map(\.id), [source.id])
        XCTAssertTrue(graph.excluded.contains(source.id))
        var lists = [KanbanList(id: 1, title: "Day", cards: [card])]
        var overrides: [UUID: UUID] = [:]
        StepRelocation.redirect(in: &lists, owner: to, source: from, oldID: 2,
                                destination: to, newID: 8, overrides: &overrides)
        XCTAssertEqual(lists[0].cards[0].checklists[0].items[0].retainedDetail?
            .checklists[0].items[0].linkedCollectionID, from)
    }
}
