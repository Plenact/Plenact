// -------------------------------------------------------------------------------------------------
// @file       ExpectedWindowRelocationTests.swift
// @brief      Expected window relocation tests
// @details    Checks whether removing times also clears the expected flag after a save and reload
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testRemovingTimesClearsExpectedFlagThroughBoardCommitAndReload
    /// @brief      Verify removing times clears expected flag through board commit and reload
    /// @details    Checks that `draft.startSchedule.intent.expected` is nil and
    ///             `restored.startSchedule.intent.expected` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRemovingTimesClearsExpectedFlagThroughBoardCommitAndReload() throws {
        let date = try day("2026-12-02")
        for format in formats {
            let lower = try timed(.card, id: 1, hour: 8)
            let upper = try timed(.card, id: 2, hour: 11)
            let card = try timed(format, expected: true)
            var (lists, move) = try board(card, destination: date)
            lists[1].cards = [lower, upper]
            move.conflict = try XCTUnwrap(DayDropReschedule(source: [lower, upper, card],
                proposed: [lower, card, upper], movedCardID: card.id, ownerID: owner,
                listID: 11, day: date, calendar: calendar))
            move.conflict?.originListID = 10
            let draft = try XCTUnwrap(move.untimed)
            XCTAssertNil(draft.startSchedule.intent.expected)
            let result = try XCTUnwrap(move.applying(to: lists, owner: owner, schedule: draft, chronological: true))
            let saved = try XCTUnwrap(result[1].cards.first { $0.id == card.id })
            var restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(saved))
            XCTAssertEqual(restored.startSchedule, draft.startSchedule)
            XCTAssertEqual(restored.finishSchedule, draft.finishSchedule)
            XCTAssertNil(restored.startSchedule.intent.expected)
            XCTAssertEqual(restored.planReminder, card.planReminder)
            XCTAssertTrue(try alerts(restored, on: date).isEmpty)
            restored.startSchedule.kind = .dateAndTime
            restored.finishSchedule.kind = .dateAndTime
            restored.startDate = try day("2026-12-02", hour: 9)
            restored.dueDate = try day("2026-12-02", hour: 10)
            XCTAssertNil(restored.expectedWindow, "Restoring ordinary times must not revive an arrival window")
        }
    }
}

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testExpectedWindowKeepShiftEditAndInvalidRange
    /// @brief      Verify expected window keep shift edit and invalid range
    /// @details    Checks that `dateOnlyFinish.startSchedule.intent.expected` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testExpectedWindowKeepShiftEditAndInvalidRange() throws {
        for format in formats {
            let card = try timed(format, expected: true)
            let (lists, move) = try board(card, destination: day("2027-01-06"))
            let kept = try applied(move, to: lists, schedule: nil)
            XCTAssertEqual(kept.expectedWindow, card.expectedWindow)
            var draft = try XCTUnwrap(move.shifted)
            let shifted = try applied(move, to: lists, schedule: draft)
            let window = try XCTUnwrap(shifted.expectedWindow)
            XCTAssertEqual(window.start, try day("2027-01-06", hour: 16))
            XCTAssertEqual(window.finish, try day("2027-01-06", hour: 18))
            XCTAssertEqual(shifted.startSchedule.intent, card.startSchedule.intent)
            XCTAssertEqual(shifted.finishSchedule.intent, card.finishSchedule.intent)
            XCTAssertEqual(window.phase(at: window.start), .open)
            XCTAssertEqual(window.phase(at: window.finish), .ended)
            draft.dueDate = draft.startDate
            XCTAssertNil(move.applying(to: lists, owner: owner, schedule: draft, chronological: true))
            draft.dueDate = try day("2027-01-06", hour: 20)
            let revised = try applied(move, to: lists, schedule: draft)
            XCTAssertEqual(revised.expectedWindow?.finish, draft.dueDate)
            draft.dueDateKind = .date
            let dateOnlyFinish = try applied(move, to: lists, schedule: draft)
            XCTAssertNil(dateOnlyFinish.startSchedule.intent.expected)
            XCTAssertEqual(dateOnlyFinish.startSchedule.intent.context, card.startSchedule.intent.context)
        }
    }
}

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testSuggestedDropKeepsWindowDurationAndRejectedSaveLeavesOriginal
    /// @brief      Verify suggested drop keeps window duration and rejected save leaves original
    /// @details    Checks `finish.timeIntervalSince`, `drop.saving` and `week.collection.lists`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSuggestedDropKeepsWindowDurationAndRejectedSaveLeavesOriginal() throws {
        let date = try day("2026-12-01")
        for format in formats {
            let moving = try timed(format, expected: true)
            let lower = try timed(.card, id: 1, hour: 7)
            let upper = try timed(.card, id: 2, hour: 13)
            let source = [lower, upper, moving]
            var week = DatedPlanningWeek.make(for: date, calendar: calendar)
            let listID = try XCTUnwrap(week.dayListIDs["2026-12-01"])
            let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == listID })
            week.collection.lists[index].cards = source
            let drop = try XCTUnwrap(DayDropReschedule(source: source, proposed: [lower, moving, upper],
                movedCardID: moving.id, ownerID: week.id, listID: listID, day: date, calendar: calendar))
            let start = try XCTUnwrap(drop.suggestedTime)
            let finish = drop.initialFinish
            XCTAssertEqual(finish.timeIntervalSince(start), 7200)
            XCTAssertNil(drop.saving(in: week, start: start, finish: finish) { _ in false })
            XCTAssertEqual(week.collection.lists[index].cards, source)
            let saved = try XCTUnwrap(drop.saving(in: week, start: start, finish: finish) { _ in true })
            let result = saved.collection.lists[index].cards
            XCTAssertEqual(result.map(\.id), [lower.id, moving.id, upper.id])
            XCTAssertEqual(result[1].expectedWindow, ExpectedWindow(start: start, finish: finish))
            XCTAssertEqual(result[1].startSchedule.intent, moving.startSchedule.intent)
            XCTAssertEqual(result[1].finishSchedule.intent, moving.finishSchedule.intent)
            XCTAssertEqual(try alerts(result[1], on: date).first?.anchor, start)
        }
    }
}
