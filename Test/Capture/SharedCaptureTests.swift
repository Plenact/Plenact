// -------------------------------------------------------------------------------------------------
// @file       SharedCaptureTests.swift
// @brief      Shared capture tests
// @details    Checks extension activation rules, supported files and independent copies during
//             retry
//
// -------------------------------------------------------------------------------------------------

@testable import Plenact
import XCTest
import UniformTypeIdentifiers

///
/// Shared capture tests
///
/// @section    Purpose
///     Exercise shared capture with `testBothActionsAreEmbeddedAndMatchSingleSupportedFiles` and
///     `testSharedFileRetryAndCommitKeepIndependentCopies`
///
final class SharedCaptureTests: XCTestCase {
    ///
    /// @fcn        SharedCaptureTests.testBothActionsAreEmbeddedAndMatchSingleSupportedFiles
    /// @brief      Verify both actions are embedded and match single supported files
    /// @details    Checks `bundle.object`, `bundle.bundleIdentifier` and `info` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testBothActionsAreEmbeddedAndMatchSingleSupportedFiles() throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        for kind in ["Card", "Note"] {
            let bundle = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("NewPlenact\(kind).appex")))
            XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "New Plenact \(kind)")
            XCTAssertEqual(bundle.bundleIdentifier, "com.plenact.app." + kind.lowercased())
            let info = try XCTUnwrap(bundle.infoDictionary?["NSExtension"] as? [String: Any])
            XCTAssertEqual(info["NSExtensionPointIdentifier"] as? String, "com.apple.ui-services")
            let attributes = try XCTUnwrap(info["NSExtensionAttributes"] as? [String: Any])
            let predicate = NSPredicate(format: try XCTUnwrap(attributes["NSExtensionActivationRule"] as? String))

            ///
            /// @fcn        SharedCaptureTests.testBothActionsAreEmbeddedAndMatchSingleSupportedFiles.accepts(_:)
            /// @brief      Check the accepts condition for
            ///             testBothActionsAreEmbeddedAndMatchSingleSupportedFiles
            /// @details    Uses `predicate.evaluate` and `identifiers.map`
            ///
            /// @param[in]  identifiers  Identifiers ([String])
            ///
            /// @return     (Bool) Whether the condition holds
            ///
            func accepts(_ identifiers: [String]) -> Bool {
                predicate.evaluate(with: ["extensionItems": [["attachments": identifiers.map {
                    ["registeredTypeIdentifiers": [$0]]
                }]]])
            }


            for id in ["public.jpeg", "com.adobe.pdf", "org.openxmlformats.wordprocessingml.document",
                       "public.mpeg-4", "com.apple.quicktime-movie", "public.mp3"] {
                XCTAssertTrue(accepts([id]), id)
            }
            XCTAssertTrue(accepts(["public.file-url"]))
            XCTAssertFalse(accepts(["public.url"]))
            XCTAssertFalse(accepts(["public.jpeg", "public.jpeg"]))
        }
    }


    ///
    /// @fcn        SharedCaptureTests.testSharedFileRetryAndCommitKeepIndependentCopies
    /// @brief      Verify shared file retry and commit keep independent copies
    /// @details    Checks `SharedCapture.pending`, `item.file.lastPathComponent` and `draft.save`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor func testSharedFileRetryAndCommitKeepIndependentCopies() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let inbox = root.appendingPathComponent("Inbox")
        for (ext, kind) in [("pdf", KanbanAttachmentKind.document), ("docx", .document),
                            ("jpg", .photo), ("mov", .video), ("m4a", .audio)] {
            let source = root.appendingPathComponent("My plan." + ext)
            let bytes = Data("Synthetic fixture \(ext)".utf8)
            try bytes.write(to: source)
            let type = try XCTUnwrap(UTType(filenameExtension: ext))
            for target in [SharedCapture.Destination.note, .card] {
                let item = try SharedCapture.stage(source, name: "../My plan." + ext, type: type,
                                                   destination: target, in: inbox)
                XCTAssertEqual(try SharedCapture.pending(in: inbox), [item])
                XCTAssertEqual(item.file.lastPathComponent, source.lastPathComponent)
                let draft = CreationAttachmentDraft(sharedFile: item.file)
                var saved: KanbanAttachment?
                XCTAssertFalse(try draft.save { saved = $0.first; return false })
                let rejected = try XCTUnwrap(CardAttachmentStore.fileURL(for: XCTUnwrap(saved)))
                XCTAssertFalse(fm.fileExists(atPath: rejected.path))
                XCTAssertEqual(try Data(contentsOf: item.file), bytes)
                XCTAssertTrue(try draft.save { saved = $0.first; return true })
                let attachment = try XCTUnwrap(saved)
                defer { try? CardAttachmentStore.removeDeletedFiles(Set(attachment.storedFileNames), keeping: []) }
                XCTAssertEqual(attachment.kind, kind)
                let encoded = try JSONEncoder().encode(attachment)
                XCTAssertEqual(try JSONDecoder().decode(KanbanAttachment.self, from: encoded).kind, kind)
                try item.remove()
                XCTAssertTrue(try SharedCapture.pending(in: inbox).isEmpty)
                XCTAssertEqual(try Data(contentsOf: XCTUnwrap(CardAttachmentStore.fileURL(for: attachment))), bytes)
                XCTAssertEqual(try Data(contentsOf: source), bytes)
            }
        }
    }


    ///
    /// @fcn        SharedCaptureTests.testProviderCopiesBeforeItsTemporaryFileExpires
    /// @brief      Verify provider copies before its temporary file expires
    /// @details    Checks that `copied` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testProviderCopiesBeforeItsTemporaryFileExpires() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("Meeting.pdf")
        let bytes = Data("%PDF-1.4".utf8)
        try bytes.write(to: source)
        let provider = NSItemProvider()
        provider.suggestedName = "Plan v1.2"
        provider.registerFileRepresentation(forTypeIdentifier: UTType.pdf.identifier,
                                            fileOptions: [], visibility: .all) { callback in
            callback(source, false, nil)
            return nil
        }
        let inbox = root.appendingPathComponent("Inbox")
        let copied = await withCheckedContinuation { continuation in
            SharedCapture.receive(provider, destination: .card, in: inbox) { continuation.resume(returning: $0) }
        }
        XCTAssertTrue(copied)
        try fm.removeItem(at: source)
        let file = try XCTUnwrap(SharedCapture.pending(in: inbox).first?.file)
        XCTAssertEqual(file.lastPathComponent, "Plan v1.2.pdf")
        XCTAssertEqual(try Data(contentsOf: file), bytes)
    }


    ///
    /// @fcn        SharedCaptureTests.testQueueKeepsIdenticallyNamedSharesSeparate
    /// @brief      Verify queue keeps identically named shares separate
    /// @details    Checks `SharedCapture.pending` and `Data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testQueueKeepsIdenticallyNamedSharesSeparate() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("Report.pdf")
        let inbox = root.appendingPathComponent("Inbox")
        try Data([1]).write(to: source)
        let first = try SharedCapture.stage(source, name: nil, type: .pdf, destination: .note, in: inbox)
        try Data([2]).write(to: source)
        let second = try SharedCapture.stage(source, name: nil, type: .pdf, destination: .card, in: inbox)
        XCTAssertEqual(try SharedCapture.pending(in: inbox).count, 2)
        XCTAssertEqual(try Data(contentsOf: first.file), Data([1]))
        try first.remove()
        XCTAssertEqual(try SharedCapture.pending(in: inbox), [second])
        XCTAssertEqual(try Data(contentsOf: second.file), Data([2]))
    }


    ///
    /// @fcn        SharedCaptureTests.testInvalidFilesAndUnfinishedTransfersStayOutOfInbox
    /// @brief      Verify invalid files and unfinished transfers stay out of inbox
    /// @details    Checks `SharedCapture.stage`, `SharedCapture.supported` and
    ///             `SharedCapture.pending` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInvalidFilesAndUnfinishedTransfersStayOutOfInbox() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: root.appendingPathComponent(".partial"), withIntermediateDirectories: true)
        let empty = root.appendingPathComponent("Empty.pdf")
        try Data().write(to: empty)
        XCTAssertThrowsError(try SharedCapture.stage(empty, name: nil, type: .pdf, destination: .note, in: root))
        XCTAssertFalse(SharedCapture.supported(.executable))
        XCTAssertTrue(try SharedCapture.pending(in: root).isEmpty)
    }
}
