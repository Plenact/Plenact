// -------------------------------------------------------------------------------------------------
// @file       Fix02RoutineCopyTests.swift
// @brief      Routine copy tests
// @details    Checks that copied routines relink steps independently of insertion order
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

extension PlanningTemplateHistoryTests {
    ///
    /// @fcn        PlanningTemplateHistoryTests.testRoutineCopyRelinksStepsInEitherOrderAndKeepsCopiesIndependent
    /// @brief      Verify routine copy relinks steps in either order and keeps copies independent
    /// @details    Checks `group.id`, `identities.insert` and `step.content` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testRoutineCopyRelinksStepsInEitherOrderAndKeepsCopiesIndependent() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let date = try XCTUnwrap(PlanningDate.date("2026-01-05", calendar: calendar))
        var week = DatedPlanningWeek.make(for: date, calendar: calendar)
        let day = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == week.dayListIDs["2026-01-05"] })
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let steps = KanbanChecklist(title: "Steps", subtitle: "Setup", style: .steps, showsCompletedCount: false)
        week.collection.lists[day].cards = [
            KanbanCard(id: 7, word: "Parent", listTitle: "Monday", checklists: [steps])]
        _ = try StepCardCreation.append("Child", to: &week.collection, list: day, parent: 0,
                                        checklist: 0, replacing: nil, root: root)
        var routine = try PlanningRoutineTemplate.capture(name: "Review", week: week, calendar: calendar)
        let original = routine.collection.lists[day].cards
        var identities = Set([original[0].checklists[0].items[0].id])
        for offset in 1...2 {
            let target = (day + offset) % 7
            let batch = offset == 1 ? original : Array(original.reversed())
            try routine.transferRoutineItems(batch, from: day, to: target, copy: true, root: root)
            let cards = routine.collection.lists[target].cards
            let parent = try XCTUnwrap(cards.first { $0.word == "Parent" })
            let child = try XCTUnwrap(cards.first { $0.word == "Child" })
            let group = try XCTUnwrap(parent.checklists.first)
            let step = try XCTUnwrap(group.items.first)
            XCTAssertNotEqual(group.id, steps.id)
            XCTAssertTrue(identities.insert(step.id).inserted)
            XCTAssertEqual(step.content, .linkedCard(cardID: child.id))
            XCTAssertEqual(step.retainedCardID, child.id)
            XCTAssertEqual(step.linkedCollectionID, routine.collection.id)
            XCTAssertEqual(group.subtitle, "Setup")
            XCTAssertEqual(group.showsCompletedCount, false)
            XCTAssertEqual(group.style, .steps)
        }
        let finishedDay = (day + 1) % 7
        let finishedList = routine.collection.lists[finishedDay].id
        let position = try XCTUnwrap(routine.collection.lists[finishedDay].cards.firstIndex { $0.word == "Child" })
        routine.collection.lists[finishedDay].cards[position].isTitleChecked = true
        XCTAssertEqual(routine.collection.lists[day].cards, original)
        routine.collection.lists[day].cards.removeAll()
        let reopened = try JSONDecoder().decode(PlanningRoutineTemplate.self, from: JSONEncoder().encode(routine))
        let sources = reopened.collection.lists.flatMap { list in
            list.cards.map { PlanningSearchResult(weekKey: nil, collectionID: reopened.collection.id,
                collectionTitle: "Review", listID: list.id, listTitle: list.title, card: $0) }
        }
        for parent in sources where parent.card.word == "Parent" {
            let graph = StepWorkspace(owner: reopened.collection.id, cardID: parent.card.id, sources: sources)
            let group = try XCTUnwrap(parent.card.checklists.first)
            let step = try XCTUnwrap(group.items.first)
            XCTAssertEqual(graph.target(step)?.listID, parent.listID)
            XCTAssertEqual(graph.displaying(group).items.first?.isCompleted, parent.listID == finishedList)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testRoutineCopyPreservesOutsideLinksAndRemapsNestedAndRetainedSteps
    /// @brief      Verify routine copy preserves outside links and remaps nested and retained steps
    /// @details    Checks `items`, `copiedDetail.id` and `step.id` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testRoutineCopyPreservesOutsideLinksAndRemapsNestedAndRetainedSteps() throws {
        var routine = try XCTUnwrap(PlanningRoutineLibrary.seeded.templates.first { $0.kind == .week })
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let day = 0
        let title = routine.collection.lists[day].title
        let child = try XCTUnwrap(routine.collection.lists[day].cards.first)
        let external = UUID()
        var outside = KanbanChecklistItem(title: "External", content: .linkedCard(cardID: child.id))
        outside.linkedCollectionID = external
        let local = KanbanChecklistItem(title: "Local", content: .linkedCard(cardID: child.id))
        let nested = KanbanChecklist(title: "Inside", style: .steps, items: [local])
        let detail = KanbanChecklistActionDetail(description: "Instructions", checklists: [nested])
        var retained = KanbanChecklistItem(title: "Alternate", isCompleted: true, content: .actionDetail(detail))
        retained.retainedCardID = child.id
        retained.content = .standard
        let active = KanbanChecklistItem(title: "Detail", content: .actionDetail(detail))
        let group = KanbanChecklist(title: "Links", items: [outside, retained, active])
        let parent = KanbanCard(id: KanbanList.reservedCardMaximum(routine.collection.lists) + 1,
                                word: "Parent", listTitle: title, checklists: [group])
        routine.collection.lists[day].cards.append(parent)
        try routine.transferRoutineItems([parent, child], from: day, to: 1, copy: true, root: root)
        let copies = routine.collection.lists[1].cards.suffix(2)
        let newID = try XCTUnwrap(copies.last?.id)
        let items = try XCTUnwrap(copies.first?.checklists.first?.items)
        XCTAssertEqual(items[0].linkedCollectionID, external)
        XCTAssertEqual(items[0].content, outside.content)
        XCTAssertEqual(items[1].content, .standard)
        XCTAssertTrue(items[1].isCompleted)
        XCTAssertEqual(items[1].retainedCardID, newID)
        for item in items.dropFirst() {
            let copiedDetail = try XCTUnwrap(item.retainedDetail)
            XCTAssertNotEqual(copiedDetail.id, detail.id)
            let step = try XCTUnwrap(copiedDetail.checklists.first?.items.first)
            XCTAssertNotEqual(step.id, local.id)
            XCTAssertEqual(step.content, .linkedCard(cardID: newID))
        }
        XCTAssertEqual(items[2].content, .actionDetail(try XCTUnwrap(items[2].retainedDetail)))

        try routine.transferRoutineItems([parent], from: day, to: day, copy: true, root: root)
        let duplicate = try XCTUnwrap(routine.collection.lists[day].cards.last)
        XCTAssertEqual(duplicate.checklists[0].items[1].retainedCardID, child.id)
        try routine.transferRoutineItems([duplicate], from: day, to: 2, copy: false, root: root)
        XCTAssertEqual(routine.collection.lists[2].cards.last?.checklists, duplicate.checklists)
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testRoutineDayCopyEditDuplicateAndMoveLeaveSavedRoutineUnchanged
    /// @brief      Verify routine day copy edit duplicate and move leave saved routine unchanged
    /// @details    Checks `combined.dropFirst`, `draft.collection.lists` and `moving.id` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testRoutineDayCopyEditDuplicateAndMoveLeaveSavedRoutineUnchanged() throws {
        try isolated { defaults in
            let initial = try PlanningRoutineStore.load(from: defaults)
            var library = initial
            let index = try XCTUnwrap(library.templates.firstIndex { $0.kind == .week })
            library.defaultWeekID = library.templates[index].id
            let saved = try PlanningRoutineStore.save(library, baseline: initial, to: defaults)
            let original = saved.templates[index]
            var draft = original
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let monday = try XCTUnwrap(draft.collection.lists.firstIndex { $0.id == draft.weekdays[2] })
            let tuesday = try XCTUnwrap(draft.collection.lists.firstIndex { $0.id == draft.weekdays[3] })
            let wednesday = try XCTUnwrap(draft.collection.lists.firstIndex { $0.id == draft.weekdays[4] })
            var source = draft.collection.lists[monday]
            try PlanningTemplateItemCreation.append(.card, to: &source, allLists: draft.collection.lists,
                                                     root: root, title: "Copy check")
            source.cards[source.cards.count - 1].checklists = [KanbanChecklist(title: "Pack", items: ["Pack notebook"])]
            draft.collection.lists[monday] = source
            let existing = original.collection.lists[tuesday].cards
            try draft.transferRoutineItems(source.cards, from: monday, to: tuesday, copy: true, root: root)
            let combined = draft.collection.lists[tuesday].cards
            XCTAssertEqual(Array(combined.prefix(existing.count)), existing)
            XCTAssertEqual(combined.dropFirst(existing.count).map { $0.word }, source.cards.map { $0.word })

            let copied = try XCTUnwrap(combined.indices.last)
            draft.collection.lists[tuesday].cards[copied].word = "Tuesday check"
            draft.collection.lists[tuesday].cards[copied].checklists[0].items[0].title = "Pack charger"
            let edited = draft.collection.lists[tuesday].cards[copied]
            XCTAssertEqual(draft.collection.lists[monday], source)
            try draft.transferRoutineItems([edited], from: tuesday, to: tuesday, copy: true, root: root)
            let duplicate = try XCTUnwrap(draft.collection.lists[tuesday].cards.indices.last)
            draft.collection.lists[tuesday].cards[duplicate].word = "Wednesday check"
            let moving = draft.collection.lists[tuesday].cards[duplicate]
            XCTAssertNotEqual(moving.id, edited.id)
            try draft.transferRoutineItems([moving], from: tuesday, to: wednesday, copy: false, root: root)
            XCTAssertEqual(draft.collection.lists[tuesday].cards.count, combined.count)
            XCTAssertEqual(draft.collection.lists[tuesday].cards.last, edited)
            let destination = draft.collection.lists[wednesday].cards
            XCTAssertEqual(destination.count, original.collection.lists[wednesday].cards.count + 1)
            let moved = try XCTUnwrap(destination.last)
            XCTAssertEqual(moved.id, moving.id)
            XCTAssertEqual(moved.word, "Wednesday check")
            XCTAssertEqual(moved.checklists.first?.items.first?.title, "Pack charger")
            XCTAssertEqual(draft.collection.lists[monday], source)

            // Reload without publishing the draft. The actual Cancel dialog is a UI check.
            XCTAssertEqual(try PlanningRoutineStore.load(from: defaults), saved)
        }
    }
}

extension PlanSettingsTests {
    ///
    /// @fcn        PlanSettingsTests.testRoutineCopyMoveAndClockPreserveDaysAndDuration
    /// @brief      Verify routine copy move and clock preserve days and duration
    /// @details    Checks `updated.dueDate`, `week.routineMatches` and `copy.id` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRoutineCopyMoveAndClockPreserveDaysAndDuration() throws {
        var week = try XCTUnwrap(PlanningRoutineLibrary.seeded.templates.first { $0.id == PlanningRoutineLibrary.jmrID })
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == week.weekdays[2] })
        let target = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == week.weekdays[3] })
        let item = try XCTUnwrap(week.collection.lists[source].cards.first { $0.word == "Wake" })
        var later = item.startSchedule
        later.date = try XCTUnwrap(item.startDate).addingTimeInterval(1800)
        let updated = week.rescheduled(item, start: later)
        XCTAssertEqual(updated.dueDate, item.dueDate?.addingTimeInterval(1800))
        XCTAssertEqual(week.routineMatches(item, on: target).count, 1)
        try week.transferRoutineItems([item], from: source, to: target, copy: true, root: root)
        let copy = try XCTUnwrap(week.collection.lists[target].cards.last)
        XCTAssertNotEqual(copy.id, item.id)
        XCTAssertEqual(week.routineMatches(item, on: target).count, 2)
        XCTAssertEqual(week.calendar.component(.weekday, from: try XCTUnwrap(copy.startDate)), 3)
        XCTAssertEqual(week.routineMatches(item, on: source), [item])
        try week.transferRoutineItems([copy], from: target, to: source, copy: false, root: root)
        XCTAssertEqual(week.collection.lists[source].cards.last?.id, copy.id)
        XCTAssertEqual(week.collection.lists[source].cards.last?.startDate, item.startDate)
        XCTAssertEqual(week.routineMatches(item, on: target).count, 1)
        XCTAssertTrue(GuidedRoutineDraft.canPublish(week))
    }
}
