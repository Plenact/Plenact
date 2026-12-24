// -------------------------------------------------------------------------------------------------
// @file       Fix04PortableReminderTests.swift
// @brief      Portable reminder tests
// @details    Verifies reminder and inactivity edits through portable export and reconstruction
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

@MainActor
extension MigrationStudioTests {
    ///
    /// @fcn        MigrationStudioTests.testReminderAndInactiveEditedRoundTrip
    /// @brief      Verify reminder and inactive edited round trip
    /// @details    Checks `before.map`, `live.weeks` and `cards.map` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testReminderAndInactiveEditedRoundTrip() throws {
        var alarm = PlanItemReminder(mode: .alarm, leadMinutes: 10, followUpMinutes: 30)
        alarm.recurrence = PlanRecurrence(frequency: .times, start: "2026-01-01", times: [480, 840],
                                          completed: ["2026-01-05 08:00", "2026-01-06 14:00"])
        alarm.startReminderMinutes = [0, 15]
        alarm.dateOnlyTimeMinutes = 480
        alarm.timeOnlyDay = Date(timeIntervalSince1970: 1760000000)
        try retainedTemplateFixture(edit: { values in
            var library = try JSONDecoder().decode(PlanningRoutineLibrary.self,
                from: XCTUnwrap(values[PlanningRoutineStore.key] as? Data))
            library.templates[0].collection.lists[0].cards[0].planReminder = alarm
            library.templates[0].collection.lists[0].cards[0].isInactive = true
            library.templates[1].collection.lists[0].cards[0].planReminder = alarm
            library.templates[1].collection.lists[0].cards[0].isInactive = true
            values[PlanningRoutineStore.key] = try JSONEncoder().encode(library)
        }) { backup, url in

            ///
            /// @fcn        MigrationStudioTests.testReminderAndInactiveEditedRoundTrip.read(_:)
            /// @brief      Read
            /// @details    Uses `PortableWorkspaceCandidate.prepare` and
            ///             `PortablePackageReview.review`
            ///
            /// @param[in]  folder  Folder (FileWrapper)
            ///
            /// @return     (PortableWorkspaceCandidate) read
            ///
            /// @throws     Propagates errors from the throwing calls in read
            ///
            @MainActor func read(_ folder: FileWrapper) throws -> PortableWorkspaceCandidate {
                let files = try XCTUnwrap(folder.fileWrappers?["PortableTestPackage"])
                return try PortableWorkspaceCandidate.prepare(PortablePackageReview.review(files: files))
            }


            let preview = try MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID: "America/Chicago")
            let original = try read(MigrationTestPackage.prepare(preview))
            let root = url.deletingLastPathComponent().appendingPathComponent("FocusContainer")
            let stage = url.deletingLastPathComponent().appendingPathComponent("FocusStage")
            let domain = "Plenact.FocusExport." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
            defer { defaults.removePersistentDomain(forName: domain) }
            try original.stage(at: stage)
            try original.install(from: stage, root: root, defaults: defaults, domain: domain)
            let key = PlanningCalendarStore.key
            var calendar = try JSONDecoder().decode(PlanningCalendarDocument.self,
                from: XCTUnwrap(defaults.data(forKey: key)))
            calendar.weeks[0].collection.lists[0].cards[0].planReminder = alarm
            calendar.weeks[0].collection.lists[0].cards[0].isInactive = true
            calendar.weeks[0].collection.lists[0].cards[0].setMissedNote("Home chores")
            defaults.set(try JSONEncoder().encode(calendar), forKey: key)
            defaults.set(try JSONEncoder().encode(calendar.weeks[0].collection.lists), forKey: "Plenact.Board.v1")
            let previous = try PlanningRoutineStore.load(from: defaults)
            let before = previous.templates.map { $0.collection.lists[0].cards[0] }
            XCTAssertEqual(before.map(\.planReminder), [alarm, alarm, nil])
            XCTAssertEqual(before.map(\.isInactive), [true, true, false])
            var library = previous
            library.templates[0].collection.lists[0].cards[0].subtitleOverride = "Unrelated edit"
            library.templates[0].collection.lists[0].cards[0].setOutcome(.skipped)
            library.templates[1].collection.lists[0].cards[0].setOutcome(.canceled)
            library.templates[1].collection.lists[0].cards[0].planReminder = nil
            library.templates[1].collection.lists[0].cards[0].isInactive = false
            library.templates[2].collection.lists[0].cards[0].planReminder = .init(mode: .notification)
            try PlanningRoutineStore.save(library, baseline: previous, to: defaults)
            let frozen = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
            let output = try PortableEditedExport.prepare(frozen)
            let fresh = try read(output)
            let live = try JSONDecoder().decode(PlanningCalendarDocument.self,
                from: XCTUnwrap(fresh.values[key] as? Data))
            XCTAssertEqual(live.weeks[0].collection.lists[0].cards[0].planReminder, alarm)
            XCTAssertTrue(live.weeks[0].collection.lists[0].cards[0].isInactive)
            XCTAssertEqual(live.weeks[0].collection.lists[0].cards[0].missedNote, "Home chores")
            let data = try XCTUnwrap(fresh.values[PlanningRoutineStore.key] as? Data)
            let restored = try JSONDecoder().decode(PlanningRoutineLibrary.self, from: data)
            let cards = restored.templates.map { $0.collection.lists[0].cards[0] }
            XCTAssertEqual(cards.map(\.isInactive), [true, false, false])
            XCTAssertEqual(cards.map(\.planReminder), [alarm, nil, .init(mode: .notification)])
            XCTAssertEqual(cards[0].subtitleOverride, "Unrelated edit")
            XCTAssertEqual(cards[0].outcome, .skipped)
            XCTAssertEqual(cards[1].outcome, .canceled)
        }
    }


    ///
    /// @fcn        MigrationStudioTests.testUnknownReminderMetadataRejected
    /// @brief      Verify unknown reminder metadata rejected
    /// @details    Checks `MigrationContentGuard.check` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testUnknownReminderMetadataRejected() {
        let card: [String: Any] = ["checklists": [], "planReminder": ["mode": "alarm", "unknown": "value"]]
        XCTAssertThrowsError(try MigrationContentGuard.check(card, type: "KanbanCard")) { error in
            guard case MigrationContentValues.Failure.unsupportedField("PlanItemReminder") = error
            else { return XCTFail("Unexpected rejection: \(error)") }
        }
    }
}

extension MigrationContentTests {
    ///
    /// @fcn        MigrationContentTests.testPortableReminderShapeAndLegacyOmissions
    /// @brief      Verify portable reminder shape and legacy omissions
    /// @details    Checks `read` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testPortableReminderShapeAndLegacyOmissions() throws {
        try fixture { backup, url in
            let zone = "America/Chicago"
            let preview = try MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID: zone)
            let records = try documents(preview)
            let adapter = try PortableEditableContent(records: records, assetFiles: [:])
            var note = try XCTUnwrap(records.first {
                ($0["payload"] as? [String: Any])?["title"] as? String == "Linked Note"
            })
            var payload = try XCTUnwrap(note["payload"] as? [String: Any])

            ///
            /// @fcn        MigrationContentTests.testPortableReminderShapeAndLegacyOmissions.read
            /// @brief      Read
            /// @details    Uses `adapter.card`
            ///
            /// @return     (KanbanCard) read
            ///
            /// @throws     Propagates errors from the throwing calls in read
            ///
            @MainActor func read() throws -> KanbanCard {
                note["payload"] = payload
                return try adapter.card(note, listTitle: "Monday", timeZoneID: zone, civilDate: nil)
            }


            XCTAssertNil(try read().planReminder)
            XCTAssertFalse(try read().isInactive)
            payload["inactive"] = 1
            XCTAssertThrowsError(try read())
            payload["inactive"] = true
            XCTAssertTrue(try read().isInactive)
            for bad: Any in [NSNull(), ["mode": "unknown"], ["unknown": true],
                             ["startReminderMinutes": [5, 5]], ["dateOnlyTimeMinutes": 1440]] {
                payload["plan_reminder"] = bad
                XCTAssertThrowsError(try read())
            }
            payload["plan_reminder"] = ["mode": "off"]
            XCTAssertEqual(try read().planReminder?.mode, .off)
        }
    }
}
