// -------------------------------------------------------------------------------------------------
// @file       PerformanceIntegrity.swift
// @brief      Data integrity under load
// @details    Checks mutation, persistence, backup and recovery against synthetic workspaces
//
// -------------------------------------------------------------------------------------------------

import XCTest
import UIKit
@testable import Plenact

///
/// Performance integrity tests
///
/// @section    Purpose
///     Exercise performance integrity with `testMutationAndPersistence` and
///     `testBackupAndMediaRecovery`
///
@MainActor
final class PerformanceIntegrityTests: XCTestCase {
    ///
    /// @fcn        PerformanceIntegrityTests.testMutationAndPersistence
    /// @brief      Verify mutation and persistence
    /// @details    Checks `card.word`, `card.editHistory?.last?.changes.first?.field` and
    ///             `BoardCardMovement.move` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMutationAndPersistence() throws {
        let fixture = PerformanceFixture()
        let level = PerformanceFixture.level
        let count = level == .quick ? 20 : 1000
        let domain = "Plenact.Performance." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let baseline = fixture.cards(100)
        var document = fixture.document(baseline)
        var lists = document.weeks[0].collection.lists
        let source = lists[0].id, destination = lists[1].id
        var saved: Set<Int> = [1]
        try PerformanceFixture.measure("mutate", count) {
            for id in 101..<(101 + count) {
                var card = lists[0].makeItem(id: id, title: "New \(id)", createdAt: fixture.day,
                    presentationOverride: id.isMultiple(of: 2) ? .card : .note,
                    creationPreferences: LocalProfilePreferences())
                lists[0].cards.append(card)
                card.word = "Edited \(id)"
                lists[0].cards[baseline.count] = card
                // Assigning into the live list records a revision. Preserve that revision during movement.
                card = lists[0].cards[baseline.count]
                XCTAssertEqual(card.word, "Edited \(id)")
                XCTAssertEqual(card.editHistory?.last?.changes.first?.field, "word")
                saved.insert(id)
                XCTAssertTrue(try BoardCardMovement.move(id, to: destination, in: &lists))
                card.listTitle = lists[1].title
                XCTAssertEqual(lists[1].cards.last, card)
                BoardContentDeletion.card(id, in: &lists, savedCardIDs: &saved)
                XCTAssertTrue(lists[1].retiredCardIDs.contains(id))
            }
        }
        XCTAssertEqual(saved, [1])
        XCTAssertTrue(lists.flatMap(\.cards) == baseline)
        for index in 0..<level.cycles {
            let target = index.isMultiple(of: 2) ? destination : source
            XCTAssertTrue(try BoardCardMovement.move(2, to: target, in: &lists))
            document.weeks[0].collection.lists = lists
            try PerformanceFixture.measure("save", baseline.count) {
                try PlanningCalendarStore.save(document, to: defaults)
            }
            let reopened = try PerformanceFixture.measure("reopen", baseline.count) {
                try XCTUnwrap(PlanningCalendarStore.load(from: defaults))
            }
            XCTAssertTrue(reopened == document)
            let cards = reopened.weeks[0].collection.lists.flatMap(\.cards)
            XCTAssertEqual(cards.count, baseline.count)
            XCTAssertEqual(Set(cards.map(\.id)), Set(baseline.map(\.id)))
            for var row in cards {
                row.listTitle = "Monday"
                guard baseline.indices.contains(row.id - 1) else { XCTFail("Unexpected identity"); continue }
                XCTAssertEqual(row, baseline[row.id - 1])
            }
        }
    }


    #if targetEnvironment(simulator)

    ///
    /// @fcn        PerformanceIntegrityTests.testBackupAndMediaRecovery
    /// @brief      Verify backup and media recovery
    /// @details    Checks that `store.needsRecovery` is false and `store.hasNativeRestoreBackup` is
    ///             true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Reports `CocoaError`
    ///
    func testBackupAndMediaRecovery() throws {
        let fixture = PerformanceFixture()
        let level = PerformanceFixture.level
        for pass in 1...level.cycles {
            try autoreleasepool {
                let domain = "Plenact.PerformanceRestore." + UUID().uuidString
                let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
                let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    .resolvingSymlinksInPath()
                defer {
                    defaults.removePersistentDomain(forName: domain)
                    try? FileManager.default.removeItem(at: root)
                }
                let source = root.appendingPathComponent("source")
                let media = source.appendingPathComponent("Documents/CardAttachments")
                try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
                let size = level == .quick ? 64 : 1536
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                let bytes = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
                    .jpegData(withCompressionQuality: 0.9) { context in
                        for x in 0..<size {
                            UIColor(hue: CGFloat(x % 97) / 97, saturation: 0.8, brightness: 0.8, alpha: 1).setFill()
                            context.fill(CGRect(x: x, y: 0, width: 1, height: size))
                        }
                    }
                let name = "synthetic-\(pass).jpg"
                try bytes.write(to: media.appendingPathComponent(name))
                var cards = fixture.cards(20)
                cards[0].attachments = [KanbanAttachment(id: fixture.uuid(999), fileName: name,
                                                        mediaKind: .photo, addedAt: fixture.day)]
                cards[0].descriptionOverride = PlanRichText.prefix + (try JSONEncoder().encode([
                    PlanRichText.Run(text: "\u{FFFC}", imageFileName: name, imageWidth: 0.5)
                ])).base64EncodedString()
                let document = fixture.document(cards)
                let original = try JSONEncoder().encode(document)
                let board = try JSONEncoder().encode(document.weeks[0].collection.lists)
                defaults.set(original, forKey: PlanningCalendarStore.key)
                defaults.set(board, forKey: "Plenact.Board.v1")
                let output = root.appendingPathComponent("backup")
                try PerformanceFixture.measure("backup", size) {
                    let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: source)
                    let preview = try MigrationPreview.prepare(backup: backup,
                        journalURL: root.appendingPathComponent("journal/identities.json"), timeZoneID: "America/Chicago")
                    try preview.files.write(to: output, options: .atomic, originalContentsURL: nil)
                }
                defaults.removePersistentDomain(forName: domain)
                XCTAssertNil(defaults.persistentDomain(forName: domain)?[PlanningCalendarStore.key])
                let destination = root.appendingPathComponent("destination")
                let store = FullMonthExampleStore(root: destination.appendingPathComponent("Library/Recovery"),
                    documents: destination.appendingPathComponent("Documents"),
                    support: destination.appendingPathComponent("Library/Application Support"), domainName: domain)
                // Inject a full disk after partial installation without consuming host storage.
                defaults.set("original", forKey: "Plenact.PerformanceMarker")
                XCTAssertThrowsError(try store.installNativeSource {
                    defaults.set("partial", forKey: "Plenact.PerformanceMarker")
                    throw CocoaError(.fileWriteOutOfSpace)
                })
                XCTAssertEqual(defaults.string(forKey: "Plenact.PerformanceMarker"), "original")
                XCTAssertFalse(store.needsRecovery)
                // A failed import retains the original snapshot. A retry must not overwrite it.
                XCTAssertTrue(store.hasNativeRestoreBackup)
                XCTAssertThrowsError(try store.installNativeSource { XCTFail("Overwrote retained recovery point") })
                try store.undoNativeSource()
                XCTAssertFalse(store.hasNativeRestoreBackup)
                XCTAssertEqual(defaults.string(forKey: "Plenact.PerformanceMarker"), "original")
                try PerformanceFixture.measure("restore", size) {
                    let review = try LocalBackupRestore.review(at: output)
                    try store.installNativeSource {
                        try LocalBackupRestore.install(review, root: destination, defaults: defaults, domain: domain)
                    }
                }
                XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), board)
                XCTAssertEqual(try WorkspacePayload.read(PlanningCalendarStore.key, in: defaults), original)
                XCTAssertTrue(try PlanningCalendarStore.load(from: defaults) == document)
                let recovered = try Data(contentsOf: destination.appendingPathComponent("Documents/CardAttachments/" + name))
                XCTAssertEqual(recovered, bytes)
                XCTAssertEqual(UIImage(data: recovered)?.cgImage?.width, size)
                print("PLBYTES media \(size) \(bytes.count)")
            }
        }
    }
    #endif
}
