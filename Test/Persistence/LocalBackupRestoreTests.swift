// -------------------------------------------------------------------------------------------------
// @file       LocalBackupRestoreTests.swift
// @brief      Isolated Simulator backup review, source recovery and undo regression tests
// @details    User Data Model 1.0 preparation; legacy-source restore only. Synthetic private
//             preference suites and temporary containers never access the user's Simulator data
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import Foundation
import XCTest


///
/// Verifies review-before-write and rollback-protected source recovery
///
/// @section    Purpose
///     Demonstrate recovery behavior without claiming complete portable migration
///
@MainActor
final class LocalBackupRestoreTests: XCTestCase
{
    ///
    /// @fcn        LocalBackupRestoreTests.fixture(large:_:)
    /// @brief      Provide a synthetic source backup, isolated destination and transactional store
    /// @details    Uses `FileManager.default.temporaryDirectory.appendingPathComponent`,
    ///             `FileManager.default.createDirectory` and `defaults.removePersistentDomain`
    ///
    /// @param[in]  large  Large (Bool)
    /// @param[in]  body   Assertions with source, destination root, suite/domain and recovery store
    ///
    /// @return     (Void) Void after removing only this test's owned files and suite
    ///
    /// @throws     Setup or test-operation errors
    ///
    private func fixture(large: Bool = false, _ body: (URL, URL, UserDefaults, String, FullMonthExampleStore) throws -> Void) throws
    {
        let root     =                                                  /* Synthetic workspace root    */
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()
        let domain   = "Plenact.RestoreTests." + UUID().uuidString      /* Lookup or storage namespace */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer
        {
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: root)
        }

        let sourceRoot = root.appendingPathComponent("source")          /* Source root */

        try FileManager.default.createDirectory(at: sourceRoot, withIntermediateDirectories: true)

        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        calendar.firstWeekday = 2

        var week     =                                                                                  /* Synthetic week fixture    */
            DatedPlanningWeek.make(for: Date(timeIntervalSince1970: 1792843200), calendar: calendar)
        week.collection.lists[0].cards.append(KanbanCard(
            id: 999, word: "Location backup fixture", listTitle: week.collection.lists[0].title,
            location: "Cafe", locationOptions: ["Cafe", "Park"]
        ))
        let document =                                                                                  /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])

        defaults.set(try JSONEncoder().encode(document), forKey: "Plenact.CalendarWeeks.v1")
        defaults.set(try JSONEncoder().encode(week.collection.lists), forKey: "Plenact.Board.v1")

        if large {
            try WorkspacePayload.write(JSONEncoder().encode(PlanningRoutineLibrary.seeded),
                                        key: PlanningRoutineStore.key, in: defaults)
        }
        let originals =                                                         /* Retained original files */
            sourceRoot.appendingPathComponent("Documents/CardAttachments")

        try FileManager.default.createDirectory(at: originals, withIntermediateDirectories: true)
        try Data([7, 8, 9]).write(to: originals.appendingPathComponent("original.bin"))

        let backup   =                                                                                  /* Recoverable native snapshot */
            try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: sourceRoot)
        let preview  =                                                                                  /* Prepared content preview    */
            try MigrationPreview.prepare(backup: backup, journalURL: root.appendingPathComponent(
                "SourceJournal/identities.json"
            ))
        let exported = root.appendingPathComponent("backup")                                            /* Prepared portable export    */

        try preview.files.write(to: exported, options: .atomic, originalContentsURL: nil)
        defaults.setPersistentDomain(["destinationOnly": "retained", "Plenact.Board.v1": Data("[]".utf8)], forName: domain)

        let destination =                                                                       /* Destination for the operation */
            root.appendingPathComponent("destination")
        let store       =                                                                       /* Persistence boundary          */
            FullMonthExampleStore(root: destination.appendingPathComponent("Library/Recovery"),
                documents: destination.appendingPathComponent("Documents"),
                support: destination.appendingPathComponent("Library/Application Support"), domainName: domain)

        try body(exported, destination, defaults, domain, store)
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testReviewDoesNotChangeDestination
    /// @brief      Review actual saved source bytes without creating a recovery journal or changing
    ///             stores
    /// @details    Checks that `review.journal` is present and `store.hasNativeRestoreBackup` is
    ///             false
    ///
    /// @return     (Void) Void after source counts and destination nonmutation assertions
    ///
    /// @throws     Fixture or review errors
    ///
    func testReviewDoesNotChangeDestination() throws
    {
        try fixture { source, _, defaults, domain, store in

            let before =                                        /* State before the operation    */
                defaults.persistentDomain(forName: domain)!
            let review =                                        /* Review record being inspected */
                try LocalBackupRestore.review(at: source)

            XCTAssertEqual(review.storeCount, 2)
            XCTAssertEqual(review.listCount, 7)
            XCTAssertEqual(review.mediaCount, 1)
            XCTAssertNotNil(review.journal)
            XCTAssertFalse(store.hasNativeRestoreBackup)
            XCTAssertTrue(NSDictionary(dictionary: before).isEqual(to: defaults.persistentDomain(forName: domain)!))
        }
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testRestoreAndUndoPreserveExactSavedBytesAndOriginalFiles
    /// @brief      Install reviewed source, retain rollback evidence, and restore the exact
    ///             previous destination
    /// @details    Checks that `store.hasNativeRestoreBackup` is true and `store.needsRecovery` is
    ///             false
    ///
    /// @return     (Void) Void after import and undo comparisons
    ///
    /// @throws     Fixture, filesystem or persistence errors
    ///
    func testRestoreAndUndoPreserveExactSavedBytesAndOriginalFiles() throws
    {
        try fixture { source, destination, defaults, domain, store in

            let review   =                                                      /* Review record being inspected */
                try LocalBackupRestore.review(at: source)
            let original = defaults.persistentDomain(forName: domain)!          /* Baseline before changes       */
            let folder   =                                                      /* Working folder location       */
                destination.appendingPathComponent("Documents/CardAttachments")

            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

            let oldMedia = folder.appendingPathComponent("old.bin")     /* Old media */

            try Data([1, 2, 3]).write(to: oldMedia)
            try store.installNativeSource
            {
                try LocalBackupRestore.install(review, root: destination, defaults: defaults, domain: domain)
            }
            XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), review.values[
                "Plenact.Board.v1"] as? Data)
            let restoredLists = try JSONDecoder().decode(
                [KanbanList].self, from: XCTUnwrap(defaults.data(forKey: "Plenact.Board.v1"))
            )
            let restoredCard = try XCTUnwrap(restoredLists.flatMap(\.cards).first {
                $0.word == "Location backup fixture"
            })
            XCTAssertEqual(restoredCard.location, "Cafe")
            XCTAssertEqual(restoredCard.locationOptions, ["Cafe", "Park"])
            XCTAssertEqual(defaults.string(forKey: "destinationOnly"), "retained")
            XCTAssertFalse(FileManager.default.fileExists(atPath: oldMedia.path))
            XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("original.bin")), Data([7, 8, 9]))
            XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent(
                "Library/Application Support/PlenactMigration/source-identities-v1.json"
            )), review.journal)
            XCTAssertTrue(store.hasNativeRestoreBackup)
            XCTAssertFalse(store.needsRecovery)
            try store.undoNativeSource()
            XCTAssertTrue(NSDictionary(dictionary: original).isEqual(to: defaults.persistentDomain(forName: domain)!))
            XCTAssertEqual(try Data(contentsOf: oldMedia), Data([1, 2, 3]))
            XCTAssertFalse(store.hasNativeRestoreBackup)
        }
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testInstallationFailureRestoresPreviousDestination
    /// @brief      Fail after partial preference/media changes and require verified transactional
    ///             rollback
    /// @details    Checks that `store.needsRecovery` is false
    ///
    /// @return     (Void) Void after exact original-state verification
    ///
    /// @throws     Fixture errors
    ///
    func testInstallationFailureRestoresPreviousDestination() throws
    {
        try fixture { _, destination, defaults, domain, store in

            let original = defaults.persistentDomain(forName: domain)!          /* Baseline before changes */

            XCTAssertThrowsError(try store.installNativeSource
            {
                defaults.set("partial", forKey: "Plenact.Partial")
                try FileManager.default.createDirectory(at: destination.appendingPathComponent(
                    "Documents"
                ), withIntermediateDirectories: true)
                try Data([9]).write(to: destination.appendingPathComponent("Documents/partial.bin"))
                throw CocoaError(.fileWriteUnknown)
            })
            XCTAssertTrue(NSDictionary(dictionary: original).isEqual(to: defaults.persistentDomain(forName: domain)!))
            XCTAssertFalse(FileManager.default.fileExists(atPath: destination.appendingPathComponent(
                "Documents/partial.bin"
            ).path))
            XCTAssertFalse(store.needsRecovery)
        }
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testTamperedPreferencesAreRejectedBeforeRestore
    /// @brief      Do not accept altered bytes merely because a backup folder name matches
    /// @details    Checks that `store.hasNativeRestoreBackup` is false
    ///
    /// @return     (Void) Void after integrity failure and no rollback-state creation
    ///
    /// @throws     Fixture errors
    ///
    func testTamperedPreferencesAreRejectedBeforeRestore() throws
    {
        try fixture { source, _, _, _, store in
            try Data("changed".utf8).write(to: source.appendingPathComponent("Preferences.plist"))
            XCTAssertThrowsError(try LocalBackupRestore.review(at: source))
            XCTAssertFalse(store.hasNativeRestoreBackup)
        }
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testUndeclaredMediaAndSymlinksAreRejected
    /// @brief      Verify full original-file membership and refuse filesystem link traversal
    /// @details    Checks `LocalBackupRestore.review` against the expected outcome
    ///
    /// @return     (Void) Void after both rejection paths
    ///
    /// @throws     Fixture errors
    ///
    func testUndeclaredMediaAndSymlinksAreRejected() throws
    {
        try fixture { source, _, _, _, _ in

            let directory =                                                     /* Working directory location */
                source.appendingPathComponent("Documents/CardAttachments")

            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let file = directory.appendingPathComponent("extra.bin")    /* File being processed */

            try Data([7]).write(to: file)
            XCTAssertThrowsError(try LocalBackupRestore.review(at: source))
            try FileManager.default.removeItem(at: directory)
            try FileManager.default.createSymbolicLink(at: source.appendingPathComponent("alias"), withDestinationURL: source.appendingPathComponent(
                "Preferences.plist"
            ))
            XCTAssertThrowsError(try LocalBackupRestore.review(at: source))
        }
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testRepeatedImportCannotReplacePreviousUndoEvidence
    /// @brief      Preserve the original destination rather than overwrite its recovery copy on
    ///             another import
    /// @details    Checks that `store.hasNativeRestoreBackup` is true
    ///
    /// @return     (Void) Void after rejecting repeat import and retaining undo
    ///
    /// @throws     Fixture or persistence errors
    ///
    func testRepeatedImportCannotReplacePreviousUndoEvidence() throws
    {
        try fixture { source, destination, defaults, domain, store in

            let review =                                        /* Review record being inspected */
                try LocalBackupRestore.review(at: source)

            try store.installNativeSource
            {
                try LocalBackupRestore.install(review, root: destination, defaults: defaults, domain: domain)
            }
            XCTAssertThrowsError(try store.installNativeSource {})
            XCTAssertTrue(store.hasNativeRestoreBackup)
            try store.undoNativeSource()
        }
    }


    ///
    /// @fcn        LocalBackupRestoreTests.testLargeRoutineBackupRestoresWithoutEmbeddedLocalReferences
    /// @brief      Verify large routine backup restores without embedded local references
    /// @details    Checks `raw.count`, `XCTUnwrap` and `PlanningRoutineStore.load` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLargeRoutineBackupRestoresWithoutEmbeddedLocalReferences() throws {
        try fixture(large: true) { source, destination, defaults, domain, store in
            let review = try LocalBackupRestore.review(at: source)
            let raw = try XCTUnwrap(review.values[PlanningRoutineStore.key] as? Data)
            let original = try JSONDecoder().decode(PlanningRoutineLibrary.self, from: raw)
            XCTAssertGreaterThan(raw.count, WorkspacePayload.limit)
            try store.installNativeSource {
                try LocalBackupRestore.install(review, root: destination, defaults: defaults, domain: domain)
            }
            XCTAssertLessThan(try XCTUnwrap(defaults.data(forKey: PlanningRoutineStore.key)).count, 128)
            XCTAssertEqual(try PlanningRoutineStore.load(from: defaults), original)
            try store.undoNativeSource()
            XCTAssertNil(defaults.object(forKey: PlanningRoutineStore.key))
        }
    }

}
