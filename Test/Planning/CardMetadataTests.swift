// -------------------------------------------------------------------------------------------------
// @file       CardMetadataTests.swift
// @brief      Card metadata tests
// @details    Checks query scope, dates and compatibility with missing history
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
import CoreLocation
@testable import Plenact

///
/// Card metadata tests
///
/// @section    Purpose
///     Exercise card metadata with `testSearchAndScopeIsolation` and `testDatesAndMissingHistory`
///
@MainActor
final class CardMetadataTests: XCTestCase {
    private let author = CardHistoryAuthor(id: UUID(), name: "Alex Smith")
    private let now = Date(timeIntervalSince1970: 1797969600)

    ///
    /// @fcn        CardMetadataTests.sample
    /// @brief      Sample for CardMetadataTests
    /// @details    Uses `card.recordCreation` and `card.recordingEdits`
    ///
    /// @return     (KanbanCard) sample
    ///
    private func sample() -> KanbanCard {
        var card = KanbanCard(id: 2, word: "Coffee", listTitle: "Tuesday", checklists: [], createdAt: now)
        card.recordCreation(.createdHere, author: author)
        let original = card
        card.location = "Madison"
        card.metadata = CardMetadata(keywords: ["Café", "Old friends"],
            fields: [.init(name: "Project", value: "Workshop")], creationPlace: "Oshkosh")
        return card.recordingEdits(from: original, at: now, author: author)
    }


    ///
    /// @fcn        CardMetadataTests.testSearchAndScopeIsolation
    /// @brief      Verify search and scope isolation
    /// @details    Checks `matches` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testSearchAndScopeIsolation() {
        var card = sample()
        for kind in [ItemPresentation.card, .note] {
            card.presentation = kind

            ///
            /// @fcn        CardMetadataTests.testSearchAndScopeIsolation.matches(_:_:)
            /// @brief      Check whether testSearchAndScopeIsolation matches
            /// @details    Uses `TodaySearchIndex.results`
            ///
            /// @param[in]  query  Search text to match
            /// @param[in]  scope  Scope (TodaySearchScope)
            ///
            /// @return     (Bool) Whether the condition holds
            ///
            func matches(_ query: String, _ scope: TodaySearchScope = .all) -> Bool {
                TodaySearchIndex.results(query: query, scope: scope,
                    lists: [KanbanList(id: 1, title: "Tuesday", cards: [card])], library: .starter).count == 1
            }


            for query in ["Old friends", "Workshop", "cafe", "keyword:cafe Coffee",
                          "keyword:\"Old friends\" author:Alex", "captured:Oshkosh location:Madison",
                          "editor:Smith field:Workshop", "origin:Here"] {
                XCTAssertTrue(matches(query), query)
            }
            XCTAssertFalse(matches("Café", .labels))
            XCTAssertFalse(matches("Alex", .users))
            XCTAssertFalse(matches("keyword:friends"))
            XCTAssertFalse(matches("location:Oshkosh"))
            XCTAssertFalse(matches("has:no-keywords"))
        }
    }


    ///
    /// @fcn        CardMetadataTests.testDatesAndMissingHistory
    /// @brief      Verify dates and missing history
    /// @details    Checks `MetadataQuery` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testDatesAndMissingHistory() {
        let calendar = Calendar(identifier: .gregorian)
        let day = PlanningDate.key(now, calendar: calendar)
        let card = sample()
        XCTAssertTrue(MetadataQuery("created:\(day) updated:this-week", now: now, calendar: calendar).accepts(card))
        XCTAssertTrue(MetadataQuery("created:yesterday", now: now.addingTimeInterval(86400), calendar: calendar).accepts(card))
        XCTAssertFalse(MetadataQuery("updated:last-month", now: now, calendar: calendar).accepts(card))
        let old = KanbanCard(id: 4, word: "Legacy", listTitle: "List", checklists: [], createdAt: nil)
        XCTAssertFalse(MetadataQuery("created:today").accepts(old))
        XCTAssertTrue(MetadataQuery("has:no-keywords").accepts(old))
        XCTAssertEqual(MetadataQuery("https://example.com").text, "https://example.com")
    }


    ///
    /// @fcn        CardMetadataTests.testHistoryUndoClearCopyAndMove
    /// @brief      Verify history undo clear copy and move
    /// @details    Checks that `copy.metadata?.creationPlace` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testHistoryUndoClearCopyAndMove() throws {
        let card = sample()
        let moved = card.replacingLocation(id: 3, listTitle: "New")
        XCTAssertEqual(moved.metadata, card.metadata)
        let copy = card.replacingLocation(id: 4, listTitle: "Copy", creationDate: now)
        XCTAssertEqual(copy.metadata?.keywords, card.metadata?.keywords)
        XCTAssertNotEqual(copy.metadata?.id, card.metadata?.id)
        XCTAssertNil(copy.metadata?.creationPlace)
        XCTAssertEqual(card.clearingRevisionHistory().metadata, card.metadata)
        let restored = try XCTUnwrap(card.revisions.last).undo(on: card, author: author)
        XCTAssertEqual(restored.metadata?.creationPlace, "Oshkosh")
        XCTAssertEqual(restored.metadata?.keywords, [])
        for change in card.revisions.flatMap(\.changes) {
            for payload in [change.newValue, change.previousValue].compactMap({ $0 }) {
                XCTAssertFalse(String(decoding: payload, as: UTF8.self).contains("Oshkosh"))
            }
        }
    }


    ///
    /// @fcn        CardMetadataTests.testCompletionCarrierAndMetadataCoexist
    /// @brief      Verify completion carrier and metadata coexist
    /// @details    Checks `JSONDecoder` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionCarrierAndMetadataCoexist() throws {
        var card = sample()
        card.isTitleChecked = true
        for history in [card.editHistory, nil, []] {
            card.editHistory = history
            let data = try JSONEncoder().encode(card)
            try MigrationContentGuard.check(JSONSerialization.jsonObject(with: data), type: "KanbanCard")
            XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: data), card)
        }
    }


    ///
    /// @fcn        CardMetadataTests.testMergeRemoveAndLock
    /// @brief      Verify merge remove and lock
    /// @details    Checks `CardMetadata.unique`, `KeywordCatalog.replace` and `lists` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMergeRemoveAndLock() throws {
        XCTAssertEqual(CardMetadata.unique([" café ", "Cafe", "", "test"]), ["café", "test"])
        let card = sample()
        var lists = [KanbanList(id: 1, title: "Today", cards: [card])]
        XCTAssertEqual(try KeywordCatalog.replace("cafe", with: "Old friends", in: &lists), 1)
        XCTAssertEqual(lists[0].cards[0].metadata?.keywords, ["Old friends"])
        XCTAssertEqual(try KeywordCatalog.replace("Old friends", with: nil, in: &lists), 1)
        XCTAssertEqual(lists[0].cards[0].metadata?.fields, card.metadata?.fields)
        lists[0].cards = [card]
        lists[0].cards[0].isEditingLocked = true
        XCTAssertThrowsError(try KeywordCatalog.replace("cafe", with: nil, in: &lists))
        XCTAssertEqual(lists[0].cards[0].metadata, card.metadata)
    }


    ///
    /// @fcn        CardMetadataTests.testNewNoteRetainsIntentionalMetadataButIgnoresAutomaticPlace
    /// @brief      Verify new note retains intentional metadata but ignores automatic place
    /// @details    Checks `NewNoteSession.hasContent` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testNewNoteRetainsIntentionalMetadataButIgnoresAutomaticPlace() {
        var note = KanbanCard(id: 1, word: "", listTitle: "Today", checklists: [], presentation: .note)
        note.metadata = CardMetadata(creationPlace: "Oshkosh")
        XCTAssertFalse(NewNoteSession.hasContent(note))
        note.metadata?.keywords = ["Friends"]
        XCTAssertTrue(NewNoteSession.hasContent(note))
    }


    ///
    /// @fcn        CardMetadataTests.testAccountEditorsPreserveTheOtherSectionWhenClearingValues
    /// @brief      Verify account editors preserve the other section when clearing values
    /// @details    Checks `MetadataEditor.Scope.keywords.result`,
    ///             `MetadataEditor.Scope.metadata.result` and
    ///             `MetadataEditor.Scope.combined.result` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testAccountEditorsPreserveTheOtherSectionWhenClearingValues() throws {
        let original = try XCTUnwrap(sample().metadata)
        let cleared = CardMetadata(id: original.id)
        var withoutKeywords = original
        withoutKeywords.keywords = []
        var withoutFields = original
        withoutFields.fields = []
        withoutFields.creationPlace = nil
        XCTAssertEqual(MetadataEditor.Scope.keywords.result(draft: cleared, entry: "", existing: original), withoutKeywords)
        XCTAssertEqual(MetadataEditor.Scope.metadata.result(draft: cleared, entry: "", existing: original), withoutFields)
        XCTAssertNil(MetadataEditor.Scope.combined.result(draft: cleared, entry: "", existing: original))
    }


    ///
    /// @fcn        CardMetadataTests.testSecondaryScreensRenderWithoutSaving
    /// @brief      Verify secondary screens render without saving
    /// @details    Checks that `saved` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSecondaryScreensRenderWithoutSaving() async throws {
        let card = sample()
        var saved = false

        ///
        /// @fcn        CardMetadataTests.testSecondaryScreensRenderWithoutSaving.accountScreen(_:width:height:)
        /// @brief      Present account screen in testSecondaryScreensRenderWithoutSaving
        /// @details    Composes `AccountSettingsView` for testSecondaryScreensRenderWithoutSaving
        ///
        /// @param[in]  size    Available dimensions
        /// @param[in]  width   Width (CGFloat)
        /// @param[in]  height  Height (CGFloat)
        ///
        /// @return     (some View) account screen view
        ///
        func accountScreen(_ size: DynamicTypeSize, width: CGFloat, height: CGFloat = 667) -> some View {
            AccountSettingsView(profile: nil, lists: [], onSave: { _ in saved = true }, onRemove: { saved = true })
                .environment(\.openFirstRunSetup, { saved = true })
                .environment(\.dynamicTypeSize, size)
                .frame(width: width, height: height)
        }


        ///
        /// @fcn        CardMetadataTests.testSecondaryScreensRenderWithoutSaving.iconScreen(_:)
        /// @brief      Present icon screen in testSecondaryScreensRenderWithoutSaving
        /// @details    Composes `NavigationStack` and `ProfileAvatarIconPicker` for
        ///             testSecondaryScreensRenderWithoutSaving
        ///
        /// @param[in]  photo  Photo (Data?)
        ///
        /// @return     (some View) icon screen view
        ///
        func iconScreen(_ photo: Data?) -> some View {
            NavigationStack {
                ProfileAvatarIconPicker(selection: .constant(.initials), avatarColor: .constant(.teal),
                    foregroundColor: .constant(.white), photoData: .constant(photo), displayName: "Example Tester",
                    onRemoveProfile: { saved = true })
            }
        }


        let screens = [
            AnyView(iconScreen(UIImage(systemName: "person.fill")?.pngData())),
            AnyView(iconScreen(nil)),
            AnyView(CardEditHistorySheet(card: .constant(card), canUndo: true, onUndo: { _, _ in },
                onClear: { false }, onMetadata: { _ in saved = true; return false })),
            AnyView(NavigationStack { MetadataEditor(existing: card.metadata, editable: true) { _ in saved = true; return false } }),
            AnyView(accountScreen(.large, width: 430, height: 860)),
            AnyView(accountScreen(.large, width: 375)),
            AnyView(accountScreen(.xLarge, width: 375)),
            AnyView(accountScreen(.accessibility1, width: 375)),
            AnyView(NavigationStack { KeywordSettings() }),
            AnyView(NavigationStack { MetadataSettings() }),
            AnyView(NavigationStack { MetadataEditor(existing: card.metadata, editable: true, scope: .keywords) { _ in saved = true; return false } }),
            AnyView(NavigationStack { MetadataEditor(existing: card.metadata, editable: true, scope: .metadata) { _ in saved = true; return false } })
        ]
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        for (index, screen) in screens.enumerated() {
            let host = UIHostingController(rootView: screen)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(300))
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image {
                _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let result = XCTAttachment(image: image)
            result.name = "Metadata\(index)"
            result.lifetime = .keepAlways
            add(result)
            XCTAssertFalse(saved)
        }
    }


    ///
    /// @fcn        CardMetadataTests.testCatalogCountsEachItemOnceAndIgnoresUnrelatedEdits
    /// @brief      Verify catalog counts each item once and ignores unrelated edits
    /// @details    Checks `catalog.words` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testCatalogCountsEachItemOnceAndIgnoresUnrelatedEdits() {
        let first = sample()
        var later = first
        later.word = "Updated"
        later = later.recordingEdits(from: first, at: now.addingTimeInterval(5000), author: author)
        let second = first.replacingLocation(id: 5, listTitle: "Tuesday")
        let catalog = KeywordCatalog(lists: [KanbanList(id: 1, title: "Today", cards: [later, second])])
        XCTAssertEqual(catalog.words["cafe"]?.count, 2)
        XCTAssertEqual(catalog.words["cafe"]?.latest, now)
    }


    ///
    /// @fcn        CardMetadataTests.testAccountMetadataUsesLiveOwnerAndProtectsOtherItems
    /// @brief      Verify account metadata uses live owner and protects other items
    /// @details    Checks `access.saveItemMetadata`, `personal.lists` and `week.collection.lists`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testAccountMetadataUsesLiveOwnerAndProtectsOtherItems() throws {
        let calendar = Calendar(identifier: .gregorian)
        var week = DatedPlanningWeek.make(for: now, calendar: calendar)
        let list = week.prepareDay(now)
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == list })
        var card = sample()
        card.metadata = nil
        week.collection.lists[index].cards = [card]
        var personal = PersonalCollection(title: "Journal", kind: .list)
        var note = card
        note.presentation = .note
        personal.lists = [KanbanList(id: list, title: "Journal", cards: [note])]
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        var access = PlanningCalendarAccess(document: document, library: [personal],
            saveWeek: { week = $0; return true }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { personal = $0; return true },
            resolveStepLibrary: { _ in personal }, resolveWeek: { _ in week })
        let first = try XCTUnwrap(access.searchableItems.first { $0.weekKey != nil })
        let second = try XCTUnwrap(access.searchableItems.first { $0.weekKey == nil })
        let value = CardMetadata(keywords: ["Percy"], fields: [.init(name: "Place", value: "Cafe")])
        personal.lists[0].cards.append(KanbanCard(id: 9, word: "Later", listTitle: "Journal"))
        XCTAssertTrue(access.saveItemMetadata(value, for: second))
        XCTAssertEqual(personal.lists[0].cards[0].metadata, value)
        XCTAssertEqual(personal.lists[0].cards.count, 2)
        XCTAssertEqual(personal.lists[0].cards[0].revisions.last?.changes.first?.field, "metadata")
        XCTAssertNil(week.collection.lists[index].cards[0].metadata)
        XCTAssertFalse(access.saveItemMetadata(nil, for: second))
        XCTAssertTrue(access.saveItemMetadata(value, for: first))
        XCTAssertEqual(week.collection.lists[index].cards[0].metadata, value)
        access.library = [personal]
        let updated = try XCTUnwrap(access.searchableItems.first { $0.weekKey == nil })
        XCTAssertTrue(access.saveItemMetadata(nil, for: updated))
        XCTAssertNil(personal.lists[0].cards[0].metadata)
        personal.lists[0].cards[0].isEditingLocked = true
        access.library = [personal]
        XCTAssertFalse(access.saveItemMetadata(value, for: try XCTUnwrap(access.searchableItems.first { $0.weekKey == nil })))
        personal.lists[0].cards[0].isEditingLocked = false
        personal.lists[0].cards[0].isTitleChecked = true
        access.library = [personal]
        let completed = try XCTUnwrap(access.searchableItems.first { $0.weekKey == nil })
        XCTAssertFalse(access.saveItemMetadata(value, for: completed))
        XCTAssertTrue(access.saveItemMetadata(value, for: completed, approved: true))
        access.resolveWeek = { _ in nil }
        XCTAssertFalse(access.saveItemMetadata(value, for: first))
    }


    ///
    /// @fcn        CardMetadataTests.testCreationPrivacy
    /// @brief      Verify creation privacy
    /// @details    Checks `CreationPrecision.off.coordinates`, `CreationPrecision.city.coordinates`
    ///             and `CreationPrecision.approximate.coordinates` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testCreationPrivacy() {
        let coordinate = CLLocationCoordinate2D(latitude: 44.12345, longitude: -88.54321)
        XCTAssertNil(CreationPrecision.off.coordinates(coordinate))
        XCTAssertNil(CreationPrecision.city.coordinates(coordinate))
        XCTAssertEqual(CreationPrecision.approximate.coordinates(coordinate), "44.12, -88.54")
        XCTAssertEqual(CreationPrecision.precise.coordinates(coordinate), "44.12345, -88.54321")
    }
}


extension MigrationContentTests {
    ///
    /// @fcn        MigrationContentTests.testMetadataSurvivesPortableNoteReconstruction
    /// @brief      Verify metadata survives portable note reconstruction
    /// @details    Checks `restored.metadata` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMetadataSurvivesPortableNoteReconstruction() throws {
        let metadata = CardMetadata(keywords: ["Estuary"], fields: [.init(name: "Trip", value: "Coast")])
        try fixture(edit: { values in
            var calendar = try JSONDecoder().decode(PlanningCalendarDocument.self,
                from: XCTUnwrap(values[PlanningCalendarStore.key] as? Data))
            calendar.weeks[0].collection.lists[0].cards[1].metadata = metadata
            values[PlanningCalendarStore.key] = try JSONEncoder().encode(calendar)
            values["Plenact.Board.v1"] = try JSONEncoder().encode(calendar.weeks[0].collection.lists)
        }) { backup, url in
            let zone = "America/Chicago"
            let records = try documents(MigrationPreview.prepare(backup: backup, journalURL: url, timeZoneID: zone))
            let adapter = try PortableEditableContent(records: records, assetFiles: [:])
            let note = try XCTUnwrap(records.first {
                ($0["payload"] as? [String: Any])?["title"] as? String == "Linked Note"
            })
            let restored = try adapter.card(note, listTitle: "Monday", timeZoneID: zone, civilDate: nil)
            XCTAssertEqual(restored.metadata, metadata)
        }
    }
}
