// -------------------------------------------------------------------------------------------------
// @file       ScheduleRelocationTests.swift
// @brief      Shared scheduling relocation fixtures and tests
// @details    Exercises moves between weeks and Library collections with dated items
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

///
/// Schedule relocation tests
///
/// @section    Purpose
///     Exercise schedule relocation with `testShiftOvernightAcrossLeapDayAndBothClockChanges` and
///     `testDateFirstAndManualCaptureAcrossYearBoundary`
///
@MainActor
final class ScheduleRelocationTests: XCTestCase {
    let owner = UUID()
    let formats: [ItemPresentation] = [.card, .note]

    ///
    /// @fcn        ScheduleRelocationTests.calendar
    /// @brief      Resolve calendar for ScheduleRelocationTests
    /// @details    Returns `PerformanceFixture().calendar`
    ///
    /// @return     (Calendar) calendar
    ///
    var calendar: Calendar { PerformanceFixture().calendar }

    ///
    /// @fcn        ScheduleRelocationTests.day(_:hour:)
    /// @brief      Resolve day for ScheduleRelocationTests
    /// @details    Uses `PlanningDate.date` and `calendar.date`
    ///
    /// @param[in]  key   Lookup key
    /// @param[in]  hour  Hour (Int)
    ///
    /// @return     (Date) day
    ///
    /// @throws     Propagates errors from the throwing calls in day
    ///
    func day(_ key: String, hour: Int = 0) throws -> Date {
        let date = try XCTUnwrap(PlanningDate.date(key, calendar: calendar))
        return try XCTUnwrap(calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date))
    }


    ///
    /// @fcn        ScheduleRelocationTests.timed(_:expected:id:hour:)
    /// @brief      Resolve timed for ScheduleRelocationTests
    /// @details    Sets `card`, `card.startDate` and `card.startDateKind` before returning
    ///
    /// @param[in]  format    Format (ItemPresentation)
    /// @param[in]  expected  Expected (Bool)
    /// @param[in]  id        Identifier of the target
    /// @param[in]  hour      Hour (Int)
    ///
    /// @return     (KanbanCard) timed
    ///
    /// @throws     Propagates errors from the throwing calls in timed
    ///
    func timed(_ format: ItemPresentation, expected: Bool = false, id: Int = 3, hour: Int = 16) throws -> KanbanCard {
        var card = KanbanCard(id: id, word: "Delivery", listTitle: "Tuesday",
                              presentation: format, createdAt: try day("2026-12-01"))
        card.startDate = try day("2026-12-01", hour: hour)
        card.startDateKind = .dateAndTime
        card.dueDate = try day("2026-12-01", hour: hour + 2)
        card.dueDateKind = .dateAndTime
        card.startSchedule.intent.expected = expected ? true : nil
        card.startSchedule.intent.context = "Use side entrance"
        card.startSchedule.intent.importance = .essential
        card.startSchedule.intent.commitment = .confirmed
        card.startSchedule.intent.flexibility = .somewhatFlexible
        card.finishSchedule.intent.context = "Before closing"
        card.finishSchedule.intent.commitment = .tentative
        var reminder = PlanItemReminder(mode: .alarm, followUpMinutes: 15)
        reminder.startReminderMinutes = [0, 15, 60]
        card.planReminder = reminder
        return card
    }


    ///
    /// @fcn        ScheduleRelocationTests.board(_:destination:)
    /// @brief      Resolve board for ScheduleRelocationTests
    /// @details    Sets `lists` and `move` before returning
    ///
    /// @param[in]  card         Card to process
    /// @param[in]  destination  Destination (Date)
    ///
    /// @return     (([KanbanList], BoardListMove)) board
    ///
    /// @throws     Propagates errors from the throwing calls in board
    ///
    func board(_ card: KanbanCard, destination: Date) throws -> ([KanbanList], BoardListMove) {
        let lists = [KanbanList(id: 10, title: "Tuesday", cards: [card]),
                     KanbanList(id: 11, title: "Wednesday", cards: [])]
        let move = try XCTUnwrap(BoardListMove(cardID: card.id, target: .init(listID: 11, beforeCardID: nil),
            lists: lists, owner: owner, day: destination, calendar: calendar))
        return (lists, move)
    }


    ///
    /// @fcn        ScheduleRelocationTests.applied(_:to:schedule:)
    /// @brief      Resolve applied for ScheduleRelocationTests
    /// @details    Uses `move.applying`
    ///
    /// @param[in]  move      Move (BoardListMove)
    /// @param[in]  lists     Lists ([KanbanList])
    /// @param[in]  schedule  Schedule (KanbanCard?)
    ///
    /// @return     (KanbanCard) applied
    ///
    /// @throws     Propagates errors from the throwing calls in applied
    ///
    func applied(_ move: BoardListMove, to lists: [KanbanList], schedule: KanbanCard?) throws -> KanbanCard {
        let result = try XCTUnwrap(move.applying(to: lists, owner: owner, schedule: schedule, chronological: true))
        XCTAssertTrue(result[0].cards.isEmpty)
        XCTAssertEqual(result[1].cards.count, 1)
        let moved = try XCTUnwrap(result[1].cards.first)
        XCTAssertEqual(moved.id, move.original.id)
        XCTAssertEqual(moved.createdAt, move.original.createdAt)
        XCTAssertEqual(moved.presentation, move.original.presentation)
        XCTAssertEqual(moved.listTitle, lists[1].title)
        return try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(moved))
    }
}


extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testShiftOvernightAcrossLeapDayAndBothClockChanges
    /// @brief      Verify shift overnight across leap day and both clock changes
    /// @details    Checks `saved.expectedWindow?.start`, `saved.expectedWindow?.finish` and
    ///             `saved.startSchedule.intent` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testShiftOvernightAcrossLeapDayAndBothClockChanges() throws {
        for (from, destination, following) in [
            ("2026-12-01", "2026-12-31", "2027-01-01"),
            ("2028-02-25", "2028-02-28", "2028-02-29"),
            ("2026-03-04", "2026-03-07", "2026-03-08"),
            ("2026-10-28", "2026-10-31", "2026-11-01")
        ] {
            for format in formats {
                var card = try timed(format, expected: true)
                card.startDate = try day(from, hour: 22)
                card.dueDate = card.startDate?.addingTimeInterval(6 * 3600)
                let (lists, move) = try board(card, destination: day(destination))
                let saved = try applied(move, to: lists, schedule: XCTUnwrap(move.shifted))
                XCTAssertEqual(saved.expectedWindow?.start, try day(destination, hour: 22))
                XCTAssertEqual(saved.expectedWindow?.finish, try day(following, hour: 4))
                XCTAssertEqual(saved.startSchedule.intent, card.startSchedule.intent)
                XCTAssertEqual(saved.finishSchedule.intent, card.finishSchedule.intent)
            }
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testDateFirstAndManualCaptureAcrossYearBoundary
    /// @brief      Verify date first and manual capture across year boundary
    /// @details    Checks `calendar.isDate`, `StartDatePlacement.Destination.manual` and
    ///             `cards.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDateFirstAndManualCaptureAcrossYearBoundary() throws {
        let from = try day("2026-12-29"), target = try day("2027-01-06")
        let week = DatedPlanningWeek.make(for: from, calendar: calendar)
        let sourceID = try XCTUnwrap(week.list(on: from)?.id)
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
        for format in formats {
            var schedule = QuickCaptureSchedule(start: try day("2027-01-06", hour: 16),
                stop: try day("2027-01-06", hour: 18), includesTime: true)
            schedule.startIntent.expected = true
            let proposed = try XCTUnwrap(WeekToolbarDateContext.proposedDay(schedule: schedule,
                sourceDay: from, calendar: calendar))
            XCTAssertTrue(calendar.isDate(proposed, inSameDayAs: target))
            XCTAssertTrue(StartDatePlacement.Destination.manual(keeping: from).needsConfirmation(for: proposed, calendar: calendar))
            let submission = QuickCaptureSubmission(listID: sourceID, title: "Delivery", body: "",
                subtitle: "", presentation: format, actions: [], attachments: [], schedule: schedule)
            for selection in [proposed, nil] {
                let result = try WeekToolbarCaptureCreation.make(submission, source: week, selectedDay: selection, document: document)
                let cards = try XCTUnwrap(result.week.list(on: selection == nil ? from : target)?.cards)
                XCTAssertEqual(cards.count, 1)
                XCTAssertEqual(cards.first?.presentation, format)
                XCTAssertEqual(cards.first?.expectedWindow?.start, schedule.start)
                XCTAssertEqual(cards.first?.expectedWindow?.finish, schedule.stop)
            }
            XCTAssertTrue(week.collection.lists.flatMap(\.cards).isEmpty)
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testCancelStaleChangesAndWrongOwnerLeaveBothListsUnchanged
    /// @brief      Verify cancel stale changes and wrong owner leave both lists unchanged
    /// @details    Checks `source`, `move.applying` and `current` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCancelStaleChangesAndWrongOwnerLeaveBothListsUnchanged() throws {
        let card = try timed(.note, expected: true)
        let (source, move) = try board(card, destination: day("2026-12-02"))
        let shifted = try XCTUnwrap(move.shifted)
        XCTAssertEqual(source[0].cards, [card])
        XCTAssertTrue(source[1].cards.isEmpty)
        XCTAssertNil(move.applying(to: source, owner: UUID(), schedule: shifted, chronological: false))
        var current = source
        current[0].cards[0].startSchedule.intent.context = "Changed during confirmation"
        let before = current
        XCTAssertNil(move.applying(to: current, owner: owner, schedule: shifted, chronological: true))
        XCTAssertEqual(current, before)
    }
}
