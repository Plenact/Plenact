// -------------------------------------------------------------------------------------------------
// @file       PlanningTemplateHistoryTests.swift
// @brief      Planning template history tests
// @details    Verifies revision baselines, reversible restoration and workspace payloads
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

///
/// Planning template history tests
///
/// @section    Purpose
///     Exercise planning template history with
///     `testFirstEditPreservesLegacyBaselineAndNoOpDoesNotCreateHistory` and
///     `testRestoreIsReversibleAndOnlyChangesSelectedTemplate`
///
final class PlanningTemplateHistoryTests: XCTestCase
{
    ///
    /// @fcn        PlanningTemplateHistoryTests.isolated(_:)
    /// @brief      Handle isolated for PlanningTemplateHistoryTests
    /// @details    Uses `defaults.removePersistentDomain`
    ///
    /// @param[in]  body  Callback for body
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in isolated
    ///
    func isolated(_ body: (UserDefaults) throws -> Void) throws
    {
        let name = "Plenact.TemplateHistory.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testFirstEditPreservesLegacyBaselineAndNoOpDoesNotCreateHistory
    /// @brief      Verify first edit preserves legacy baseline and no op does not create history
    /// @details    Checks that `old.revisions` is nil and `unchanged.revisions` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFirstEditPreservesLegacyBaselineAndNoOpDoesNotCreateHistory() throws
    {
        try isolated { defaults in
            let old = try PlanningRoutineStore.load(from: defaults)
            XCTAssertNil(old.revisions)
            let unchanged = try PlanningRoutineStore.save(old, baseline: old, to: defaults)
            XCTAssertNil(unchanged.revisions)
            var edited = unchanged
            edited.templates[0].name = "My new routine"
            let saved = try PlanningRoutineStore.save(edited, baseline: unchanged, to: defaults)
            let history = saved.history(for: old.templates[0].id)
            XCTAssertEqual(history.count, 2)
            XCTAssertEqual(history[0].template, edited.templates[0])
            XCTAssertEqual(history[0].summary, "Name changed")
            XCTAssertNotNil(history[0].savedAt)
            XCTAssertNil(history[1].savedAt)
            XCTAssertEqual(history[1].template, old.templates[0])
            XCTAssertEqual(try PlanningRoutineStore.load(from: defaults), saved)
            XCTAssertEqual(try PlanningRoutineStore.save(saved, baseline: saved, to: defaults), saved)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testRestoreIsReversibleAndOnlyChangesSelectedTemplate
    /// @brief      Verify restore is reversible and only changes selected template
    /// @details    Checks `restored.templates`, `restored.defaultWeekID` and `restored.history`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRestoreIsReversibleAndOnlyChangesSelectedTemplate() throws
    {
        try isolated { defaults in
            let original = try PlanningRoutineStore.load(from: defaults)
            let livePlan = Data("Existing plans stay unchanged".utf8)
            defaults.set(livePlan, forKey: PlanningCalendarStore.key)
            var edited = original
            edited.templates[0].name = "Edited routine"
            let saved = try PlanningRoutineStore.save(edited, baseline: original, to: defaults)
            let id = original.templates[0].id
            let first = try XCTUnwrap(saved.history(for: id).last)
            let editedVersion = try XCTUnwrap(saved.history(for: id).first)
            let restored = try PlanningRoutineStore.restore(templateID: id, revisionID: first.id,
                baseline: saved, to: defaults)
            XCTAssertEqual(restored.templates, original.templates)
            XCTAssertEqual(restored.defaultWeekID, original.defaultWeekID)
            XCTAssertEqual(restored.history(for: id).count, 3)
            XCTAssertEqual(restored.history(for: id).first?.restoredFrom, first.id)
            let undoRestore = try PlanningRoutineStore.restore(templateID: id, revisionID: editedVersion.id,
                baseline: restored, to: defaults)
            XCTAssertEqual(undoRestore.templates, saved.templates)
            XCTAssertEqual(undoRestore.history(for: id).count, 4)
            XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), livePlan)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testConflictingRestoreAndInvalidSaveLeaveBytesUntouched
    /// @brief      Verify conflicting restore and invalid save leave bytes untouched
    /// @details    Checks `PlanningRoutineStore.restore`, `PlanningRoutineStore.save` and
    ///             `defaults.data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testConflictingRestoreAndInvalidSaveLeaveBytesUntouched() throws
    {
        try isolated { defaults in
            let baseline = try PlanningRoutineStore.load(from: defaults)
            var edited = baseline
            edited.templates[0].name = "First edit"
            let saved = try PlanningRoutineStore.save(edited, baseline: baseline, to: defaults)
            let revision = try XCTUnwrap(saved.history(for: baseline.templates[0].id).last)
            var latest = saved
            latest.templates[0].name = "Another window"
            let current = try PlanningRoutineStore.save(latest, baseline: saved, to: defaults)
            let bytes = defaults.data(forKey: PlanningRoutineStore.key)
            XCTAssertThrowsError(try PlanningRoutineStore.restore(templateID: revision.template.id,
                revisionID: revision.id, baseline: saved, to: defaults))
            var invalid = current
            invalid.templates[0].name = " "
            XCTAssertThrowsError(try PlanningRoutineStore.save(invalid, baseline: current, to: defaults))
            XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), bytes)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testCreationDuplicationAndDeletionHaveIndependentHistory
    /// @brief      Verify creation duplication and deletion have independent history
    /// @details    Checks `saved.history` and `result.history` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCreationDuplicationAndDeletionHaveIndependentHistory() throws
    {
        try isolated { defaults in
            let baseline = try PlanningRoutineStore.load(from: defaults)
            var next = baseline
            var copy = baseline.templates[0]
            copy.id = UUID()
            copy.name = "Independent copy"
            next.templates.append(copy)
            let saved = try PlanningRoutineStore.save(next, baseline: baseline, to: defaults)
            XCTAssertEqual(saved.history(for: copy.id).count, 1)
            XCTAssertTrue(saved.history(for: baseline.templates[0].id).isEmpty)
            var deleted = saved
            deleted.templates.removeAll { $0.id == copy.id }
            let result = try PlanningRoutineStore.save(deleted, baseline: saved, to: defaults)
            XCTAssertTrue(result.history(for: copy.id).isEmpty)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testHistoryRetainsMediaRemovedFromCurrentTemplate
    /// @brief      Verify history retains media removed from current template
    /// @details    Checks `PlanningRoutineStore.retainedFiles` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testHistoryRetainsMediaRemovedFromCurrentTemplate() throws
    {
        try isolated { defaults in
            var old = try PlanningRoutineStore.load(from: defaults)
            old.templates[0].collection.lists[0].cards[0].attachments = [
                KanbanAttachment(fileName: "historical-cover.jpg", url: nil),
            ]
            defaults.set(try JSONEncoder().encode(old), forKey: PlanningRoutineStore.key)
            let baseline = try PlanningRoutineStore.load(from: defaults)
            var edited = baseline
            edited.templates[0].collection.lists[0].cards[0].attachments = nil
            _ = try PlanningRoutineStore.save(edited, baseline: baseline, to: defaults)
            XCTAssertTrue(try PlanningRoutineStore.retainedFiles(from: defaults).contains("historical-cover.jpg"))
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testHistoryRoundTripsInsideNativeLibraryAndRejectsCorruptSnapshots
    /// @brief      Verify history round trips inside native library and rejects corrupt snapshots
    /// @details    Checks `JSONDecoder`, `PlanningRoutineStore.load` and `defaults.data` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testHistoryRoundTripsInsideNativeLibraryAndRejectsCorruptSnapshots() throws
    {
        try isolated { defaults in
            let baseline = try PlanningRoutineStore.load(from: defaults)
            var next = baseline
            next.templates[0].name = "Backup history"
            let saved = try PlanningRoutineStore.save(next, baseline: baseline, to: defaults)
            let bytes = try XCTUnwrap(WorkspacePayload.read(PlanningRoutineStore.key, in: defaults))
            XCTAssertEqual(try JSONDecoder().decode(PlanningRoutineLibrary.self, from: bytes), saved)
            var corrupt = saved
            corrupt.revisions?[0].template.name = ""
            try WorkspacePayload.write(JSONEncoder().encode(corrupt), key: PlanningRoutineStore.key, in: defaults)
            let retained = defaults.data(forKey: PlanningRoutineStore.key)
            XCTAssertThrowsError(try PlanningRoutineStore.load(from: defaults))
            XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), retained)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testDefaultSelectionDoesNotCreateTemplateRevision
    /// @brief      Verify default selection does not create template revision
    /// @details    Checks that `saved.revisions` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDefaultSelectionDoesNotCreateTemplateRevision() throws
    {
        try isolated { defaults in
            let baseline = try PlanningRoutineStore.load(from: defaults)
            var next = baseline
            next.defaultWeekID = baseline.templates.first { $0.kind == .week }?.id
            let saved = try PlanningRoutineStore.save(next, baseline: baseline, to: defaults)
            XCTAssertNil(saved.revisions)
        }
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testNativeBackupPreservesHistoryBytes
    /// @brief      Verify native backup preserves history bytes
    /// @details    Checks `retained`, `JSONDecoder` and `MigrationContentGuard.check` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testNativeBackupPreservesHistoryBytes() throws
    {
        let domain = "Plenact.TemplateHistory.Backup." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer
        {
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: root)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let baseline = try PlanningRoutineStore.load(from: defaults)
        var edited = baseline
        edited.templates[0].name = "Preserved history"
        let saved = try PlanningRoutineStore.save(edited, baseline: baseline, to: defaults)
        let original = try XCTUnwrap(WorkspacePayload.read(PlanningRoutineStore.key, in: defaults))
        let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
        let bytes = try XCTUnwrap(backup.files.fileWrappers?["Preferences.plist"]?.regularFileContents)
        let values = try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
        let retained = try XCTUnwrap(values[PlanningRoutineStore.key] as? Data)
        XCTAssertEqual(retained, original)
        XCTAssertEqual(try JSONDecoder().decode(PlanningRoutineLibrary.self, from: retained), saved)
        let raw = try JSONSerialization.jsonObject(with: retained)
        // Portable Model 1.0 has no revision schema; refuse it instead of dropping history.
        XCTAssertThrowsError(try MigrationContentGuard.check(raw, type: "PlanningRoutineLibrary"))
    }


    ///
    /// @fcn        PlanningTemplateHistoryTests.testHistoryAndSnapshotPreviewRenderWithoutSaving
    /// @brief      Verify history and snapshot preview render without saving
    /// @details    Checks `defaults.data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testHistoryAndSnapshotPreviewRenderWithoutSaving() async throws
    {
        let domain = "Plenact.TemplateHistory.Preview." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let baseline = try PlanningRoutineStore.load(from: defaults)
        var edited = baseline
        edited.templates[0].name = "A week with room to grow"
        let saved = try PlanningRoutineStore.save(edited, baseline: baseline, to: defaults)
        let bytes = defaults.data(forKey: PlanningRoutineStore.key)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
            defaults.removePersistentDomain(forName: domain)
        }
        window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
        let views: [(String, AnyView)] = [
            ("Template-Version-History", AnyView(PlanningTemplateHistoryView(templateID: saved.templates[0].id,
                defaults: defaults))),
            ("Template-Version-Preview", AnyView(NavigationStack {
                PlanningTemplateVersionPreview(template: saved.templates[0])
            }))
        ]
        for (name, view) in views
        {
            let host = UIHostingController(rootView: view)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), bytes)
        }
    }

}


///
/// Workspace payload tests
///
/// @section    Purpose
///     Exercise workspace payload with `testLargeBackupLeavesExistingCalendarAndTemplatesReadable`
///     and `testUnreadableOrMisplacedReferenceFailsClosed`
///
@MainActor
final class WorkspacePayloadTests: XCTestCase {
    ///
    /// @fcn        WorkspacePayloadTests.suite(_:)
    /// @brief      Handle suite for WorkspacePayloadTests
    /// @details    Uses `defaults.removePersistentDomain`
    ///
    /// @param[in]  test  Callback for test
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in suite
    ///
    private func suite(_ test: (UserDefaults, String) throws -> Void) throws {
        let name = "Plenact.PayloadTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try test(defaults, name)
    }


    ///
    /// @fcn        WorkspacePayloadTests.testLargeBackupLeavesExistingCalendarAndTemplatesReadable
    /// @brief      Verify large backup leaves existing calendar and templates readable
    /// @details    Checks `XCTUnwrap`, `WorkspacePayload.read` and `reader.data` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLargeBackupLeavesExistingCalendarAndTemplatesReadable() throws {
        try suite { defaults, name in
            let calendar = Data(repeating: 7, count: 2732)
            let routines = Data(repeating: 3, count: 3_412_574)
            let backup = Data(repeating: 4, count: 4_556_976)
            defaults.set(calendar, forKey: PlanningCalendarStore.key)
            defaults.set(routines, forKey: PlanningRoutineStore.key)
            try WorkspacePayload.migrateLegacy(in: defaults)
            try WorkspacePayload.migrateLegacy(in: defaults)
            try WorkspacePayload.write(backup, key: ExampleCardLocations.backupKey, in: defaults)
            let reader = try XCTUnwrap(UserDefaults(suiteName: name))
            for (key, bytes) in [(PlanningRoutineStore.key, routines), (ExampleCardLocations.backupKey, backup)] {
                XCTAssertLessThan(try XCTUnwrap(reader.data(forKey: key)).count, 128)
                XCTAssertEqual(try WorkspacePayload.read(key, in: reader), bytes)
            }
            XCTAssertEqual(reader.data(forKey: PlanningCalendarStore.key), calendar)
        }
    }


    ///
    /// @fcn        WorkspacePayloadTests.testUnreadableOrMisplacedReferenceFailsClosed
    /// @brief      Verify unreadable or misplaced reference fails closed
    /// @details    Checks `ref.count`, `WorkspacePayload.resolve` and
    ///             `WorkspacePayload.encodeDomain` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUnreadableOrMisplacedReferenceFailsClosed() throws {
        try suite { defaults, _ in
            let key = PlanningRoutineStore.key
            let bytes = try JSONEncoder().encode(PlanningRoutineLibrary.seeded)
            try WorkspacePayload.write(bytes, key: key, in: defaults)
            var ref = try XCTUnwrap(defaults.data(forKey: key))
            XCTAssertLessThan(ref.count, 128)
            XCTAssertThrowsError(try WorkspacePayload.resolve(ref, key: PlanningCalendarStore.key, in: defaults))
            XCTAssertThrowsError(try WorkspacePayload.encodeDomain([key: ref], in: defaults))
            ref[ref.count - 1] ^= 1
            defaults.set(ref, forKey: key)
            XCTAssertThrowsError(try WorkspacePayload.migrateLegacy(in: defaults))
            XCTAssertThrowsError(try PlanningRoutineStore.load(from: defaults))
            XCTAssertEqual(defaults.data(forKey: key), ref)
        }
    }


    ///
    /// @fcn        WorkspacePayloadTests.testLargeJournalRecoversOriginalBytesWithFreshReader
    /// @brief      Verify large journal recovers original bytes with fresh reader
    /// @details    Checks `XCTUnwrap`, `WorkspacePayload.read` and `reader.object` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLargeJournalRecoversOriginalBytesWithFreshReader() throws {
        try suite { defaults, name in
            let key = PlanningRoutineStore.key
            let original = try JSONEncoder().encode(PlanningRoutineLibrary.seeded)
            try WorkspacePayload.write(original, key: key, in: defaults)
            _ = try DailyReviewTransaction.begin(in: defaults, additionalKeys: [key])
            XCTAssertLessThan(try XCTUnwrap(defaults.data(forKey: DailyReviewTransaction.key)).count, 128)
            defaults.set(Data("edited".utf8), forKey: key)
            let reader = try XCTUnwrap(UserDefaults(suiteName: name))
            try DailyReviewTransaction.recover(in: reader)
            XCTAssertEqual(try WorkspacePayload.read(key, in: reader), original)
            XCTAssertNil(reader.object(forKey: DailyReviewTransaction.key))
        }
    }


    ///
    /// @fcn        WorkspacePayloadTests.testInterruptedLocationMigrationRecoversAndRetainsEvidence
    /// @brief      Verify interrupted location migration recovers and retains evidence
    /// @details    Checks `WorkspacePayload.read` and `reader.object` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInterruptedLocationMigrationRecoversAndRetainsEvidence() throws {
        try suite { defaults, name in
            let key = PlanningCalendarStore.key
            let snapshot = [key: Data(repeating: 9, count: 4_500_000), "Plenact.Board.v1": Data("[]".utf8)]
            let bytes = try JSONEncoder().encode(snapshot)
            try WorkspacePayload.write(bytes, key: ExampleCardLocations.backupKey, in: defaults)
            let pending = "Plenact.ExampleCardLocations.Pending.v4"
            defaults.set(true, forKey: pending)
            defaults.set(Data("partial".utf8), forKey: key)
            defaults.set(Data("new library".utf8), forKey: "Plenact.PersonalCollections.v1")
            let reader = try XCTUnwrap(UserDefaults(suiteName: name))
            try ExampleCardLocations.recoverPending(in: reader)
            XCTAssertEqual(try WorkspacePayload.read(key, in: reader), snapshot[key])
            XCTAssertNil(reader.object(forKey: "Plenact.PersonalCollections.v1"))
            XCTAssertNil(reader.object(forKey: pending))
            XCTAssertEqual(try WorkspacePayload.read(ExampleCardLocations.backupKey, in: reader), bytes)
        }
    }


    ///
    /// @fcn        WorkspacePayloadTests.testLargeCalendarBoardAndLibraryRoundTrip
    /// @brief      Verify large calendar board and library round trip
    /// @details    Checks `XCTUnwrap`, `PlanningCalendarStore.load` and
    ///             `PersonalCollectionStore.loadChecked` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLargeCalendarBoardAndLibraryRoundTrip() async throws {
        let name = "Plenact.LargeWorkspace." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var week = DatedPlanningWeek.make(for: .now)
        let title = week.collection.lists[0].title
        let text = String(repeating: "A long description. ", count: 230_000)
        let card = KanbanCard(id: 73, word: "Large", listTitle: title, checklists: [], descriptionOverride: text)
        week.collection.lists[0].cards = [card]
        let calendar = PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
        try PlanningCalendarStore.save(calendar, to: defaults)
        try PersonalCollectionStore.saveChecked([week.collection], to: defaults)
        try KanbanBoardPersistence.saveListsChecked(week.collection.lists, suiteName: name)
        let reader = try XCTUnwrap(UserDefaults(suiteName: name))
        for key in [PlanningCalendarStore.key, "Plenact.PersonalCollections.v1", "Plenact.Board.v1"] {
            XCTAssertLessThan(try XCTUnwrap(reader.data(forKey: key)).count, 128)
        }
        XCTAssertEqual(try PlanningCalendarStore.load(from: reader), calendar)
        XCTAssertEqual(try PersonalCollectionStore.loadChecked(from: reader), [week.collection])
        let board = await KanbanBoardPersistence.loadListsInBackground(suiteName: name)
        XCTAssertEqual(board, week.collection.lists)
    }
}
