// -------------------------------------------------------------------------------------------------
// @file       ReminderRelocationTests.swift
// @brief      Reminder relocation tests
// @details    Verifies alerts, alarms and follow-ups after keeping or shifting a schedule
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.alerts(_:on:)
    /// @brief      Resolve alerts for ScheduleRelocationTests
    /// @details    Uses `PlanReminderPlanner.events`
    ///
    /// @param[in]  card  Card to process
    /// @param[in]  date  Date used for the operation
    ///
    /// @return     ([PlanReminderEvent]) alerts
    ///
    /// @throws     Propagates errors from the throwing calls in alerts
    ///
    func alerts(_ card: KanbanCard, on date: Date?) throws -> [PlanReminderEvent] {
        let item = PlanReminderItem(source: PlanningSearchResult(weekKey: nil, collectionID: owner,
            collectionTitle: "Week", listID: 11, listTitle: card.listTitle, card: card), day: date)
        var preferences = PlanReminderPreferences()
        preferences.enabled = true
        return PlanReminderPlanner.events(items: [item], preferences: preferences,
            now: try day("2026-11-01"), calendar: calendar)
    }


    ///
    /// @fcn        ScheduleRelocationTests.testShiftReplacesEarlyAlertsAlarmAndFollowUpWhileKeepRetainsTimes
    /// @brief      Verify shift replaces early alerts alarm and follow up while keep retains times
    /// @details    Checks `alerts`, `next.map` and `moved.planReminder` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testShiftReplacesEarlyAlertsAlarmAndFollowUpWhileKeepRetainsTimes() throws {
        let from = try day("2026-12-01"), to = try day("2026-12-02")
        for format in formats {
            for expected in [true, false] {
                let card = try timed(format, expected: expected)
                let (lists, move) = try board(card, destination: to)
                let previous = try alerts(card, on: from)
                let kept = try applied(move, to: lists, schedule: nil)
                XCTAssertEqual(try alerts(kept, on: to).map(\.id), previous.map(\.id))
                let moved = try applied(move, to: lists, schedule: XCTUnwrap(move.shifted))
                let next = try alerts(moved, on: to)
                let opening = try day("2026-12-02", hour: 16)
                XCTAssertEqual(next.map(\.date), [-3600, -900, 0, 8100].map { opening.addingTimeInterval($0) })
                XCTAssertEqual(next.map(\.phase), [.upcoming, .upcoming, .scheduled, .followUp])
                XCTAssertEqual(next.map(\.usesAlarm), [false, false, true, false])
                XCTAssertTrue(Set(previous.map(\.id)).isDisjoint(with: next.map(\.id)))
                XCTAssertEqual(Set(next.map(\.id)).count, 4)
                XCTAssertEqual(moved.planReminder, card.planReminder)
            }
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testTimeOnlyFollowsOwnerAndDateOnlyUsesChosenClock
    /// @brief      Verify time only follows owner and date only uses chosen clock
    /// @details    Checks that `move.shifted` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTimeOnlyFollowsOwnerAndDateOnlyUsesChosenClock() throws {
        let target = try day("2026-12-02")
        for format in formats {
            var clock = try timed(format)
            clock.startDateKind = .time
            clock.dueDateKind = .time
            let (lists, move) = try board(clock, destination: target)
            XCTAssertNil(move.shifted)
            let moved = try applied(move, to: lists, schedule: nil)
            XCTAssertEqual(moved.startSchedule, clock.startSchedule)
            XCTAssertEqual(try alerts(moved, on: target).first?.anchor, try day("2026-12-02", hour: 16))
            XCTAssertTrue(try alerts(moved, on: nil).isEmpty)

            var dated = try timed(format)
            dated.startDateKind = .date
            dated.dueDateKind = .date
            dated.planReminder?.dateOnlyTimeMinutes = 540
            let (source, change) = try board(dated, destination: target)
            let shifted = try applied(change, to: source, schedule: XCTUnwrap(change.shifted))
            XCTAssertEqual(try alerts(shifted, on: nil).first?.anchor, try day("2026-12-02", hour: 9))
            XCTAssertEqual(shifted.startDateKind, .date)
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testFlexibleReminderStaysAnchoredAndBrewPausesUntilReturn
    /// @brief      Verify flexible reminder stays anchored and brew pauses until return
    /// @details    Checks `paused.planReminder`, `PlanReminderPlanner.items` and `events.count`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFlexibleReminderStaysAnchoredAndBrewPausesUntilReturn() throws {
        var preferences = PlanReminderPreferences()
        preferences.enabled = true
        let now = try day("2026-12-01")
        for format in formats {
            let card = try flexible(format, .soon)
            var lists = [KanbanList(id: 10, title: "Tuesday", cards: [card])]
            var saved: Set<Int> = [card.id]
            var library = BrewSpace.includingDestination([PersonalCollection(title: "Inbox", kind: .list)])
            let brew = try XCTUnwrap(BrewSpace.available(in: library))
            let inbox = try XCTUnwrap(library.first { !$0.isBrew })

            ///
            /// @fcn        ScheduleRelocationTests.testFlexibleReminderStaysAnchoredAndBrewPausesUntilReturn.transfer(_:from:to:)
            /// @brief      Resolve transfer
            /// @details    Uses `CrossBoardCardMovement.move`
            ///
            /// @param[in]  item         Item (KanbanCard)
            /// @param[in]  from         From (UUID?)
            /// @param[in]  destination  Destination (PersonalCollection)
            ///
            /// @return     (KanbanCard) transfer
            ///
            /// @throws     Propagates errors from the throwing calls in transfer
            ///
            func transfer(_ item: KanbanCard, from: UUID?, to destination: PersonalCollection) throws -> KanbanCard {
                try CrossBoardCardMovement.move(item, from: from,
                    to: CardMoveDestination(collectionID: destination.id, listID: destination.lists[0].id,
                        title: destination.title, group: "Plans"), week: &lists, collections: &library, saved: &saved)
            }


            let paused = try transfer(card, from: nil, to: brew)
            XCTAssertEqual(paused.planReminder, card.planReminder)
            XCTAssertTrue(PlanReminderPlanner.items(document: nil, library: library).isEmpty)
            let active = try transfer(paused, from: brew.id, to: inbox)
            let items = PlanReminderPlanner.items(document: nil, library: library)
            let events = PlanReminderPlanner.events(items: items, preferences: preferences, now: now, calendar: calendar)
            XCTAssertEqual(events.count, 4)
            XCTAssertTrue(events.allSatisfy { $0.target.ownerID == inbox.id && $0.target.cardID == active.id })
            XCTAssertEqual(events.first?.anchor, try day("2026-12-02", hour: 17))
            XCTAssertEqual(active.startSchedule, card.startSchedule)
        }
    }
}
