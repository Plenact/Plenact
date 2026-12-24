// -------------------------------------------------------------------------------------------------
// @file       Fix01DeletedStepTests.swift
// @brief      Deleted step tests
// @details    Checks that a missing step target stays unresolved after reopening and creating a
//             child
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

extension ChecklistMigrationTests {
    ///
    /// @fcn        ChecklistMigrationTests.testDeletedStepTargetStaysMissingAfterReopenAndNewChild
    /// @brief      Verify deleted step target stays missing after reopen and new child
    /// @details    Checks `oldStep.content`, `items.count` and `items.first?.id` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDeletedStepTargetStaysMissingAfterReopenAndNewChild() throws
    {
        var owner = PersonalCollection(title: "Plans", kind: .list)
        let steps = KanbanChecklist(title: "Steps", style: .steps)
        let parent = KanbanCard(id: 7, word: "Parent", listTitle: "Plans", checklists: [steps])
        owner.lists = [KanbanList(id: 4, title: "Plans", cards: [parent])]
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = try StepCardCreation.append("First", to: &owner, list: 0, parent: 0,
                                                checklist: 0, replacing: nil, root: root)
        let deleted = try XCTUnwrap(owner.lists[0].cards.last)
        let oldStep = try XCTUnwrap(first.checklists[0].items.first)
        XCTAssertEqual(oldStep.content, .linkedCard(cardID: deleted.id))
        var saved = Set<Int>()
        BoardContentDeletion.card(deleted.id, in: &owner.lists, savedCardIDs: &saved)
        owner = try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(owner))

        let updated = try StepCardCreation.append("Replacement", to: &owner, list: 0, parent: 0,
                                                  checklist: 0, replacing: nil, root: root)
        let sources = owner.lists[0].cards.map {
            PlanningSearchResult(weekKey: nil, collectionID: owner.id, collectionTitle: owner.title,
                                 listID: 4, listTitle: "Plans", card: $0)
        }
        let workspace = StepWorkspace(owner: owner.id, cardID: parent.id, sources: sources)
        let items = updated.checklists[0].items
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.first?.id, oldStep.id)
        XCTAssertNil(workspace.target(try XCTUnwrap(items.first)))
        XCTAssertEqual(workspace.target(try XCTUnwrap(items.last))?.card.word, "Replacement")
    }


    ///
    /// @fcn        ChecklistMigrationTests.testDescriptionCreationAndNoteMoveRespectMissingStepInArchivedCard
    /// @brief      Verify description creation and note move respect missing step in archived card
    /// @details    Checks `steps.linkStep`, `owner.lists` and `moved.id` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDescriptionCreationAndNoteMoveRespectMissingStepInArchivedCard() throws
    {
        var owner = PersonalCollection(title: "Plans", kind: .list)
        let child = KanbanCard(id: 8, word: "Gone", listTitle: "Plans")
        var steps = KanbanChecklist(title: "Steps", style: .steps)
        XCTAssertTrue(steps.linkStep(child, owner: owner.id, replacing: nil))
        let archived = KanbanCard(id: 7, word: "Parent", listTitle: "Plans", checklists: [steps])
        let text = "Prepare"
        let active = KanbanCard(id: 6, word: "Active", listTitle: "Plans", descriptionOverride: text)
        owner.lists = [KanbanList(id: 4, title: "Plans", cards: [active])]
        owner.lists[0].archivedCards = [archived]
        let selection = try XCTUnwrap(DescriptionLink(body: PlanRichText.attributed(text),
                                                      range: NSRange(location: 0, length: 7)))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        _ = try DescriptionLinkCreation.append("New", selection: selection, to: &owner,
                                                list: 0, parent: 0, root: root)
        XCTAssertEqual(owner.lists[0].cards.last?.id, 9)

        // ID 8 is now a gap below the maximum. A move must still avoid it.
        var other = PersonalCollection(title: "Other", kind: .list)
        let note = KanbanCard(id: 8, word: "Unrelated", listTitle: "Other", presentation: .note)
        other.lists = [KanbanList(id: 5, title: "Other", cards: [note])]
        var collections = [other, owner]
        let moved = try PersonalCollectionNoteMovement.move(noteID: note.id, from: other.id,
                                                            to: owner.id, in: &collections)
        XCTAssertEqual(moved.id, 10)
        XCTAssertEqual(collections[1].lists[0].archivedCards, [archived])
    }


    ///
    /// @fcn        ChecklistMigrationTests.testStepMoveRespectsCollectionAndRenumberedTarget
    /// @brief      Verify step move respects collection and renumbered target
    /// @details    Checks that `overrides.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testStepMoveRespectsCollectionAndRenumberedTarget()
    {
        let source = UUID(), destination = UUID(), unrelated = UUID()
        let child = KanbanCard(id: 1, word: "Read", listTitle: "Books")
        var steps = KanbanChecklist(title: "Sequence", style: .steps)
        XCTAssertTrue(steps.linkStep(child, owner: source, replacing: nil))
        XCTAssertTrue(steps.linkStep(child, owner: unrelated, replacing: nil))
        let card = KanbanCard(id: 2, word: "Study", listTitle: "Plan", checklists: [steps])
        var lists = [KanbanList(id: 3, title: "Plan", cards: [card])]
        var overrides = [steps.items[0].id: source]
        StepRelocation.redirect(in: &lists, owner: unrelated, source: source, oldID: 1,
                                destination: destination, newID: 9, overrides: &overrides)
        let updated = lists[0].cards[0].checklists[0]
        XCTAssertEqual(updated.items[0].content, .linkedCard(cardID: 9))
        XCTAssertEqual(updated.items[0].linkedCollectionID, destination)
        XCTAssertEqual(updated.items[1], steps.items[1])
        XCTAssertTrue(overrides.isEmpty)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testLinkedStepsUseQualifiedIDsRejectCyclesAndReflectReopening
    /// @brief      Verify linked steps use qualified I ds reject cycles and reflect reopening
    /// @details    Checks `steps.linkStep`, `previous.linkStep` and `target.parents.map` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testLinkedStepsUseQualifiedIDsRejectCyclesAndReflectReopening() throws
    {
        let home = UUID(), other = UUID()

        ///
        /// @fcn        ChecklistMigrationTests.testLinkedStepsUseQualifiedIDsRejectCyclesAndReflectReopening.source(_:_:)
        /// @brief      Resolve source
        /// @details    Uses `PlanningSearchResult`
        ///
        /// @param[in]  owner  Owner (UUID)
        /// @param[in]  card   Card to process
        ///
        /// @return     (PlanningSearchResult) source
        ///
        func source(_ owner: UUID, _ card: KanbanCard) -> PlanningSearchResult
        {
            PlanningSearchResult(weekKey: nil, collectionID: owner, collectionTitle: "Plans",
                                 listID: 1, listTitle: "Ideas", card: card)
        }


        var child = KanbanCard(id: 1, word: "Read", listTitle: "Ideas", checklists: [])
        var steps = KanbanChecklist(title: "Steps", style: .steps)
        XCTAssertTrue(steps.linkStep(child, owner: other, replacing: nil))
        let parent = KanbanCard(id: 1, word: "Prepare", listTitle: "Ideas", checklists: [steps])
        var previous = KanbanChecklist(title: "Steps", style: .steps)
        XCTAssertTrue(previous.linkStep(parent, owner: home, replacing: nil))
        let ancestor = KanbanCard(id: 2, word: "Plan", listTitle: "Ideas", checklists: [previous])

        ///
        /// @fcn        ChecklistMigrationTests.testLinkedStepsUseQualifiedIDsRejectCyclesAndReflectReopening.graph(_:)
        /// @brief      Resolve graph
        /// @details    Uses `StepWorkspace` and `source`
        ///
        /// @param[in]  owner  Owner (UUID)
        ///
        /// @return     (StepWorkspace) graph
        ///
        func graph(_ owner: UUID) -> StepWorkspace
        {
            StepWorkspace(owner: owner, cardID: 1, sources: [source(home, parent), source(home, ancestor), source(other, child)])
        }


        let target = graph(other)
        XCTAssertEqual(target.parents.map(\.card.word), ["Prepare"])
        XCTAssertEqual(target.excluded.count, 3)
        XCTAssertEqual(graph(home).target(steps.items[0])?.card.word, "Read")
        child.isTitleChecked = true
        XCTAssertEqual(graph(home).displaying(steps).completed, 1)
        child.isTitleChecked = false
        XCTAssertEqual(graph(home).displaying(steps).completed, 0)
        XCTAssertNil(StepWorkspace(owner: home, cardID: 1, sources: [source(home, parent)]).target(steps.items[0]))
    }
}

extension PlanningTemplateHistoryTests {
    ///
    /// @fcn        PlanningTemplateHistoryTests.testWeekCopyRemapsLocalDescriptionAndReservesDeletedTargets
    /// @brief      Verify week copy remaps local description and reserves deleted targets
    /// @details    Checks `value`, `PlanRichText.runs` and `template.collection.lists` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor func testWeekCopyRemapsLocalDescriptionAndReservesDeletedTargets() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let date = try XCTUnwrap(PlanningDate.date("2026-01-05", calendar: cal))
        var week = DatedPlanningWeek.make(for: date, calendar: cal)
        let day = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == week.dayListIDs["2026-01-05"] })
        let body = NSAttributedString(string: "See second")
        let link = try XCTUnwrap(DescriptionLink(body: body, range: NSRange(location: 4, length: 6)))
        let external = UUID()
        let encoded = try XCTUnwrap(link.replacing(in: body.string, with: DescriptionLink.item(week.collection.id, 42)))
        var runs = try XCTUnwrap(PlanRichText.runs(encoded))
        runs.append(.init(text: "External", italic: true, destination: DescriptionLink.item(external, 42)))
        runs.append(.init(text: "Photo", imageFileName: "photo.png", imageWidth: 0.5))
        let bodyWithExtras = PlanRichText.prefix + (try JSONEncoder().encode(runs)).base64EncodedString()
        week.collection.lists[day].cards = [
            KanbanCard(id: 41, word: "First", listTitle:"Monday", checklists:[], descriptionOverride:bodyWithExtras),
            KanbanCard(id: 42, word: "Second", listTitle:"Monday", checklists:[])]
        week.collection.savedCardIDs = [42]
        var template = try PlanningRoutineTemplate.capture(name:"Review", week:week, calendar:cal)
        let later = date.addingTimeInterval(7*86400)
        let result = try PlanningTemplateApplication.apply(template,to:.make(for:later,calendar:cal),date:later,calendar:cal,mode:.add)
        let cards = result.collection.lists.flatMap(\.cards)
        let first = try XCTUnwrap(cards.first { $0.word == "First" })
        let second = try XCTUnwrap(cards.first { $0.word == "Second" })
        let value = PlanRichText.runs(first.descriptionText)?.compactMap(\.destination).first
        XCTAssertEqual(value, DescriptionLink.item(result.collection.id, second.id))
        var expected = runs
        let localIndex = try XCTUnwrap(expected.firstIndex { $0.destination != nil })
        expected[localIndex].destination = DescriptionLink.item(result.collection.id, second.id)
        XCTAssertEqual(PlanRichText.runs(first.descriptionText), expected)
        XCTAssertEqual(template.collection.lists[day].cards.first?.descriptionOverride, bodyWithExtras)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let d = try XCTUnwrap(template.collection.lists.firstIndex { $0.cards.count == 2 })
        template.collection.lists[d].cards.removeLast()
        let remaining = template.collection.lists[d].cards
        try template.transferRoutineItems(remaining,from:d,to:d,copy:true,root:root)
        let reused = try XCTUnwrap(template.collection.lists[d].cards.last)
        XCTAssertGreaterThan(reused.id, 42)
        XCTAssertFalse(template.collection.savedCardIDs.contains(reused.id))
        XCTAssertEqual(KanbanList.reservedCardMaximum([KanbanList(id: 8, title: "Live", cards: remaining)]), 42)
    }
}

extension ChecklistMigrationTests {
    ///
    /// @fcn        ChecklistMigrationTests.testCrossCollectionStepSurvivesTargetDeletionAndReload
    /// @brief      Verify cross collection step survives target deletion and reload
    /// @details    Checks that `owner.emptyBoardRetiredIDs` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCrossCollectionStepSurvivesTargetDeletionAndReload() throws {
        var owner = PersonalCollection(title: "Other", kind: .list)
        let external = UUID()
        var steps = KanbanChecklist(title: "Steps", style: .steps)
        let child = KanbanCard(id: 8, word: "Original", listTitle: "Other")
        XCTAssertTrue(steps.linkStep(child, owner: owner.id, replacing: nil))
        let link = try XCTUnwrap(steps.items.first)
        let parent = KanbanCard(id: 2, word: "Parent", listTitle: "A", checklists: [steps])
        let maker = KanbanCard(id: 7, word: "Maker", listTitle: "Other",
                               checklists: [KanbanChecklist(title: "Steps", style: .steps)])
        owner.lists = [KanbanList(id: 4, title: "Other", cards: [maker, child])]

        ///
        /// @fcn        ChecklistMigrationTests.testCrossCollectionStepSurvivesTargetDeletionAndReload.target
        /// @brief      Resolve target
        /// @details    Uses `sources.append`
        ///
        /// @return     (String?) target when available
        ///
        @MainActor func target() -> String? {
            var sources = owner.lists[0].cards.map {
                PlanningSearchResult(weekKey: nil, collectionID: owner.id, collectionTitle: owner.title,
                                     listID: 4, listTitle: "Other", card: $0)
            }
            sources.append(PlanningSearchResult(weekKey: nil, collectionID: external, collectionTitle: "A",
                                                listID: 1, listTitle: "A", card: parent))
            return StepWorkspace(owner: external, cardID: 2, sources: sources).target(link)?.card.word
        }


        XCTAssertEqual(target(), "Original")
        var saved = Set<Int>()
        BoardContentDeletion.card(8, in: &owner.lists, savedCardIDs: &saved)
        XCTAssertNil(target())
        owner = try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(owner))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        _ = try StepCardCreation.append("Replacement", to: &owner, list: 0, parent: 0,
                                        checklist: 0, replacing: nil, root: root)
        XCTAssertNil(target())
        XCTAssertEqual(owner.lists[0].cards.last?.id, 9)
        owner.lists.append(KanbanList(id: 5, title: "Remaining", cards: []))
        BoardContentDeletion.list(4, in: &owner.lists, savedCardIDs: &saved)
        XCTAssertTrue(KanbanList.reservedCardIDs(owner.lists).isSuperset(of: [7, 8, 9]))
        owner.applyListDeletion([])
        owner = try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(owner))
        let retired = try XCTUnwrap(owner.emptyBoardRetiredIDs)
        let copy = ListCopying.copy(KanbanList(id: 1, title: "Source", cards: [child]),
                                    into: owner.lists, crossBoard: true, emptyBoardRetiredIDs: retired)
        XCTAssertEqual(copy.cards.first?.id, 10)
        owner.lists.append(copy)
        XCTAssertNil(owner.emptyBoardRetiredIDs)
        XCTAssertNil(target())
        XCTAssertTrue(KanbanList.reservedCardIDs(owner.lists).isSuperset(of: [7, 8, 9, 10]))
    }
}
