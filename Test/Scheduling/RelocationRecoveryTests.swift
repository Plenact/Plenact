// -------------------------------------------------------------------------------------------------
// @file       RelocationRecoveryTests.swift
// @brief      Relocation recovery tests
// @details    Verifies recovery and retry after interrupted scheduling transactions
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testInterruptedScheduleMovesRecoverAndRetry
    /// @brief      Verify interrupted schedule moves recover and retry
    /// @details    Checks `store.synchronize`, `PlanningCalendarStore.load` and
    ///             `PersonalCollectionStore.loadChecked` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Reports `Injected.interrupted`
    ///
    func testInterruptedScheduleMovesRecoverAndRetry() throws {
        ///
        /// Injected for testInterruptedScheduleMovesRecoverAndRetry
        ///
        /// @section    Purpose
        ///     Simulate an interruption during relocation to exercise recovery and retry
        ///
        enum Injected: Error { case interrupted }
        let suite = "RelocationRecovery." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let date = try day("2026-12-01")
        let samples = try formats.flatMap { try schedules($0) }
        for cycle in 0..<100 {
            let card = samples[cycle % samples.count]
            var week = DatedPlanningWeek.make(for: date, calendar: calendar)
            let listID = try XCTUnwrap(week.dayListIDs["2026-12-01"])
            let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == listID })
            week.collection.lists[index].cards = [card]
            week.collection.savedCardIDs = [card.id]

            ///
            /// @fcn        ScheduleRelocationTests.testInterruptedScheduleMovesRecoverAndRetry.document(_:)
            /// @brief      Resolve document
            /// @details    Returns `PlanningCalendarDocument(currentWeekKey: value.startKey,
            ///             firstWeekday: 2, weeks: [value])`
            ///
            /// @param[in]  value  Input value
            ///
            /// @return     (PlanningCalendarDocument) document
            ///
            func document(_ value: DatedPlanningWeek) -> PlanningCalendarDocument {
                PlanningCalendarDocument(currentWeekKey: value.startKey, firstWeekday: 2, weeks: [value])
            }


            let before = document(week)
            let inbox = PersonalCollection(title: "Inbox", kind: .list)
            var library = [inbox]
            try PlanningCalendarStore.save(before, to: store)
            try PersonalCollectionStore.saveChecked(library, to: store)
            var saved = week.collection.savedCardIDs
            try CrossBoardCardMovement.move(card, from: nil,
                to: CardMoveDestination(collectionID: inbox.id, listID: inbox.lists[0].id,
                    title: inbox.title, group: "Library"),
                week: &week.collection.lists, collections: &library, saved: &saved)
            week.collection.savedCardIDs = saved
            let after = document(week)

            ///
            /// @fcn        ScheduleRelocationTests.testInterruptedScheduleMovesRecoverAndRetry.write(_:through:)
            /// @brief      Write
            /// @details    Uses `PlanningCalendarStore.save` and
            ///             `PersonalCollectionStore.saveChecked`
            ///
            /// @param[in]  defaults  Preference store to read or update
            /// @param[in]  stage     Stage (Int)
            ///
            /// @return     (Void) No return value
            ///
            /// @throws     Propagates errors from the throwing calls in write
            ///
            func write(_ defaults: UserDefaults, through stage: Int) throws {
                if stage >= 1 { try PlanningCalendarStore.save(after, to: defaults) }
                if stage >= 2 { try PersonalCollectionStore.saveChecked(library, to: defaults) }
            }


            let stage = cycle % 3
            // Leave a real pending journal, including the case where both writes
            // succeeded but the final commit marker has not been cleared.
            _ = try DailyReviewTransaction.begin(in: store)
            try write(store, through: stage)
            XCTAssertTrue(store.synchronize())
            let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
            XCTAssertEqual(try PlanningCalendarStore.load(from: reopened), stage == 0 ? before : after)
            XCTAssertEqual(try PersonalCollectionStore.loadChecked(from: reopened), stage == 2 ? library : [inbox])
            XCTAssertThrowsError(try DailyReviewTransaction.begin(in: reopened)) {
                XCTAssertEqual($0 as? DailyReviewTransaction.SaveFailure, .pendingRecovery)
            }
            try DailyReviewTransaction.recover(in: reopened)
            try DailyReviewTransaction.recover(in: reopened)

            ///
            /// @fcn        ScheduleRelocationTests.testInterruptedScheduleMovesRecoverAndRetry.check(_:committed:)
            /// @brief      Check
            /// @details    Uses `defaults.object`, `PlanReminderNotifications.loadItems` and
            ///             `PersonalCollectionStore.loadChecked`
            ///
            /// @param[in]  defaults   Preference store to read or update
            /// @param[in]  committed  Committed (Bool)
            ///
            /// @return     (Void) No return value
            ///
            /// @throws     Propagates errors from the throwing calls in check
            ///
            func check(_ defaults: UserDefaults, committed: Bool) throws {
                XCTAssertNil(defaults.object(forKey: DailyReviewTransaction.key))
                let (loaded, items) = try PlanReminderNotifications.loadItems(defaults: defaults)
                let expected = committed ? library : [inbox]
                XCTAssertEqual(loaded, committed ? after : before, "cycle \(cycle)")
                XCTAssertEqual(try PersonalCollectionStore.loadChecked(from: defaults), expected)
                XCTAssertEqual(items.map(\.source.card.id), [card.id])
                XCTAssertEqual(items.first?.source.collectionID, committed ? inbox.id : week.id)
                XCTAssertEqual(items.first?.source.card.planReminder, card.planReminder)
            }


            try check(reopened, committed: false)
            XCTAssertThrowsError(try DailyReviewTransaction.perform(in: reopened) {
                try write(reopened, through: stage)
                throw Injected.interrupted
            }) { XCTAssertTrue($0 is Injected) }
            try check(reopened, committed: false)
            try DailyReviewTransaction.perform(in: reopened) { try write(reopened, through: 2) }
            let committed = try XCTUnwrap(UserDefaults(suiteName: suite))
            try DailyReviewTransaction.recover(in: committed)
            try check(committed, committed: true)
        }
    }
}
