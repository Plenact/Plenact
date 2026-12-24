// -------------------------------------------------------------------------------------------------
// @file       ReminderChurnTests.swift
// @brief      Reminder churn tests
// @details    Checks reminder capacity and repeated moves while protecting unrelated requests
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testReminderCapacityProtectsUnrelatedRequests
    /// @brief      Verify reminder capacity protects unrelated requests
    /// @details    Checks `events.count`, `changes.selected` and `changes.stale` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testReminderCapacityProtectsUnrelatedRequests() throws {
        let events = try alerts(timed(.card), on: day("2026-12-01"))
        XCTAssertEqual(events.count, 4)
        for count in [56, 58, 60, 65] {
            let unrelated = (0..<count).map { "review.\($0)" }
            let changes = PlanReminderNotifications.pendingChanges(events: events,
                identifiers: unrelated + events.map(\.id), authorized: true)
            let space = max(0, 60 - count)
            XCTAssertEqual(changes.selected, Array(events.prefix(space)))
            XCTAssertEqual(changes.stale, events.dropFirst(space).map(\.id))
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testReminderChurnAcrossMoves
    /// @brief      Verify reminder churn across moves
    /// @details    Checks `events.map`, `events.filter` and `pending.insert` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testReminderChurnAcrossMoves() throws {
        var pending: Set<String> = ["review.daily"]
        let base = try day("2026-12-01")
        for format in formats {
            var card = try timed(format, expected: true)
            for step in 1...500 {
                let date = try XCTUnwrap(calendar.date(byAdding: .day, value: step, to: base))
                let (lists, move) = try board(card, destination: date)
                card = try applied(move, to: lists, schedule: XCTUnwrap(move.shifted))
                var copy = card
                copy.isTitleChecked = step.isMultiple(of: 7)
                if step.isMultiple(of: 11) { copy.planReminder?.mode = .off }
                let events = try alerts(copy, on: date)
                let muted = step.isMultiple(of: 7) || step.isMultiple(of: 11)
                let start = try XCTUnwrap(calendar.date(bySettingHour: 16, minute: 0, second: 0, of: date))
                let offsets: [TimeInterval] = muted ? [] : [-3600, -900, 0, 8100]
                XCTAssertEqual(events.map(\.date), offsets.map { start.addingTimeInterval($0) })
                XCTAssertEqual(events.filter(\.usesAlarm).count, muted ? 0 : 1)
                let alarmAccess = step.isMultiple(of: 2)
                let allowed = !step.isMultiple(of: 5)
                let requests = events.filter { !$0.usesAlarm || !alarmAccess }
                let changes = PlanReminderNotifications.pendingChanges(events: requests,
                    identifiers: Array(pending), authorized: allowed)
                XCTAssertEqual(Set(changes.stale), pending.subtracting(["review.daily"]))
                pending.subtract(changes.stale)
                for event in changes.selected {
                    let request = try PlanReminderNotifications.request(for: event)
                    XCTAssertTrue(pending.insert(request.identifier).inserted)
                    XCTAssertEqual(PlanReminderNotifications.event(from: request.content.userInfo), event)
                }
                XCTAssertEqual(pending, Set(allowed ? requests.map(\.id) : []).union(["review.daily"]))
                XCTAssertTrue(PlanReminderNotifications.pendingChanges(events: requests,
                    identifiers: Array(pending), authorized: allowed).stale.isEmpty)
            }
        }
    }
}
