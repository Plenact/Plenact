// -------------------------------------------------------------------------------------------------
// @file       MigrationPreviewTests.swift
// @brief      Repeatable source identities and first canonical migration adapters
// @details    Supported User Data Model versions: 1.0; local journal/preview format 1. Uses
//             isolated source preferences and temporary media/journals only; never real accounts
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import Foundation
import XCTest


///
/// Exercises retry identity, integrity failure and explicit partial conversion boundaries
///
/// @section    Purpose
///     Demonstrate source preservation and portable metadata before full-workspace migration
///
@MainActor
final class MigrationPreviewTests: XCTestCase
{
    ///
    /// @fcn        MigrationPreviewTests.fixture(_:_:)
    /// @brief      Capture synthetic source values inside a disposable test container
    /// @details    Uses `FileManager.default.temporaryDirectory.appendingPathComponent`,
    ///             `FileManager.default.createDirectory` and `defaults.setPersistentDomain`
    ///
    /// @param[in]  values  Explicit saved preferences
    /// @param[in]  body    Assertions receiving the frozen backup and private journal path
    ///
    /// @return     (Void) Void after cleanup
    ///
    /// @throws     Setup, source capture or assertion support errors
    ///
    private func fixture(
        _ values: [String: Any] = [:],
        _ body:   (LegacyWorkspaceBackup, URL) throws -> Void) throws
    {
        let domain   =                                          /* Lookup or storage namespace */
            "Plenact.MigrationTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))
        let root     =                                          /* Synthetic workspace root    */
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defaults.setPersistentDomain(values, forName: domain)
        defer
        {
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: root)
        }

        let backup =                                                                            /* Recoverable native snapshot */
            try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)

        try body(backup, root.appendingPathComponent(
            "Library/Application Support/PlenactMigration/source-identities-v1.json"
        ))
    }


    ///
    /// @fcn        MigrationPreviewTests.library(category:)
    /// @brief      Build exact legacy label JSON without source examples or loaders
    /// @details    Uses `JSONSerialization.data`
    ///
    /// @param[in]  category  Referenced category, optionally missing for a rejection case
    ///
    /// @return     (Data) Synthetic label-library bytes
    ///
    /// @throws     JSON encoding errors
    ///
    private func library(category: String = "same") throws -> Data
    {
        try JSONSerialization.data(withJSONObject: [
            "categories": [["id": "same", "name": "  Personal 🪴  "]],
            "labels": [["id": "same", "name": "Quiet attention", "categoryID": category, "color":
                "green"]]
        ])
    }


    ///
    /// @fcn        MigrationPreviewTests.records(_:)
    /// @brief      Decode the preview's canonical record files for independent assertions
    /// @details    Uses `JSONSerialization.jsonObject`
    ///
    /// @param[in]  preview  Completed partial migration
    ///
    /// @return     ([[String: Any]]) Ordered JSON document objects
    ///
    /// @throws     Missing output or invalid JSON
    ///
    private func records(_ preview: MigrationPreview) throws -> [[String: Any]]
    {
        let folder =                                                                                    /* Working folder location */
            try XCTUnwrap(preview.files.fileWrappers?["MigrationPreview"]?.fileWrappers?["Records"])

        return try (folder.fileWrappers ?? [:]).sorted { $0.key < $1.key }.map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap($0.value.regularFileContents)) as? [String: Any])
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testIdentitySurvivesRestartAndPreservesOwnerDiscriminators
    /// @brief      Retry mappings without merging owners, kinds or distinct source creations
    /// @details    Checks `reopened.resolve` and `reopened.sourceInstallationID` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after source-key comparisons
    ///
    /// @throws     Journal resolution/encoding errors
    ///
    func testIdentitySurvivesRestartAndPreservesOwnerDiscriminators() throws
    {
        var journal  = MigrationIdentityJournal()                       /* Migration identity journal      */
        let source   =                                                  /* Source value for this operation */
            MigrationSourceIdentity(recordType: "card", owner: "collection-A", legacyID: "7", discriminator: nil)
        let identity = try journal.resolve(source)                      /* Stable record reference         */
        var reopened =                                                  /* Instance reloaded from storage  */
            try MigrationIdentityJournal.decode(journal.encoded())

        XCTAssertEqual(try reopened.resolve(source), identity)
        XCTAssertEqual(reopened.sourceInstallationID, journal.sourceInstallationID)
        for other in [
            MigrationSourceIdentity(recordType: "card", owner: "collection-B", legacyID: "7", discriminator: nil),
            MigrationSourceIdentity(recordType: "list", owner: "collection-A", legacyID: "7", discriminator: nil),
            MigrationSourceIdentity(recordType: "card", owner: "collection-A", legacyID: "7", discriminator:
                "source-created-2"
            )
        ]
        {
            XCTAssertNotEqual(try reopened.resolve(other), identity)
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testCorruptFutureUnknownAndCollidingJournalsAreRejected
    /// @brief      Fail closed rather than silently resetting or dropping mapping evidence
    /// @details    Checks `MigrationIdentityJournal.decode` against the expected outcome
    ///
    /// @return     (Void) Void after structural rejection cases
    ///
    /// @throws     Fixture encoding errors
    ///
    func testCorruptFutureUnknownAndCollidingJournalsAreRejected() throws
    {
        XCTAssertThrowsError(try MigrationIdentityJournal.decode(Data("not-json".utf8)))

        var journal = MigrationIdentityJournal()        /* Migration identity journal */

        _ = try journal.resolve(MigrationSourceIdentity(recordType: "label", owner: "labels", legacyID:
            "one", discriminator: nil))

        var object =                                                                                    /* Decoded JSON object */
            try XCTUnwrap(JSONSerialization.jsonObject(with: journal.encoded()) as? [String: Any])

        object["formatVersion"] = 4

        XCTAssertThrowsError(try MigrationIdentityJournal.decode(JSONSerialization.data(withJSONObject: object)))

        object["formatVersion"] = 1
        object["future"] = true

        XCTAssertThrowsError(try MigrationIdentityJournal.decode(JSONSerialization.data(withJSONObject: object)))
        object.removeValue(forKey: "future")

        let entries =                                                   /* Entries being processed */
            try XCTUnwrap(object["entries"] as? [[String: Any]])

        object["entries"] = entries + entries

        XCTAssertThrowsError(try MigrationIdentityJournal.decode(JSONSerialization.data(withJSONObject: object)))

        object["entries"] = entries
        object["previewWorkspaceID"] = "00000000-0000-0000-0000-000000000000"

        XCTAssertThrowsError(try MigrationIdentityJournal.decode(JSONSerialization.data(withJSONObject: object)))
    }


    ///
    /// @fcn        MigrationPreviewTests.testStaleJournalWriterCannotOverwriteDurableMappings
    /// @brief      Compare the exact baseline before atomic replacement
    /// @details    Checks `MigrationIdentityStore.save` and `MigrationIdentityStore.read` against
    ///             the expected outcome
    ///
    /// @return     (Void) Void after durable bytes remain unchanged
    ///
    /// @throws     Fixture or journal I/O errors
    ///
    func testStaleJournalWriterCannotOverwriteDurableMappings() throws
    {
        try fixture { _, url in

            let journal = MigrationIdentityJournal()    /* Migration identity journal */

            try MigrationIdentityStore.save(journal, at: url, expected: nil)

            let original =                                              /* Baseline before changes */
                try XCTUnwrap(MigrationIdentityStore.read(at: url))

            XCTAssertThrowsError(try MigrationIdentityStore.save(MigrationIdentityJournal(), at: url, expected: nil))
            XCTAssertEqual(try MigrationIdentityStore.read(at: url), original)
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testConvertedRecordsAreStableAndRetainExactWriting
    /// @brief      Convert labels/display values twice, independently preserving source bytes and
    ///             UUID links
    /// @details    Checks `first.recordCount`, `JSONSerialization.data` and `category` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after attaching actual Swift output for external schema validation
    ///
    /// @throws     Fixture, conversion or output-decoding errors
    ///
    func testConvertedRecordsAreStableAndRetainExactWriting() throws
    {
        let source = try library()      /* Source value for this operation */

        try fixture(["Plenact.LabelLibrary.v1": source, "Plenact.ActivityShowsCovers": false,
            "Plenact.BoardPresentation.v1": "overview", "Plenact.Board.v1": Data("[]".utf8)]) { backup, url in

            let first  =                                                        /* First comparison value  */
                try MigrationPreview.prepare(backup: backup, journalURL: url)
            let second =                                                        /* Second comparison value */
                try MigrationPreview.prepare(backup: backup, journalURL: url)

            XCTAssertEqual(first.recordCount, 3)

            let documents = try records(first)          /* Store document snapshots         */
            let repeated  = try records(second)         /* Result of the repeated operation */

            XCTAssertEqual(try JSONSerialization.data(withJSONObject: documents, options: .sortedKeys),
                try JSONSerialization.data(withJSONObject: repeated, options: .sortedKeys))

            let category =                                                      /* Category comparison fixture */
                try XCTUnwrap(documents[0]["payload"] as? [String: Any])
            let label    =                                                      /* Resolved display label      */
                try XCTUnwrap(documents[1]["payload"] as? [String: Any])

            XCTAssertEqual(category["name"] as? String, "  Personal 🪴  ")
            XCTAssertEqual(label["category_id"] as? String, documents[0]["id"] as? String)
            XCTAssertNotEqual(documents[0]["id"] as? String, documents[1]["id"] as? String)
            XCTAssertEqual(try MigrationBackupReader.file("Preferences.plist", in: first.files),
                try MigrationBackupReader.file("Preferences.plist", in: backup.files))

            let copy =          /* Independent working copy */
                try MigrationBackupReader.file("MigrationPreview/IdentityJournal.json", in: first.files)

            XCTAssertEqual(copy, try MigrationIdentityStore.read(at: url))
            XCTAssertEqual(first.remainingStores, ["Plenact.Board.v1"])

            let attachment =    /* Synthetic test evidence */
                XCTAttachment(data: try JSONSerialization.data(withJSONObject: documents, options: [.prettyPrinted, .sortedKeys]),
                    uniformTypeIdentifier: "public.json")

            attachment.name = "native-migration-records.json"
            attachment.lifetime = .keepAlways

            add(attachment)
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testUnsetFalseAndTrueDisplayChoicesRemainDistinct
    /// @brief      Never coerce missing preferences into the current platform's defaults
    /// @details    Checks `payload` against the expected outcome
    ///
    /// @return     (Void) Void after complete-value payload checks
    ///
    /// @throws     Fixture or conversion errors
    ///
    func testUnsetFalseAndTrueDisplayChoicesRemainDistinct() throws
    {
        try fixture(["Plenact.CardCovers.enabled": false, "Plenact.ActivityShowsCovers": true]) { backup, url in

            let payload =       /* Canonical record payload */
                try XCTUnwrap(records(MigrationPreview.prepare(backup: backup, journalURL: url)).first?[
                    "payload"] as? [String: Any])

            XCTAssertEqual(payload["card_covers_enabled"] as? Bool, false)
            XCTAssertEqual(payload["activity_shows_covers"] as? Bool, true)
            XCTAssertTrue(payload["board_presentation"] is NSNull)
            XCTAssertTrue(payload["activity_recent_square_cards"] is NSNull)
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testAbsentStoresNeverManufacturePortableExamples
    /// @brief      Leave an empty source empty even though the app has bundled defaults
    /// @details    Checks `result.recordCount` and `report` against the expected outcome
    ///
    /// @return     (Void) Void after confirming explicit partial/unlinked status
    ///
    /// @throws     Fixture or conversion errors
    ///
    func testAbsentStoresNeverManufacturePortableExamples() throws
    {
        try fixture { backup, url in

            let result =                                                        /* Result being assembled */
                try MigrationPreview.prepare(backup: backup, journalURL: url)

            XCTAssertEqual(result.recordCount, 0)

            let report =        /* Validation findings */
                try XCTUnwrap(JSONSerialization.jsonObject(with: MigrationBackupReader.file(
                    "MigrationPreview/Report.json", in: result.files)) as? [String: Any])

            XCTAssertEqual(report["portable_conversion_complete"] as? Bool, false)
            XCTAssertEqual(report["cloud_account_linked"] as? Bool, false)
            XCTAssertEqual(report["workspace_identity_scope"] as? String, "local_preview")
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testCustomLabelColorStaysPendingWithOriginalCatalog
    /// @brief      Verify custom label color stays pending with original catalog
    /// @details    Checks `preview.remainingStores.contains`, `report` and `records` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCustomLabelColorStaysPendingWithOriginalCatalog() throws
    {
        var catalog = try JSONDecoder().decode(LabelLibrary.self, from: library())
        catalog.labels[0].color = try XCTUnwrap(KanbanLabelColor(rawValue: "#0033FF"))
        try fixture(["Plenact.LabelLibrary.v1": JSONEncoder().encode(catalog)]) { backup, url in
            let preview = try MigrationPreview.prepare(backup: backup, journalURL: url)
            XCTAssertTrue(preview.remainingStores.contains("Plenact.LabelLibrary.v1"))
            let report = try XCTUnwrap(JSONSerialization.jsonObject(with: MigrationBackupReader.file(
                "MigrationPreview/Report.json", in: preview.files)) as? [String: Any])
            XCTAssertEqual(report["pending_custom_label_color_count"] as? Int, 1)
            XCTAssertTrue(try records(preview).contains { ($0["payload"] as? [String: Any])?["color"] as? String == "blue" })
            XCTAssertEqual(try MigrationBackupReader.file("Preferences.plist", in: preview.files),
                           try MigrationBackupReader.file("Preferences.plist", in: backup.files))
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testSublabelPreviewRetainsNativeHierarchyForLaterConversion
    /// @brief      Verify sublabel preview retains native hierarchy for later conversion
    /// @details    Checks `preview.remainingStores.contains`, `records` and
    ///             `MigrationBackupReader.file` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSublabelPreviewRetainsNativeHierarchyForLaterConversion() throws
    {
        var catalog = try JSONDecoder().decode(LabelLibrary.self, from: library())
        let root = try XCTUnwrap(catalog.labels.first)
        let child = try catalog.sublabel(named: "Idea", under: root.id, color: .blue)
        try fixture(["Plenact.LabelLibrary.v1": JSONEncoder().encode(catalog)]) { backup, url in
            let preview = try MigrationPreview.prepare(backup: backup, journalURL: url)
            XCTAssertTrue(preview.remainingStores.contains("Plenact.LabelLibrary.v1"))
            XCTAssertTrue(try records(preview).contains { ($0["payload"] as? [String: Any])?["name"] as? String == child.name })
            XCTAssertEqual(try MigrationBackupReader.file("Preferences.plist", in: preview.files),
                           try MigrationBackupReader.file("Preferences.plist", in: backup.files))
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testMissingLabelCategoryRejectsWithoutCreatingJournal
    /// @brief      Do not fabricate a category to make a broken source library appear valid
    /// @details    Checks `MigrationPreview.prepare` and `MigrationIdentityStore.read` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after verifying no output identity file is persisted
    ///
    /// @throws     Fixture errors
    ///
    func testMissingLabelCategoryRejectsWithoutCreatingJournal() throws
    {
        try fixture(["Plenact.LabelLibrary.v1": library(category: "missing")]) { backup, url in
            XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
            XCTAssertNil(try MigrationIdentityStore.read(at: url))
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testDuplicateLabelsAndUnknownSourceFieldsAreRejected
    /// @brief      Reject lossy decoder normalization and ambiguous duplicate source identities
    /// @details    Checks `MigrationPreview.prepare` and `MigrationIdentityStore.read` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after explicit failures
    ///
    /// @throws     Fixture encoding errors
    ///
    func testDuplicateLabelsAndUnknownSourceFieldsAreRejected() throws
    {
        var object =                                                                            /* Decoded JSON object         */
            try XCTUnwrap(JSONSerialization.jsonObject(with: library()) as? [String: Any])
        let labels =                                                                            /* Available label definitions */
            try XCTUnwrap(object["labels"] as? [[String: Any]])

        object["labels"] = labels + labels

        try fixture(["Plenact.LabelLibrary.v1": JSONSerialization.data(withJSONObject: object)]) { backup, url in
            XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
            XCTAssertNil(try MigrationIdentityStore.read(at: url))
        }

        object["labels"] = labels
        object["new-field"] = "must not be discarded"

        try fixture(["Plenact.LabelLibrary.v1": JSONSerialization.data(withJSONObject: object)]) { backup, url in
            XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testWrongNativePreferenceTypesAreNotCoerced
    /// @brief      Distinguish Boolean storage from integer 0/1 and reject future display tokens
    /// @details    Checks `MigrationPreview.prepare` and `MigrationIdentityStore.read` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after explicit rejection
    ///
    /// @throws     Fixture errors
    ///
    func testWrongNativePreferenceTypesAreNotCoerced() throws
    {
        for values: [String: Any] in [["Plenact.CardCovers.enabled": 1], [
            "Plenact.BoardPresentation.v1":
            "future"]]
        {
            try fixture(values) { backup, url in
                XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
                XCTAssertNil(try MigrationIdentityStore.read(at: url))
            }
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testChangedSourceEvidenceBlocksBeforeJournalWrite
    /// @brief      Hash-check source bytes rather than converting an unverified modified wrapper
    /// @details    Checks `MigrationPreview.prepare` and `MigrationIdentityStore.read` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after integrity rejection
    ///
    /// @throws     Fixture errors
    ///
    func testChangedSourceEvidenceBlocksBeforeJournalWrite() throws
    {
        try fixture { backup, url in

            let original =                                                      /* Baseline before changes */
                try XCTUnwrap(backup.files.fileWrappers?["Preferences.plist"])

            backup.files.removeFileWrapper(original)

            let changed =       /* Value with requested edits */
                FileWrapper(regularFileWithContents: try PropertyListSerialization.data(fromPropertyList: [
                    "changed": true], format: .binary, options: 0))

            changed.preferredFilename = "Preferences.plist"

            backup.files.addFileWrapper(changed)
            XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
            XCTAssertNil(try MigrationIdentityStore.read(at: url))
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testPendingReviewRecoveryBlocksConversion
    /// @brief      Preserve pending recovery rather than executing or ignoring its transactional
    ///             boundary
    /// @details    Checks `MigrationPreview.prepare` and `MigrationIdentityStore.read` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after blocked conversion
    ///
    /// @throws     Fixture errors
    ///
    func testPendingReviewRecoveryBlocksConversion() throws
    {
        try fixture(["Plenact.DailyReviewTransaction.v1": Data("pending".utf8)]) { backup, url in
            XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
            XCTAssertNil(try MigrationIdentityStore.read(at: url))
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testDeviceAndRecoveryStateAreNotListedAsSyncWork
    /// @brief      Preserve local state while keeping the partial conversion's remaining work
    ///             explicit
    /// @details    Checks `result.remainingStores` and `report` against the expected outcome
    ///
    /// @return     (Void) Void after lifecycle classification assertions
    ///
    /// @throws     Fixture or report errors
    ///
    func testDeviceAndRecoveryStateAreNotListedAsSyncWork() throws
    {
        try fixture(["Plenact.ActivityRecents.v1": Data("[]".utf8), "Plenact.ExampleLoadUndo.v1": Data(
            "old-source"
        .utf8),
            "Plenact.SavedCardIDs.v1": [7]]) { backup, url in

            let result =                                                        /* Result being assembled */
                try MigrationPreview.prepare(backup: backup, journalURL: url)

            XCTAssertEqual(result.remainingStores, ["Plenact.SavedCardIDs.v1"])

            let report =        /* Validation findings */
                try XCTUnwrap(JSONSerialization.jsonObject(with: MigrationBackupReader.file(
                    "MigrationPreview/Report.json", in: result.files)) as? [String: Any])

            XCTAssertEqual(report["device_local_stores_preserved"] as? [String], [
                "Plenact.ActivityRecents.v1"])
            XCTAssertEqual(report["recovery_stores_preserved"] as? [String], [
                "Plenact.ExampleLoadUndo.v1"])
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testCorruptExistingJournalIsNeverReset
    /// @brief      Retain original corrupt evidence when conversion cannot trust retry identity
    /// @details    Checks `MigrationPreview.prepare` and `Data` against the expected outcome
    ///
    /// @return     (Void) Void after exact file-byte comparison
    ///
    /// @throws     Fixture or filesystem errors
    ///
    func testCorruptExistingJournalIsNeverReset() throws
    {
        try fixture(["Plenact.LabelLibrary.v1": library()]) { backup, url in
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

            let original = Data("corrupt-journal".utf8)         /* Baseline before changes */

            try original.write(to: url)
            XCTAssertThrowsError(try MigrationPreview.prepare(backup: backup, journalURL: url))
            XCTAssertEqual(try Data(contentsOf: url), original)
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testExistingNamespaceCannotBeReplacedEvenWithCurrentBaseline
    /// @brief      Keep source-installation and portable identities immutable across valid writes
    /// @details    Checks `MigrationIdentityStore.save` and `MigrationIdentityStore.read` against
    ///             the expected outcome
    ///
    /// @return     (Void) Void after rejecting a fresh namespace and preserving exact journal bytes
    ///
    /// @throws     Fixture or journal errors
    ///
    func testExistingNamespaceCannotBeReplacedEvenWithCurrentBaseline() throws
    {
        try fixture { _, url in

            let original = MigrationIdentityJournal()           /* Baseline before changes */

            try MigrationIdentityStore.save(original, at: url, expected: nil)

            let baseline =                                              /* Original state for comparison */
                try XCTUnwrap(MigrationIdentityStore.read(at: url))

            XCTAssertThrowsError(try MigrationIdentityStore.save(MigrationIdentityJournal(), at: url, expected: baseline))
            XCTAssertEqual(try MigrationIdentityStore.read(at: url), baseline)
        }
    }


    ///
    /// @fcn        MigrationPreviewTests.testSubsequentBackupPreservesJournalAndPreviewResumesItsNamespace
    /// @brief      Capture durable migration state alongside source bytes before another conversion
    ///             attempt
    /// @details    Checks `MigrationBackupReader.file` and `JSONSerialization.data` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after round-trip source identity and original journal-byte checks
    ///
    /// @throws     Fixture, source-capture or conversion errors
    ///
    func testSubsequentBackupPreservesJournalAndPreviewResumesItsNamespace() throws
    {
        try fixture(["Plenact.LabelLibrary.v1": library()]) { backup, url in

            let first    =                                                      /* First comparison value        */
                try MigrationPreview.prepare(backup: backup, journalURL: url)
            let baseline =                                                      /* Original state for comparison */
                try XCTUnwrap(MigrationIdentityStore.read(at: url))
            let domain   =                                                      /* Lookup or storage namespace   */
                "Plenact.MigrationResumeTests." + UUID().uuidString
            let defaults =                                                      /* Preference store under test   */
                try XCTUnwrap(UserDefaults(suiteName: domain))

            defaults.setPersistentDomain(try MigrationBackupReader.values(in: backup), forName: domain)
            defer
            {
                defaults.removePersistentDomain(forName: domain)
            }

            var root = url      /* Synthetic workspace root */

            for _ in 0..<4
            {
                root.deleteLastPathComponent()
            }

            let resumedBackup =                                                                         /* Resumed backup */
                try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)

            XCTAssertEqual(try MigrationBackupReader.file("Migration/IdentityJournal.json", in: resumedBackup.files), baseline)

            let resumed =                                                               /* Resumed comparison fixture */
                try MigrationPreview.prepare(backup: resumedBackup, journalURL: url)

            XCTAssertEqual(try JSONSerialization.data(withJSONObject: records(first), options: .sortedKeys),
                try JSONSerialization.data(withJSONObject: records(resumed), options: .sortedKeys))
        }
    }
}
