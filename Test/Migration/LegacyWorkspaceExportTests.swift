// -------------------------------------------------------------------------------------------------
// @file       LegacyWorkspaceExportTests.swift
// @brief      Native migration-preparation backup regression coverage
// @details    Supports User Data Model 1.0 preparation and source backup format 1 only. All tests
//             use isolated preferences and temporary synthetic media; no user data is read
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import Foundation
import XCTest


///
/// Verifies exact source preservation before portable migration is implemented
///
/// @section    Purpose
///     Exercise corruption, absence, media safety, native decoding and immutable export boundaries
///
@MainActor
final class LegacyWorkspaceExportTests: XCTestCase
{
    ///
    /// @fcn        LegacyWorkspaceExportTests.fixture(_:)
    /// @brief      Run an isolated capture scenario and remove only its owned temporary fixtures
    /// @details    Uses `FileManager.default.temporaryDirectory.appendingPathComponent`,
    ///             `FileManager.default.createDirectory` and `defaults.removePersistentDomain`
    ///
    /// @param[in]  body  Assertions receiving a fresh preferences suite, domain and container
    ///
    /// @return     (Void) Void after test cleanup
    ///
    /// @throws     Fixture setup or assertion-support errors
    ///
    private func fixture(_ body: (UserDefaults, String, URL) throws -> Void) throws
    {
        let domain   = "Plenact.ExportTests." + UUID().uuidString                               /* Lookup or storage namespace */
        let defaults =                                                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))
        let root     =                                                                          /* Synthetic workspace root    */
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer
        {
            defaults.removePersistentDomain(forName: domain)
            try? FileManager.default.removeItem(at: root)
        }
        try body(defaults, domain, root)
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testUserDataExportIncludesHistoryAndSettingsButExcludesCredentials
    /// @brief      Verify the export includes reviewed history and settings while excluding
    ///             credential preferences
    /// @details    Checks `preferences` and `defaults.string` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testUserDataExportIncludesHistoryAndSettingsButExcludesCredentials() throws
    {
        try fixture { defaults, domain, root in
            defaults.set(Data("[]".utf8), forKey: DayListHistoryStore.key)
            defaults.set(false, forKey: "today.slogan.soundEnabled")
            defaults.set("secret", forKey: "Plenact.authToken")
            defaults.set("secret", forKey: "password")
            let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain,
                root: root)
            let preferences = try XCTUnwrap(PropertyListSerialization.propertyList(
                from: bytes("Preferences.plist", in: backup.files), format: nil) as? [String: Any])
            XCTAssertEqual(preferences[DayListHistoryStore.key] as? Data, Data("[]".utf8))
            XCTAssertEqual(preferences["today.slogan.soundEnabled"] as? Bool, false)
            XCTAssertNil(preferences["Plenact.authToken"])
            XCTAssertNil(preferences["password"])
            XCTAssertEqual(defaults.string(forKey: "password"), "secret")
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testUserDataArchiveCreatesZIPAndReportsFailure
    /// @brief      Verify ZIP creation and failure reporting without removing the original backup
    ///             directory
    /// @details    Checks `archive.range`, `UserDataExportArchive.create` and
    ///             `FileManager.default.fileExists` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testUserDataArchiveCreatesZIPAndReportsFailure() throws
    {
        try fixture { defaults, domain, root in
            let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain,
                root: root)
            let source = root.appendingPathComponent("Plenact User Data")
            try backup.files.write(to: source, options: .atomic, originalContentsURL: nil)
            let output = root.appendingPathComponent("export.zip")
            try UserDataExportArchive.create(directory: source, destination: output)
            let archive = try Data(contentsOf: output)
            XCTAssertEqual(Array(archive.prefix(4)), [0x50, 0x4b, 0x03, 0x04])
            XCTAssertNotNil(archive.range(of: Data("Preferences.plist".utf8)))
            XCTAssertNotNil(archive.range(of: Data("NativePreflight.json".utf8)))
            let failed = root.appendingPathComponent("missing/export.zip")
            XCTAssertThrowsError(try UserDataExportArchive.create(directory: source,
                destination: failed))
            XCTAssertFalse(FileManager.default.fileExists(atPath: failed.path))
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.bytes(_:in:)
    /// @brief      Resolve a known relative path inside an in-memory backup
    /// @details    Uses `path.split`
    ///
    /// @param[in]  path     Expected backup entry
    /// @param[in]  wrapper  Complete directory tree
    ///
    /// @return     (Data) Original regular-file bytes
    ///
    /// @throws     An XCTest unwrap failure for a missing entry
    ///
    private func bytes(_ path: String, in wrapper: FileWrapper) throws -> Data
    {
        var entry = wrapper     /* Entry being processed */

        for part in path.split(separator: "/")
        {
            entry = try XCTUnwrap(entry.fileWrappers?[String(part)])
        }
        return try XCTUnwrap(entry.regularFileContents)
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testAbsentStoresDoNotBecomeExamples
    /// @brief      Keep absent stores absent, excluding registered defaults and unrelated
    ///             preferences
    /// @details    Checks `defaults.data`, `values?.count` and `backup.storeCount` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after verifying an explicitly incomplete portable-conversion report
    ///
    /// @throws     Fixture or plist errors
    ///
    func testAbsentStoresDoNotBecomeExamples() throws
    {
        try fixture { defaults, domain, root in
            // A volatile domain is local to this reader. register(defaults:) leaks into other suites.
            let fallback = UserDefaults.argumentDomain
            let previous = defaults.volatileDomain(forName: fallback)
            defaults.removeVolatileDomain(forName: fallback)
            defaults.setVolatileDomain(["Plenact.Board.v1": Data("[]".utf8)], forName: fallback)
            defer {
                defaults.removeVolatileDomain(forName: fallback)
                defaults.setVolatileDomain(previous, forName: fallback)
            }
            XCTAssertNotNil(defaults.data(forKey: "Plenact.Board.v1"))
            defaults.set("private", forKey: "unrelated-secret")

            let backup =                                                                                /* Recoverable native snapshot */
                try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
            let values =                                                                                /* Values being processed      */
                try PropertyListSerialization.propertyList(from: bytes("Preferences.plist", in: backup.files), format: nil) as? [String: Any]

            XCTAssertEqual(values?.count, 0)
            XCTAssertEqual(backup.storeCount, 0)

            let report =        /* Validation findings */
                try JSONSerialization.jsonObject(with: bytes("NativePreflight.json", in: backup.files)) as? [String: Any]

            XCTAssertEqual(report?["portable_conversion_complete"] as? Bool, false)
            XCTAssertEqual(defaults.string(forKey: "unrelated-secret"), "private")
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testCorruptBytesAndRecoveryArePreserved
    /// @brief      Preserve undecodable data and report recovery without executing either store
    /// @details    Checks `values`, `backup.reviewCodes.contains` and `NSDictionary` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void after exact source-byte and review-code comparisons
    ///
    /// @throws     Fixture or serialization errors
    ///
    func testCorruptBytesAndRecoveryArePreserved() throws
    {
        try fixture { defaults, domain, root in

            let corrupt = Data([0, 255, 3])     /* Malformed input fixture */

            defaults.set(corrupt, forKey: "Plenact.Board.v1")
            defaults.set(Data("pending".utf8), forKey: "Plenact.DailyReviewTransaction.v1")

            let before =                                                                                /* State before the operation  */
                defaults.persistentDomain(forName: domain)!
            let backup =                                                                                /* Recoverable native snapshot */
                try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
            let values =                                                                                /* Values being processed      */
                try XCTUnwrap(try PropertyListSerialization.propertyList(from: bytes(
                    "Preferences.plist", in: backup.files), format: nil) as? [String: Any])

            XCTAssertEqual(values["Plenact.Board.v1"] as? Data, corrupt)
            XCTAssertTrue(backup.reviewCodes.contains("native_decode_failed: Plenact.Board.v1"))
            XCTAssertTrue(backup.reviewCodes.contains(
                "pending_recovery_transaction: Plenact.DailyReviewTransaction.v1"
            ))
            XCTAssertTrue(NSDictionary(dictionary: before).isEqual(to: defaults.persistentDomain(forName: domain)!))
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testUnknownKeysAreNotSilentlyExported
    /// @brief      Surface unknown app storage without guessing that its contents are safe
    /// @details    Checks `backup.storeCount`, `backup.reviewCodes` and `defaults.string` against
    ///             the expected outcome
    ///
    /// @return     (Void) Void after checking review status and source retention
    ///
    /// @throws     Fixture or capture errors
    ///
    func testUnknownKeysAreNotSilentlyExported() throws
    {
        try fixture { defaults, domain, root in
            defaults.set("sensitive", forKey: "Plenact.Future.private")

            let backup =                                                                                /* Recoverable native snapshot */
                try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)

            XCTAssertEqual(backup.storeCount, 0)
            XCTAssertEqual(backup.reviewCodes, ["unclassified_preference: Plenact.Future.private"])
            XCTAssertEqual(defaults.string(forKey: "Plenact.Future.private"), "sensitive")
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testEveryMediaAreaPreservesOriginals
    /// @brief      Include unreferenced original files in all owned areas with exact source bytes
    /// @details    Checks `backup.mediaCount` and `bytes` against the expected outcome
    ///
    /// @return     (Void) Void after comparing each preserved file
    ///
    /// @throws     Fixture, media I/O or capture errors
    ///
    func testEveryMediaAreaPreservesOriginals() throws
    {
        try fixture { defaults, domain, root in
            for area in LegacyWorkspaceExport.mediaRoots
            {
                let folder = root.appendingPathComponent(area)          /* Working folder location */

                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Data([0, 1, 255]).write(to: folder.appendingPathComponent("original.bin"))
            }

            let backup =                                                                                /* Recoverable native snapshot */
                try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)

            XCTAssertEqual(backup.mediaCount, 4)
            for area in LegacyWorkspaceExport.mediaRoots
            {
                XCTAssertEqual(try bytes(area + "/original.bin", in: backup.files), Data([0, 1, 255]))
            }
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testSymlinkMediaRejectsWholeCapture
    /// @brief      Reject even an internal symlink rather than exporting an incomplete successful
    ///             backup
    /// @details    Checks `LegacyWorkspaceExport.capture` and `Data` against the expected outcome
    ///
    /// @return     (Void) Void after checking the original linked file remains untouched
    ///
    /// @throws     Fixture or filesystem errors
    ///
    func testSymlinkMediaRejectsWholeCapture() throws
    {
        try fixture { defaults, domain, root in

            let folder =                                                                /* Working folder location */
                root.appendingPathComponent(LegacyWorkspaceExport.mediaRoots[0])

            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

            let original =                                      /* Baseline before changes */
                folder.appendingPathComponent("original.bin")

            try Data([7]).write(to: original)
            try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("alias.bin"), withDestinationURL: original)
            XCTAssertThrowsError(try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root))
            XCTAssertEqual(try Data(contentsOf: original), Data([7]))
        }
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testNativeDecodersRejectFutureVersionAndWrongType
    /// @brief      Distinguish valid source, unsupported documents and incorrectly stored native
    ///             types
    /// @details    Checks `LegacyStoreValidation.check` against the expected outcome
    ///
    /// @return     (Void) Void after checking stable review codes
    ///
    /// @throws     Native fixture encoding errors
    ///
    func testNativeDecodersRejectFutureVersionAndWrongType() throws
    {
        XCTAssertNil(LegacyStoreValidation.check(key: "Plenact.Board.v1", value: Data("[]".utf8)))
        XCTAssertEqual(LegacyStoreValidation.check(key: "Plenact.DailyPlans.v1", value: Data(
            "{\"version\":2,\"plans\":{}}"
        .utf8)),
            "unsupported_store_version"
        )
        XCTAssertEqual(LegacyStoreValidation.check(key: "Plenact.CardCovers.enabled", value: NSNumber(value: 1)),
            "wrong_storage_type"
        )
        XCTAssertNil(LegacyStoreValidation.check(key: "Plenact.CardCovers.enabled", value: true))
    }


    ///
    /// @fcn        LegacyWorkspaceExportTests.testMissingAndUnsafeMediaReferencesRequireReview
    /// @brief      Never represent a missing original as an empty asset or accept a path as a
    ///             filename
    /// @details    Checks `LegacyStoreValidation.mediaIssues` against the expected outcome
    ///
    /// @return     (Void) Void after checking reference diagnostics
    ///
    func testMissingAndUnsafeMediaReferencesRequireReview()
    {
        XCTAssertEqual(LegacyStoreValidation.mediaIssues(["fileName": "missing.bin"], store: "test", files: []), [
            "missing_media: test"])
        XCTAssertEqual(LegacyStoreValidation.mediaIssues(["photoFileName": "../private"], store:
            "test", files: []), [
            "unsafe_media_reference: test"])
        XCTAssertTrue(LegacyStoreValidation.mediaIssues(["fileName": "ok.bin"], store: "test", files: [
            "Documents/CardAttachments/ok.bin"]).isEmpty)
    }
}


/// @section Purpose
///     Keep new header placement metadata and attached originals in the native backup
extension LegacyWorkspaceExportTests
{
    ///
    /// @fcn        LegacyWorkspaceExportTests.testHeaderPhotoNativeBackupPreservesOriginalBytes
    /// @brief      Native export retains the complete board bytes containing independent header
    ///             crops
    /// @details    Checks `preferences` and `backup.reviewCodes.contains` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testHeaderPhotoNativeBackupPreservesOriginalBytes() throws
    {
        try fixture { defaults, domain, root in
            let photo = KanbanAttachment(exampleImage: .garden)
            var card = KanbanCard(id: 1, word: "Header", listTitle: "Local", checklists: [],
                                  attachments: [photo])
            try card.setHeaderPhoto(CardHeaderPhoto(attachmentID: photo.id, zoom: 1.5))
            let data = try JSONEncoder().encode([KanbanList(id: 1, title: "Local", cards: [card])])
            defaults.set(data, forKey: "Plenact.Board.v1")
            let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain,
                                                           root: root)
            let preferences = try XCTUnwrap(PropertyListSerialization.propertyList(
                from: bytes("Preferences.plist", in: backup.files), format: nil) as? [String: Any])
            XCTAssertEqual(preferences["Plenact.Board.v1"] as? Data, data)
            XCTAssertFalse(backup.reviewCodes.contains("native_decode_failed: Plenact.Board.v1"))
        }
    }
}
