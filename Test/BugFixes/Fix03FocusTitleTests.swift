// -------------------------------------------------------------------------------------------------
// @file       Fix03FocusTitleTests.swift
// @brief      Portable reconstruction of Note content and schedules
// @details    Checks portable reconstruction of expected Notes, rich descriptions and timing
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

extension MigrationContentTests {
    ///
    /// @fcn        MigrationContentTests.testExpectedNoteSurvivesPortableReconstruction
    /// @brief      Verify expected note survives portable reconstruction
    /// @details    Checks `restored.expectedWindow` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testExpectedNoteSurvivesPortableReconstruction() throws {
        let start = Date(timeIntervalSince1970: 1792843200)
        let finish = start.addingTimeInterval(7200)
        try fixture(edit: { values in
            var calendar = try JSONDecoder().decode(PlanningCalendarDocument.self,
                from: XCTUnwrap(values[PlanningCalendarStore.key] as? Data))
            var draft = QuickCaptureSchedule(start: start, stop: finish, includesTime: true)
            draft.startIntent.expected = true
            draft.apply(to: &calendar.weeks[0].collection.lists[0].cards[1])
            values[PlanningCalendarStore.key] = try JSONEncoder().encode(calendar)
            values["Plenact.Board.v1"] = try JSONEncoder().encode(calendar.weeks[0].collection.lists)
        }) { backup, url in
            let zone = "America/Chicago"
            let preview = try MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID: zone)
            let records = try documents(preview)
            let adapter = try PortableEditableContent(records: records, assetFiles: [:])
            let note = try XCTUnwrap(records.first {
                ($0["payload"] as? [String: Any])?["title"] as? String == "Linked Note"
            })
            let restored = try adapter.card(note, listTitle: "Monday", timeZoneID: zone, civilDate: nil)
            XCTAssertEqual(restored.expectedWindow, ExpectedWindow(start: start, finish: finish))
        }
    }


    ///
    /// @fcn        MigrationContentTests.testPortableRichDescriptionAndTimingSurviveReconstruction
    /// @brief      Verify portable rich description and timing survive reconstruction
    /// @details    Checks that `note.todayFocusTitle` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testPortableRichDescriptionAndTimingSurviveReconstruction() throws {
        let origin = RoutineOrigin(templateID: UUID(), activityID: 42, revisionID: UUID(),
            routineName: "Sample", activityName: "Write", day: "2026-10-19", start: .init(), finish: .init())
        try fixture(edit: { values in
            var calendar = try JSONDecoder().decode(PlanningCalendarDocument.self,
                from: XCTUnwrap(values[PlanningCalendarStore.key] as? Data))
            let owner = calendar.weeks[0].collection.id
            let runs = [PlanRichText.Run(text: "See note", bold: true, destination: DescriptionLink.item(owner, 2)),
                        PlanRichText.Run(text: "\u{FFFC}", imageFileName: "original.bin", imageWidth: 0.4,
                                         imageAlignment: "right")]
            var card = calendar.weeks[0].collection.lists[0].cards[0]
            card.descriptionOverride = PlanRichText.prefix + (try JSONEncoder().encode(runs)).base64EncodedString()
            card.todayFocusTitle = "  Café 🌱 — 午後  "
            card.dueDate = nil
            card.dueDateKind = .date
            card.finishSchedule.intent.when = .resolve(.soon, on: Date(), calendar: .current)
            card.routineOrigin = origin
            card.locationOptions = ["Oshkosh", "Madison"]
            card.checklists = [KanbanChecklist(title: "Steps", subtitle: "Before leaving",
                style: .numbered, showsCompletedCount: false, items: ["One", "Two"])]
            card.startDate = nil
            card.startDateKind = .date
            card.startSchedule.intent.when = .resolve(.soon, on: Date(), calendar: .current)
            card.appearance?.headerPhoto = CardHeaderPhoto(attachmentID: try XCTUnwrap(card.coverAttachmentID), zoom: 1.5)
            card.appearance?.showsChecklistCompletedCount = false
            card.appearance?.bannerStyle = .softGradient
            calendar.weeks[0].collection.lists[0].cards[0] = card
            values[PlanningCalendarStore.key] = try JSONEncoder().encode(calendar)
            values["Plenact.Board.v1"] = try JSONEncoder().encode(calendar.weeks[0].collection.lists)
        }) { backup, url in
            let preview       =                                                 /* Converted migration preview  */
                try MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID:
                    "America/Chicago"
                )
            let records       = try documents(preview)                          /* Records being processed      */
            let assetDocument =                                                 /* Asset document               */
                try XCTUnwrap(JSONSerialization.jsonObject(with:
                MigrationBackupReader.file("MigrationPreview/AssetPreview.json", in: preview.files)) as? [String: Any])
            let entries =                                                       /* Entries being processed      */
                try XCTUnwrap(assetDocument["entries"] as? [[String: Any]])
            let files   =                                                       /* Files used by this operation */
                Dictionary(uniqueKeysWithValues: try entries.map { entry in
                (try XCTUnwrap(entry["asset_id"] as? String), try XCTUnwrap(entry["original_name"] as? String))
            })
            let adapter  =                                                                              /* Store conversion adapter    */
                try PortableEditableContent(records: records, assetFiles: files)
            let exactCard    =                                                                  /* Exact card                 */
                try XCTUnwrap(records.first { ($0["payload"] as? [String: Any])?["title"] as? String ==
                    "  Exact Card 🪴  "
                 })
            let owningListID =                                                                  /* Owning list ID             */
                try XCTUnwrap((exactCard["payload"] as? [String: Any])?["list_id"] as? String)
            let owningList   =                                                                  /* Owning list                */
                try XCTUnwrap(records.first { $0["id"] as? String == owningListID })
            let ownerID      =                                                                  /* Record owner identifier    */
                try XCTUnwrap((owningList["payload"] as? [String: Any])?["collection_id"] as? String)
            let owner        =                                                                  /* Owning collection or Week  */
                try XCTUnwrap(records.first { $0["id"] as? String == ownerID })
            let accountID    =                                                                  /* Package account identifier */
                "f0000000-0000-4000-8000-000000000001"
            let nativeOwner  =                                                                  /* Native owner               */
                try adapter.collection(owner, selections: [], accountID: accountID,
                    timeZoneID: "America/Chicago", listDates: [:])

            let card = try XCTUnwrap(nativeOwner.lists.first?.cards.first)
            let note = try XCTUnwrap(nativeOwner.lists.first?.cards.last)
            let runs = try XCTUnwrap(PlanRichText.runs(card.descriptionText))
            XCTAssertEqual(runs.first?.destination, DescriptionLink.item(nativeOwner.id, note.id))
            XCTAssertEqual(runs.last?.imageFileName, "original.bin")
            XCTAssertEqual(runs.last?.imageWidth, 0.4)
            XCTAssertEqual(runs.last?.imageAlignment, "right")
            XCTAssertEqual(card.startSchedule.intent.when?.expression, .soon)
            var invalidRecord = exactCard
            var payload = try XCTUnwrap(exactCard["payload"] as? [String: Any])
            XCTAssertEqual(payload["today_focus_title"] as? String, "  Café 🌱 — 午後  ")
            for badTitle: Any in [NSNull(), 42, ["unexpected"]] {
                payload["today_focus_title"] = badTitle
                invalidRecord["payload"] = payload
                XCTAssertThrowsError(try adapter.card(invalidRecord, listTitle: card.listTitle,
                                                       timeZoneID: "America/Chicago", civilDate: nil))
            }
            XCTAssertEqual(card.todayFocusTitle, "  Café 🌱 — 午後  ")
            XCTAssertEqual(card.resolvedTodayFocusTitle, "Café 🌱 — 午後")
            XCTAssertEqual(card.word, "  Exact Card 🪴  ")
            XCTAssertNil(note.todayFocusTitle)
            XCTAssertEqual(note.resolvedTodayFocusTitle, note.word)
            XCTAssertEqual(card.finishSchedule.intent.when?.expression, .soon)
            XCTAssertEqual(card.routineOrigin, origin)
            XCTAssertEqual(card.locationOptions, ["Oshkosh", "Madison"])
            XCTAssertEqual(card.checklists.first?.style, .numbered)
            XCTAssertEqual(card.checklists.first?.subtitle, "Before leaving")
            XCTAssertEqual(card.checklists.first?.showsCompletedCount, false)
            XCTAssertEqual(card.appearance?.headerPhoto?.zoom, 1.5)
            XCTAssertEqual(card.headerAttachment?.id, card.coverAttachmentID)
            XCTAssertEqual(card.appearance?.showsChecklistCompletedCount, false)
            XCTAssertEqual(card.appearance?.bannerStyle, .softGradient)
        }
    }


    ///
    /// @fcn        MigrationContentTests.testPortableContentRejectsUnknownFieldsAndMissingFiles
    /// @brief      Keep unsupported content from silently entering the native editor
    /// @details    Checks `adapter.card` and `adapter.date` against the expected outcome
    ///
    /// @return     (Void) Void after fail-closed assertions
    ///
    /// @throws     Fixture or preview errors
    ///
    func testPortableContentRejectsUnknownFieldsAndMissingFiles() throws
    {
        try fixture { backup, url in

            let preview =                                                       /* Converted migration preview */
                try MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID:
                    "America/Chicago"
                )
            let records = try documents(preview)                                /* Records being processed     */
            let adapter =                                                       /* Store conversion adapter    */
                try PortableEditableContent(records: records, assetFiles: [:])
            var card    =                                                       /* Synthetic card fixture      */
                try XCTUnwrap(records.first { ($0["payload"] as? [String: Any])?["title"] as? String ==
                    "  Exact Card 🪴  "
                 })

            XCTAssertThrowsError(try adapter.card(card, listTitle: "Monday", timeZoneID:
                "America/Chicago", civilDate: nil))

            var payload =                                               /* Canonical record payload */
                try XCTUnwrap(card["payload"] as? [String: Any])

            payload["future_authored_value"] = "must not be lost"
            card["payload"] = payload

            XCTAssertThrowsError(try adapter.card(card, listTitle: "Monday", timeZoneID:
                "America/Chicago", civilDate: nil))
            XCTAssertThrowsError(try adapter.date(["kind": "time", "time": "01:30:00.000"], timeZoneID:
                "America/Chicago", civilDate: nil))
            XCTAssertThrowsError(try adapter.date(["kind": "time", "time": "01:30:00.000"], timeZoneID:
                "America/Chicago", civilDate:
                "2026-11-01"
            ))
            XCTAssertThrowsError(try adapter.date(["kind": "time", "time": "02:30:00.000"], timeZoneID:
                "America/Chicago", civilDate:
                "2026-03-08"
            ))
        }
    }
}

@MainActor
extension MigrationStudioTests {
    ///
    /// @fcn        MigrationStudioTests.testFocusTitleSurvivesEditedExportAndClearingRestoresFallback
    /// @brief      Verify focus title survives edited export and clearing restores fallback
    /// @details    Checks `before`, `cards.map` and `cards` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFocusTitleSurvivesEditedExportAndClearingRestoresFallback() throws {
        try retainedTemplateFixture(edit: { values in
            var library = try JSONDecoder().decode(PlanningRoutineLibrary.self,
                from: XCTUnwrap(values[PlanningRoutineStore.key] as? Data))
            library.templates[0].collection.lists[0].cards[0].todayFocusTitle = "Keep me"
            library.templates[1].collection.lists[0].cards[0].todayFocusTitle = "Clear me"
            values[PlanningRoutineStore.key] = try JSONEncoder().encode(library)
        }) { backup, url in

            ///
            /// @fcn        MigrationStudioTests.testFocusTitleSurvivesEditedExportAndClearingRestoresFallback.read(_:)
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
            let previous = try PlanningRoutineStore.load(from: defaults)
            let before = previous.templates.map { $0.collection.lists[0].cards[0].todayFocusTitle }
            XCTAssertEqual(before, ["Keep me", "Clear me", nil])
            var library = previous
            library.templates[0].collection.lists[0].cards[0].subtitleOverride = "Unrelated edit"
            library.templates[1].collection.lists[0].cards[0].todayFocusTitle = nil
            library.templates[2].collection.lists[0].cards[0].todayFocusTitle = "  Call ☕️  "
            try PlanningRoutineStore.save(library, baseline: previous, to: defaults)
            let frozen = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
            let output = try PortableEditedExport.prepare(frozen)
            let fresh = try read(output)
            let data = try XCTUnwrap(fresh.values[PlanningRoutineStore.key] as? Data)
            let restored = try JSONDecoder().decode(PlanningRoutineLibrary.self, from: data)
            let cards = restored.templates.map { $0.collection.lists[0].cards[0] }
            XCTAssertEqual(cards.map { $0.todayFocusTitle }, ["Keep me", nil, "  Call ☕️  "])
            XCTAssertEqual(cards[0].subtitleOverride, "Unrelated edit")
            XCTAssertEqual(cards[1].resolvedTodayFocusTitle, cards[1].word)
            XCTAssertEqual(cards[2].resolvedTodayFocusTitle, "Call ☕️")
        }
    }


    ///
    /// @fcn        MigrationStudioTests.testEditedTemplateRichLinkAndScheduleReopen
    /// @brief      Verify edited template rich link and schedule reopen
    /// @details    Checks `MigrationBackupReader.file`, `PlanRichText.runs` and
    ///             `result.startSchedule.intent.when?.expression` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testEditedTemplateRichLinkAndScheduleReopen() throws {
        try retainedTemplateFixture { backup, url in
            let preview = try MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID: "America/Chicago")
            let package = try MigrationTestPackage.prepare(preview)

            ///
            /// @fcn        MigrationStudioTests.testEditedTemplateRichLinkAndScheduleReopen.read(_:)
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


            let original = try read(package)
            let root = url.deletingLastPathComponent().appendingPathComponent("RichContainer")
            let stage = url.deletingLastPathComponent().appendingPathComponent("RichStage")
            let domain = "Plenact.RichExport." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
            defer { defaults.removePersistentDomain(forName: domain) }
            try original.stage(at: stage)
            try original.install(from: stage, root: root, defaults: defaults, domain: domain)
            let previous = try PlanningRoutineStore.load(from: defaults)
            var library = previous
            let other = previous.templates[1].collection
            let link = DescriptionLink.item(other.id, other.lists[0].cards[0].id)
            let runs = [PlanRichText.Run(text: "See activity", italic: true, destination: link)]
            var card = library.templates[0].collection.lists[0].cards[0]
            card.descriptionOverride = PlanRichText.prefix + (try JSONEncoder().encode(runs)).base64EncodedString()
            card.startSchedule.intent.when = .resolve(.soon, on: Date(), calendar: .current)
            library.templates[0].collection.lists[0].cards[0] = card
            try PlanningRoutineStore.save(library, baseline: previous, to: defaults)
            let frozen = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
            let output = try PortableEditedExport.prepare(frozen)
            XCTAssertEqual(try MigrationBackupReader.file("Preferences.plist", in: frozen.files),
                           try MigrationBackupReader.file("EditedNativeBackup/Preferences.plist", in: output))
            let fresh = try read(output)
            let data = try XCTUnwrap(fresh.values[PlanningRoutineStore.key] as? Data)
            let restored = try JSONDecoder().decode(PlanningRoutineLibrary.self, from: data)
            let result = restored.templates[0].collection.lists[0].cards[0]
            let target = restored.templates[1].collection
            XCTAssertEqual(PlanRichText.runs(result.descriptionText)?.first?.destination,
                           DescriptionLink.item(target.id, target.lists[0].cards[0].id))
            XCTAssertEqual(result.startSchedule.intent.when?.expression, .soon)
        }
    }
}
