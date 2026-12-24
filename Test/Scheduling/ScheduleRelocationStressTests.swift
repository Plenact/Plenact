// -------------------------------------------------------------------------------------------------
// @file       ScheduleRelocationStressTests.swift
// @brief      Schedule relocation stress tests
// @details    Exercises repeated transfers across weeks and Library collections
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.schedules(_:)
    /// @brief      Three exact precisions, nine flexible expressions and the Expected Window
    /// @details    Uses `PlenactSchedule.Expression.allCases` and `values.append`
    ///
    /// @param[in]  format  Format (ItemPresentation)
    ///
    /// @return     ([KanbanCard]) schedules
    ///
    /// @throws     Propagates errors from the throwing calls in schedules
    ///
    func schedules(_ format: ItemPresentation) throws -> [KanbanCard] {
        var date = try timed(format)
        date.startDateKind = .date
        date.dueDateKind = .date
        date.planReminder?.dateOnlyTimeMinutes = 600
        var clock = try timed(format)
        clock.startDateKind = .time
        clock.dueDateKind = .time
        var values = [date, clock, try timed(format), try timed(format, expected: true)]
        for phrase in PlenactSchedule.Expression.allCases {
            values.append(try flexible(format, phrase))
        }
        return values
    }


    ///
    /// @fcn        ScheduleRelocationTests.testRepeatedScheduleRelocationAcrossWeeksAndLibrary
    /// @brief      Verify repeated schedule relocation across weeks and library
    /// @details    Checks `count`, `actual.cards` and `bookmarks` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRepeatedScheduleRelocationAcrossWeeksAndLibrary() throws {
        let names = ["On the Table", "In the Queue", "Scheduled", BrewSpace.title]
        var destinations = names.map { DefaultListTutorial.makeStarter(title: $0) }
        destinations.append(PersonalCollection(title: "Reading", kind: .list))
        destinations.append(PersonalCollection(title: "Work", kind: .board))
        for key in ["2026-11-24", "2027-01-05"] {
            let week = DatedPlanningWeek.make(for: try day(key), calendar: calendar)
            destinations.append(week.collection)
        }
        let linkOwner = try XCTUnwrap(destinations.firstIndex { $0.title == "Work" })
        destinations[linkOwner].lists[1].cards = [KanbanCard(id: 99, word: "Child", listTitle: "In progress")]
        var step = KanbanChecklistItem(title: "Child", content: .linkedCard(cardID: 99))
        step.linkedCollectionID = destinations[linkOwner].id
        let count = 1000
        try PerformanceFixture.measure("relocate", count) {
            var completed = 0
            let cases = try formats.flatMap { try schedules($0) }
            XCTAssertGreaterThanOrEqual(count / cases.count, destinations.count + 1)
            for (caseIndex, sample) in cases.enumerated() {
                var original = sample
                original.checklists = [KanbanChecklist(title: "Steps", style: .steps, items: [step])]
                original.completionEvents = [ItemCompletionEvent(id: UUID(), completedAt: try day("2026-11-01"))]
                var lists = [KanbanList(id: 10, title: "Tuesday", cards: [original])]
                var saved: Set<Int> = [original.id]
                var owners = destinations
                var source: UUID?
                var live = original
                // Each case completes a full circuit before the remaining repetitions.
                let iterations = count / cases.count + (caseIndex < count % cases.count ? 1 : 0)
                for index in 0..<iterations {
                    let route = index % (owners.count + 1)
                    let target = route == owners.count ? nil : owners[route]
                    let list = try XCTUnwrap(target?.lists.first ?? lists.first)
                    let destination = CardMoveDestination(collectionID: target?.id,
                        listID: list.id, title: list.title, group: "Plans")
                    let moved = try CrossBoardCardMovement.move(live, from: source, to: destination,
                        week: &lists, collections: &owners, saved: &saved)
                    source = target?.id
                    let actual = target == nil ? lists[0] : owners[route].lists[0]
                    let bookmarks = target == nil ? saved : owners[route].savedCardIDs
                    XCTAssertEqual(actual.cards, [moved])
                    XCTAssertEqual(bookmarks, [moved.id])
                    XCTAssertEqual(owners.reduce(saved.count) { $0 + $1.savedCardIDs.count }, 1)
                    XCTAssertEqual((lists + owners.flatMap(\.lists)).flatMap(\.cards).filter { $0.id != 99 }.count, 1)
                    XCTAssertEqual(owners[linkOwner].lists[1].cards, destinations[linkOwner].lists[1].cards)
                    live = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(moved))
                    XCTAssertEqual(live.id, original.id)
                    XCTAssertEqual(live.createdAt, original.createdAt)
                    XCTAssertEqual(live.presentation, original.presentation)
                    XCTAssertEqual(live.startSchedule, original.startSchedule)
                    XCTAssertEqual(live.finishSchedule, original.finishSchedule)
                    XCTAssertEqual(live.planReminder, original.planReminder)
                    XCTAssertEqual(live.completionEvents, original.completionEvents)
                    XCTAssertEqual(live.checklists, original.checklists)
                    completed += 1
                }
            }
            XCTAssertEqual(completed, count)
        }
    }
}

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testRepeatedBoardShiftsKeepWallClockAndReminderIdentity
    /// @brief      Verify repeated board shifts keep wall clock and reminder identity
    /// @details    Checks `lists`, `calendar.isDate` and `calendar.component` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRepeatedBoardShiftsKeepWallClockAndReminderIdentity() throws {
        for format in formats {
            let original = try timed(format, expected: true)
            var lists = [KanbanList(id: 10, title: "Tuesday", cards: [original]),
                         KanbanList(id: 11, title: "Wednesday", cards: [])]
            let dates = try ["2026-12-01", "2026-12-02"].map { try day($0) }
            let originalEvents = try alerts(original, on: dates[0])
            for round in 0..<100 {
                let destination = (round + 1) % 2
                let move = try XCTUnwrap(BoardListMove(cardID: original.id,
                    target: .init(listID: lists[destination].id, beforeCardID: nil),
                    lists: lists, owner: owner, day: dates[destination], calendar: calendar))
                lists = try XCTUnwrap(move.applying(to: lists, owner: owner,
                    schedule: XCTUnwrap(move.shifted), chronological: true))
                XCTAssertTrue(lists[1 - destination].cards.isEmpty)
                XCTAssertEqual(lists[destination].cards.count, 1)
                let saved = try XCTUnwrap(lists[destination].cards.first)
                let window = try XCTUnwrap(saved.expectedWindow)
                XCTAssertTrue(calendar.isDate(window.start, inSameDayAs: dates[destination]))
                XCTAssertEqual(calendar.component(.hour, from: window.start), 16)
                XCTAssertEqual(window.finish.timeIntervalSince(window.start), 7200)
                XCTAssertEqual(saved.startSchedule.intent, original.startSchedule.intent)
                XCTAssertEqual(saved.finishSchedule.intent, original.finishSchedule.intent)
                let events = try alerts(saved, on: dates[destination])
                XCTAssertEqual(events.count, originalEvents.count)
                if destination == 0 { XCTAssertEqual(events, originalEvents) }
                else { XCTAssertTrue(Set(events.map(\.id)).isDisjoint(with: originalEvents.map(\.id))) }
            }
        }
    }
}
