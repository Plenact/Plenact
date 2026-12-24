// -------------------------------------------------------------------------------------------------
// @file       ScheduleIntegrityTests.swift
// @brief      Schedule integrity tests
// @details    Checks undo, conflicting edits and reminder ownership after identifier collisions
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testUndoRestoresOriginalScheduleAndRejectsConflictingEdits
    /// @brief      Verify undo restores original schedule and rejects conflicting edits
    /// @details    Checks `persisted`, `before.restore` and `PlanningCalendarStore.load` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUndoRestoresOriginalScheduleAndRejectsConflictingEdits() throws {
        let suite = "RelocationUndo." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let destination = try day("2026-12-02")
        for format in formats {
            for card in try schedules(format) {
                var week = DatedPlanningWeek.make(for: destination, calendar: calendar)
                let start = try XCTUnwrap(week.dayListIDs["2026-12-01"])
                let end = try XCTUnwrap(week.dayListIDs["2026-12-02"])
                let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == start })
                week.collection.lists[index].cards = [card]
                week.collection.savedCardIDs = [card.id]

                ///
                /// @fcn        ScheduleRelocationTests.testUndoRestoresOriginalScheduleAndRejectsConflictingEdits.state(_:)
                /// @brief      Resolve state
                /// @details    Uses `MoveWorkspaceState` and `PlanningCalendarDocument`
                ///
                /// @param[in]  value  Input value
                ///
                /// @return     (MoveWorkspaceState) state
                ///
                func state(_ value: DatedPlanningWeek) -> MoveWorkspaceState {
                    MoveWorkspaceState(generation: owner, document: PlanningCalendarDocument(
                        currentWeekKey: value.startKey, firstWeekday: 2, weeks: [value]),
                        lists: value.collection.lists, bookmarks: value.collection.savedCardIDs, library: [])
                }


                let before = state(week)
                let move = try XCTUnwrap(BoardListMove(cardID: card.id, target: .init(listID: end, beforeCardID: nil),
                    lists: before.lists, owner: week.id, day: destination, calendar: calendar))
                week.collection.lists = try XCTUnwrap(move.applying(to: before.lists, owner: week.id,
                    schedule: move.shifted, chronological: true))
                let after = state(week)
                try PlanningCalendarStore.save(XCTUnwrap(after.document), to: defaults)
                let persisted = try XCTUnwrap(PlanningCalendarStore.load(from: defaults))
                XCTAssertEqual(persisted, after.document)
                let movedIndex = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == end })
                week.collection.lists[movedIndex].cards[0].finishSchedule.intent.context = "More recent edit"
                let conflict = state(week)
                try PlanningCalendarStore.save(XCTUnwrap(conflict.document), to: defaults)
                XCTAssertThrowsError(try before.restore(ifCurrent: conflict, matches: after, suiteName: suite) {
                    XCTFail("A stale undo must reject the write")
                })
                XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), conflict.document)
                try PlanningCalendarStore.save(persisted, to: defaults)
                try before.restore(ifCurrent: after, matches: after, suiteName: suite) {}
                XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), before.document)
                let bytes = try XCTUnwrap(WorkspacePayload.read("Plenact.Board.v1", in: defaults))
                XCTAssertEqual(try JSONDecoder().decode([KanbanList].self, from: bytes), before.lists)
            }
        }
    }


    ///
    /// @fcn        ScheduleRelocationTests.testIDCollisionMovesReminderToNewOwnerAndLeavesExistingCardAlone
    /// @brief      Verify ID collision moves reminder to new owner and leaves existing card alone
    /// @details    Checks that `saved.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testIDCollisionMovesReminderToNewOwnerAndLeavesExistingCardAlone() throws {
        let card = try timed(.note, expected: true)
        var lists = [KanbanList(id: 10, title: "Tuesday", cards: [card])]
        var library = [PersonalCollection(title: "Inbox", kind: .list)]
        let other = KanbanCard(id: card.id, word: "Unrelated", listTitle: "Inbox")
        library[0].lists[0].cards = [other]
        let target = CardMoveDestination(collectionID: library[0].id, listID: library[0].lists[0].id,
                                         title: "Inbox", group: "Library")
        var saved: Set<Int> = [card.id]
        let moved = try CrossBoardCardMovement.move(card, from: nil, to: target, week: &lists,
            collections: &library, saved: &saved)
        XCTAssertNotEqual(moved.id, card.id)
        XCTAssertEqual(library[0].lists[0].cards, [other, moved])
        XCTAssertEqual(moved.startSchedule, card.startSchedule)
        XCTAssertEqual(moved.finishSchedule, card.finishSchedule)
        XCTAssertTrue(saved.isEmpty)
        XCTAssertEqual(library[0].savedCardIDs, [moved.id])
        var preferences = PlanReminderPreferences()
        preferences.enabled = true
        let events = PlanReminderPlanner.events(items: PlanReminderPlanner.items(document: nil, library: library),
            preferences: preferences, now: try day("2026-11-30"), calendar: calendar)
        XCTAssertEqual(events.count, 4)
        XCTAssertTrue(events.allSatisfy { $0.target.ownerID == library[0].id && $0.target.cardID == moved.id })
    }


    #if targetEnvironment(simulator)

    ///
    /// @fcn        ScheduleRelocationTests.testMovedSchedulesSurviveNativeBackupAndRestore
    /// @brief      Verify moved schedules survive native backup and restore
    /// @details    Checks `week.collection.lists`, `PlanningCalendarStore.load` and
    ///             `WorkspacePayload.read` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMovedSchedulesSurviveNativeBackupAndRestore() throws {
        let domain = "ScheduleBackup." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()
        defer {
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: root)
        }
        let source = root.appendingPathComponent("source")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let target = try day("2026-12-02")
        var week = DatedPlanningWeek.make(for: target, calendar: calendar)
        let fromID = try XCTUnwrap(week.dayListIDs["2026-12-01"])
        let toID = try XCTUnwrap(week.dayListIDs["2026-12-02"])
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == fromID })
        let cases = try formats.flatMap { try schedules($0) }
        for (offset, sample) in cases.enumerated() {
            let card = sample.replacingLocation(id: offset + 1, listTitle: week.collection.lists[index].title)
            week.collection.lists[index].cards.append(card)
            let move = try XCTUnwrap(BoardListMove(cardID: card.id, target: .init(listID: toID, beforeCardID: nil),
                lists: week.collection.lists, owner: week.id, day: target, calendar: calendar))
            week.collection.lists = try XCTUnwrap(move.applying(to: week.collection.lists, owner: week.id,
                schedule: move.shifted, chronological: true))
        }
        XCTAssertTrue(week.collection.lists[index].cards.isEmpty)
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
        try PlanningCalendarStore.save(document, to: defaults)
        let board = try JSONEncoder().encode(week.collection.lists)
        defaults.set(board, forKey: "Plenact.Board.v1")
        let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: source)
        let preview = try MigrationPreview.prepare(backup: backup,
            journalURL: root.appendingPathComponent("journal/identities.json"), timeZoneID: calendar.timeZone.identifier)
        let output = root.appendingPathComponent("backup")
        try preview.files.write(to: output, options: .atomic, originalContentsURL: nil)
        defaults.removePersistentDomain(forName: domain)
        XCTAssertNil(try PlanningCalendarStore.load(from: defaults))
        let destination = root.appendingPathComponent("destination")
        let store = FullMonthExampleStore(root: destination.appendingPathComponent("Library/Recovery"),
            documents: destination.appendingPathComponent("Documents"),
            support: destination.appendingPathComponent("Library/Application Support"), domainName: domain)
        let review = try LocalBackupRestore.review(at: output)
        try store.installNativeSource {
            try LocalBackupRestore.install(review, root: destination, defaults: defaults, domain: domain)
        }
        XCTAssertTrue(try PlanningCalendarStore.load(from: defaults) == document)
        XCTAssertEqual(try WorkspacePayload.read("Plenact.Board.v1", in: defaults), board)
    }
    #endif
}
