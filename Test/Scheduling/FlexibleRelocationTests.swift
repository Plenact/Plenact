// -------------------------------------------------------------------------------------------------
// @file       FlexibleRelocationTests.swift
// @brief      Flexible relocation tests
// @details    Checks bounds and open scheduling intentions when flexible items move
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.flexible(_:_:)
    /// @brief      Resolve flexible for ScheduleRelocationTests
    /// @details    Sets `card`, `anchor` and `card.startSchedule` before returning
    ///
    /// @param[in]  format  Format (ItemPresentation)
    /// @param[in]  phrase  Phrase (PlenactSchedule.Expression)
    ///
    /// @return     (KanbanCard) flexible
    ///
    /// @throws     Propagates errors from the throwing calls in flexible
    ///
    func flexible(_ format: ItemPresentation, _ phrase: PlenactSchedule.Expression) throws -> KanbanCard {
        var card = try timed(format)
        let anchor = try day("2026-12-01")
        card.startSchedule = PlenactSchedule()
        card.finishSchedule = PlenactSchedule()
        card.startSchedule.intent.when = .resolve(phrase, on: anchor, calendar: calendar)
        card.startSchedule.intent.period = .afterWork
        card.startSchedule.intent.importance = .moderate
        card.startSchedule.intent.flexibility = .veryFlexible
        card.startSchedule.intent.commitment = .tentative
        card.startSchedule.intent.context = "Call after work"
        card.finishSchedule.intent.when = .resolve(.someday, on: anchor, calendar: calendar)
        card.finishSchedule.intent.context = "No firm deadline"
        card.planReminder?.timeOnlyDay = try day("2026-12-02")
        card.planReminder?.dateOnlyTimeMinutes = 1020
        return card
    }


    ///
    /// @fcn        ScheduleRelocationTests.testEveryFlexibleExpressionPreservesBoundsAndOpenIntentions
    /// @brief      Verify every flexible expression preserves bounds and open intentions
    /// @details    Checks that `move.offersSchedule` is false and `move.shifted` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testEveryFlexibleExpressionPreservesBoundsAndOpenIntentions() throws {
        for format in formats {
            for phrase in PlenactSchedule.Expression.allCases {
                let card = try flexible(format, phrase)
                let (lists, move) = try board(card, destination: day("2027-01-06"))
                XCTAssertFalse(move.offersSchedule)
                XCTAssertNil(move.shifted)
                let result = try applied(move, to: lists, schedule: nil)
                XCTAssertEqual(result.startSchedule, card.startSchedule, phrase.title)
                XCTAssertEqual(result.finishSchedule, card.finishSchedule, phrase.title)
                XCTAssertEqual(result.planReminder, card.planReminder)
                XCTAssertNil(result.startDate)
                XCTAssertNil(result.dueDate)
                XCTAssertFalse(result.hasWindow(on: try day("2027-01-06"), calendar: calendar))
            }
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testFlexibleCaptureOnlyProposesUnambiguousDifferentDay
    /// @brief      Verify flexible capture only proposes unambiguous different day
    /// @details    Checks `proposed.map`,
    ///             `StartDatePlacement.Destination.followStart.needsConfirmation` and
    ///             `StartDatePlacement.Destination.manual` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFlexibleCaptureOnlyProposesUnambiguousDifferentDay() throws {
        let anchor = try day("2026-12-01")
        for phrase in PlenactSchedule.Expression.allCases {
            var draft = QuickCaptureSchedule(start: nil, stop: nil)
            draft.startIntent.when = .resolve(phrase, on: anchor, calendar: calendar)
            let proposed = WeekToolbarDateContext.proposedDay(schedule: draft, sourceDay: anchor, calendar: calendar)
            XCTAssertEqual(proposed.map { PlanningDate.key($0, calendar: calendar) },
                           phrase == .tomorrow ? "2026-12-02" : nil, phrase.title)
            if let proposed {
                XCTAssertFalse(StartDatePlacement.Destination.followStart.needsConfirmation(for: proposed, calendar: calendar))
                XCTAssertTrue(StartDatePlacement.Destination.manual(keeping: anchor).needsConfirmation(for: proposed, calendar: calendar))
            }
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testMovingExactStartPreservesFlexibleFinish
    /// @brief      Verify moving exact start preserves flexible finish
    /// @details    Checks `result.startDate` and `result.finishSchedule` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMovingExactStartPreservesFlexibleFinish() throws {
        var card = try timed(.note)
        card.finishSchedule = try flexible(.note, .soon).finishSchedule
        let (lists, move) = try board(card, destination: day("2026-12-02"))
        let result = try applied(move, to: lists, schedule: XCTUnwrap(move.shifted))
        XCTAssertEqual(result.startDate, try day("2026-12-02", hour: 16))
        XCTAssertEqual(result.finishSchedule, card.finishSchedule)
    }
}
