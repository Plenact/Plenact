import SwiftUI
import XCTest
@testable import Plenact

final class PlanningTemplateHistoryTests: XCTestCase
{
    private func isolated(_ body: (UserDefaults) throws -> Void) throws
    {
        let name = "Plenact.TemplateHistory.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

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

    func testHistoryRoundTripsInsideNativeLibraryAndRejectsCorruptSnapshots() throws
    {
        try isolated { defaults in
            let baseline = try PlanningRoutineStore.load(from: defaults)
            var next = baseline
            next.templates[0].name = "Backup history"
            let saved = try PlanningRoutineStore.save(next, baseline: baseline, to: defaults)
            let bytes = try XCTUnwrap(defaults.data(forKey: PlanningRoutineStore.key))
            XCTAssertEqual(try JSONDecoder().decode(PlanningRoutineLibrary.self, from: bytes), saved)
            var corrupt = saved
            corrupt.revisions?[0].template.name = ""
            defaults.set(try JSONEncoder().encode(corrupt), forKey: PlanningRoutineStore.key)
            let retained = defaults.data(forKey: PlanningRoutineStore.key)
            XCTAssertThrowsError(try PlanningRoutineStore.load(from: defaults))
            XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), retained)
        }
    }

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
        let original = try XCTUnwrap(defaults.data(forKey: PlanningRoutineStore.key))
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
