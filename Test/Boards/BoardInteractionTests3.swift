// -------------------------------------------------------------------------------------------------
// @file       BoardInteractionTests3.swift
// @brief      Board Interaction regression tests3
// @details    Verifies related workspace behavior with synthetic fixtures and the shared
//             PlenactBoardDocumentTests helpers. Retains original test identities and checked
//             assertions while separating this coverage from unrelated feature tests
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import AVFoundation
import CoreLocation
import PencilKit
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UserNotifications
import XCTest


///
/// BoardInteraction regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.nativePickup(_:in:at:)
    /// @brief      Resolve native pickup for PlenactBoardDocumentTests
    /// @details    Uses `view.isDescendant`, `holds.contains` and `source.begin`
    ///
    /// @param[in]  source  Source (BoardCardDragSource.Coordinator)
    /// @param[in]  list    List containing the affected items
    /// @param[in]  point   Point (CGPoint)
    ///
    /// @return     (UIDragItem) native pickup
    ///
    /// @throws     Propagates errors from the throwing calls in nativePickup
    ///
    @MainActor
    private func nativePickup(_ source: BoardCardDragSource.Coordinator, in list: UICollectionView,
                              at point: CGPoint) throws -> UIDragItem
    {
        let interaction = try XCTUnwrap(source.interaction)
        XCTAssertTrue(interaction.isEnabled, "The row must accept native pickup before we simulate a drop")
        let view = try XCTUnwrap(interaction.view)
        XCTAssertTrue(view.isDescendant(of: list))
        let holds = (view.gestureRecognizers ?? []).compactMap { $0 as? UILongPressGestureRecognizer }
        XCTAssertTrue(holds.contains { $0.isEnabled && $0.minimumPressDuration == 0.22 && $0.allowableMovement == 18 })
        let item = UIDragItem(itemProvider: source.begin(at: point))
        item.localObject = source
        return item
    }

    ///
    /// @fcn        PlenactBoardDocumentTests.nativeDrop(_:in:at:)
    /// @brief      Handle native drop for PlenactBoardDocumentTests
    /// @details    Uses `source.finish`, `source.source.onChanged` and `Task.sleep`
    ///
    /// @param[in]  item   Item (UIDragItem)
    /// @param[in]  list   List containing the affected items
    /// @param[in]  point  Point (CGPoint)
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in nativeDrop
    ///
    @MainActor
    private func nativeDrop(_ item: UIDragItem, in list: UICollectionView, at point: CGPoint) async throws
    {
        let source = try XCTUnwrap(item.localObject as? BoardCardDragSource.Coordinator)
        defer { source.finish() }
        let receiver = try XCTUnwrap(list.dropDelegate as? BoardCardDropSurface.Coordinator)
        source.source.onChanged(point)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(source.isDragging, "The drag must survive insertion marker updates")
        XCTAssertTrue(receiver.perform([item], at: point))
    }

    ///
    /// @fcn        PlenactBoardDocumentTests.testDayViewDragReordersCardsInLiveList
    /// @brief      Verify day view drag reorders cards in live list
    /// @details    Exercise the mounted Day List's actual native source and receiver against its
    ///             live binding
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    @MainActor
    func testDayViewDragReordersCardsInLiveList() async throws
    {
        let scene    = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window   = UIWindow(windowScene: scene)
        let suite    = "Plenact.DayDrag.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let owner    = UUID()
        let date     = Date(timeIntervalSince1970: 1_793_016_000)
        var records  = [KanbanList(id: 4, title: "Synthetic day", cards: (0 ..< 3).map
            { KanbanCard(id: $0, word: "Synthetic \($0)", listTitle: "Synthetic day") })]
        let original = records[0].cards
        let view     = TodayListDetailView(
            lists: Binding(get: { records }, set: { records = $0 }), reservedLists: [],
            labelLibrary: .constant(.starter), savedCardIDs: .constant([]), listID: 4,
            currentUserName: "Test", onClose: {}, onOpenWeek: {}, onPermanentDelete: { _ in false },
            representedDate: date)
            .defaultAppStorage(defaults)
            .environment(\.cardMovementSource, owner)
        let host = UIHostingController(rootView: view)

        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
            defaults.removePersistentDomain(forName: suite)
            UserDefaults.standard.removeObject(forKey: BoardViewportMemory.prefix + owner.uuidString +
                ".focused."
             + PlanningDate.key(date))
        }
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 1400)
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(500))
        host.view.layoutIfNeeded()

        ///
        /// @fcn        PlenactBoardDocumentTests.testDayViewDragReordersCardsInLiveList.descendants(_:)
        /// @brief      Collect a view and its descendants for the hosted interaction test
        /// @details    Collect a view and its descendants for the hosted interaction test
        ///
        /// @param[in]  view  Native view whose hierarchy or gestures are inspected
        ///
        /// @return     ([UIView]) result produced from the current inputs and state
        ///
        func descendants(_ view: UIView) -> [UIView]
        {
            [view] + view.subviews.flatMap(descendants)
        }

        let native = try XCTUnwrap(descendants(host.view).compactMap { $0 as? UICollectionView }.first)
        let sources = descendants(native).flatMap(\.interactions).compactMap
            { ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator }
            .sorted { ($0.container?.convert(.zero, to: window).y ?? 0) < ($1.container?.convert(.zero, to: window).y ?? 0) }

        XCTAssertEqual(sources.count, 3, "Every Day Card needs a native drag source")

        let source = try XCTUnwrap(sources.first)
        let first  = try XCTUnwrap(source.container)
        let last   = try XCTUnwrap(sources.dropFirst().first?.container)
        let start  = first.convert(CGPoint(x: first.bounds.midX, y: first.bounds.midY), to: window)
        let end    = last.convert(CGPoint(x: last.bounds.midX, y: last.bounds.maxY - 1), to: window)

        let hit = try XCTUnwrap(window.hitTest(start, with: nil))
        XCTAssertTrue(hit.isDescendant(of: try XCTUnwrap(source.container)), "List touch missed the drag surface: \(hit)")
        XCTAssertTrue(source.canBegin(at: start, in: window))

        _ = try nativePickup(source, in: native, at: start)
        source.source.onChanged(end)
        source.finish()
        XCTAssertEqual(records[0].cards, original)
        XCTAssertFalse(source.isDragging)

        try await nativeDrop(nativePickup(source, in: native, at: start), in: native, at: end)

        XCTAssertFalse(source.isDragging)
        XCTAssertEqual(records[0].cards.map(\.id), [1, 0, 2])
        XCTAssertEqual(Set(records[0].cards), Set(original))

        // Rows inserted while the Day list is already mounted need the same native drag installation
        records[0].cards.append(KanbanCard(id: 3, word: "New untimed", listTitle: "Synthetic day"))
        host.rootView = view
        try await Task.sleep(for: .milliseconds(300))
        host.view.layoutIfNeeded()
        let insertedSources = descendants(native).flatMap(\.interactions).compactMap
            { ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator }
            .sorted { ($0.container?.convert(.zero, to: window).y ?? 0) < ($1.container?.convert(.zero, to: window).y ?? 0) }
        XCTAssertEqual(insertedSources.count, 4,
            "Newly created Day rows must install their drag source"
        )
        let insertedSource = try XCTUnwrap(insertedSources.last)
        let insertedContainer = try XCTUnwrap(insertedSource.container)
        let firstContainer = try XCTUnwrap(insertedSources.first?.container)
        let insertedStart = insertedContainer.convert(CGPoint(x: 150, y: 20), to: window)
        let insertedEnd = firstContainer.convert(CGPoint(x: 150, y: 1), to: window)
        try await nativeDrop(nativePickup(insertedSource, in: native, at: insertedStart), in: native, at: insertedEnd)
        XCTAssertEqual(records[0].cards.first?.id, 3,
            "A card created in the mounted Day view must retain its new position"
        )

        for (id, title) in [(4, "--- Section"), (5, "---")]
        {
            records[0].cards.append(contentsOf: records[0].makeItems(startingAt: id, titles: title))
            host.rootView = view
            try await Task.sleep(for: .milliseconds(300))
            host.view.layoutIfNeeded()
            let rowSources = descendants(native).flatMap(\.interactions).compactMap
                { ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator }
                .sorted { ($0.container?.convert(.zero, to: window).y ?? 0) < ($1.container?.convert(.zero, to: window).y ?? 0) }
            XCTAssertEqual(rowSources.count, records[0].cards.count,
                "Each divider needs a native source"
            )
            let dividerSource = try XCTUnwrap(rowSources.last)
            let dividerContainer = try XCTUnwrap(dividerSource.container)
            XCTAssertFalse(dividerContainer.interactions.contains { $0 is UIContextMenuInteraction },
                "The divider row must reserve its long press for dragging")
            let destinationContainer = try XCTUnwrap(rowSources.first?.container)
            let dividerStart = dividerContainer.convert(CGPoint(x: 150, y: dividerContainer.bounds.midY), to: window)
            let dividerEnd = destinationContainer.convert(CGPoint(x: 150, y: 1), to: window)
            try await nativeDrop(nativePickup(dividerSource, in: native, at: dividerStart), in: native, at: dividerEnd)
            XCTAssertEqual(records[0].cards.first?.id, id,
                "A Day-created divider must retain its dropped position"
            )
        }


    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMapSearchTracksQueriesSelectionAndFailureStates
    /// @brief      Keep map-search results distinct from an accepted Card location
    /// @details    Uses a deterministic provider to verify normalization, no implicit selection,
    ///             query edits, empty results, failures, and clearing without any Card persistence
    ///
    /// @return     (Void) records query, selection, and feedback regressions
    ///
    @MainActor
    func testCardMapSearchTracksQueriesSelectionAndFailureStates() async
    {
        let place             =                                 /* Resolved place record  */
            CardLocationSearchResult(name: "Coffee Shop", address: "123 Main St", latitude: 41.88, longitude: -87.63)
        var queries: [String] = []                              /* Pending search queries */
        let model             =                                 /* Current data model     */
            CardLocationSearchModel(query: "  Coffee \n")
        {
        query, _ in
            queries.append(query)
            if query == "Failure"
            {
                throw NSError(domain: "MapSearchFixture", code: 1)
            }

            return query == "Coffee" ? [place] : []
        }

        await model.search()
        XCTAssertEqual(queries, ["Coffee"])
        XCTAssertEqual(model.phase, .results)
        XCTAssertEqual(model.results, [place])
        XCTAssertNil(model.selectedResult, "Search must not choose a result without user selection")

        model.selectedID = place.id

        XCTAssertEqual(model.selectedResult?.savedLocation, "Coffee Shop, 123 Main St")

        model.query = "No matches"

        XCTAssertNil(model.selectedResult)
        XCTAssertTrue(model.results.isEmpty)
        await model.search()
        XCTAssertEqual(model.phase, .empty)

        model.query = "Failure"

        await model.search()
        XCTAssertEqual(model.phase, .failed)

        model.query = " \n "

        await model.search()
        XCTAssertEqual(model.phase, .idle)
        XCTAssertEqual(queries.count, 3, "Blank text must not make a service request")
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMapSearchIgnoresResponsesFromAnOlderQuery
    /// @brief      Prevent a slow earlier search from replacing current matches
    /// @details    Completes injected requests in reverse order and verifies selected current
    ///             results remain intact; leaving the search invalidates the selection
    ///
    /// @return     (Void) records stale-response and cancellation regressions
    ///
    @MainActor
    func testCardMapSearchIgnoresResponsesFromAnOlderQuery() async
    {
        let oldStarted                                                                =         /* Old started                   */
            expectation(description: "Older request started")
        let newStarted                                                                =         /* New started                   */
            expectation(description: "Newer request started")
        var pending: [String: CheckedContinuation<[CardLocationSearchResult], Error>] =         /* Operation awaiting completion */
            [:]
        let model                                                                     =         /* Current data model            */
            CardLocationSearchModel(query: "Old")
        {
        query, _ in
            try await withCheckedThrowingContinuation
            {
                pending[query] = $0

                if query == "Old"
                {
                    oldStarted.fulfill()
                }

                else
                {
                    newStarted.fulfill()
                }
            }
        }

        let oldTask = Task      /* Old task */
        {
            await model.search()
        }

        await fulfillment(of: [oldStarted], timeout: 1)

        model.query = "New"

        let newTask = Task      /* New task */
        {
            await model.search()
        }

        await fulfillment(of: [newStarted], timeout: 1)

        let current =           /* Current operation snapshot */
            CardLocationSearchResult(name: "New place", address: "New address", latitude: 40, longitude: -80)

        pending["New"]?.resume(returning: [current])
        await newTask.value

        model.selectedID = current.id

        pending["Old"]?.resume(returning: [CardLocationSearchResult(
            name: "Old place", address: "Old address", latitude: 41, longitude: -81)])
        await oldTask.value
        XCTAssertEqual(model.results, [current])
        XCTAssertEqual(model.selectedResult, current)
        model.cancel()
        XCTAssertEqual(model.phase, .idle)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertNil(model.selectedResult)
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMapSearchTaskCancellationDiscardsPendingResults
    /// @brief      Return to idle when the active search task is cancelled
    /// @details    An injected provider intentionally finishes after cancellation, proving that its
    ///             late response cannot become selectable or leave a permanent loading state
    ///
    /// @return     (Void) records cancelled-request state regressions
    ///
    @MainActor
    func testCardMapSearchTaskCancellationDiscardsPendingResults() async
    {
        let started = expectation(description: "Search started")                /* Started comparison fixture    */
        var pending: CheckedContinuation<[CardLocationSearchResult], Error>?    /* Operation awaiting completion */
        let model = CardLocationSearchModel(query: "Place")                     /* Current data model            */
        {
        _, _ in
            try await withCheckedThrowingContinuation
            {
                pending = $0

                started.fulfill()
            }
        }

        let task = Task         /* Pending asynchronous work */
        {
            await model.search()
        }

        await fulfillment(of: [started], timeout: 1)
        task.cancel()
        pending?.resume(returning: [CardLocationSearchResult(
            name: "Cancelled place", address: "Address", latitude: 40, longitude: -80)])
        await task.value
        XCTAssertEqual(model.phase, .idle)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertNil(model.selectedResult)
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMapSearchSelectionBuildsUsefulPlaceText
    /// @brief      Retain a place and distinguishing address without duplicated display text
    /// @details    Covers named places, address-only results, duplicate names, and coordinate
    ///             fallback so the existing preferred-provider links can reopen the chosen place
    ///
    /// @return     (Void) records location-text formatting regressions
    ///
    func testCardMapSearchSelectionBuildsUsefulPlaceText()
    {
        XCTAssertEqual(CardLocationSearchResult(name: "Library", address: "12 Main St", latitude: 1, longitude: 2)
            .savedLocation, "Library, 12 Main St")
        XCTAssertEqual(CardLocationSearchResult(name: "12 MAIN ST", address: "12 Main St", latitude: 1, longitude: 2)
            .savedLocation, "12 MAIN ST")
        XCTAssertEqual(CardLocationSearchResult(name: " ", address: "12 Main St", latitude: 1, longitude: 2)
            .savedLocation, "12 Main St")
        XCTAssertEqual(CardLocationSearchResult(name: "", address: "", latitude: 1, longitude: 2)
            .savedLocation, "1.000000, 2.000000")
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMapSearchRendersResultsWithoutAcceptingOrSaving
    /// @brief      Render the searchable map with a deterministic place and explicit selection
    /// @details    Does not contact the live search service, launch another app, or accept a result
    ///             during rendering. Captures a native map picker preview for visual review
    ///
    /// @return     (Void) records unintended selection callbacks or map-picker rendering failures
    ///
    /// @throws     Propagates missing simulator scene and preview image errors
    ///
    @MainActor
    func testCardMapSearchRendersResultsWithoutAcceptingOrSaving() async throws
    {
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }

        let place =                                                                                     /* Resolved place record */
            CardLocationSearchResult(name: "Coffee on Main", address: "123 Main St, Chicago, IL",
                latitude: 41.8827, longitude: -87.6233)
        let model = CardLocationSearchModel(query: "Coffee")                                            /* Current data model    */
        {
        _, _ in
            [place]
        }

        var selections: [String] = []                           /* Retained selection state */
        let host                 =                              /* Synthetic SwiftUI host   */
            UIHostingController(rootView: NavigationStack
            {
                CardLocationSearchView(query: "Coffee", model: model)
                {
                    selections.append($0)
                }
            })

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host

        window.makeKeyAndVisible()
        for _ in 0 ..< 60
        {
            if model.results == [place]
            {
                break
            }

            try await Task.sleep(for: .milliseconds(50))
        }

        XCTAssertEqual(model.results, [place])

        model.selectedID = place.id

        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(model.selectedResult, place)
        XCTAssertTrue(selections.isEmpty,
            "Selecting a result must not accept it until Use this location"
        )

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
        _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-card-location-map-search.png"
            )

        try XCTUnwrap(image.pngData()).write(to: url)
        print("CARD_MAP_SEARCH_RENDER=" + url.path)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardLocationsPersistCopyAndDecodeLegacyRecords
    /// @brief      Retain optional place text across storage and destination-local copies
    /// @details    Legacy records have no location; outer whitespace is trimmed and blank values
    ///             remain absent. Relocation retains the place without inventing new content
    ///
    /// @return     (Void) records location compatibility and retention regressions
    ///
    /// @throws     Propagates fixture encoding and decoding errors
    ///
    func testCardLocationsPersistCopyAndDecodeLegacyRecords() throws
    {
        let card =                                                              /* Synthetic card fixture */
            KanbanCard(id: 1201, word: "Meet for coffee", listTitle: "Today",
                location: " \n Café & Bakery, 12 Main St \n")

        XCTAssertEqual(card.location, "Café & Bakery, 12 Main St")

        let encoded = try JSONEncoder().encode(card)    /* Serialized representation */

        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: encoded), card)
        XCTAssertEqual(card.replacingLocation(id: 1202, listTitle: "Tomorrow").location, card.location)

        var legacy =                                                                            /* Earlier-format input */
            try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])

        legacy.removeValue(forKey: "location")
        XCTAssertNil(try JSONDecoder().decode(KanbanCard.self,
            from: JSONSerialization.data(withJSONObject: legacy)).location)
        XCTAssertNil(KanbanCard(id: 1, word: "Empty", listTitle: "Today", location: " \n ").location)
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testCardLocationHistoryAndLocksUseNormalContentRules
    /// @brief      Record saved place changes and enforce the existing Card lock
    /// @details    Adding and removing a location use ordinary List history. A locked Card cannot
    ///             accept a place edit, and an in-place date change preserves live location text
    ///
    /// @return     (Void) records content-history, lock, and schedule-merge regressions
    ///
    func testCardLocationHistoryAndLocksUseNormalContentRules()
    {
        let original =                                                  /* Baseline before changes    */
            KanbanCard(id: 1301, word: "Gym", listTitle: "Today")
        var list     =                                                  /* Synthetic list fixture     */
            KanbanList(id: 13, title: "Today", cards: [original])
        var located  = original                                         /* Located comparison fixture */

        located.location = "123 Fitness Lane"
        list.cards[0] = located

        XCTAssertTrue(list.cards[0].editHistory?.last?.changes.contains
            {
                $0.field == "location"
            }
            == true)
        XCTAssertTrue(list.cards[0].editHistory?.last?.summary.contains("Location") == true)

        let copied =                                                            /* Copied comparison fixture */
            list.cards[0].replacingLocation(id: 1302, listTitle: "Tomorrow")

        XCTAssertEqual(copied.location, located.location)
        XCTAssertEqual(copied.editHistory, list.cards[0].editHistory)

        var lists    = [list]           /* Ordered List records */
        var dateEdit = original         /* Date edit            */

        dateEdit.startDate = .now
        dateEdit.startDateKind = .time

        XCTAssertTrue(TodayFocusDateUpdate.apply(dateEdit, isStart: true, to: &lists))
        XCTAssertEqual(lists[0].cards[0].location, located.location)

        var locked = lists[0].cards[0]          /* Read-only operation state */

        locked.isEditingLocked = true

        var edited = locked     /* Snapshot after requested edits */

        edited.location = "Different place"

        XCTAssertFalse(locked.acceptsContentUpdate(edited))

        var removed = list.cards[0]     /* Entries selected for removal */

        removed.location = nil
        list.cards[0] = removed

        XCTAssertNil(list.cards[0].location)
        XCTAssertEqual(list.cards[0].editHistory?.count, 2)
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testPreferredMapsAppDefaultsAndPersistsWithoutAProfile
    /// @brief      Default fresh and older settings to Apple Maps and retain Google selection
    /// @details    Uses an isolated preference domain and checks Codable persistence without
    ///             creating a profile or modifying the running app's preferences
    ///
    /// @return     (Void) records provider default and storage regressions
    ///
    /// @throws     Propagates decoding and isolated-domain creation errors
    ///
    func testPreferredMapsAppDefaultsAndPersistsWithoutAProfile() throws
    {
        XCTAssertEqual(LocalProfilePreferences().preferredMapsApp, .apple)
        XCTAssertEqual(try JSONDecoder().decode(LocalProfilePreferences.self,
            from: Data("{}".utf8)).preferredMapsApp, .apple)

        let suite    = "MapsPreference." + UUID().uuidString    /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let preferences =                                       /* Planning and display choices */
            LocalProfilePreferences(preferredMapsApp: .google)

        PlanPreferencesStore.save(preferences, to: defaults)
        XCTAssertEqual(PlanPreferencesStore.load(from: defaults).preferredMapsApp, .google)
        XCTAssertNil(LocalProfileStore.load(from: defaults))
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testLocationLinksEncodePlaceTextWithoutRequestingDirections
    /// @brief      Keep every place query inside the selected provider's official search URL
    /// @details    Covers Unicode, literal plus signs, reserved punctuation, multiline addresses,
    ///             empty values, and text resembling a URL without changing the destination host
    ///
    /// @return     (Void) records query-encoding and place-only routing regressions
    ///
    /// @throws     Propagates missing URL and component errors
    ///
    func testLocationLinksEncodePlaceTextWithoutRequestingDirections() throws
    {
        for provider in PreferredMapsApp.allCases
        {
            XCTAssertNil(provider.placeURL(for: nil))
            XCTAssertNil(provider.placeURL(for: " \n "))
            for place in ["Café + Tea & Books #2", "123 Main St\nChicago, IL",
                "https://example.com/?x=1&y=2"]
            {
                let url        =                                                                /* Resource location       */
                    try XCTUnwrap(provider.placeURL(for: place))
                let components =                                                                /* Parsed value components */
                    try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

                XCTAssertEqual(components.scheme, "https")
                XCTAssertEqual(components.host, provider == .apple ? "maps.apple.com" :
                    "www.google.com"
                )

                let parameters =                                                        /* Requested operation options */
                    Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map
                    {
                        ($0.name, $0.value ?? "")
                    })

                XCTAssertEqual(parameters[provider == .apple ? "q" : "query"], place)
                XCTAssertNil(parameters["daddr"])
                XCTAssertNil(parameters["saddr"])
                XCTAssertNil(parameters["destination"])
                XCTAssertNil(parameters["travelmode"])
                if provider == .google
                {
                    XCTAssertEqual(components.path, "/maps/search/")
                    XCTAssertEqual(parameters["api"], "1")
                }

                XCTAssertTrue(url.absoluteString.contains("%2B") || !place.contains("+"))
            }
        }
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testLocationEditorAndRowsRenderWithoutSavingOrLaunchingMaps
    /// @brief      Render the native editor and saved-place controls without side effects
    /// @details    Exercises empty, saved, and read-only rows plus the provider settings picker.
    ///             Captures a preview for visual review and asserts rendering never invokes actions
    ///
    /// @return     (Void) records unintended mutations or external map launches
    ///
    /// @throws     Propagates simulator scene and preview image errors
    ///
    @MainActor
    func testLocationEditorAndRowsRenderWithoutSavingOrLaunchingMaps() async throws
    {
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }

        var saves = 0                   /* Number of requested saves   */
        var edits = 0                   /* Requested workspace changes */
        var opens = 0                   /* Opens comparison fixture    */
        let rows  = NavigationStack     /* Rows used by this layout    */
        {
            Form
            {
                Section("Details")
                {
                    CardLocationRow(location: "Café & Bakery, 12 Main St", canEdit: true)
                    {
                        edits += 1
                    }

                    CardLocationRow(location: nil, canEdit: true)
                    {
                        edits += 1
                    }

                    CardLocationRow(location: "A saved read-only location")
                }

                MapsAppSettingsSection(selection: .constant(.apple))
            }
            .navigationTitle("Card locations")
        }
        .environment(\.openURL, OpenURLAction
            {
            _ in

                opens += 1

                return .handled
            })
        let rowHost = UIHostingController(rootView: rows)       /* Row host */

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = rowHost

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(300))

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: rowHost.view.bounds).image
        {
        _ in
            rowHost.view.drawHierarchy(in: rowHost.view.bounds, afterScreenUpdates: true)
        }

        let file =      /* File being processed */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-card-location-rows.png"
            )

        try XCTUnwrap(image.pngData()).write(to: file)
        print("CARD_LOCATION_RENDER=" + file.path)

        let editor =                                                                            /* Active editing surface */
            UIHostingController(rootView: CardLocationEditorSheet(location: "Existing place")
            {
            _ in

                saves += 1

                return true
            })

        window.rootViewController = editor

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(saves, 0)
        XCTAssertEqual(edits, 0)
        XCTAssertEqual(opens, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayTimeOrderingDefaultsOnAndPersistsOptOut
    /// @brief      Enable automatic Day ordering for fresh and legacy preferences
    /// @details    Keeps an explicit opt-out through standalone preferences and Codable round trips
    ///
    /// @return     (Void) records default and persistence regressions
    ///
    /// @throws     Propagates preference encoding and decoding errors
    ///
    func testDayTimeOrderingDefaultsOnAndPersistsOptOut() throws
    {
        XCTAssertTrue(LocalProfilePreferences().keepsDayListsInTimeOrder)
        XCTAssertTrue(try JSONDecoder().decode(LocalProfilePreferences.self,
            from: Data("{}".utf8)).keepsDayListsInTimeOrder)

        let manual  =                                                   /* Manual comparison fixture */
            LocalProfilePreferences(keepsDayListsInTimeOrder: false)
        let decoded =                                                   /* Decoded input value       */
            try JSONDecoder().decode(LocalProfilePreferences.self, from: JSONEncoder().encode(manual))

        XCTAssertFalse(decoded.keepsDayListsInTimeOrder)

        let suite    = "DayTimeOrder." + UUID().uuidString      /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        PlanPreferencesStore.save(manual, to: defaults)
        XCTAssertFalse(PlanPreferencesStore.load(from: defaults).keepsDayListsInTimeOrder)
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testUntimedDayCardsCanMoveAroundTimedCards
    /// @brief      Verify untimed day cards can move around timed cards
    /// @details    Manual untimed placements survive the same normalization used after saving and
    ///             reopening Manual untimed placements survive the same normalization used after
    ///             saving and reopening
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testUntimedDayCardsCanMoveAroundTimedCards() throws
    {
        var early = KanbanCard(id: 1, word: "Early", listTitle: "Day", checklists: [])
        var late  = KanbanCard(id: 2, word: "Late", listTitle: "Day", checklists: [])
        let free  = KanbanCard(id: 3, word: "Untimed", listTitle: "Day", checklists: [])

        early.startDate = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now)
        early.startDateKind = .time
        late.startDate = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: .now)
        late.startDateKind = .time

        for (anchor, expected) in [(Optional(1), [3, 1, 2]), (Optional(2), [1, 3, 2]), (nil, [1, 2, 3])]
        {
            var lists = [KanbanList(id: 4, title: "Day", cards: [early, free, late])]

            _ = try BoardCardMovement.move(3, to: 4, before: anchor, in: &lists)
            lists = DayListTimeOrder.lists(lists, dayListIDs: [4], calendar: .current)
            XCTAssertEqual(lists[0].cards.map(\.id), expected)
            XCTAssertEqual(Set(lists[0].cards), Set([early, late, free]))

            let reopened = try JSONDecoder().decode([KanbanList].self, from: JSONEncoder().encode(lists))

            XCTAssertEqual(DayListTimeOrder.lists(reopened, dayListIDs: [4], calendar: .current), lists)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayFocusAfterSecondCardAndReload
    /// @brief      Verify today focus after second card and reload
    /// @details    Checks `DayListTimeOrder.cards` and `focus.map` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTodayFocusAfterSecondCardAndReload() throws
    {
        let calendar = Calendar.current
        let day = Date.now
        let preferences = LocalProfilePreferences()
        var first = KanbanCard(id: 1, word: "First", listTitle: "Today", checklists: [])
        first.startDate = calendar.date(bySettingHour: 14, minute: 0, second: 0, of: day)
        first.startDateKind = .time
        var second = KanbanCard(id: 2, word: "Second", listTitle: "Today", checklists: [])
        XCTAssertEqual(DayListTimeOrder.cards([first]), [first])
        for hour in [nil, 14, 9] as [Int?]
        {
            second.startDate = hour.flatMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) }
            second.startDateKind = .time
            let cards = [first, second]
            let data = try JSONEncoder().encode(cards)
            let restored = try JSONDecoder().decode([KanbanCard].self, from: data)
            for snapshot in [cards, restored]
            {
                let focus = preferences.todayFocusEntries(in: snapshot, on: day, calendar: calendar)
                XCTAssertEqual(focus.map(\.id), hour == 9 ? [2, 1] : [1, 2])
                XCTAssertEqual(focus.map(\.card), DayListTimeOrder.cards(snapshot, calendar: calendar))
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayTimeOrderingPreservesUntimedSlotsAndFocusInSync
    /// @brief      Sort timed Day slots and retain interleaved untimed Cards after an edited time
    /// @details    Covers stable equal times, untimed and date-only contents, due-time fallback,
    ///             time-only normalization, start-time precedence, and manual opt-out
    ///
    /// @return     (Void) records ordering and live rescheduling regressions
    ///
    func testDayTimeOrderingPreservesUntimedSlotsAndFocusInSync()
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let day = Date(timeIntervalSince1970: 1792800000)       /* Day under consideration */

        ///
        /// @fcn        PlenactBoardDocumentTests.testDayTimeOrderingPreservesUntimedSlotsAndFocusInSync.card(_:hour:)
        /// @brief      Build a Card with an optional timed start on one controlled day
        /// @details    Fixture offsets produce independent identities without relying on wall-clock
        ///             time
        ///
        /// @param[in]  id    Stable fixture identity
        /// @param[in]  hour  Optional start hour; nil creates an untimed Card
        ///
        /// @return     (KanbanCard) an explicit precision-aware schedule fixture
        ///
        func card(_ id: Int, hour: Int? = nil) -> KanbanCard
        {
            var card =                                                                          /* Synthetic card fixture */
                KanbanCard(id: id, word: "Item \(id)", listTitle: "Today", checklists: [])

            card.startDate = hour.map
            {
                calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day)!
            }

            card.startDateKind = .time

            return card
        }

        var dateOnly = card(4)          /* Date only */

        dateOnly.startDate = day
        dateOnly.startDateKind = .date

        var dueOnly = card(5)           /* Due only */

        dueOnly.dueDate = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: day)
        dueOnly.dueDateKind = .dateAndTime

        var startWins = card(7, hour: 9)        /* Start wins */

        startWins.dueDate = calendar.date(bySettingHour: 4, minute: 0, second: 0, of: day)
        startWins.dueDateKind = .time

        let input =                                                             /* Source operation input  */
            [card(1, hour: 5), card(2), card(3, hour: 6), dateOnly, dueOnly,
            card(6, hour: 6), startWins, card(8)]
        let ordered =                                                           /* Values in display order */
            DayListTimeOrder.cards(input, calendar: calendar)

        XCTAssertEqual(ordered.map(\.id), [1, 2, 3, 4, 6, 5, 7, 8])
        XCTAssertEqual(DayListTimeOrder.cards(ordered, calendar: calendar), ordered)
        XCTAssertEqual(Set(ordered), Set(input), "Sorting must preserve every Card value")

        XCTAssertTrue(DayListTimeOrder.displacesTimedDrop(input, ordered: ordered, movedCardID: 5),
            "A timed card displaced by sorting needs an explanation")
        XCTAssertFalse(DayListTimeOrder.displacesTimedDrop(input, ordered: ordered, movedCardID: 1),
            "A timed card retaining its requested slot must stay quiet")
        XCTAssertFalse(DayListTimeOrder.displacesTimedDrop(input, ordered: ordered, movedCardID: 2),
            "Untimed cards remain manually movable")
        XCTAssertFalse(DayListTimeOrder.displacesTimedDrop(input, ordered: ordered, movedCardID: 4),
            "A date without a time must not trigger the notice")
        XCTAssertFalse(DayListTimeOrder.displacesTimedDrop(ordered, ordered: ordered, movedCardID: 6),
            "Equal-time cards may retain their manual order")
        XCTAssertFalse(DayListTimeOrder.displacesTimedDrop(input, ordered: ordered, movedCardID: -1))


        let preferences =                                       /* Planning and display choices */
            LocalProfilePreferences(todayFocusItemCount: 0)

        XCTAssertEqual(preferences.todayFocusEntries(in: input, on: day, calendar: calendar).map(\.id), ordered.map(\.id))

        var edited = input      /* Snapshot after requested edits */

        edited[0].startDate = calendar.date(bySettingHour: 7, minute: 0, second: 0, of: day)

        XCTAssertEqual(DayListTimeOrder.cards(edited, calendar: calendar).map(\.id), [3, 2, 6, 4, 1, 5, 7, 8])
        XCTAssertEqual(preferences.todayFocusEntries(in: edited, on: day, calendar: calendar).map(\.id),
            [3, 2, 6, 4, 1, 5, 7, 8])

        let manual =                                                    /* Manual comparison fixture */
            LocalProfilePreferences(keepsDayListsInTimeOrder: false)

        XCTAssertEqual(manual.todayFocusEntries(in: edited, on: day, calendar: calendar).map(\.id), edited.map(\.id))
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testDayFreeRowsRetainDroppedSlots
    /// @brief      Move untimed cards and individual dividers throughout a time-ordered Day list
    /// @details    Includes named dividers, date-only cards, and moves across section boundaries
    ///
    /// @return     (Void) records free-placement and content-preservation regressions
    ///
    func testDayFreeRowsRetainDroppedSlots()
    {
        var early = KanbanCard(id: 1, word: "Early", listTitle: "Today", checklists: [])
        early.startDate = Calendar.current.date(bySettingHour: 5, minute: 0, second: 0, of: .now)
        early.startDateKind = .time
        var late = KanbanCard(id: 2, word: "Late", listTitle: "Today", checklists: [])
        late.startDate = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now)
        late.startDateKind = .time
        let untimed = KanbanCard(id: 3, word: "Untimed", listTitle: "Today", checklists: [])
        var dateOnly = KanbanCard(id: 4, word: "Date only", listTitle: "Today", checklists: [])
        dateOnly.startDate = .now
        dateOnly.startDateKind = .date
        let namedDivider = KanbanCard(id: 5, word: "--- Afternoon", listTitle: "Today", isDivider: true)
        let plainDivider = KanbanCard(id: 6, word: "---", listTitle: "Today", isDivider: true)
        let original = [early, untimed, namedDivider, late, dateOnly, plainDivider]

        for movedID in [3, 4, 5, 6]
        {
            for destination in original.indices
            {
                var proposed = original
                BoardCardReordering.move(movedID, to: destination, in: &proposed)
                let ordered = DayListTimeOrder.cards(proposed)
                XCTAssertEqual(ordered[destination].id, movedID,
                    "Untimed and divider rows must retain every requested slot")
                XCTAssertEqual(Set(ordered), Set(original),
                    "Moving must preserve every complete record"
                )
                XCTAssertFalse(DayListTimeOrder.displacesTimedDrop(proposed, ordered: ordered, movedCardID: movedID))
            }
        }

        var movedDivider = original
        BoardCardReordering.move(5, to: 0, in: &movedDivider)
        XCTAssertEqual(movedDivider.map(\.id), [5, 1, 3, 2, 4, 6],
            "Dragging a named divider must not carry its former section members")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayTimeOrderingPreservesSectionsAndNonDayLists
    /// @brief      Limit canonical sorting to active date-mapped Lists and existing sections
    /// @details    Reorders no Card across a divider, creates no history entries, and leaves
    ///             personal and archived Lists untouched. Repeated normalization is idempotent
    ///
    /// @return     (Void) records scope, section, history, and stability regressions
    ///
    func testDayTimeOrderingPreservesSectionsAndNonDayLists()
    {
        var early =                                                                     /* Early Card example */
            KanbanCard(id: 1, word: "Early", listTitle: "Today", checklists: [])

        early.startDate = Calendar.current.date(bySettingHour: 5, minute: 0, second: 0, of: .now)
        early.startDateKind = .time

        var late =                                                              /* Late Card example */
            KanbanCard(id: 2, word: "Late", listTitle: "Today", checklists: [])

        late.startDate = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now)
        late.startDateKind = .time

        let untimed =                                                                                   /* Items without scheduled times */
            KanbanCard(id: 3, word: "Untimed", listTitle: "Today", checklists: [])
        let divider =                                                                                   /* Structural section divider    */
            KanbanCard(id: 4, word: "--- Another section", listTitle: "Today", isDivider: true)
        let input   =                                                                                   /* Source operation input        */
            [untimed, late, early, divider, untimed.replacingLocation(id: 5, listTitle: "Today"),
            early.replacingLocation(id: 6, listTitle: "Today")]
        let day      =                                                                                  /* Day under consideration       */
            KanbanList(id: 10, title: "Today", cards: input)
        let personal =                                                                                  /* Personal collection fixture   */
            KanbanList(id: 11, title: "Personal", cards: input)
        var archived =                                                                                  /* Archived records or state     */
            KanbanList(id: 12, title: "Archived", cards: input)

        archived.isArchived = true

        let normalized =        /* Comparison-normalized value */
            DayListTimeOrder.lists([day, personal, archived], dayListIDs: [10, 12], calendar: .current)

        XCTAssertEqual(normalized[0].cards.map(\.id), [3, 1, 2, 4, 5, 6])
        XCTAssertEqual(normalized[1], personal)
        XCTAssertEqual(normalized[2], archived)
        XCTAssertTrue(normalized[0].cards.allSatisfy
            {
                $0.editHistory == nil
            })
        XCTAssertEqual(DayListTimeOrder.lists(normalized, dayListIDs: [10, 12], calendar: .current), normalized)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusDateUpdatesMergeOnlyTheSelectedLiveValue
    /// @brief      Save Focus dates without reverting unrelated edits or bypassing locks
    /// @details    Covers start and due values, date removal, retained history, stale snapshots,
    ///             deleted items, replacement identities, and a lock applied while editing
    ///
    /// @return     (Void) records schedule-merge and identity protection regressions
    ///
    func testFocusDateUpdatesMergeOnlyTheSelectedLiveValue()
    {
        let original = KanbanCard(                                      /* Baseline before changes        */
            id: 765, word: "Before editing", listTitle: "Today", createdAt: Date(timeIntervalSince1970: 100))
        var lists  =                                                    /* Ordered List records           */
            [KanbanList(id: 1, title: "Today", cards: [original])]
        var edited = original                                           /* Snapshot after requested edits */

        let scheduleDay = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 0))
        edited.startDate = scheduleDay.addingTimeInterval(10000)
        edited.startDateKind = .time
        lists[0].cards[0].word = "Changed while the date editor was open"
        lists[0].cards[0].dueDate = scheduleDay.addingTimeInterval(20000)
        lists[0].cards[0].dueDateKind = .dateAndTime

        let liveDue = lists[0].cards[0].dueDate         /* Live due */

        XCTAssertTrue(TodayFocusDateUpdate.apply(edited, isStart: true, to: &lists))
        XCTAssertEqual(lists[0].cards[0].word, "Changed while the date editor was open")
        XCTAssertEqual(lists[0].cards[0].startDate, edited.startDate)
        XCTAssertEqual(lists[0].cards[0].startDateKind, .time)
        XCTAssertEqual(lists[0].cards[0].dueDate, liveDue)
        XCTAssertEqual(lists[0].cards[0].dueDateKind, .dateAndTime)
        XCTAssertFalse(lists[0].cards[0].editHistory?.isEmpty ?? true)

        edited.dueDate = scheduleDay.addingTimeInterval(30000)
        edited.dueDateKind = .dateAndTime

        XCTAssertTrue(TodayFocusDateUpdate.apply(edited, isStart: false, to: &lists))
        XCTAssertEqual(lists[0].cards[0].dueDate, edited.dueDate)
        XCTAssertEqual(lists[0].cards[0].startDate, edited.startDate)

        edited.startDate = nil

        XCTAssertTrue(TodayFocusDateUpdate.apply(edited, isStart: true, to: &lists))
        XCTAssertNil(lists[0].cards[0].startDate)
        XCTAssertEqual(lists[0].cards[0].startDateKind, .date)
        XCTAssertEqual(lists[0].cards[0].dueDate, edited.dueDate)

        lists[0].cards[0].isEditingLocked = true

        let locked = lists      /* Read-only operation state */

        XCTAssertFalse(TodayFocusDateUpdate.apply(edited, isStart: false, to: &lists))
        XCTAssertEqual(lists, locked)

        lists[0].cards = [KanbanCard(
            id: original.id, word: "Replacement", listTitle: "Today", createdAt: Date(timeIntervalSince1970: 200))]

        let replacement = lists         /* Replacement content or state */

        XCTAssertFalse(TodayFocusDateUpdate.apply(edited, isStart: false, to: &lists))
        XCTAssertEqual(lists, replacement)

        lists[0].cards.removeAll()
        XCTAssertFalse(TodayFocusDateUpdate.apply(edited, isStart: true, to: &lists))

        lists[0].cards = [original]
        lists[0].isArchived = true

        XCTAssertFalse(TodayFocusDateUpdate.apply(edited, isStart: true, to: &lists))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayFocusRefreshesLiveWorkspaceEdits
    /// @brief      Refresh native Focus rows without navigation or a minute ticking over
    /// @details    Keeps the same Today screen identity while changing titles, completion, dates,
    ///             bookmarks, and membership through its shared bindings. Inspects the native Focus
    ///             collection, isolating its rendered rows from unrelated slogan and subtitle
    ///             animations
    ///
    /// @return     (Void) records stale row or membership regressions
    ///
    /// @throws     Propagates missing simulator scene, collection, and image errors
    ///
    @MainActor
    func testTodayFocusRefreshesLiveWorkspaceEdits() async throws
    {
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous            = scene.windows.first(where: \.isKeyWindow)     /* Prior key window       */
        let window              = UIWindow(windowScene: scene)                  /* Synthetic scene window */
        let originalPreferences =                                               /* Original preferences   */
            UserDefaults.standard.data(forKey: PlanPreferencesStore.key)

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
            UserDefaults.standard.set(originalPreferences, forKey: PlanPreferencesStore.key)
        }

        PlanPreferencesStore.save(LocalProfilePreferences(
            todayFocusItemCount: 0, todayFocusHidesCompleted: false))

        let title =                                                                                     /* User-facing title     */
            Calendar.current.weekdaySymbols[Calendar.current.component(.weekday, from: .now) - 1]
        var lists = [KanbanList(id: 7654, title: title, cards: [                                        /* Ordered List records  */
                    KanbanCard(id: 765401, word: "Original focus title", listTitle: title, checklists: [])
                ])]
        var bookmarks: Set<Int> = []                                                                    /* Saved Card selections */

        ///
        /// @fcn        PlenactBoardDocumentTests.testTodayFocusRefreshesLiveWorkspaceEdits.makeToday
        /// @brief      Recreate the parent value while retaining the Today screen identity
        /// @details    Uses the same live workspace bindings on every parent update
        ///
        /// @return     (TodayHomeView) the configured Today screen
        ///
        func makeToday() -> TodayHomeView
        {
            TodayHomeView(
                lists: Binding(get:
                    {
                        lists
                    }, set:
                    {
                        lists = $0
                    }),
                archivedLists: .constant([]),
                savedCardIDs: Binding(get:
                    {
                        bookmarks
                    }, set:
                    {
                        bookmarks = $0
                    }),
                profile: nil, onSaveProfile:
                {
                _ in
                }, onRemoveProfile:
                {
                },
                onAddCard:
                {
                _, _, _, _, _, _ in
                }, onAddCapture:
                {
                _ in
                    false
                },
                onToggleCardCompletion:
                {
                _, _ in
                }, onOpenBoardList:
                {
                _ in
                },
                onOpenBoardCard:
                {
                _, _ in
                }, onArchiveCard:
                {
                _ in false
                },
                onDeleteCard:
                {
                _ in
                    false
                }, onArchiveList:
                {
                _ in false
                },
                onDeleteList:
                {
                _ in
                    false
                }, quickCreateRequest: 0
            )
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testTodayFocusRefreshesLiveWorkspaceEdits.collection(in:)
        /// @brief      Locate the native collection backing Focus rows
        /// @details    Searches the visible Today page, excluding the retained offscreen Pre/Post
        ///             Forms
        ///
        /// @param[in]  view  Root or descendant UIKit view
        ///
        /// @return     (UICollectionView?) first native collection, if rendered
        ///
        func collection(in view: UIView) -> UICollectionView?
        {
            guard !view.isHidden, view.alpha > 0.01 else { return nil }
            if let collection = view as? UICollectionView, let window = collection.window,
               collection.convert(collection.bounds, to: window)
                .intersection(window.bounds).width > 1
            {
                return collection
            }

            return view.subviews.lazy.compactMap
            {
                collection(in: $0)
            } .first
        }


        let welcomeCue = TodayWelcomeCue()                                              /* Welcome cue            */
        let host       =                                                                /* Synthetic SwiftUI host */
            UIHostingController(rootView: makeToday().environmentObject(welcomeCue))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host

        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        for _ in 0 ..< 20
        {
            if collection(in: host.view) != nil
            {
                break
            }
            try await Task.sleep(for: .milliseconds(50))
            host.view.layoutIfNeeded()
        }

        ///
        /// @fcn        PlenactBoardDocumentTests.testTodayFocusRefreshesLiveWorkspaceEdits.rowsImage
        /// @brief      Capture only the current native Focus rows
        /// @details    Excludes the surrounding Today content and its timed visual effects
        ///
        /// @return     (Data) PNG data suitable for comparing before and after an edit
        ///
        /// @throws     Propagates absent collection and image encoding errors
        ///
        func rowsImage() throws -> Data
        {
            let rows  = try XCTUnwrap(collection(in: host.view))        /* Rows used by this layout     */
            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: rows.bounds).image
            {
            _ in
                rows.drawHierarchy(in: rows.bounds, afterScreenUpdates: true)
            }

            return try XCTUnwrap(image.pngData())
        }


        let original = try rowsImage()          /* Baseline before changes */

        lists[0].cards[0].word = "A visibly updated title"
        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))

        let renamed = try rowsImage()           /* Item after renaming */

        XCTAssertNotEqual(renamed, original, "Saved title edits must redraw Focus immediately")

        lists[0].cards[0].isTitleChecked = true
        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertNotEqual(try rowsImage(), renamed, "Completion edits must redraw the existing row")

        let completed = try rowsImage()         /* Completion state */

        lists[0].cards[0].startDate = .now.addingTimeInterval(3600)
        lists[0].cards[0].startDateKind = .dateAndTime
        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertNotEqual(try rowsImage(), completed,
            "Saved schedule edits must update Focus metadata"
        )

        lists[0].cards.append(KanbanCard(
            id: 765402, word: "Newly added focus card", listTitle: title, checklists: []))

        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(try XCTUnwrap(collection(in: host.view)).numberOfItems(inSection: 0), 2)

        lists[0].cards.removeFirst()

        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(try XCTUnwrap(collection(in: host.view)).numberOfItems(inSection: 0), 1)

        bookmarks = [765402]

        PlanPreferencesStore.save(LocalProfilePreferences(
            todayFocusItemCount: 0, todayFocusHidesCompleted: false, todayFocusIncludesBookmarked: true))

        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(try XCTUnwrap(collection(in: host.view)).numberOfItems(inSection: 0), 1)

        bookmarks.remove(765402)

        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertNil(collection(in: host.view),
            "Removing the last matching bookmark must clear Focus rows"
        )

        bookmarks.insert(765402)

        host.rootView = makeToday().environmentObject(welcomeCue)

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(try XCTUnwrap(collection(in: host.view)).numberOfItems(inSection: 0), 1,
            "Restoring a bookmark must immediately restore its matching Focus row")
    }





    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusMetadataMatchesSelectionAndExplainsItsSources
    /// @brief      Keep schedules and whole-day progress out of purely personal Focus selections
    /// @details    Covers all filter combinations and verifies that the context names selected
    ///             sources without describing a filtered collection as the entire day
    ///
    /// @return     (Void) records metadata-policy or context regressions
    ///
    func testFocusMetadataMatchesSelectionAndExplainsItsSources()
    {
        for important in [false, true]
        {
            for bookmarked in [false, true]
            {
                for upNext in [false, true]
                {
                    XCTAssertEqual(TodayFocusPresentation.showsSchedule(important: important,
                        bookmarked: bookmarked, upNext: upNext), upNext || (!important && !bookmarked))

                    let context =                                                                       /* Operation context */
                        TodayFocusPresentation.context(important: important, bookmarked: bookmarked,
                            upNext: upNext, chronological: false)

                    XCTAssertTrue(context.contains("today’s list"))
                    XCTAssertEqual(context.contains("Important"), important)
                    XCTAssertEqual(context.contains("Bookmarked"), bookmarked)
                    XCTAssertEqual(context.contains("Up Next"), upNext)
                }
            }
        }
        XCTAssertTrue(TodayFocusPresentation.context(important: false, bookmarked: false,
            upNext: false, chronological: true).contains("time order"))
    }




    ///
    /// @fcn        PlenactBoardDocumentTests.testStudioNativeEditorRendersReadableMaterialControls
    /// @brief      Host the native editor to verify live artwork and native controls mount together
    /// @details    Uses a synthetic canvas and captures a review image without importing, saving,
    ///             or changing the user's appearance preferences
    ///
    /// @return     (Void) records presentation failures
    ///
    /// @throws     Fixture setup and image export failures propagate to XCTest
    ///
    @MainActor
    func testStudioNativeEditorRendersReadableMaterialControls() async throws
    {
        let scene    =                                                  /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                     /* Synthetic scene window */
        let host     = UIHostingController(rootView: NavigationStack    /* Synthetic SwiftUI host */
        {
            StudioSurfaceEditor(surface: .constant(StudioSurface(material: .canvas, readability: 0.4)))
        })

        window.rootViewController = host

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        XCTAssertGreaterThan(host.view.bounds.width, 0)

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-studio-native-preview.png"
            )

        try XCTUnwrap(image.pngData()).write(to: url)
        print("Studio review image: " + url.path)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStudioMaterialsRoundTripWithoutChangingLegacyAppearance
    /// @brief      Preserve existing appearance defaults and explicit new material metadata
    /// @details    Exercises every material kind, explicit plain overrides, Card relocation, and
    ///             saved-look reuse
    ///
    /// @return     (Void) records persistence or compatibility failures
    ///
    /// @throws     Fixture encoding and decoding failures propagate to XCTest
    ///
    func testStudioMaterialsRoundTripWithoutChangingLegacyAppearance() throws
    {
        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.studioSurface)
        XCTAssertTrue(legacy.isEmpty)
        for material in StudioMaterial.allCases
        {
            let surface =                                                                       /* Artwork surface definition  */
                StudioSurface(material: material, color: "ABCDEF", strength: 0.42,
                    readability: 0.7, verticalPosition: 0.2, zoom: 1.4, showsInPreviews: false)
            var appearance = ItemAppearance()                                                   /* Resolved appearance choices */

            appearance.studioSurface = surface

            XCTAssertFalse(appearance.isEmpty)

            var card =                                                                  /* Synthetic card fixture */
                KanbanCard(id: 7, word: "My note", listTitle: "Ideas", checklists: [])

            card.appearance = appearance

            let restored =                                                                      /* Recovered state under review */
                try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

            XCTAssertEqual(restored.appearance?.studioSurface, surface)
            XCTAssertEqual(restored.replacingLocation(id: 22, listTitle: "Other").appearance?.studioSurface, surface)

            let look =          /* Look comparison fixture */
                StudioArtwork(name: "Favorite", surface: surface, header: .teal, italicSubtitle: true)

            XCTAssertEqual(try JSONDecoder().decode(StudioArtwork.self, from: JSONEncoder().encode(look)), look)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStudioCreationDefaultsRespectExplicitArtAndNotes
    /// @brief      Store new-item variety once while honoring existing per-item artwork and headers
    /// @details    Uses an injected single-color palette for deterministic results and checks
    ///             divider exclusion
    ///
    /// @return     (Void) records creation-default or explicit-choice regressions
    ///
    func testStudioCreationDefaultsRespectExplicitArtAndNotes()
    {
        var settings = StudioSettings()         /* Workspace settings snapshot */

        settings.defaultCardSurface = StudioSurface(material: .gradient)
        settings.defaultNoteSurface = StudioSurface(material: .linen)
        settings.variesNewSurfaces = true
        settings.variesNewHeaders = true
        settings.palette = ["AABBCC"]

        for presentation in [ItemPresentation.card, .note]
        {
            var card =          /* Synthetic card fixture */
                KanbanCard(id: 1, word: "New", listTitle: "Inbox", checklists: [], presentation: presentation)

            StudioSettings.apply(to: &card, settings: settings)
            XCTAssertEqual(card.appearance?.studioSurface?.color, "AABBCC")
            XCTAssertEqual(card.appearance?.studioSurface?.material, presentation == .note ? .linen : .gradient)
            XCTAssertNotNil(card.appearance?.background)

            var explicit = ItemAppearance()     /* Explicit comparison fixture */

            explicit.studioSurface = StudioSurface(material: .paper, color: "123456")
            explicit.background = .rose
            card.appearance = explicit

            StudioSettings.apply(to: &card, settings: settings)
            XCTAssertEqual(card.appearance, explicit)
        }

        var divider =                                                           /* Structural section divider */
            KanbanCard(id: 9, word: "---", listTitle: "Inbox", isDivider: true)

        StudioSettings.apply(to: &divider, settings: settings)
        XCTAssertNil(divider.appearance)

        var unchanged =                                                                 /* Unchanged Card example */
            KanbanCard(id: 3, word: "Existing", listTitle: "Inbox", checklists: [])

        StudioSettings.apply(to: &unchanged, settings: StudioSettings())
        XCTAssertNil(unchanged.appearance)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNoteBackgroundPortfolioRotatesAndRetainsPortablePhotos
    /// @brief      Verify every bundled background and a complete persistent Note rotation
    /// @details    Exercises the regression scenario with synthetic fixtures and assertions
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testNoteBackgroundPortfolioRotatesAndRetainsPortablePhotos() throws
    {
        let suite    = "Plenact.NoteBackground.Tests." + UUID().uuidString      /* Isolated rotation  */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Device preferences */
        let root     = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer
        {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }

        var names = Set<String>()       /* One unique photo for each portfolio entry */

        for index in CardBackgroundPortfolio.titles.indices
        {
            let surface = try CardBackgroundPortfolio.nextSurface(defaults: defaults, directory: root)
            let name    = try XCTUnwrap(surface.photoFileName)                          /* Portable local reference */
            let bytes   = try Data(contentsOf: root.appendingPathComponent(name))

            XCTAssertEqual(name, CardBackgroundPortfolio.assetName(at: index) + ".jpg")
            XCTAssertEqual(surface.material, .photo)
            XCTAssertNotNil(UIImage(data: bytes))
            XCTAssertTrue(names.insert(name).inserted)
            XCTAssertEqual(try JSONDecoder().decode(StudioSurface.self, from: JSONEncoder().encode(surface)), surface)
        }

        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))                                    /* Reopened local rotation */
        let wrapped  = try CardBackgroundPortfolio.nextSurface(defaults: reopened, directory: root)

        XCTAssertEqual(wrapped.photoFileName, CardBackgroundPortfolio.assetName(at: 0) + ".jpg")
        XCTAssertEqual(names.count, 15)
        XCTAssertThrowsError(try CardBackgroundPortfolio.surface(at: -1, directory: root))

        let position = reopened.integer(forKey: CardBackgroundPortfolio.rotationKey)    /* Retained cursor */

        XCTAssertThrowsError(try CardBackgroundPortfolio.nextSurface(
            defaults: reopened, directory: root.appendingPathComponent("Missing")))
        XCTAssertEqual(reopened.integer(forKey: CardBackgroundPortfolio.rotationKey), position)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNewNotesUsePortfolioWithoutOverridingAppearance
    /// @brief      Apply Note photos only during creation while respecting explicit and configured
    ///             art
    /// @details    Exercises the regression scenario with synthetic fixtures and assertions
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testNewNotesUsePortfolioWithoutOverridingAppearance() throws
    {
        let suite    = "Plenact.NoteCreation.Tests." + UUID().uuidString        /* Isolated rotation   */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Local test settings */

        defer { defaults.removePersistentDomain(forName: suite) }

        var note = KanbanCard(id: 1, word: "Synthetic Note", listTitle: "Inbox", checklists: [], presentation: .note)

        StudioSettings.apply(to: &note, settings: StudioSettings(), defaults: defaults)

        let chosen = try XCTUnwrap(note.appearance?.studioSurface)      /* Saved creation choice */

        XCTAssertEqual(chosen.material, .photo)
        XCTAssertEqual(chosen.photoFileName, CardBackgroundPortfolio.assetName(at: 0) + ".jpg")
        StudioSettings.apply(to: &note, settings: StudioSettings(), defaults: defaults)
        XCTAssertEqual(note.appearance?.studioSurface, chosen)
        XCTAssertEqual(defaults.integer(forKey: CardBackgroundPortfolio.rotationKey), 1)

        var settings = StudioSettings()         /* Explicit creation preference */

        settings.defaultNoteSurface = StudioSurface(material: .plain)
        note.appearance = nil
        StudioSettings.apply(to: &note, settings: settings, defaults: defaults)
        XCTAssertEqual(note.appearance?.studioSurface?.material, .plain)
        XCTAssertEqual(defaults.integer(forKey: CardBackgroundPortfolio.rotationKey), 1)

        var card = KanbanCard(id: 2, word: "Synthetic Card", listTitle: "Inbox", checklists: [])

        StudioSettings.apply(to: &card, settings: StudioSettings(), defaults: defaults)
        XCTAssertNil(card.appearance)
        XCTAssertEqual(defaults.integer(forKey: CardBackgroundPortfolio.rotationKey), 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStudioWorkspaceSettingsUseAnIsolatedPreferencesDomain
    /// @brief      Persist independent view wallpapers without changing unconfigured destinations
    /// @details    Confirms defaults do not write preferences and settings retain explicit preview
    ///             visibility
    ///
    /// @return     (Void) records workspace setting persistence failures
    ///
    /// @throws     Fixture encoding and preferences setup failures propagate to XCTest
    ///
    func testStudioWorkspaceSettingsUseAnIsolatedPreferencesDomain() throws
    {
        let suite    = "Plenact.Studio.Tests." + UUID().uuidString      /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(StudioSettings.load(from: defaults), StudioSettings())
        XCTAssertNil(defaults.data(forKey: StudioSettings.key))

        var settings = StudioSettings()         /* Workspace settings snapshot */

        settings.views[StudioDestination.today.rawValue] = StudioSurface(material: .canvas)
        settings.defaultNoteSurface = StudioSurface(material: .dots, showsInPreviews: false)

        defaults.set(try JSONEncoder().encode(settings), forKey: StudioSettings.key)
        XCTAssertEqual(StudioSettings.load(from: defaults), settings)
        XCTAssertNil(StudioSettings.load(from: defaults).views[StudioDestination.activity.rawValue])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStudioImportOwnsImagesOutsideAttachmentStorage
    /// @brief      Keep reusable personal artwork independent of attachment cleanup
    /// @details    Imports a synthetic image, validates safe lookup, and removes only the test's
    ///             generated file
    ///
    /// @return     (Void) records image import, ownership, or lookup failures
    ///
    /// @throws     Image preparation and filesystem errors propagate to XCTest
    ///
    @MainActor
    func testStudioImportOwnsImagesOutsideAttachmentStorage() throws
    {
        let image =                                                             /* Image used by this operation */
            UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).image
        {
            context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        }
        let name =                                                              /* Display or lookup name */
            try StudioArtworkStore.importImage(XCTUnwrap(image.pngData()))
        let url  =                                                              /* Resolved file location */
            try StudioArtworkStore.directory().appendingPathComponent(name)

        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNotNil(StudioArtworkStore.image(name))
        XCTAssertNil(StudioArtworkStore.image("../" + name))
        XCTAssertNil(StudioArtworkStore.image("/tmp/" + name))
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "PlenactStudioArtwork")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStudioUnsplashRejectsCredentialRequestsToOtherHosts
    /// @brief      Prevent saved metadata from sending provider credentials to arbitrary hosts
    /// @details    Uses invalid hosts and insecure URLs, all rejected before any network request
    ///
    /// @return     (Void) records missing credential-boundary enforcement
    ///
    func testStudioUnsplashRejectsCredentialRequestsToOtherHosts() async
    {
        for text in ["https://example.com/download", "http://api.unsplash.com/photos/test/download"]
        {
            do
            {
                _ = try await StudioUnsplash.request(URL(string: text)!)

                XCTFail("Unapproved credential destination was accepted")
            }
            catch { XCTAssertNotNil(error) }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSubtitleItalicsInheritAndPreserveExplicitRegularOverrides
    /// @brief      Resolve Board, List, and Card subtitle styles without losing explicit false
    /// @details    Covers legacy defaults, the complete override chain, optional-field encoding,
    ///             and clearing List overrides when applying Board defaults
    ///
    /// @return     (Void) records inheritance, compatibility, or persistence failures
    ///
    /// @throws     Propagates JSON fixture decoding and encoding failures to XCTest
    ///
    func testSubtitleItalicsInheritAndPreserveExplicitRegularOverrides() throws
    {
        var board =                                                                     /* Board state under review */
            try JSONDecoder().decode(BoardAppearance.self, from: Data("{}".utf8))
        var list  =                                                                     /* Synthetic list fixture   */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))
        var card  = ItemAppearance()                                                    /* Synthetic card fixture   */

        XCTAssertNil(board.subtitleItalic)
        XCTAssertNil(list.subtitleItalic)
        XCTAssertFalse(board.resolvedSubtitleItalic(card: card, list: list))

        board.subtitleItalic = true

        XCTAssertTrue(board.resolvedSubtitleItalic(card: card, list: list))

        list.subtitleItalic = false

        XCTAssertFalse(board.resolvedSubtitleItalic(card: card, list: list))
        XCTAssertFalse(list.isEmpty, "Explicit regular type must survive appearance normalization")

        card.subtitleItalic = true

        XCTAssertTrue(board.resolvedSubtitleItalic(card: card, list: list))

        list.subtitleItalic = true
        card.subtitleItalic = false

        XCTAssertFalse(board.resolvedSubtitleItalic(card: card, list: list))

        let savedCard =                                                                         /* Saved card */
            try JSONDecoder().decode(ItemAppearance.self, from: JSONEncoder().encode(card))

        XCTAssertEqual(savedCard.subtitleItalic, false)

        let savedBoard =                                                                        /* Saved board */
            try JSONDecoder().decode(BoardAppearance.self, from: JSONEncoder().encode(board))

        XCTAssertEqual(savedBoard.subtitleItalic, true)

        card.subtitleItalic = nil

        XCTAssertTrue(board.resolvedSubtitleItalic(card: card, list: list))

        var owner = KanbanList(id: 12, title: "Work", cards: [])        /* Owning collection or Week */

        owner.appearance = list

        XCTAssertNil(BoardAppearance.inheritingLists([owner]).first?.appearance?.subtitleItalic)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSubtitleOverridesSurviveCardAndListPersistence
    /// @brief      Retain italic and regular choices through canonical Card and List saves
    /// @details    Exercises explicit regular Card overrides, italic List defaults, relocation, and
    ///             archive restoration without changing subtitle content
    ///
    /// @return     (Void) records content or appearance retention failures
    ///
    /// @throws     Propagates JSON fixture encoding and decoding failures to XCTest
    ///
    func testSubtitleOverridesSurviveCardAndListPersistence() throws
    {
        var card       =                        /* Synthetic card fixture      */
            KanbanCard(id: 1, word: "Task", listTitle: "Work", subtitleOverride: "A softer subtitle")
        var appearance = ItemAppearance()       /* Resolved appearance choices */

        appearance.subtitleItalic = false
        card.appearance = appearance
        appearance.subtitleItalic = true

        var list = KanbanList(id: 1, title: "Work", cards: [card])      /* Synthetic list fixture */

        list.appearance = appearance

        let saved =                                                                     /* Saved state under review */
            try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

        XCTAssertEqual(saved.cards.first?.appearance?.subtitleItalic, false)
        XCTAssertEqual(saved.appearance?.subtitleItalic, true)
        XCTAssertEqual(saved.cards.first?.subtitleOverride, "A softer subtitle")
        XCTAssertEqual(card.replacingLocation(id: 9, listTitle: "Other").appearance?.subtitleItalic, false)
        list.archiveCard(id: 1)
        list.restoreArchivedCard(id: 1)
        XCTAssertEqual(list.cards.first?.appearance?.subtitleItalic, false)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardHistoryCoalescesTypingWithoutCombiningSeparateActions
    /// @brief      Keep autosaved writing readable while preserving initial and final values
    /// @details    Uses deterministic timestamps to distinguish a typing burst, a later title edit,
    ///             and a separate completion action
    ///
    /// @return     (Void) records grouping or retained-value failures
    ///
    /// @throws     Propagates fixture unwrap and JSON decoding failures to XCTest
    ///
    func testCardHistoryCoalescesTypingWithoutCombiningSeparateActions() throws
    {
        let original =                                                          /* Baseline before changes */
            KanbanCard(id: 1, word: "A", listTitle: "Work", checklists: [])
        var next     = original                                                 /* Candidate next state    */

        next.word = "AB"

        let first =                                                                     /* First comparison value */
            next.recordingEdits(from: original, at: Date(timeIntervalSince1970: 100))

        next.word = "ABC"

        let burst =                                                                     /* Burst comparison fixture */
            next.recordingEdits(from: first, at: Date(timeIntervalSince1970: 101))

        XCTAssertEqual(burst.editHistory?.count, 1)
        XCTAssertEqual(burst.editHistory?.first?.id, first.editHistory?.first?.id)

        let change =                                                    /* Change comparison fixture */
            try XCTUnwrap(burst.editHistory?.first?.changes.first)

        XCTAssertEqual(try JSONDecoder().decode(String.self, from: XCTUnwrap(change.previousValue)),
            "A"
        )
        XCTAssertEqual(try JSONDecoder().decode(String.self, from: XCTUnwrap(change.newValue)),
            "ABC"
        )

        next.word = "Later"

        let later =                                                                     /* Later comparison fixture */
            next.recordingEdits(from: burst, at: Date(timeIntervalSince1970: 110))

        XCTAssertEqual(later.editHistory?.count, 2)

        next.isTitleChecked = true

        let completed =                                                                 /* Completion state */
            next.recordingEdits(from: later, at: Date(timeIntervalSince1970: 111))

        XCTAssertEqual(completed.editHistory?.count, 3)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardHistoryRecordsGroupedEditsAndRetainsReversibleValues
    /// @brief      Persist a grouped save and accumulate subsequent preview and completion edits
    /// @details    Exercises the List owner boundary, no-op saves, stale reconstructed snapshots,
    ///             precise before/after values, and JSON round trips with synthetic content
    ///
    /// @return     (Void) records history grouping, retention, or persistence failures
    ///
    /// @throws     Propagates fixture encoding and unwrapping failures to XCTest
    ///
    func testCardHistoryRecordsGroupedEditsAndRetainsReversibleValues() throws
    {
        let original =                                                                  /* Baseline before changes */
            KanbanCard(id: 12, word: "Before", listTitle: "Work", checklists: [])
        var list     =                                                                  /* Synthetic list fixture  */
            KanbanList(id: 7, title: "Work", cards: [original])

        XCTAssertNil(list.cards[0].editHistory, "Insertion must not invent earlier history")

        var edited = original           /* Snapshot after requested edits */

        edited.word = "After"
        edited.dueDate = Date(timeIntervalSince1970: 123456)
        edited.dueDateKind = .dateAndTime
        list.cards[0] = edited

        let first = try XCTUnwrap(list.cards[0].editHistory?.first)     /* First comparison value */

        XCTAssertEqual(list.cards[0].editHistory?.count, 1)
        XCTAssertEqual(Set(first.changes.map(\.field)), ["word", "dueDate", "dueDateKind"])

        let title =                                                     /* User-facing title */
            try XCTUnwrap(first.changes.first { $0.field == "word" })

        XCTAssertEqual(try JSONDecoder().decode(String.self, from: XCTUnwrap(title.previousValue)),
            "Before"
        )
        XCTAssertEqual(try JSONDecoder().decode(String.self, from: XCTUnwrap(title.newValue)),
            "After"
        )
        XCTAssertNil(first.changes.first { $0.field == "dueDate" }?.previousValue)
        XCTAssertFalse(first.changes.contains { $0.field == "editHistory" })

        list.cards[0] = edited

        XCTAssertEqual(list.cards[0].editHistory, [first],
            "No-op and reconstructed saves retain history"
        )

        list.cards[0].isTitleChecked = true

        XCTAssertEqual(list.cards[0].editHistory?.count, 2)
        XCTAssertEqual(list.cards[0].editHistory?.last?.changes.map(\.field), ["isTitleChecked"])

        let roundTrip =                                                                 /* Round trip */
            try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

        XCTAssertEqual(roundTrip, list)
        XCTAssertEqual(roundTrip.cards[0].editHistory?.count, 2, "Loading must not append edits")
        XCTAssertEqual(list.cards[0].replacingLocation(id: 99, listTitle: "Elsewhere").editHistory,
            list.cards[0].editHistory)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardHistoryPreservesPreparedEventsAndLegacyLocks
    /// @brief      Avoid duplicate detail-save entries and maintain locked Card update protection
    /// @details    Reconciles a pre-recorded detail edit with the canonical owner, excludes reorder
    ///             and list-context changes, and decodes legacy Cards without a history key
    ///
    /// @return     (Void) records duplicate, compatibility, or protection failures
    ///
    /// @throws     Propagates synthetic fixture encoding and unwrap failures to XCTest
    ///
    func testCardHistoryPreservesPreparedEventsAndLegacyLocks() throws
    {
        let original =                                                                  /* Baseline before changes */
            KanbanCard(id: 3, word: "Legacy", listTitle: "Work", checklists: [])
        let data     = try JSONEncoder().encode(original)                               /* Encoded record bytes    */
        let object   =                                                                  /* Decoded JSON object     */
            try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertNil(object["editHistory"])
        XCTAssertNil(try JSONDecoder().decode(KanbanCard.self, from: data).editHistory)

        var edited = original           /* Snapshot after requested edits */

        edited.word = "Renamed"

        let prepared =                                                                  /* Prepared operation input */
            edited.recordingEdits(from: original, at: Date(timeIntervalSince1970: 100))
        var list     =                                                                  /* Synthetic list fixture   */
            KanbanList(id: 8, title: "Work", cards: [original])

        list.cards[0] = prepared

        XCTAssertEqual(list.cards[0].editHistory, prepared.editHistory)
        list.cards.reverse()
        XCTAssertEqual(list.cards[0].editHistory?.count, 1)

        let relocated =                                                 /* Content after changing owner */
            prepared.replacingLocation(id: 3, listTitle: "Other")

        list.cards[0] = relocated

        XCTAssertEqual(list.cards[0].editHistory, prepared.editHistory)

        list.cards[0].isEditingLocked = true

        let locked = list.cards[0]      /* Read-only operation state */
        var unlock = locked             /* Unlock comparison fixture */

        unlock.editHistory = nil
        unlock.isEditingLocked = false

        XCTAssertTrue(locked.acceptsContentUpdate(unlock),
            "History metadata must not block an unchanged unlock"
        )

        unlock.word = "Unexpected stale edit"

        XCTAssertFalse(locked.acceptsContentUpdate(unlock))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityBrowserScrollsWithinVisibleBounds
    /// @brief      Keep long Saved results inside the Activity browser viewport
    /// @details    Hosts eighty synthetic bookmarks with isolated preferences, scrolls to the last
    ///             row, and verifies the viewport and independent header retain their positions
    ///
    /// @return     (Void) records failures for unbounded content or coupled scrolling
    ///
    /// @throws     Propagates missing window, preferences, or browser fixture failures to XCTest
    ///
    @MainActor
    func testActivityBrowserScrollsWithinVisibleBounds() async throws
    {
        let suite    =                                          /* Isolated preference domain  */
            "Plenact.ActivityLayoutTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defaults.set(Data("[]".utf8), forKey: ActivityRecentStore.key)
        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let cards = (0 ..< 80).map      /* Card records under consideration */
        {
            KanbanCard(id: $0, word: "Saved fixture \($0)", listTitle: "Fixture", checklists: [])
        }
        let list  = KanbanList(id: 987, title: "Fixture", cards: cards)         /* Synthetic list fixture */
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
        {
            $0 as? UIWindowScene
        }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                     /* Synthetic scene window */
        let host     = UIHostingController(rootView: SavedCardsView(    /* Synthetic SwiftUI host */
            planningDocument: nil,
            revisitDestination: .constant(.bookmarked),
            lists: [list],
            savedCardIDs: Set(cards.map(\.id)),
            collections: .constant([]),
            onOpenBoardCard: { _, _ in },
            onOpenPersonalCard: { _ in },
            onRestoreBoard: { _ in },
            onDeleteBoard: { _ in false },
            onArchiveCard: { _ in false },
            onDeleteCard: { _ in false }, onRestoreCard: { _ in false }
        ).defaultAppStorage(defaults))

        window.rootViewController = host

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }

        try await Task.sleep(for: .milliseconds(300))
        host.view.layoutIfNeeded()


        ///
        /// @fcn        PlenactBoardDocumentTests.testActivityBrowserScrollsWithinVisibleBounds.scrollViews(in:)
        /// @brief      Collect UIKit scrolling viewports beneath the hosted Activity view
        /// @details    Descends all child views without depending on private SwiftUI class names
        ///
        /// @param[in]  view  (UIView) subtree to inspect
        ///
        /// @return     ([UIScrollView]) scrolling views in traversal order
        ///
        func scrollViews(in view: UIView) -> [UIScrollView]
        {
            let own = (view as? UIScrollView).map { [$0] } ?? []        /* Mapped own values */

            return own + view.subviews.flatMap { scrollViews(in: $0) }
        }

        let scrolls = scrollViews(in: host.view)        /* Mounted native scroll views */
        let browser = try XCTUnwrap(scrolls.max         /* Browser comparison fixture  */
        {
            $0.contentSize.height - $0.bounds.height < $1.contentSize.height - $1.bounds.height
        })
        let frame = browser.convert(browser.bounds, to: host.view)      /* Layout frame */

        // Each result must be a native row to support its own trailing swipe action.
        let nativeList = try XCTUnwrap(browser as? UICollectionView)
        let rowCount = (0..<nativeList.numberOfSections).reduce(0) {
            $0 + nativeList.numberOfItems(inSection: $1)
        }
        XCTAssertGreaterThanOrEqual(rowCount, cards.count)
        XCTAssertGreaterThan(browser.bounds.height, 100)
        XCTAssertGreaterThan(browser.contentSize.height, browser.bounds.height + 500)
        XCTAssertGreaterThanOrEqual(frame.minY, 0)
        XCTAssertLessThanOrEqual(frame.maxY, host.view.bounds.maxY + 1)

        let otherOffsets =                                              /* Other offsets */
            scrolls.filter { $0 !== browser }.map(\.contentOffset)

        browser.setContentOffset(CGPoint(x: 0, y: browser.contentSize.height - browser.bounds.height), animated: false)
        host.view.layoutIfNeeded()
        let scrolledFrame = browser.convert(browser.bounds, to: host.view)
        XCTAssertEqual(scrolledFrame.minX, frame.minX, accuracy: 0.01)
        XCTAssertEqual(scrolledFrame.minY, frame.minY, accuracy: 0.01)
        XCTAssertEqual(scrolledFrame.width, frame.width, accuracy: 0.01)
        XCTAssertEqual(scrolledFrame.height, frame.height, accuracy: 0.01)
        XCTAssertEqual(scrolls.filter { $0 !== browser }.map(\.contentOffset), otherOffsets)
        XCTAssertGreaterThan(browser.contentOffset.y, 500)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNativeCardDragSourceUsesLocalTokenAndEndsCancellationOnce
    /// @brief      Verify built-app type registration, local token payload, and one-time cleanup
    /// @details    Reads the bundled exported type declaration, loads the synthetic token
    ///             representation, and checks active-state transitions plus UIKit recognition of
    ///             the session-end selector
    ///
    /// @return     (Void) records assertion failures for registration, payload, or lifecycle
    ///             regressions
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    @MainActor
    func testNativeCardDragSourceUsesLocalTokenAndEndsCancellationOnce() async throws
    {
        let declarations = try XCTUnwrap(       /* Declarations comparison fixture */
            Bundle.main.object(forInfoDictionaryKey: "UTExportedTypeDeclarations") as? [[String: Any]])         /* Declarations under inspection       */
        let declaration = try XCTUnwrap(        /* Declaration comparison fixture  */
            declarations.first
            {                                                                                           /* Declaration record under inspection */
                ($0 ["UTTypeIdentifier"] as? String) == BoardCardDragSource.contentType.identifier
            })

        XCTAssertEqual(declaration["UTTypeConformsTo"] as? [String], ["public.data"])

        var points: [CGPoint] = []                              /* Sample layout coordinates       */
        var ended             = 0                               /* Completed drag state            */
        let source            = BoardCardDragSource(            /* Source value for this operation */
            token: "synthetic-session",                 /* Source state before the operation */
            onBegan:
            {
                points.append($0)
            },
            onChanged:
            {
                points.append($0)
            },
            onEnded:
            {
                ended += 1
            })
        let coordinator = source.makeCoordinator()              /* Drop coordinator under test     */
        let point       = CGPoint(x: 150, y: 320)               /* Synthetic drop coordinate       */
        let provider    = coordinator.begin(at: point)          /* Native drag-item provider       */

        XCTAssertEqual(points, [point])
        XCTAssertTrue(coordinator.isDragging)
        XCTAssertEqual(provider.suggestedName, "synthetic-session")
        XCTAssertEqual(provider.registeredTypeIdentifiers, [BoardCardDragSource.contentType.identifier])

        let data: Data = try await withCheckedThrowingContinuation      /* Encoded or loaded bytes */
        {
        continuation in         /* Serialized fixture bytes */
            provider.loadDataRepresentation(forTypeIdentifier: BoardCardDragSource.contentType.identifier)
            {
            data, error in
                if let error    /* Captured operation error */
                {
                    continuation.resume(throwing: error)
                }
                else if let data        /* Response bytes supplied by the data-provider callback */
                {
                    continuation.resume(returning: data)
                }
                else
                {
                    continuation.resume(throwing: CocoaError(.fileReadUnknown))
                }
            }
        }


        XCTAssertEqual(
            String(data: data, encoding: .utf8), "synthetic-session",
            "Native drag payload must not contain card content or file references")

        coordinator.finish()
        coordinator.finish()

        XCTAssertFalse(coordinator.isDragging)
        XCTAssertEqual(ended, 1, "Drop/cancellation cleanup must not run twice")
        XCTAssertTrue(
            coordinator.responds(to: NSSelectorFromString(
                "dragInteraction:session:didEndWithOperation:"
            )),
            "UIKit must recognize the real optional session-end callback")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNativeCardDragSourceSurvivesSourceRemovalUntilSessionEnd
    /// @brief      Verify source virtualization does not end a live native session
    /// @details    Dismantles a synthetic active source probe, checks that cancellation is
    ///             deferred, and confirms explicit finish ends the session exactly once
    ///
    /// @return     (Void) records assertion failures for premature or repeated session completion
    ///
    @MainActor
    func testNativeCardDragSourceSurvivesSourceRemovalUntilSessionEnd()
    {
        var ended  = 0                                                  /* Completed drag state            */
        let source = BoardCardDragSource(                               /* Source value for this operation */
            token: "synthetic-session", onBegan:
            {
                _ in
            }, onChanged:
            {
                _ in
            },          /* Source state before the operation */
            onEnded:
            {
                ended += 1
            })
        let coordinator = source.makeCoordinator()                      /* Drop coordinator under test     */
        let container   = UIView()                                      /* Target drop container           */
        let interaction = UIDragInteraction(delegate: coordinator)      /* Captured drag interaction       */

        container.addInteraction(interaction)

        coordinator.container = container
        coordinator.interaction = interaction
        _ = coordinator.begin(at: CGPoint(x: 1, y: 2))

        BoardCardDragSource.dismantleUIView(BoardCardDragSource.Probe(), coordinator: coordinator)

        XCTAssertEqual(ended, 0, "Virtualizing the source row must not end a live drag")
        XCTAssertTrue(coordinator.isDragging)
        XCTAssertTrue(container.interactions.contains
            {
                $0 === interaction
            })

        coordinator.finish()

        XCTAssertEqual(ended, 1)
        XCTAssertFalse(container.interactions.contains
            {
                $0 === interaction
            })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListDragEdgeThresholdsAndInvalidGeometry
    /// @brief      Verify drag-edge activation at exact thresholds
    /// @details    Shared thresholds govern both list reordering and card-drag horizontal scrolling
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    func testListDragEdgeThresholdsAndInvalidGeometry()
    {
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 63, viewportWidth: 400), -1)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 64, viewportWidth: 400), 0)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 336, viewportWidth: 400), 0)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 337, viewportWidth: 400), 1)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 200, viewportWidth: 400), 0)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: .nan, viewportWidth: 400), 0)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 20, viewportWidth: 0), 0)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 20, viewportWidth: .infinity), 0)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 17, viewportWidth: 100), -1)
        XCTAssertEqual(BoardListReordering.edgeDirection(at: 83, viewportWidth: 100), 1)
    }



    ///
    /// @fcn        PlenactBoardDocumentTests.testToolbarBackgroundRetainsHomeIndicatorCoverageWithoutInheritedInsets
    /// @brief      Verify that a transient missing safe-area environment does not uncover the
    ///             footer
    /// @details    Renders the actual toolbar surface over a conspicuous green workspace, with an
    ///             explicit home-indicator allowance and no inherited container inset. Checks
    ///             pixels in the controls' background and the lower reserved strip independently of
    ///             the toolbar buttons
    ///
    /// @return     (Void) records rendered background coverage assertions
    ///
    /// @throws     Image rendering or bitmap fixture errors propagate to XCTest
    ///
    @MainActor
    func testToolbarBackgroundRetainsHomeIndicatorCoverageWithoutInheritedInsets() throws
    {
        for layout in [BottomToolbarLayout.phoneRegular, .phoneCompact, .padRegular, .padCompact]
        {
            for reportedInset: CGFloat in [0, 21, 34]
            {
                let height  = layout.height                             /* Measured layout height  */
                let inset   =                                           /* Viewport content inset  */
                    max(reportedInset, layout.safeAreaAllowance)
                let content = ZStack(alignment: .top)                   /* Content being processed */
                {
                    Color(red: 0, green: 1, blue: 0)
                    Color.clear
                    .frame(height: height)
                    .background
                    {
                        BottomToolbarBackground(topInset: layout.backgroundTopInset, bottomInset: inset)
                    }
                }
                .frame(width: 200, height: height + inset)

                let renderer = ImageRenderer(content: content)          /* Image rendering context */

                renderer.scale = 1

                let image =                                             /* Image used by this operation */
                    try XCTUnwrap(renderer.uiImage?.cgImage)
                let data  = try XCTUnwrap(image.dataProvider?.data)     /* Encoded or loaded bytes      */
                let bytes = try XCTUnwrap(CFDataGetBytePtr(data))       /* Serialized or original bytes */

                XCTAssertEqual(image.bitsPerPixel, 32)
                for y in [Int((layout.backgroundTopInset + height) / 2), Int(height + inset) - 2]
                {
                    let offset    = y * image.bytesPerRow + 100 * 4                             /* Current position offset      */
                    let uncovered =                                                             /* Uncovered comparison fixture */
                        bytes[offset] < 25 && bytes[offset + 1] > 230 && bytes[offset + 2] < 25

                    XCTAssertFalse(uncovered,
                        "Toolbar background is missing at y=\(y), bottom inset=\(inset)"
                    )
                }
                if layout.backgroundTopInset > 0
                {
                    let offset      =                                                           /* Current position offset */
                        Int(layout.backgroundTopInset / 2) * image.bytesPerRow + 100 * 4
                    let clearTopGap =                                                           /* Clear top gap           */
                        bytes[offset] < 25 && bytes[offset + 1] > 230 && bytes[offset + 2] < 25

                    XCTAssertTrue(clearTopGap, "The preset overlap gap must remain transparent")
                }
            }
        }
    }
}


/// @section Purpose
///     Cover saved location alternatives, movement copies, and revision Undo
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testLocationAlternativesPersistMoveAndKeepLegacySingleLocation
    /// @brief      Verify location alternatives survive encoding and movement while legacy single
    ///             locations stay compact
    /// @details    Checks `decoded.location`, `decoded.locationOptions` and `moved.locationOptions`
    ///             against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Template loading or transactional persistence fails
    ///
    func testLocationAlternativesPersistMoveAndKeepLegacySingleLocation() throws
    {
        let choices = ["Cafe, Example Street", "Dunkin Donuts, Sample Ave", "Home, Sample Street"]
        let card = KanbanCard(id: 77, word: "Routine", listTitle: "Monday",
                              location: choices[0], locationOptions: choices)
        let decoded = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(decoded.location, choices[0])
        XCTAssertEqual(decoded.locationOptions, choices)
        let moved = decoded.replacingLocation(id: 78, listTitle: "Tuesday")
        XCTAssertEqual(moved.locationOptions, choices)
        XCTAssertEqual(moved.location, choices[0])
        let single = KanbanCard(id: 1, word: "One", listTitle: "Ideas", location: choices[0])
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(single))
            as? [String: Any])
        XCTAssertNil(raw["locationOptions"], "Single-place records keep their legacy storage shape")
        XCTAssertEqual(CardLocationChoices.values(active: " Cafe ", alternatives: ["Cafe", " cafe ", " "]),
                       ["Cafe"])
    }

    ///
    /// @fcn        PlenactBoardDocumentTests.testLocationAlternativeChangesCanBeUndoneTogether
    /// @brief      Verify that active-location and alternative-choice edits can be undone in one
    ///             revision
    /// @details    Checks `restored.location` and `restored.locationOptions` against the expected
    ///             outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Template loading or transactional persistence fails
    ///
    func testLocationAlternativeChangesCanBeUndoneTogether() throws
    {
        let original = KanbanCard(id: 77, word: "Routine", listTitle: "Monday", location: "Cafe")
        var changed = original
        changed.location = "Home"
        changed.locationOptions = ["Cafe", "Home"]
        changed = changed.recordingEdits(from: original)
        let event = try XCTUnwrap(changed.editHistory?.last)
        XCTAssertEqual(Set(event.undoableChanges.map(\.field)), ["location", "locationOptions"])
        let restored = try event.undo(on: changed)
        XCTAssertEqual(restored.location, original.location)
        XCTAssertEqual(restored.locationOptions, original.locationOptions)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPaperBackgroundsRetainOwnedImagesAndLeavePhotoRotationAlone
    /// @brief      Verify paper backgrounds retain owned images and leave photo rotation alone
    /// @details    Checks `PaperBackgroundPortfolio.titles.count`, `image.size.width` and
    ///             `filenames.insert` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testPaperBackgroundsRetainOwnedImagesAndLeavePhotoRotationAlone() throws
    {
        let suite = "Plenact.PaperBackground.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer
        {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.set(4, forKey: CardBackgroundPortfolio.rotationKey)
        XCTAssertEqual(PaperBackgroundPortfolio.titles.count, 19)
        var filenames = Set<String>()
        for index in PaperBackgroundPortfolio.titles.indices
        {
            let image = try XCTUnwrap(UIImage(named: PaperBackgroundPortfolio.assetName(at: index)))
            XCTAssertEqual(image.size.width / image.size.height, 2.0 / 3.0, accuracy: 0.001)
            let surface = try PaperBackgroundPortfolio.surface(at: index, directory: root)
            let name = try XCTUnwrap(surface.photoFileName)
            XCTAssertTrue(filenames.insert(name).inserted)
            XCTAssertEqual(surface.material, .photo)
            let bytes = try Data(contentsOf: root.appendingPathComponent(name))
            XCTAssertNotNil(UIImage(data: bytes))
            XCTAssertEqual(try PaperBackgroundPortfolio.surface(at: index, directory: root), surface)
            var card = KanbanCard(id: 1, word: "Keep my writing", listTitle: "Ideas", checklists: [],
                                  descriptionOverride: "A useful next step", presentation: index % 2 == 0 ? .note : .card)
            card.appearance = ItemAppearance()
            card.appearance?.studioSurface = surface
            XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)), card)
        }
        XCTAssertThrowsError(try PaperBackgroundPortfolio.surface(at: -1, directory: root))
        XCTAssertThrowsError(try PaperBackgroundPortfolio.surface(at: 19, directory: root))
        XCTAssertEqual(defaults.integer(forKey: CardBackgroundPortfolio.rotationKey), 4)
        let next = try CardBackgroundPortfolio.nextSurface(defaults: defaults, directory: root)
        XCTAssertEqual(next.photoFileName, CardBackgroundPortfolio.assetName(at: 4) + ".jpg")
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testRenderedWallpapersSupportCardAndNoteCreationDefaults
    /// @brief      Verify rendered wallpapers support card and note creation defaults
    /// @details    Checks `RenderedBackgroundPortfolio.titles.count`, `UIImage` and
    ///             `filenames.insert` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testRenderedWallpapersSupportCardAndNoteCreationDefaults() throws
    {
        let suite = "Plenact.RenderedBackground.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer
        {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        XCTAssertEqual(RenderedBackgroundPortfolio.titles.count, 11)
        var filenames = Set<String>()
        for index in RenderedBackgroundPortfolio.titles.indices
        {
            XCTAssertNotNil(UIImage(named: RenderedBackgroundPortfolio.assetName(at: index)))
            let surface = try RenderedBackgroundPortfolio.surface(at: index, directory: root)
            let name = try XCTUnwrap(surface.photoFileName)
            XCTAssertTrue(filenames.insert(name).inserted)
            XCTAssertNotNil(UIImage(data: try Data(contentsOf: root.appendingPathComponent(name))))
            var settings = StudioSettings()
            settings.defaultCardSurface = surface
            settings.defaultNoteSurface = surface
            let reopened = try JSONDecoder().decode(StudioSettings.self, from: JSONEncoder().encode(settings))
            for presentation in [ItemPresentation.card, .note]
            {
                var item = KanbanCard(id: 1, word: "New item", listTitle: "Ideas", checklists: [],
                                      presentation: presentation)
                StudioSettings.apply(to: &item, settings: reopened, defaults: defaults)
                XCTAssertEqual(item.appearance?.studioSurface, surface)
                StudioSettings.apply(to: &item, settings: StudioSettings(), defaults: defaults)
                XCTAssertEqual(item.appearance?.studioSurface, surface)
            }
        }
        XCTAssertNil(defaults.object(forKey: CardBackgroundPortfolio.rotationKey))
        XCTAssertThrowsError(try RenderedBackgroundPortfolio.surface(at: -1, directory: root))
        XCTAssertThrowsError(try RenderedBackgroundPortfolio.surface(at: 11, directory: root))
    }
}


///
/// Card map test location manager
///
/// @section    Purpose
///     Count permission and fix requests without relying on device location
///
private final class CardMapTestLocationManager: CLLocationManager
{
    var status: CLAuthorizationStatus = .authorizedWhenInUse
    var fixRequests = 0
    var permissionRequests = 0

    ///
    /// @fcn        CardMapTestLocationManager.authorizationStatus
    /// @brief      Resolve authorization status for CardMapTestLocationManager
    /// @details    Returns `status`
    ///
    /// @return     (CLAuthorizationStatus) authorization status
    ///
    override var authorizationStatus: CLAuthorizationStatus { status }

    ///
    /// @fcn        CardMapTestLocationManager.requestLocation
    /// @brief      Handle request location for CardMapTestLocationManager
    /// @details    Counts location requests without contacting the device location service
    ///
    /// @return     (Void) No return value
    ///
    override func requestLocation() { fixRequests += 1 }

    ///
    /// @fcn        CardMapTestLocationManager.requestWhenInUseAuthorization
    /// @brief      Handle request when in use authorization for CardMapTestLocationManager
    /// @details    Counts permission requests without displaying a system prompt
    ///
    /// @return     (Void) No return value
    ///
    override func requestWhenInUseAuthorization() { permissionRequests += 1 }

    ///
    /// @fcn        CardMapTestLocationManager.stopUpdatingLocation
    /// @brief      Handle stop updating location for CardMapTestLocationManager
    /// @details    Leaves the simulated location source idle
    ///
    /// @return     (Void) No return value
    ///
    override func stopUpdatingLocation() { }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testMapLocatorRequestsOnlyOnTapAndCancelsLateResults
    /// @brief      Verify map locator requests only on tap and cancels late results
    /// @details    Checks that `locator.isLocating` is true and `locator.isLocating` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testMapLocatorRequestsOnlyOnTapAndCancelsLateResults()
    {
        let manager = CardMapTestLocationManager()
        let locator = CardMapLocationLocator(manager: manager)
        XCTAssertEqual(manager.fixRequests, 0)
        XCTAssertEqual(manager.permissionRequests, 0)
        locator.find()
        XCTAssertEqual(manager.fixRequests, 1)
        XCTAssertTrue(locator.isLocating)
        locator.locationManager(manager, didUpdateLocations: [CLLocation(latitude: 43.99, longitude: -88.54)])
        XCTAssertFalse(locator.isLocating)
        XCTAssertEqual(locator.coordinate?.latitude, 43.99)
        locator.find()
        locator.cancel()
        locator.locationManager(manager, didUpdateLocations: [CLLocation(latitude: 1, longitude: 2)])
        XCTAssertEqual(locator.coordinate?.latitude, 43.99)
    }

    ///
    /// @fcn        PlenactBoardDocumentTests.testMapLocatorHandlesPermissionAndFailureWithoutSelectingAPlace
    /// @brief      Verify map locator handles permission and failure without selecting A place
    /// @details    Checks that `locator.isLocating` is false and `locator.needsSettings` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testMapLocatorHandlesPermissionAndFailureWithoutSelectingAPlace()
    {
        let manager = CardMapTestLocationManager()
        manager.status = .notDetermined
        let locator = CardMapLocationLocator(manager: manager)
        locator.find()
        XCTAssertEqual(manager.permissionRequests, 1)
        XCTAssertEqual(manager.fixRequests, 0)
        manager.status = .denied
        locator.locationManagerDidChangeAuthorization(manager)
        XCTAssertFalse(locator.isLocating)
        XCTAssertTrue(locator.needsSettings)
        XCTAssertNotNil(locator.errorMessage)
        XCTAssertNil(locator.coordinate)
        manager.status = .authorizedWhenInUse
        locator.find()
        locator.locationManager(manager, didFailWithError: CLError(.locationUnknown))
        XCTAssertFalse(locator.isLocating)
        XCTAssertNotNil(locator.errorMessage)
        XCTAssertNil(locator.coordinate)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testLongFocusedListLastCardHasWorkingHoldAndReorder
    /// @brief      Verify long focused list last card has working hold and reorder
    /// @details    Checks `sources.count`, `hit.isDescendant` and `source.canBegin` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testLongFocusedListLastCardHasWorkingHoldAndReorder() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let suite = "Plenact.LongListDrag." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible(); defaults.removePersistentDomain(forName: suite) }
        var records = [KanbanList(id: 4, title: "On the Table", cards: (0..<50).map
            { KanbanCard(id: $0, word: "Synthetic \($0)", listTitle: "On the Table", checklists: []) })]
        let view = TodayListDetailView(lists: Binding(get: { records }, set: { records = $0 }),
            reservedLists: [], labelLibrary: .constant(.starter), savedCardIDs: .constant([]), listID: 4,
            currentUserName: "Test", onClose: {}, onOpenWeek: {}, onPermanentDelete: { _ in false })
            .defaultAppStorage(defaults)
        let host = UIHostingController(rootView: view)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(500))

        ///
        /// @fcn        PlenactBoardDocumentTests.testLongFocusedListLastCardHasWorkingHoldAndReorder.descendants(_:)
        /// @brief      Resolve descendants
        /// @details    Returns `[view] + view.subviews.flatMap(descendants)`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UIView]) descendants
        ///
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }
        let native = try XCTUnwrap(descendants(host.view).compactMap { $0 as? UICollectionView }.first)
        native.layoutIfNeeded()
        let section = try XCTUnwrap((0..<native.numberOfSections).last { native.numberOfItems(inSection: $0) > 0 })
        native.scrollToItem(at: IndexPath(item: native.numberOfItems(inSection: section) - 1, section: section), at: .bottom, animated: false)
        try await Task.sleep(for: .milliseconds(500))
        host.view.layoutIfNeeded()
        let sources = descendants(native).flatMap(\.interactions).compactMap
            { ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator }
            .filter { $0.container?.window != nil }
            .sorted { ($0.container?.convert(.zero, to: window).y ?? 0) < ($1.container?.convert(.zero, to: window).y ?? 0) }
        XCTAssertGreaterThanOrEqual(sources.count, 2)
        let source = try XCTUnwrap(sources.last)
        let last = try XCTUnwrap(source.container)
        let prior = try XCTUnwrap(sources.dropLast().last?.container)
        let start = last.convert(CGPoint(x: last.bounds.midX, y: last.bounds.midY), to: window)
        let end = prior.convert(CGPoint(x: prior.bounds.midX, y: prior.bounds.minY + 1), to: window)
        let hit = try XCTUnwrap(window.hitTest(start, with: nil))
        XCTAssertTrue(hit.isDescendant(of: try XCTUnwrap(source.container)), "List touch missed the drag surface: \(hit)")
        XCTAssertTrue(source.canBegin(at: start, in: window))
        try await nativeDrop(nativePickup(source, in: native, at: start), in: native, at: end)
        XCTAssertEqual(records[0].cards.count, 50)
        XCTAssertEqual(Set(records[0].cards.map(\.id)), Set(0..<50))
        XCTAssertNotEqual(records[0].cards.last?.id, 49, "The final Card must be movable upward")
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testUSLocationLabelsKeepFullMapsQuery
    /// @brief      Verify US location labels keep full maps query
    /// @details    Checks `CardLocation.display` and `query.contains` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUSLocationLabelsKeepFullMapsQuery() throws
    {
        let full = "123 Main St, 123 Main St, Madison, WI 53703, United States"
        XCTAssertEqual(CardLocation.display(full), "123 Main St, Madison, WI 53703")
        XCTAssertEqual(CardLocation.display("Cafe, 123 Main St, Madison, WI, United States"), "Cafe, 123 Main St, Madison, WI")
        XCTAssertEqual(CardLocation.display("123 Main St\r\nMadison, WI\r\nUNITED STATES "), "123 Main St\r\nMadison, WI")
        for label in ["United States", "United States Postal Service, Madison, WI", "Vancouver, BC, Canada",
                      "London, United Kingdom", "United States Embassy, Paris, France", "Home"]
        {
            XCTAssertEqual(CardLocation.display(label), label)
        }
        for provider in PreferredMapsApp.allCases
        {
            let url = try XCTUnwrap(provider.placeURL(for: full))
            let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            XCTAssertTrue(query.contains { $0.value == full })
        }
    }
}
