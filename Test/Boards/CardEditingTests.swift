// -------------------------------------------------------------------------------------------------
// @file       CardEditingTests.swift
// @brief      Card Editing regression tests
// @details    Verifies related workspace behavior with synthetic fixtures and the shared
//             PlenactBoardDocumentTests helpers. Retains original test identities and checked
//             assertions while separating this coverage from unrelated feature tests
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import AVFoundation
import PencilKit
import PhotosUI
import SwiftUI
import UserNotifications
import XCTest


///
/// CardEditing regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testClearRevisionHistoryPersistsWithoutErasingCreationOrLastEdit
    /// @brief      Verify clear revision history persists without erasing creation or last edit
    /// @details    Clearing removes reversible values through the List save boundary and retains
    ///             attribution Clearing removes reversible values through the List save boundary
    ///             and retains attribution
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testClearRevisionHistoryPersistsWithoutErasingCreationOrLastEdit() throws
    {
        let date = Date(timeIntervalSince1970: 1_793_016_000)
        let author = CardHistoryAuthor(id: UUID(), name: "Synthetic author")
        var card = KanbanCard(id: 1, word: "Old title", listTitle: "Synthetic", createdAt: date)

        card.recordCreation(.createdHere, author: author)
        let creation = card.creationHistory
        var list = KanbanList(id: 0, title: "Synthetic", cards: [card])
        var edited = card

        edited.word = "Current title"
        list.cards[0] = edited.recordingEdits(from: card, at: date.addingTimeInterval(10), author: author)

        let latest = try XCTUnwrap(list.cards[0].lastEditHistory)

        list.cards[0] = list.cards[0].clearingRevisionHistory()
        let reopened = try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))
        let cleared = reopened.cards[0]

        XCTAssertEqual(cleared.word, "Current title")
        XCTAssertEqual(cleared.creationHistory, creation)
        XCTAssertEqual(cleared.lastEditHistory?.timestamp, latest.timestamp)
        XCTAssertEqual(cleared.lastEditHistory?.context?.author, author)
        XCTAssertTrue(cleared.revisions.isEmpty)
        XCTAssertTrue(cleared.lastEditHistory?.changes.isEmpty == true)
        XCTAssertThrowsError(try latest.undo(on: cleared, author: author))

        var next = cleared

        next.word = "Next edit"
        list.cards[0] = next.recordingEdits(from: cleared, at: date.addingTimeInterval(20), author: author)
        XCTAssertEqual(list.cards[0].revisions.count, 1)
        XCTAssertEqual(list.cards[0].lastEditHistory?.timestamp, date.addingTimeInterval(20))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardRevisionUndoPreservesLaterChangesAndRequiresConflictConfirmation
    /// @brief      Verify card revision undo preserves later changes and requires conflict
    ///             confirmation
    /// @details    Undo one supported revision without removing later unrelated changes or origin
    ///             Undo one supported revision without removing later unrelated changes or origin
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testCardRevisionUndoPreservesLaterChangesAndRequiresConflictConfirmation() throws
    {
        let date = Date(timeIntervalSince1970: 1_793_016_000)
        let author = CardHistoryAuthor(id: UUID(), name: "Synthetic author")
        var original = KanbanCard(id: 1, word: "Original", listTitle: "Synthetic", checklists: [],
            presentation: .note, createdAt: date)

        original.recordCreation(.template("Synthetic routine"), author: author)
        var edited = original

        edited.word = "Updated"
        edited.descriptionOverride = "New Note body"
        edited.dueDate = date
        edited.dueDateKind = .dateAndTime
        edited = edited.recordingEdits(from: original, at: date.addingTimeInterval(10), author: author)
        let revision = try XCTUnwrap(edited.revisions.last)

        var later = edited

        later.checklists = [KanbanChecklist(title: "Later checklist", items: [])]
        later = later.recordingEdits(from: edited, at: date.addingTimeInterval(20), author: author)

        let reopened = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(later))
        let restored = try revision.undo(on: reopened, author: author, at: date.addingTimeInterval(30))

        XCTAssertEqual(restored.word, original.word)
        XCTAssertNil(restored.descriptionOverride)
        XCTAssertNil(restored.dueDate)
        XCTAssertEqual(restored.dueDateKind, original.dueDateKind)
        XCTAssertEqual(restored.checklists, later.checklists)
        XCTAssertEqual(restored.creationHistory?.context?.origin, .template("Synthetic routine"))
        XCTAssertEqual(restored.creationHistory?.context?.author, author)
        XCTAssertEqual(Array(restored.revisions.dropLast()), later.revisions)
        XCTAssertEqual(restored.revisions.last?.context?.undid, revision.summary)
        XCTAssertEqual(restored.revisions.last?.context?.author, author)

        var conflict = later

        conflict.word = "Newer title"
        conflict = conflict.recordingEdits(from: later, at: date.addingTimeInterval(40), author: author)
        XCTAssertThrowsError(try revision.undo(on: conflict, author: author))
        {
            XCTAssertTrue($0 is CardRevisionUndoError)
        }
        XCTAssertEqual(conflict.word, "Newer title")
        XCTAssertEqual(try revision.undo(on: conflict, replacingConflicts: true, author: author).word, original.word)

        var locked = conflict

        locked.isEditingLocked = true
        XCTAssertThrowsError(try revision.undo(on: locked, replacingConflicts: true, author: author))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDetailHeaderCoversStatusAreaWhileScrolling
    /// @brief      Keep Card and Note body text behind the header throughout the top safe area
    /// @details    Checks that `emissions.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window, scroll-view or image failures
    ///
    @MainActor
    func testDetailHeaderCoversStatusAreaWhileScrolling() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            { $0 as? UIWindowScene }.first)                                             /* Automated test scene */
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window        */
        let window = UIWindow(windowScene: scene)                       /* Synthetic detail window */

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }

        ///
        /// @fcn        PlenactBoardDocumentTests.testDetailHeaderCoversStatusAreaWhileScrolling.scrollers(_:)
        /// @brief      Collect native scroll views for the detail-layout assertions
        /// @details    Collect native scroll views for the detail-layout assertions
        ///
        /// @param[in]  view  Native view whose hierarchy or gestures are inspected
        ///
        /// @return     ([UIScrollView]) result produced from the current inputs and state
        ///
        func scrollers(_ view: UIView) -> [UIScrollView]
        {
            ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollers)
        }


        let photo = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 400)).image
        {
            context in
            for row in 0 ..< 400
            {
                UIColor(red: CGFloat(row) / 400, green: 0.3, blue: 0.6, alpha: 1).setFill()
                context.fill(CGRect(x: 0, y: row, width: 200, height: 1))
            }
        }
        let filename = try StudioArtworkStore.importImage(XCTUnwrap(photo.pngData()))
        let photoURL = try StudioArtworkStore.directory().appendingPathComponent(filename)
        let surface  = StudioSurface(material: .photo, strength: 1, readability: 0, photoFileName: filename)

        defer { try? FileManager.default.removeItem(at: photoURL) }

        ///
        /// @fcn        PlenactBoardDocumentTests.testDetailHeaderCoversStatusAreaWhileScrolling.pixels(in:rect:)
        /// @brief      Capture rendered pixels from the requested native-view rectangle
        /// @details    Capture rendered pixels from the requested native-view rectangle
        ///
        /// @param[in]  view  Native view whose hierarchy or gestures are inspected
        /// @param[in]  rect  Rect supplied to this operation
        ///
        /// @return     (Data) result produced from the current inputs and state
        ///
        /// @throws     Propagates errors from validation, decoding, persistence, or throwing
        ///             callbacks
        ///
        func pixels(in view: UIView, rect: CGRect) throws -> Data
        {
            let image = UIGraphicsImageRenderer(bounds: view.bounds).image
            { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
            let scaled = rect.applying(CGAffineTransform(scaleX: image.scale, y: image.scale))
            let crop = try XCTUnwrap(image.cgImage?.cropping(to: scaled))

            return try XCTUnwrap(UIImage(cgImage: crop).pngData())
        }


        let fixtures: [(ItemPresentation, ItemAppearance?)] =           /* Plain and banner-colored details */
        [
            (.card, nil), (.note, nil),
            (.card, ItemAppearance(background: .rose)), (.note, ItemAppearance(background: .rose)),
            (.note, ItemAppearance(studioSurface: surface))
        ]

        for (presentation, appearance) in fixtures
        {
            let text = (0..<90).map { "SCROLL COVERAGE \($0) — synthetic detail text" }
                .joined(separator: "\n")                                                        /* Long synthetic body */
            let card = KanbanCard(id: 908, word: "Header coverage", listTitle: "Synthetic",
                checklists: [], descriptionOverride: text, presentation: presentation,
                appearance: appearance)                                                 /* Synthetic detail record */
            var emissions: [KanbanCard] = []                            /* Edits unexpectedly emitted by scrolling */
            let host = UIHostingController(rootView: NavigationStack
                {
                    CardDetailView(card: card, onTitleToggle: { emissions.append($0) })
                })                                                                      /* Rendered detail surface */

            var canvasPixels: Data?

            if appearance?.studioSurface != nil
            {
                let canvas = UIHostingController(rootView: StudioSurfaceView(surface: surface).ignoresSafeArea())

                window.rootViewController = canvas
                window.makeKeyAndVisible()
                try await Task.sleep(for: .milliseconds(150))
                canvas.view.layoutIfNeeded()

                canvasPixels = try pixels(in: canvas.view, rect: CGRect(x: 140,
                    y: canvas.view.safeAreaInsets.top + 16, width: 48, height: 16))
            }

            window.rootViewController = host

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))
            host.view.layoutIfNeeded()

            let scroll = try XCTUnwrap(scrollers(host.view).filter
                { $0.contentSize.height > $0.bounds.height + 500 }
                .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height })
                /* Main detail scroller */
            let safeTop = host.view.safeAreaInsets.top          /* Status-area height */

            XCTAssertGreaterThan(safeTop, 20)

            ///
            /// @fcn        PlenactBoardDocumentTests.testDetailHeaderCoversStatusAreaWhileScrolling.topPixels
            /// @brief      Capture the hosted detail header pixels for comparison
            /// @details    Capture the hosted detail header pixels for comparison
            ///
            /// @return     (Data) result produced from the current inputs and state
            ///
            /// @throws     Propagates errors from validation, decoding, persistence, or throwing
            ///             callbacks
            ///
            func topPixels() throws -> Data
            {
                let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image
                {
                    _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
                }                                                                                       /* Rendered detail frame */
                let rect = CGRect(x: 16 * image.scale, y: image.scale,
                    width: (host.view.bounds.width - 32) * image.scale,
                    height: (safeTop - 2) * image.scale)                        /* Top strip excluding edge scroll indicators */
                let crop = try XCTUnwrap(image.cgImage?.cropping(to: rect))     /* Status-area pixels */

                return try XCTUnwrap(UIImage(cgImage: crop).pngData())
            }


            let headerSample = CGRect(x: 140, y: safeTop + 16, width: 48, height: 16)

            if let canvasPixels
            {
                XCTAssertEqual(try pixels(in: host.view, rect: headerSample), canvasPixels,
                    "The initial Note header must show the matching part of the full photo")
            }

            let baseline = try topPixels()      /* Header before scrolling */

            for offset in [CGFloat(130), 310, 570]
            {
                scroll.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
                try await Task.sleep(for: .milliseconds(150))
                host.view.layoutIfNeeded()
                XCTAssertEqual(try topPixels(), baseline,
                    """
                    \(presentation): body content must not paint in the status area at offset \
                    \(offset)
                    """
                    )
                // Editable Notes place their toolbar at the bottom. The inline title
                // scrolls with the body, while the status strip above stays fixed.
                XCTAssertGreaterThan(scroll.contentOffset.y, 0)
            }

            let attachment = XCTAttachment(image: UIGraphicsImageRenderer(bounds: host.view.bounds).image
                { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) })
                /* Scrolled synthetic detail evidence */

            attachment.name = "Header-safe-area-" + String(describing: presentation)
                + (appearance == nil ? "-plain" : "-banner")
            attachment.lifetime = .keepAlways

            add(attachment)
            XCTAssertTrue(emissions.isEmpty)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNoteListDayLayoutRendersAtPhoneAndTabletWidths
    /// @brief      Verify note list day layout renders at phone and tablet widths
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertGreaterThan(host.view.bounds.height, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testNoteListDayLayoutRendersAtPhoneAndTabletWidths() async throws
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
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }

        var list = KanbanList(          /* Synthetic list fixture */
            id: 8, title: "Wednesday",
            cards: [
                KanbanCard(
                    id: 1, word: "Plan the next useful step", listTitle: "Wednesday", checklists: [],
                    descriptionOverride: "Make room for a focused morning"),
                KanbanCard(
                    id: 2, word: "Capture a thought", listTitle: "Wednesday", checklists: [],
                    descriptionOverride: "Writing stays in its original Note", presentation: .note),
                KanbanCard(
                    id: 3, word: "A completed task", listTitle: "Wednesday", isTitleChecked: true, checklists: [])
            ])

        list.setSingleListViewMode(.noteList)
        for width: CGFloat in [393, 820]
        {
            let view = TodayListDetailView(                                                     /* View being rendered    */
                lists: .constant([list]), reservedLists: [], labelLibrary: .constant(.starter),
                savedCardIDs: .constant([]), listID: list.id, currentUserName: "Test", onClose:
                {
                }, onOpenWeek:
                {
                },
                onPermanentDelete:
                {
                    _ in
                    false
                }, representedDate: Date(timeIntervalSince1970: 1791936000))
            let host = UIHostingController(rootView: view)                                      /* Synthetic SwiftUI host */

            window.frame = CGRect(x: 0, y: 0, width: width, height: width < 500 ? 852 : 1180)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(300))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-note-list-\(Int(width)).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("NOTE_LIST_RENDER=" + url.path)
            XCTAssertGreaterThan(host.view.bounds.height, 0)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCheckInPersistsSharedPlanAndTracksLiveProgressWithoutCountingNotes
    /// @brief      Verify check in persists shared plan and tracks live progress without counting
    ///             notes
    /// @details    Exercises `DatedPlanningWeek.make`, `sources.map`, `DailyPlanStore.save`. Checks
    ///             `XCTAssertNil(try DailyPlanStore.load(from: defaults).plans[plan.id]?.checkIn)`;
    ///             `XCTAssertEqual(restored, saved)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCheckInPersistsSharedPlanAndTracksLiveProgressWithoutCountingNotes() throws
    {
        let name     = "PlenactTests.CheckIn." + UUID().uuidString      /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        var table =                                                     /* Table content under review */
            PersonalCollection(title: "On the Table", kind: .list)

        table.lists[0].cards = [
            KanbanCard(id: 0, word: "Next task", listTitle: table.title, checklists: []),
            KanbanCard(id: 1, word: "Finished", listTitle: table.title, isTitleChecked: true, checklists: []),
            KanbanCard(id: 2, word: "Context", listTitle: table.title, checklists: [], presentation: .note)
        ]

        let week   = DatedPlanningWeek.make(for: .now)          /* Synthetic week fixture      */
        let access = PlanningCalendarAccess(                    /* Scoped workspace operations */
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [table],
            saveWeek:
            {
                _ in
                false
            }, openCurrentWeek:
            {
            }, openToday:
            {
            }, openLibraryCard:
            {
                _ in
            },
            saveLibrary:
            {
                _ in
                false
            })
        let sources = access.searchableItems                    /* Source records or files     */
        var plan    = DailyPlan(date: .now)                     /* Daily planning record       */

        plan.priorities = sources.map(DailyPlanPriority.init)
        plan.visionCompletedAt = .now;
        plan.eveningReview = DailyEveningReview()

        let initial =                                                   /* Initial operation state */
            try DailyPlanStore.save(plan, replacing: nil, to: defaults)

        XCTAssertNil(try DailyPlanStore.load(from: defaults).plans[plan.id]?.checkIn)

        let next = try XCTUnwrap(plan.priorities.first          /* Candidate next state */
            {
                $0.title == "Next task"
            })

        plan.checkIn = DailyCheckIn(focus: next, changed: "Less time available", savedAt: .now)
        plan.constraints = "Only one hour"

        let saved    =                                                          /* Saved state under review     */
            try DailyPlanStore.save(plan, replacing: initial, to: defaults)
        let restored =                                                          /* Recovered state under review */
            try XCTUnwrap(DailyPlanStore.load(from: defaults).plans[plan.id])

        XCTAssertEqual(restored, saved)
        XCTAssertEqual(restored.visionCompletedAt, initial.visionCompletedAt)
        XCTAssertEqual(restored.eveningReview, initial.eveningReview)

        let counts =                                                            /* Aggregate record counts */
            DailyCheckInProgress.counts(plan: restored, sources: sources)

        XCTAssertEqual(counts.tasks, 2);
        XCTAssertEqual(counts.completed, 1);
        XCTAssertEqual(counts.notes, 1)
        XCTAssertEqual(DailyCheckInProgress.focus(plan: restored, sources: sources), next)

        var removed = restored;         /* Entries selected for removal */

        removed.priorities.removeAll
        {
            $0.id == next.id
        }

        XCTAssertNil(DailyCheckInProgress.focus(plan: removed, sources: sources))
        XCTAssertNil(DailyCheckInProgress.focus(plan: restored, sources: []))

        var completed = sources                                 /* Completion state       */
        let index     = try XCTUnwrap(completed.firstIndex      /* Element position       */
            {
                $0.card.word == "Next task"
            })
        var card = completed[index].card;                       /* Synthetic card fixture */

        card.isTitleChecked = true

        let old = completed[index]      /* Previous operation state */

        completed[index] = PlanningSearchResult(
            weekKey: old.weekKey, collectionID: old.collectionID, collectionTitle: old.collectionTitle,
            listID: old.listID, listTitle: old.listTitle, card: card)

        XCTAssertNil(DailyCheckInProgress.focus(plan: restored, sources: completed))
        XCTAssertEqual(DailyCheckInProgress.counts(plan: restored, sources: completed).completed, 2)
        XCTAssertEqual(access.library[0], table)
        XCTAssertThrowsError(try DailyPlanStore.save(plan, replacing: initial, to: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMorningTransferPreservesDetailsAndReturnsOneNewDestinationIdentity
    /// @brief      Verify morning transfer preserves details and returns one new destination
    ///             identity
    /// @details    Exercises `table.lists[0].cards.map`, `CrossBoardCardMovement.move`,
    ///             `collections[1].lists[0].cards.first`. Checks
    ///             `XCTAssertTrue(collections[0].lists[0].cards.isEmpty)`;
    ///             `XCTAssertEqual(collections[1].lists[0].cards.count, 2)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testMorningTransferPreservesDetailsAndReturnsOneNewDestinationIdentity() throws
    {
        var source =                                                    /* Source value for this operation */
            PersonalCollection(title: "Scheduled", kind: .list)
        var table  =                                                    /* Table content under review      */
            PersonalCollection(title: "On the Table", kind: .list)
        let card   = KanbanCard(                                        /* Synthetic card fixture          */
            id: 7, word: "Scheduled work", listTitle: source.title, startDate: Date(timeIntervalSince1970: 100),
            dueDate: Date(timeIntervalSince1970: 200),
            checklists: [KanbanChecklist(title: "Steps", items: ["One", "Two"])],
            descriptionOverride: "Keep my details", presentation: .note, createdAt: Date(timeIntervalSince1970: 50),
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime)

        source.lists[0].cards = [card]
        table.lists[0].cards = [KanbanCard(id: 7, word: "Already here", listTitle: table.title)]

        let before             =                        /* State before the operation    */
            Set(table.lists[0].cards.map(\.id))
        var collections        = [source, table]        /* Retained personal collections */
        var week: [KanbanList] = []                     /* Synthetic week fixture        */
        var saved              = Set<Int>()             /* Saved state under review      */
        let destination        =                        /* Destination for the operation */
            CardMoveDestination(collectionID: table.id, listID: 0, title: table.title, group:
                "Plans"
            )

        try CrossBoardCardMovement.move(
            card, from: source.id, to: destination, week: &week, collections: &collections, saved: &saved)
        XCTAssertTrue(collections[0].lists[0].cards.isEmpty)

        let moved = try XCTUnwrap(              /* Item after transfer */
            collections[1].lists[0].cards.first
            {
                !before.contains($0.id) && $0.createdAt == card.createdAt
            })

        XCTAssertEqual(collections[1].lists[0].cards.count, 2)
        XCTAssertEqual(moved.descriptionOverride, card.descriptionOverride)
        XCTAssertEqual(moved.startDate, card.startDate)
        XCTAssertEqual(moved.dueDate, card.dueDate)
        XCTAssertEqual(moved.startDateKind, .dateAndTime)
        XCTAssertEqual(moved.presentation, .note)
        XCTAssertEqual(moved.checklists, card.checklists)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testAddingDailyPrioritySavesCanonicalCardOrNoteAndRejectsFailedDestinations
    /// @brief      Verify adding daily priority saves canonical card or note and rejects failed
    ///             destinations
    /// @details    Exercises `DatedPlanningWeek.make`, `DailyPriorityCreation.create`,
    ///             `DailyPlanPriority(source).resolve`. Checks `XCTAssertEqual(source.card.id,
    ///             91)`; `XCTAssertEqual(source.card.word, "New priority")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testAddingDailyPrioritySavesCanonicalCardOrNoteAndRejectsFailedDestinations() throws
    {
        let priorRecentData = UserDefaults.standard.data(forKey: ActivityRecentStore.key)
        defer { UserDefaults.standard.set(priorRecentData, forKey: ActivityRecentStore.key) }
        let week     = DatedPlanningWeek.make(for: .now)                                /* Synthetic week fixture    */
        let document =                                                                  /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        var owner    =                                                                  /* Owning collection or Week */
            PersonalCollection(title: "On the Table", kind: .list)

        owner.lists[0].archivedCards = [KanbanCard(id: 90, word: "Archived", listTitle: owner.title)]

        let target =                                                                                    /* Target under consideration   */
            WorkspaceListReference(ownerID: owner.id, listID: owner.lists[0].id)
        let link   =                                                                                    /* Linked destination reference */
            KanbanAttachment(url: URL(string: "https://example.com/priority"), mediaKind: .link)

        for kind in [ItemPresentation.card, .note]
        {
            var savedOwner: PersonalCollection?                 /* Saved owner                 */
            let access = PlanningCalendarAccess(                /* Scoped workspace operations */
                document: document, library: [owner], saveWeek:
                {
                    _ in
                    false
                }, openCurrentWeek:
                {
                }, openToday:
                {
                },
                openLibraryCard:
                {
                    _ in
                },
                saveLibrary:
                {
                    savedOwner = $0;

                    return true
                })
            let source = try XCTUnwrap(         /* Source value for this operation */
                DailyPriorityCreation.create(
                    title: "  New priority  ", body: "Useful context", presentation: kind, destination: target,
                    access: access, attachments: [link]))

            XCTAssertEqual(ActivityRecentStore.load().first,
                LibraryRecentItem(collectionID: owner.id, cardID: source.card.id))
            XCTAssertEqual(source.card.id, 91)
            XCTAssertEqual(source.card.word, "New priority")
            XCTAssertEqual(source.card.descriptionOverride, "Useful context")
            XCTAssertEqual(source.card.presentation, kind)
            XCTAssertEqual(source.card.attachments, [link])
            XCTAssertNotNil(source.card.createdAt)
            XCTAssertEqual(source.collectionID, owner.id)
            XCTAssertEqual(savedOwner?.lists[0].cards, [source.card])
            XCTAssertTrue(owner.lists[0].cards.isEmpty)
            XCTAssertEqual(DailyPlanPriority(source).resolve(in: [source])?.card, source.card)
            XCTAssertNil(
                DailyPriorityCreation.create(
                    title: " ", body: "", presentation: kind, destination: target, access: access))
        }

        let failed = PlanningCalendarAccess(                    /* Rejected operation result */
            document: document, library: [owner], saveWeek:
            {
                _ in
                false
            }, openCurrentWeek:
            {
            }, openToday:
            {
            },
            openLibraryCard:
            {
                _ in
            }, saveLibrary:
            {
                _ in
                false
            })

        let historyBeforeFailure = UserDefaults.standard.data(forKey: ActivityRecentStore.key)
        XCTAssertNil(
            DailyPriorityCreation.create(
                title: "Keep draft", body: "", presentation: .card, destination: target, access: failed))

        XCTAssertEqual(UserDefaults.standard.data(forKey: ActivityRecentStore.key), historyBeforeFailure)
        let missing =                                                           /* Unavailable reference or input */
            WorkspaceListReference(ownerID: UUID(), listID: target.listID)

        XCTAssertNil(
            DailyPriorityCreation.create(
                title: "Missing", body: "", presentation: .card, destination: missing, access: failed))

        var savedWeek: DatedPlanningWeek?       /* Saved week                  */
        let access = PlanningCalendarAccess(    /* Scoped workspace operations */
            document: document, library: [],
            saveWeek:
            {
                savedWeek = $0;

                return true
            }, openCurrentWeek:
            {
            }, openToday:
            {
            }, openLibraryCard:
            {
                _ in
            }, saveLibrary:
            {
                _ in
                false
            })
        let datedTarget =                                                                       /* Dated target          */
            WorkspaceListReference(ownerID: week.id, listID: week.collection.lists[0].id)
        let dated       = try XCTUnwrap(                                                        /* Calendar-backed owner */
            DailyPriorityCreation.create(
                title: "Day priority", body: "", presentation: .card, destination: datedTarget, access: access))

        XCTAssertEqual(savedWeek?.collection.lists[0].cards.first, dated.card)
        XCTAssertEqual(dated.weekKey, week.startKey)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDirectCardAndNoteBackDismissesResultToItsPresenter
    /// @brief      Verify direct card and note back dismisses result to its presenter
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `PlanningDate.date`. Checks
    ///             `XCTAssertTrue(probe.presented)`; `XCTAssertFalse(probe.presented, "Back must
    ///             dismiss the direct result for week=\(usesWeek), note=\(isNote)")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDirectCardAndNoteBackDismissesResultToItsPresenter() async throws
    {
        let scene =                                                             /* Owning window scene */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window    */

        for usesWeek in [false, true]
        {
            for isNote in [false, true]
            {
                var owner =                                                     /* Owning collection or Week */
                    PersonalCollection(title: "Return test", kind: .list)

                owner.lists[0].cards = [
                    KanbanCard(
                        id: 701, word: "Return item", listTitle: owner.title,
                        presentation: isNote ? .note : .card)
                ]

                let date   =                                                    /* Date used by this operation */
                    try XCTUnwrap(PlanningDate.date("2026-10-15"))
                var week   = DatedPlanningWeek.make(for: date)                  /* Synthetic week fixture      */
                let listID =                                                    /* Owner-local List identifier */
                    usesWeek ? week.collection.lists[0].id : owner.lists[0].id

                week.collection.lists[0].cards = owner.lists[0].cards

                let probe  = DirectReturnTestProbe()            /* Probe comparison fixture */
                let window = UIWindow(windowScene: scene)       /* Synthetic scene window   */

                window.frame = scene.coordinateSpace.bounds

                let host = UIHostingController(         /* Synthetic SwiftUI host */
                    rootView: DirectReturnTestView(
                        probe: probe, owner: owner,
                        week: usesWeek ? week : nil, listID: listID))

                window.rootViewController = host

                window.makeKeyAndVisible()
                defer
                {
                    window.isHidden = true;
                    window.rootViewController = nil
                }

                try await Task.sleep(for: .milliseconds(150))

                probe.presented = true

                var navigation: UINavigationController?         /* Navigation comparison fixture */

                for _ in 0 ..< 40
                {
                    navigation = findDetailNavigation(in: host)

                    if navigation != nil
                    {
                        break
                    }

                    try await Task.sleep(for: .milliseconds(100))
                }

                let detail =                                                                            /* Owned action detail */
                    try XCTUnwrap(navigation, "The requested item must open above its owning board")

                XCTAssertTrue(probe.presented)
                detail.popViewController(animated: false)
                for _ in 0 ..< 30
                {
                    if !probe.presented
                    {
                        break
                    }

                    try await Task.sleep(for: .milliseconds(100))
                }

                XCTAssertFalse(
                    probe.presented,
                        "Back must dismiss the direct result for week=\(usesWeek), note=\(isNote)"
                    )
            }
        }

        previous?.makeKey()
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testItemNavigationReportsAndSettlesToolbarVisibility
    /// @brief      Verify that only Card toolbars hide after entry and that item navigation clears
    ///             the active toolbar
    /// @details    Checks that `probe.itemToolbars.active` is nil and `noteToolbar.isHidden` is
    ///             false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testItemNavigationReportsAndSettlesToolbarVisibility() async throws
    {
        let scene =                                                             /* Owning window scene      */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window         */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window   */
        let probe    = NoteNavigationProbe()                                    /* Probe comparison fixture */
        let host     =                                                          /* Synthetic SwiftUI host   */
            UIHostingController(rootView: NoteNavigationTestView(probe: probe))

        window.rootViewController = host

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKey()
        }

        try await Task.sleep(for: .milliseconds(150))
        XCTAssertNil(probe.itemToolbars.active)

        probe.path = [KanbanCard(id: 1, word: "Note", listTitle: "Sunday", presentation: .note)]

        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(probe.itemToolbars.active?.presentation, .note)
        let noteToolbar = try XCTUnwrap(probe.itemToolbars.active?.toolbar)
        XCTAssertFalse(noteToolbar.isHidden)

        try await Task.sleep(for: .seconds(2))
        XCTAssertFalse(noteToolbar.isHidden,
            "The Note toolbar must stay visible so Back is available"
        )

        probe.path = []
        for _ in 0 ..< 20 where probe.itemToolbars.active != nil
        {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertNil(probe.itemToolbars.active, "Returning to Week must release the item toolbar")

        probe.path = [KanbanCard(id: 2, word: "Card", listTitle: "Sunday")]

        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(probe.itemToolbars.active?.presentation, .card)
        let cardToolbar = try XCTUnwrap(probe.itemToolbars.active?.toolbar)
        XCTAssertFalse(cardToolbar.isHidden)

        for _ in 0 ..< 25 where !cardToolbar.isHidden
        {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(cardToolbar.isHidden, "The Card toolbar should hide after its delay")
        cardToolbar.keepVisible()
        XCTAssertFalse(cardToolbar.isHidden, "Revealing the toolbar should show it again")
        cardToolbar.hideIfIdle()
        XCTAssertFalse(cardToolbar.isHidden, "Revealing the toolbar should keep it visible")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardAndNoteBackUseOwningListNavigationPath
    /// @brief      Verify card and note back use owning list navigation path
    /// @details    Exercises the regression scenario with synthetic fixtures and assertions
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    @MainActor
    func testCardAndNoteBackUseOwningListNavigationPath() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let probe = NoteNavigationProbe()
        let host = UIHostingController(rootView: NoteNavigationTestView(probe: probe))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }

        try await Task.sleep(for: .milliseconds(150))
        for presentation in [ItemPresentation.card, .note]
        {
            probe.path = [KanbanCard(id: 701, word: "Return to Day", listTitle: "Tuesday", presentation: presentation)]
            for _ in 0 ..< 30 where probe.itemToolbars.active == nil
            {
                try await Task.sleep(for: .milliseconds(100))
            }
            XCTAssertEqual(probe.itemToolbars.active?.presentation, presentation)
            let back = try XCTUnwrap(PlenactKeyboard.shared.actions.exit)
            back()
            for _ in 0 ..< 30 where !probe.path.isEmpty || probe.itemToolbars.active != nil
            {
                try await Task.sleep(for: .milliseconds(100))
            }
            XCTAssertTrue(probe.path.isEmpty, "Back must pop the item from the owning Day path")
            XCTAssertNil(probe.itemToolbars.active, "Back must finish the detail session")
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testChecklistTypeSwitchesPreserveInactiveContentAndIdentity
    /// @brief      Verify checklist type switches preserve inactive content and identity
    /// @details    Exercises `.actionDetail`, `.linkedCard`, `.webLink`. Checks
    ///             `XCTAssertEqual(restored.id, id)`; `XCTAssertTrue(restored.isCompleted)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testChecklistTypeSwitchesPreserveInactiveContentAndIdentity() throws
    {
        let url    = try XCTUnwrap(URL(string: "https://example.com/plan"))                             /* Resource location        */
        let detail = KanbanChecklistActionDetail(                                                       /* Owned action detail      */
            description: "My plan", checklists: [KanbanChecklist(title: "Steps", items: ["First",
                "Next"])],
            comments: [])
        var item =                                                                                      /* Item under consideration */
            KanbanChecklistItem(title: "Action", isCompleted: true, content: .actionDetail(detail))
        let id   = item.id                                                                              /* Record or view identity  */

        item.content = .linkedCard(cardID: 42)
        item.linkedCollectionID = UUID()
        item.content = .webLink(url)
        item.content = .standard

        let restored =                                                                                  /* Recovered state under review */
            try JSONDecoder().decode(KanbanChecklistItem.self, from: JSONEncoder().encode(item))

        XCTAssertEqual(restored.id, id)
        XCTAssertTrue(restored.isCompleted)
        XCTAssertEqual(restored.title, "Action")
        XCTAssertEqual(restored.retainedDetail, detail)
        XCTAssertEqual(restored.retainedCardID, 42)
        XCTAssertEqual(restored.retainedURL, url)
        XCTAssertEqual(restored.linkedCollectionID, item.linkedCollectionID)

        var switched = restored         /* Switched comparison fixture */

        switched.content = .actionDetail(try XCTUnwrap(switched.retainedDetail))

        XCTAssertEqual(switched.type, .actionDetail)

        switched.content = .webLink(try XCTUnwrap(switched.retainedURL))

        XCTAssertEqual(
            try JSONDecoder().decode(KanbanChecklistItem.self, from: JSONEncoder().encode(switched)), switched)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLegacyTypedChecklistItemsSeedRetainedPayloads
    /// @brief      Verify legacy typed checklist items seed retained payloads
    /// @details    Exercises `.linkedCard`, `JSONSerialization.jsonObject`, `json.removeValue`.
    ///             Checks `XCTAssertEqual(restored.retainedCardID, 12)`;
    ///             `XCTAssertEqual(restored.content, .linkedCard(cardID: 12))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLegacyTypedChecklistItemsSeedRetainedPayloads() throws
    {
        let item =                                                                      /* Item under consideration */
            KanbanChecklistItem(title: "Linked", content: .linkedCard(cardID: 12))
        var json =                                                                      /* JSON representation      */
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as? [String: Any])

        json.removeValue(forKey: "retainedCardID")

        let restored = try JSONDecoder().decode(                                                /* Recovered state under review */
            KanbanChecklistItem.self, from: JSONSerialization.data(withJSONObject: json))

        XCTAssertEqual(restored.retainedCardID, 12)
        XCTAssertEqual(restored.content, .linkedCard(cardID: 12))
        json.removeValue(forKey: "content")
        XCTAssertEqual(
            try JSONDecoder().decode(KanbanChecklistItem.self, from: JSONSerialization.data(withJSONObject: json)).type,
            .standard)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompactProfileRendersSlimmerThanDetailedWithoutEditing
    /// @brief      Verify compact profile renders slimmer than detailed without editing
    /// @details    Exercises `compact.sizeThatFits`, `detailed.sizeThatFits`,
    ///             `UIApplication.shared.connectedScenes.compactMap`. Checks
    ///             `XCTAssertLessThan(compactSize.height, detailedSize.height)`;
    ///             `XCTAssertLessThanOrEqual(compactSize.height, 90)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCompactProfileRendersSlimmerThanDetailedWithoutEditing() async throws
    {
        var card =                                                                              /* Synthetic card fixture */
            KanbanCard(id: 91, word: "Plan the next garden season", listTitle: "Garden")

        card.subtitleOverride = "Choose seeds, prepare the beds, and make room for something new"

        let original = card     /* Baseline before changes */


        ///
        /// @fcn        PlenactBoardDocumentTests.testCompactProfileRendersSlimmerThanDetailedWithoutEditing.row(_:)
        /// @brief      Prepare row for the enclosing regression test
        /// @details    Supplies the local fixture for compact Profile Renders Slimmer Than Detailed
        ///             Without Editing
        ///
        /// @param[in]  compact  Whether the compact presentation is selected
        ///
        /// @return     (some View) regression fixture view
        ///
        func row(_ compact: Bool) -> some View
        {
            KanbanCardView(
                card: card, height: compact ? 64 : 150, displaySettings: BoardDisplaySettings(),
                compactCards: compact, labelLibrary: .starter,
                onUpdateCard:
                {
                    _ in
                    XCTFail("Rendering must not edit content")
                },
                onDeleteCard:
                {
                    XCTFail("Rendering must not delete")
                },
                onArchiveCard:
                {
                    XCTFail("Rendering must not archive")
                },
                onToggle:
                {
                    XCTFail("Rendering must not complete")
                })
        }


        let compact  = UIHostingController(rootView: row(true))         /* Compact comparison fixture  */
        let detailed = UIHostingController(rootView: row(false))        /* Detailed comparison fixture */

        compact.safeAreaRegions = [];
        detailed.safeAreaRegions = []

        let compactSize  =                                              /* Compact size  */
            compact.sizeThatFits(in: CGSize(width: 300, height: 1000))
        let detailedSize =                                              /* Detailed size */
            detailed.sizeThatFits(in: CGSize(width: 300, height: 1000))

        XCTAssertLessThan(compactSize.height, detailedSize.height)
        XCTAssertLessThanOrEqual(compactSize.height, 90)
        XCTAssertEqual(card, original)

        let scene =                                                             /* Owning window scene      */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window         */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window   */
        let preview  = UIHostingController(                                     /* Prepared content preview */
            rootView: VStack(alignment: .leading, spacing: 16)
            {
                Text("Detailed").font(.headline)
                row(false)
                Text("Compact").font(.headline)
                row(true)
            } .padding(20).background(Color(.systemGroupedBackground)))

        preview.safeAreaRegions = []
        window.frame = CGRect(x: 0, y: 0, width: 340, height: 400)
        window.rootViewController = preview

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKey()
        }

        try await Task.sleep(for: .milliseconds(200))

        preview.view.frame = window.bounds

        preview.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(size: window.bounds.size).image
        {
            _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }

        let attachment = XCTAttachment(image: image)    /* Synthetic test evidence */

        attachment.name = "Detailed and Compact profiles";
        attachment.lifetime = .keepAlways;

        add(attachment)

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-profile-preview.png"
            )

        try image.pngData()?.write(to: url)
        print("PROFILE_PREVIEW_PATH=\(url.path)")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardCardDetailPersistsAndDecodesLegacyAppearance
    /// @brief      Verify board card detail persists and decodes legacy appearance
    /// @details    Exercises `BoardAppearance.decodeWeek`. Checks
    ///             `XCTAssertNil(legacy.cardDetail)`; `XCTAssertEqual(try
    ///             BoardAppearance.decodeWeek(data).cardDetail, detail)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testBoardCardDetailPersistsAndDecodesLegacyAppearance() throws
    {
        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(BoardAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.cardDetail)
        for detail in BoardCardDetail.allCases
        {
            var appearance = BoardAppearance()          /* Resolved appearance choices */

            appearance.cardDetail = detail

            let data = try JSONEncoder().encode(appearance)     /* Encoded record bytes */

            XCTAssertEqual(try BoardAppearance.decodeWeek(data).cardDetail, detail)

            var collection =                                            /* Synthetic collection fixture */
                PersonalCollection(title: "Project", kind: .board)

            collection.boardAppearance = appearance

            XCTAssertEqual(
                try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(collection))
                .boardAppearance?.cardDetail, detail)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibrarySearchFindsNoteContentAndKeepsCollectionIdentity
    /// @brief      Verify library search finds note content and keeps collection identity
    /// @details    Exercises `LabelLibraryStore.load`, `LibrarySearchIndex.results`,
    ///             `results.compactMap`. Checks `XCTAssertEqual(results.count, 2)`;
    ///             `XCTAssertEqual(Set(results.compactMap(\.ownerID)), [first.id, second.id])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibrarySearchFindsNoteContentAndKeepsCollectionIdentity() throws
    {
        var first  = PersonalCollection(title: "Garden", kind: .list)           /* First comparison value  */
        var second = PersonalCollection(title: "Home", kind: .list)             /* Second comparison value */
        let note   = KanbanCard(                                                /* Note content record     */
            id: 42, word: "Ideas", listTitle: first.lists[0].title,
            descriptionOverride: "Water the seedlings", presentation: .note)

        first.lists[0].cards = [note]
        second.lists[0].cards = [note]

        let labels  = LabelLibraryStore.load()          /* Available label definitions */
        let results =                                   /* Collected operation results */
            LibrarySearchIndex.results(query: " seedlings ", collections: [first, second], labels: labels)

        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(Set(results.compactMap(\.ownerID)), [first.id, second.id])
        XCTAssertEqual(Set(results.map(\.id)).count, 2)
        XCTAssertEqual(results.first?.cardID, 42)
        XCTAssertEqual(results.first?.listID, first.lists[0].id)
        XCTAssertTrue(results.allSatisfy
            {
                $0.weekKey == nil
            })

        first.lists[0].isArchived = true
        second.isArchived = true

        XCTAssertTrue(
            LibrarySearchIndex.results(query: "seedlings", collections: [first, second], labels: labels).isEmpty)
        XCTAssertTrue(LibrarySearchIndex.results(query: "  ", collections: [first, second], labels: labels).isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCrossBoardMoveSupportsNotesAndKeepsWithinBoardIdentity
    /// @brief      Verify cross board move supports notes and keeps within board identity
    /// @details    Exercises `CrossBoardCardMovement.move`, `note.replacingLocation`. Checks
    ///             `XCTAssertEqual(moved, note.replacingLocation(id: note.id, listTitle:
    ///             "Ready"))`; `XCTAssertTrue(collections[0].lists[0].cards.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCrossBoardMoveSupportsNotesAndKeepsWithinBoardIdentity() throws
    {
        var note = SampleData.lists[0].cards[0]         /* Note content record */

        note.displayFormat = .note

        var library =                                           /* Retained library contents */
            PersonalCollection(title: "Projects", kind: .board)

        library.lists = [
            KanbanList(id: 20, title: "Ideas", cards: [note]),
            KanbanList(id: 21, title: "Ready", cards: [])
        ]
        library.savedCardIDs = [note.id]

        var collections = [library]                             /* Retained personal collections */
        var week        =                                       /* Synthetic week fixture        */
            [KanbanList(id: 10, title: "Monday", cards: [])]
        var saved       = Set<Int>()                            /* Saved state under review      */

        try CrossBoardCardMovement.move(
            note, from: library.id,
            to: CardMoveDestination(collectionID: library.id, listID: 21, title: "Ready", group:
                "Library"
            ),
            week: &week, collections: &collections, saved: &saved)

        let moved = try XCTUnwrap(collections[0].lists[1].cards.first)          /* Item after transfer */

        XCTAssertEqual(moved, note.replacingLocation(id: note.id, listTitle: "Ready"))
        XCTAssertTrue(collections[0].lists[0].cards.isEmpty)
        XCTAssertEqual(collections[0].savedCardIDs, [note.id])
        try CrossBoardCardMovement.move(
            moved, from: library.id,
            to: CardMoveDestination(collectionID: nil, listID: 10, title: "Monday", group: "Week"),
            week: &week, collections: &collections, saved: &saved)
        XCTAssertEqual(week[0].cards[0].displayFormat, .note)
        XCTAssertEqual(saved, [note.id])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEmojiReactionsValidateOneEmojiAndToggleOnlyTheCurrentAuthor
    /// @brief      Verify emoji reactions validate one emoji and toggle only the current author
    /// @details    Exercises `ItemEmojiReaction.validatedEmoji`, `ItemEmojiReaction.toggling`.
    ///             Checks `XCTAssertEqual(ItemEmojiReaction.validatedEmoji(" " + emoji + " "),
    ///             emoji)`; `XCTAssertNil(ItemEmojiReaction.validatedEmoji(invalid))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testEmojiReactionsValidateOneEmojiAndToggleOnlyTheCurrentAuthor() throws
    {
        for emoji in ["❤️", "👍🏽", "👨‍👩‍👧‍👦", "🇺🇸", "1️⃣", "🎉", "🫶"]
        {
            XCTAssertEqual(ItemEmojiReaction.validatedEmoji(" " + emoji + " "), emoji)
        }

        for invalid in ["", "hello", "a", "1", "#", "🎉🎉"]
        {
            XCTAssertNil(ItemEmojiReaction.validatedEmoji(invalid))
        }

        let first = UUID(), second = UUID()                                                     /* Independent comparison records */
        let others = [ItemEmojiReaction(emoji: "❤️", authorID: second)]                         /* Others lookup entries          */
        let added  =                                                                            /* Newly appended item            */
            try XCTUnwrap(ItemEmojiReaction.toggling("❤️", authorID: first, in: others))

        XCTAssertEqual(added.count, 2)
        XCTAssertEqual(added.first, others.first)

        let removed =                                                                   /* Entries selected for removal */
            try XCTUnwrap(ItemEmojiReaction.toggling("❤️", authorID: first, in: added))

        XCTAssertEqual(removed, others)
        XCTAssertNil(ItemEmojiReaction.toggling("words", authorID: first, in: added))
        XCTAssertEqual(try JSONDecoder().decode([ItemEmojiReaction].self, from: JSONEncoder().encode(added)), added)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReactionPreviewVisibilityDefaultsAndPersistsWithoutRemovingReactions
    /// @brief      Verify reaction preview visibility defaults and persists without removing
    ///             reactions
    /// @details    Exercises `restored.replacingLocation`. Checks
    ///             `XCTAssertNil(card.showsReactionsInPreviews)`;
    ///             `XCTAssertEqual(card.previewReactions, [reaction])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testReactionPreviewVisibilityDefaultsAndPersistsWithoutRemovingReactions() throws
    {
        let legacy =                                                                    /* Earlier-format input   */
            Data(#"{"id":1,"word":"Legacy","listTitle":"Today","checklists":[]}"#.utf8)
        var card   =                                                                    /* Synthetic card fixture */
            try JSONDecoder().decode(KanbanCard.self, from: legacy)

        XCTAssertNil(card.showsReactionsInPreviews)

        let reaction =                                          /* Reaction comparison fixture */
            ItemEmojiReaction(emoji: "🔥", authorID: UUID())

        card.reactions = [reaction]

        XCTAssertEqual(card.previewReactions, [reaction])

        card.showsReactionsInPreviews = false

        XCTAssertTrue(card.previewReactions.isEmpty)

        let restored =                                                                  /* Recovered state under review */
            try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

        XCTAssertEqual(restored.showsReactionsInPreviews, false)
        XCTAssertEqual(restored.reactions, [reaction])
        XCTAssertEqual(restored.replacingLocation(id: 42, listTitle: "Tomorrow").showsReactionsInPreviews, false)

        card.showsReactionsInPreviews = true

        XCTAssertEqual(card.previewReactions, [reaction])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReactionIdentityIsStableAndLegacyCardsRemainUnchangedUntilReactedTo
    /// @brief      Verify reaction identity is stable and legacy cards remain unchanged until
    ///             reacted to
    /// @details    Exercises `LocalReactionIdentity.current`,
    ///             `LocalReactionIdentity.forUserAction`, `LocalProfileStore.load`. Checks
    ///             `XCTAssertNil(LocalReactionIdentity.current(in: defaults))`;
    ///             `XCTAssertNil(defaults.object(forKey: LocalReactionIdentity.key))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testReactionIdentityIsStableAndLegacyCardsRemainUnchangedUntilReactedTo() throws
    {
        let suite    = "ReactionIdentity." + UUID().uuidString          /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        XCTAssertNil(LocalReactionIdentity.current(in: defaults))
        XCTAssertNil(defaults.object(forKey: LocalReactionIdentity.key))

        let author = LocalReactionIdentity.forUserAction(in: defaults)          /* Discussion author */

        XCTAssertEqual(LocalReactionIdentity.forUserAction(in: defaults), author)
        XCTAssertEqual(LocalReactionIdentity.current(in: defaults), author)
        XCTAssertNil(LocalProfileStore.load(from: defaults))

        let legacy =                                                                    /* Earlier-format input   */
            Data(#"{"id":1,"word":"Legacy","listTitle":"Today","checklists":[]}"#.utf8)
        var card   =                                                                    /* Synthetic card fixture */
            try JSONDecoder().decode(KanbanCard.self, from: legacy)

        XCTAssertNil(card.reactions)

        let unchangedJSON = try XCTUnwrap(                                                      /* Unchanged JSON */
            JSONSerialization.jsonObject(with: JSONEncoder().encode(card)) as? [String: Any])

        XCTAssertNil(unchangedJSON["reactions"])

        let before = card       /* State before the operation */

        card.reactions = ItemEmojiReaction.toggling("✅", authorID: author, in: [])

        XCTAssertEqual(card.isTitleChecked, before.isTitleChecked)
        XCTAssertEqual(card.labelIDs, before.labelIDs)
        XCTAssertEqual(card.word, before.word)
        XCTAssertEqual(card.checklists, before.checklists)
        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)), card)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLongDetailHeadersRenderWithoutEditingCardsOrNotes
    /// @brief      Verify long detail headers render without editing cards or notes
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertTrue(emissions.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLongDetailHeadersRenderWithoutEditingCardsOrNotes() async throws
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
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }

        for presentation in [ItemPresentation.card, .note]
        {
            let card = KanbanCard(                                      /* Synthetic card fixture   */
                id: 901,
                word:
                                            """
                                            Make room for today because it is so good, but not \
                                            enough for me, because of all that it was for you!
                                            """,
                listTitle: "On the Table, and more useful thoughts for this particular list",
                checklists: [], descriptionOverride: "A little space for a meaningful plan.",
                subtitleOverride:
                                            """
                                            On the Table, a quick guide to this List and what I \
                                            treasure in the rest of this subtitle.
                                            """,
                presentation: presentation)
            var emissions: [KanbanCard] = []                            /* Emissions lookup entries */
            let host                    = UIHostingController(          /* Synthetic SwiftUI host   */
                rootView: NavigationStack
                {
                    CardDetailView(card: card, onTitleToggle:
                        {
                            emissions.append($0)
                        })
                })

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            XCTAssertTrue(emissions.isEmpty)

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-sliding-header-\(presentation).png")

            try XCTUnwrap(image.pngData()).write(to: url);
            print("SLIDING_HEADER_RENDER=" + url.path)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testAppearanceRetainsCardNoteCopiesArchivesAndBothLocalStores
    /// @brief      Verify appearance retains card note copies archives and both local stores
    /// @details    Exercises `card.replacingLocation`, `list.archiveCard`, `collection.rename`.
    ///             Checks `XCTAssertEqual(copy.appearance, appearance)`;
    ///             `XCTAssertEqual(copy.attachments, card.attachments)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testAppearanceRetainsCardNoteCopiesArchivesAndBothLocalStores() async throws
    {
        let suite    =                                          /* Isolated preference domain  */
            "PlenactTests.Appearance.\(UUID().uuidString)"
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let photo      =                                                                        /* Photo selection or source   */
            KanbanAttachment(fileName: "appearance-example.jpg", caption: "Keep this caption")
        let appearance =                                                                        /* Resolved appearance choices */
            ItemAppearance(bannerStyle: .softGradient, showsChecklistCompletedCount: true,
                           accent: .purple, icon: .project, background: .rose)
        var card       = KanbanCard(                                                            /* Synthetic card fixture      */
            id: 1, word: "My plan", listTitle: "Plans", attachments: [photo],
            coverAttachmentID: photo.id, descriptionOverride: "Keep this body", appearance: appearance)
        // Match the checklist defaults captured when the list takes ownership.
        card = ChecklistCountCreationDefaults.card(card, parent: true)
        let copy = card.replacingLocation(id: 2, listTitle: "Plans")                            /* Independent working copy    */

        XCTAssertEqual(copy.appearance, appearance)
        XCTAssertEqual(copy.attachments, card.attachments)

        card.presentation = .note

        var list =                                                      /* Synthetic list fixture */
            KanbanList(id: 0, title: "Plans", cards: [card, copy])

        list.appearance = ItemAppearance(accent: .blue, icon: .upcoming, background: .green)

        list.archiveCard(id: card.id)

        var collection =                                        /* Synthetic collection fixture */
            PersonalCollection(title: "Plans", kind: .list)

        collection.lists = [list]

        collection.rename(to: "Next steps")
        XCTAssertEqual(collection.lists[0].appearance, list.appearance)
        XCTAssertEqual(collection.lists[0].archivedCards[0].appearance, appearance)
        try PersonalCollectionStore.saveChecked([collection], to: defaults)
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), [collection])
        try KanbanBoardPersistence.saveListsChecked([list], suiteName: suite)

        let restored =                                                                  /* Recovered state under review */
            await KanbanBoardPersistence.loadListsInBackground(suiteName: suite)

        XCTAssertEqual(restored, [list])

        var decoded =                                                                   /* Decoded input value */
            try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

        decoded.restoreArchivedCard(id: card.id)
        XCTAssertEqual(decoded.cards.first(where:
                {
                    $0.id == card.id
                }), card)
        XCTAssertEqual(CardAttachmentStore.fileNames(in: [decoded]), ["appearance-example.jpg"])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testAppearanceSheetAndDecoratedNoteLayoutDoNotModifyRecords
    /// @brief      Verify appearance sheet and decorated note layout do not modify records
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Uses the fixture and assertions
    ///             below to verify appearance Sheet And Decorated Note Layout Do Not Modify Records
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testAppearanceSheetAndDecoratedNoteLayoutDoNotModifyRecords() async throws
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

            previous?.makeKey()
        }

        for textSize in [DynamicTypeSize.large, .accessibility3]
        {
            for appearance in [
                nil, ItemAppearance(accent: .teal, icon: nil),
                ItemAppearance(accent: nil, icon: .heart),
                ItemAppearance(accent: .purple, icon: .project, background: .rose),
                ItemAppearance(background: .green)
            ]
            {
                let sheet = ItemAppearanceSheet(                        /* Active editor presentation */
                    title: "A long title for my next creative project",
                    appearance: appearance,
                    onOpenCover:
                    {
                        XCTFail("Presentation must not open cover settings")
                    }
                )
                {
                    _ in
                    XCTFail("Presentation must not save appearance")
                    return false
                }

                let controller =                                                                        /* Native view controller */
                    UIHostingController(rootView: sheet.environment(\.dynamicTypeSize, textSize))
                let size       = CGSize(width: 393, height: 852)                                        /* Content or layout size */

                window.frame = CGRect(origin: .zero, size: size)
                window.rootViewController = controller

                window.makeKeyAndVisible()
                controller.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(150))

                let image =                                     /* Image used by this operation */
                    UIGraphicsImageRenderer(size: size).image
                {
                    _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }

                let attachment = XCTAttachment(image: image)    /* Synthetic test evidence */

                attachment.name =
                                                """
                                                Appearance-\
                                                \(appearance?.accent?.rawValue ?? "none")-\(
                                                    appearance?.icon?.rawValue ?? "none"
                                                )-\(textSize)
                                                """
                attachment.lifetime = .keepAlways

                add(attachment)
            }

            let note = KanbanCard(                                                              /* Note content record    */
                id: 61, word: "A long title for my next creative project", listTitle: "Ideas",
                presentation: .note, appearance: ItemAppearance(accent: .teal, icon: .notes, background: .blue))
            let controller = UIHostingController(                                               /* Native view controller */
                rootView: NavigationStack
                {
                    CardDetailView(card: note, onTitleToggle:
                        {
                            _ in
                            XCTFail("Layout must not modify this Note")
                        })
                    .environment(\.dynamicTypeSize, textSize)
                })

            window.rootViewController = controller

            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEditingLockRoundTripsAndSurvivesCopyArchiveAndRelocation
    /// @brief      Persist Card and Note locks without changing legacy editable records
    /// @details    Verifies omitted legacy lock keys, explicit locking and unlocking, owner
    ///             storage, list copying, archive restoration, and destination identity changes
    ///             while retaining attachments and content
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Fixture encoding, decoding, or checked storage failures
    ///
    func testEditingLockRoundTripsAndSurvivesCopyArchiveAndRelocation() throws
    {
        let suite    = "EditingLock." + UUID().uuidString       /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        for presentation in ItemPresentation.allCases
        {
            var card = KanbanCard(                                                              /* Synthetic card fixture */
                id: 6, word: "Protected", listTitle: "Projects", checklists: [],
                attachments: [KanbanAttachment(exampleImage: .mountains)], descriptionOverride:
                    "Keep this writing",
                presentation: presentation, createdAt: Date(timeIntervalSince1970: 1234))
            let legacyData = try JSONEncoder().encode(card)                                     /* Legacy data            */

            XCTAssertNil(
                try XCTUnwrap(JSONSerialization.jsonObject(with: legacyData) as? [String: Any]) [
                    "editingLocked"])
            XCTAssertFalse(try JSONDecoder().decode(KanbanCard.self, from: legacyData).isEditingLocked)

            card.isEditingLocked = true

            XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)), card)
            XCTAssertTrue(card.replacingLocation(id: 40, listTitle: "Elsewhere").isEditingLocked)

            var list =                                                  /* Synthetic list fixture   */
                KanbanList(id: 2, title: "Projects", cards: [card])
            let normalizedCard = try XCTUnwrap(list.cards.first)
            let copy =                                                  /* Independent working copy */
                ListCopying.copy(list, into: [list], crossBoard: true)

            XCTAssertTrue(try XCTUnwrap(copy.cards.first).isEditingLocked)
            XCTAssertEqual(copy.cards.first?.attachments, card.attachments)
            list.archiveCard(id: card.id)
            XCTAssertTrue(try XCTUnwrap(list.archivedCards.first).isEditingLocked)
            list.restoreArchivedCard(id: card.id)
            XCTAssertEqual(list.cards, [normalizedCard])

            var owner =                                                         /* Owning collection or Week */
                PersonalCollection(title: "Protected owner", kind: .board)

            owner.lists = [list]

            try PersonalCollectionStore.saveChecked([owner], to: defaults)
            XCTAssertEqual(PersonalCollectionStore.load(from: defaults).first?.lists.first?.cards.first, normalizedCard)

            card.isEditingLocked = false

            XCTAssertFalse(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)).isEditingLocked)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLockedContentRejectsEditsAndAllowsOnlyAnUnchangedUnlock
    /// @brief      Protect locked content from stale editors and bulk completion clearing
    /// @details    Rejects title, completion, nested checklist, attachment, and unlock-with-edit
    ///             proposals. A pure unlock remains accepted, and clearing list checkmarks changes
    ///             only unlocked cards
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     XCTest fixture unwrapping failures
    ///
    func testLockedContentRejectsEditsAndAllowsOnlyAnUnchangedUnlock() throws
    {
        var locked = KanbanCard(                                                /* Read-only operation state */
            id: 1, word: "Protected", listTitle: "Tasks", isTitleChecked: true,
            checklists: [KanbanChecklist(title: "Steps", items: ["Retain this step"], completedItemIndices: [0])],
            attachments: [KanbanAttachment(exampleImage: .garden)], isEditingLocked: true)

        XCTAssertTrue(locked.acceptsContentUpdate(locked))

        var edited = locked     /* Snapshot after requested edits */

        edited.word = "Unexpected replacement"

        XCTAssertFalse(locked.acceptsContentUpdate(edited))

        edited.isEditingLocked = false

        XCTAssertFalse(locked.acceptsContentUpdate(edited))

        edited = locked
        edited.isTitleChecked = false

        XCTAssertFalse(locked.acceptsContentUpdate(edited))

        edited = locked
        edited.checklists = []

        XCTAssertFalse(locked.acceptsContentUpdate(edited))

        edited = locked
        edited.attachments = []

        XCTAssertFalse(locked.acceptsContentUpdate(edited))

        edited = locked
        edited.isEditingLocked = false

        XCTAssertTrue(locked.acceptsContentUpdate(edited))

        var editable =                                          /* Editable comparison fixture */
            locked.replacingLocation(id: 2, listTitle: "Tasks")

        editable.isEditingLocked = false

        let list             =                                                  /* Synthetic list fixture */
            KanbanList(id: 0, title: "Tasks", cards: [locked, editable])
        let (reset, cleared) = ListCheckmarkReset.reset(list)                   /* Reset cleared          */

        XCTAssertEqual(cleared.first, list.cards.first,
            "Reset must preserve the locked record after normal List initialization")
        XCTAssertFalse(try XCTUnwrap(cleared.last).isTitleChecked)

        var clearedList = list          /* Cleared list */

        clearedList.cards = cleared

        XCTAssertTrue(reset.canRestore(clearedList))

        var expectedRestored = list.cards       /* Expected restored */

        expectedRestored[1].editHistory = clearedList.cards[1].editHistory

        XCTAssertNil(clearedList.cards[0].editHistory,
            "Locked content must not gain a completion edit"
        )
        XCTAssertEqual(clearedList.cards[1].editHistory?.count, 1)
        XCTAssertEqual(reset.restoring(clearedList), expectedRestored)

        locked.isEditingLocked = false

        XCTAssertTrue(locked.acceptsContentUpdate(edited))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLockedCardAndNoteDetailsDoNotMountEditableTextInputs
    /// @brief      Render locked Cards and Notes for reading without opening editors or saving
    /// @details    Mounts both item kinds with body text, nested checklist content, and an attached
    ///             picture. The locked presentation must not contain enabled text fields or
    ///             editable text views, and rendering must never invoke the owner update callback
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     XCTest fixture setup or cancelled layout delays
    ///
    @MainActor
    func testLockedCardAndNoteDetailsDoNotMountEditableTextInputs() async throws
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
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testLockedCardAndNoteDetailsDoNotMountEditableTextInputs.descendants(_:)
        /// @brief      Collect hosted native views for input inspection
        /// @details    Includes the root and recursively traverses child views without assuming
        ///             private containers
        ///
        /// @param[in]  view  Native subtree to inspect
        ///
        /// @return     ([UIView]) root and all descendants in traversal order
        ///
        func descendants(_ view: UIView) -> [UIView]
        {
            [view] + view.subviews.flatMap(descendants)
        }


        for presentation in ItemPresentation.allCases
        {
            let card = KanbanCard(                                              /* Synthetic card fixture    */
                id: 3, word: "Protected writing", listTitle: "Projects",
                checklists: [KanbanChecklist(title: "Read these steps", items: ["Preserved action"])],
                attachments: [KanbanAttachment(exampleImage: .mountains)], descriptionOverride:
                    "The retained body",
                presentation: presentation, isEditingLocked: true)
            var saves = 0                                                       /* Number of requested saves */
            let host  = UIHostingController(                                    /* Synthetic SwiftUI host    */
                rootView: CardDetailView(
                    card: card, labelLibrary: .constant(.starter),
                    onTitleToggle:
                    {
                        _ in

                        saves += 1
                    }))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host

            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertFalse(descendants(host.view).compactMap
                {
                    $0 as? UITextField
                } .contains
                {
                    $0.isEnabled
                })
            XCTAssertFalse(descendants(host.view).compactMap
                {
                    $0 as? UITextView
                } .contains
                {
                    $0.isEditable
                })
            XCTAssertEqual(saves, 0)

            window.rootViewController = nil
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNoteCardSwitchPreservesTheCompleteRecord
    /// @brief      Change presentation without losing identity, metadata, or media references
    /// @details    Round-trips a populated Note, then switches it back to its original Card
    ///
    /// @return     (Void) records retained-content assertion failures
    ///
    /// @throws     Synthetic fixture encoding or decoding errors
    ///
    func testNoteCardSwitchPreservesTheCompleteRecord() throws
    {
        var original   = SampleData.lists[0].cards[0]                           /* Pre-operation value for preservation checks */
        let attachment = KanbanAttachment(                                      /* Owned attachment content                    */
            fileName: "synthetic-note-reference.jpg", mediaKind: .photo)        /* Attachment fixture under test               */

        original.descriptionOverride = "Synthetic idea\nA second paragraph."
        original.subtitleOverride = "Retained context"
        original.isTitleChecked = true
        original.startDate = Date(timeIntervalSince1970: 1200)
        original.dueDate = Date(timeIntervalSince1970: 2400)
        original.attachments = [attachment]
        original.coverAttachmentID = attachment.id
        original.comments = [KanbanComment(author: "Synthetic", body: "Retain this comment")]
        original.members = [.manual("Synthetic")]
        original.labelIDs = ["synthetic-label"]
        original.dismissedActivityIDs = ["addedCard"]

        var note = original     /* Note value under verification */

        note.presentation = .note

        let decoded = try JSONDecoder().decode(                 /* Decoded input value */
            KanbanCard.self, from: JSONEncoder().encode(note))          /* Decoded Card round-trip value */

        XCTAssertEqual(decoded, note)

        var restored = decoded          /* Restored value under verification */

        restored.presentation = .card

        XCTAssertEqual(restored, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRichTextFormattingPreservesSelectedRunsAndCardPersistence
    /// @brief      Verify selected-run rich-text formatting and retained content
    /// @details    Applies bold, italic, and color changes to the selected native text range,
    ///             checks unaffected writing and selection, and round-trips formatted Card and
    ///             comment content through Codable
    ///
    /// @return     (Void) records rich-text editing and persistence assertions
    ///
    /// @throws     Fixture setup, decoding, or checked creation errors propagate to XCTest
    ///
    @MainActor
    func testRichTextFormattingPreservesSelectedRunsAndCardPersistence() throws
    {
        var stored = "Before selected after"                                    /* Value loaded from persistence */
        let editor =                                                            /* Active editing surface        */
            RichTextEditor(placeholder: "Description", text: Binding(get:
                {
                    stored
                }, set:
                {
                    stored = $0
                }))
        let coordinator = editor.makeCoordinator()                              /* Native view lifecycle bridge  */
        let view        = UITextView()                                          /* View being rendered           */

        view.attributedText = PlanRichText.attributed(stored)
        view.selectedRange = NSRange(location: 7, length: 8)
        coordinator.view = view

        coordinator.toggle(.traitBold)
        coordinator.toggle(.traitItalic)
        coordinator.color("Blue")
        XCTAssertEqual(view.selectedRange, NSRange(location: 7, length: 8))
        XCTAssertEqual(PlanRichText.plain(stored), "Before selected after")

        let selected =                                                                  /* Current selection  */
            PlanRichText.attributed(stored).attributes(at: 7, effectiveRange: nil)
        let font     = try XCTUnwrap(selected[.font] as? UIFont)                        /* Resolved text font */

        XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitItalic))
        XCTAssertEqual(selected[NSAttributedString.Key("PlenactColor")] as? String, "Blue")
        XCTAssertFalse(
            (PlanRichText.attributed(stored).attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.fontDescriptor
            .symbolicTraits.contains(.traitBold) ?? true)

        var card =      /* Synthetic card fixture */
            KanbanList(id: 1, title: "Ideas", cards: []).makeItem(id: 2, title: "Formatted", description: stored)

        card.comments = [KanbanComment(author: "Alex", body: stored)]

        let decoded =                                                                   /* Decoded input value */
            try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

        XCTAssertEqual(decoded.descriptionOverride, stored)
        XCTAssertEqual(decoded.comments.first?.body, stored)
        XCTAssertTrue(NoteTextSharing.text(for: decoded).contains("Before selected after"))
        XCTAssertFalse(NoteTextSharing.text(for: decoded).contains(PlanRichText.prefix))
        coordinator.toggle(.traitBold)
        coordinator.toggle(.traitItalic)
        coordinator.color("Default")
        XCTAssertEqual(stored, "Before selected after")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRichTextEditorProvidesAccessibleKeyboardToolbar
    /// @brief      Verify rich text editor provides accessible keyboard toolbar
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `.constant`. Checks
    ///             `XCTAssertNotNil(controls.first(where: { $0.accessibilityLabel == "Font and
    ///             formatting" })?.menu)`; `XCTAssertEqual(text.text, "A multiline
    ///             description\nwith a second line")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testRichTextEditorProvidesAccessibleKeyboardToolbar() async throws
    {
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previousWindow = scene.windows.first(where: \.isKeyWindow)          /* Previous window        */
        let window         = UIWindow(windowScene: scene)                       /* Synthetic scene window */
        let host           = UIHostingController(                               /* Synthetic SwiftUI host */
            rootView: RichTextEditor(
                placeholder: "Description", text: .constant(
                    "A multiline description\nwith a second line"
                )))

        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;

            previousWindow?.makeKeyAndVisible()
        }

        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))


        ///
        /// @fcn        PlenactBoardDocumentTests.testRichTextEditorProvidesAccessibleKeyboardToolbar.editor(in:)
        /// @brief      Find editor in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UITextView. Returns the first
        ///             qualifying match, or nil when none is present
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (UITextView?) matching or resolved value, or nil when unavailable
        ///
        func editor(in view: UIView) -> UITextView?
        {
            if let text = view as? UITextView
            {
                return text
            }

            return view.subviews.lazy.compactMap
            {
                editor(in: $0)
            } .first
        }


        let text    = try XCTUnwrap(editor(in: host.view))                      /* Text being processed      */
        let toolbar =                                                           /* Available editor controls */
            try XCTUnwrap(text.inputAccessoryView as? PlenactKeyboardToolbar)


        ///
        /// @fcn        PlenactBoardDocumentTests.testRichTextEditorProvidesAccessibleKeyboardToolbar.buttons(in:)
        /// @brief      Find buttons in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UIButton. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIButton]) resulting values in the ordering described above
        ///
        func buttons(in view: UIView) -> [UIButton]
        {
            (view as? UIButton).map
            {
                [$0]
            }
            ?? view.subviews.flatMap
            {
                buttons(in: $0)
            }
        }


        let controls = buttons(in: toolbar)     /* Controls comparison fixture */

        XCTAssertEqual(
            controls.compactMap(\.accessibilityLabel),
            [
                                "Return from Card or Note", "Previous item in this list",
                                    "Next item in this list",
                                    "Undo text edit",
                                "Redo text edit", "Add attachment", "Add checklist",
                                    "Font and formatting",
                                    "Hide keyboard"
            ])
        XCTAssertNotNil(controls.first(where:
                {
                    $0.accessibilityLabel == "Font and formatting"
                })?.menu)
        XCTAssertEqual(text.text, "A multiline description\nwith a second line")
        XCTAssertGreaterThan(text.sizeThatFits(CGSize(width: 300, height: 1000)).height, 40)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRichTextTypingStylesAndLegacyText
    /// @brief      Verify rich text typing styles and legacy text
    /// @details    Exercises `editor.makeCoordinator`, `PlanRichText.attributed`,
    ///             `UIFont.preferredFont`. Checks `XCTAssertEqual(stored, "Legacy plain text 😊")`;
    ///             `XCTAssertTrue((view.typingAttributes[.font] as?
    ///             UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false)`
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    func testRichTextTypingStylesAndLegacyText()
    {
        var stored = "Legacy plain text 😊"                              /* Value loaded from persistence */
        let editor =                                                    /* Active editing surface        */
            RichTextEditor(placeholder: "Comment", text: Binding(get:
                {
                    stored
                }, set:
                {
                    stored = $0
                }))
        let coordinator = editor.makeCoordinator()                      /* Native view lifecycle bridge  */
        let view        = UITextView()                                  /* View being rendered           */

        view.attributedText = PlanRichText.attributed(stored)
        view.selectedRange = NSRange(location: view.textStorage.length, length: 0)
        view.typingAttributes = [.font: UIFont.preferredFont(forTextStyle: .body)]
        coordinator.view = view

        coordinator.toggle(.traitBold)
        coordinator.color("Purple")
        XCTAssertEqual(stored, "Legacy plain text 😊")
        XCTAssertTrue(
            (view.typingAttributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false)
        XCTAssertEqual(view.typingAttributes[NSAttributedString.Key("PlenactColor")] as? String,
            "Purple"
        )
        XCTAssertEqual(PlanRichText.encode(PlanRichText.attributed(stored)), stored)
        XCTAssertEqual(PlanRichText.plain("plenact-rich-v1:invalid"), "plenact-rich-v1:invalid")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testChecklistEditingStartsAfterExistingEmoji
    /// @brief      Typing should append without replacing existing text, including emoji
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks the focused
    ///             insertion point.
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testChecklistEditingStartsAfterExistingEmoji() async throws
    {
        let scene =                                                             /* Owning window scene     */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window        */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window  */
        var text     = "Cut or replace this item 😊"                             /* Text being processed    */
        var focused  = false                                                    /* Current focus selection */
        let host     = UIHostingController(                                     /* Synthetic SwiftUI host  */
            rootView: ChecklistTextField(
                text: Binding(get:
                    {
                        text
                    }, set:
                    {
                        text = $0
                    }),
                focus: Binding(get:
                    {
                        focused
                    }, set:
                    {
                        focused = $0
                    })))

        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        window.makeKeyAndVisible()
        defer
        {
            window.endEditing(true);

            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        host.view.layoutIfNeeded()


        ///
        /// @fcn        PlenactBoardDocumentTests.testChecklistEditingStartsAfterExistingEmoji.find(in:)
        /// @brief      Find find in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UITextField. Returns the first
        ///             qualifying match, or nil when none is present
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (UITextField?) matching or resolved value, or nil when unavailable
        ///
        func find(in view: UIView) -> UITextField?
        {
            if let field = view as? UITextField
            {
                return field
            }

            return view.subviews.lazy.compactMap
            {
                find(in: $0)
            } .first
        }


        let field = try XCTUnwrap(find(in: host.view))          /* Native input field */

        XCTAssertTrue(field.becomeFirstResponder())
        try await Task.sleep(for: .milliseconds(150))

        let selection = try XCTUnwrap(field.selectedTextRange)          /* Current selection state */

        XCTAssertTrue(selection.isEmpty)
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: selection.start), (text as NSString).length)
        XCTAssertEqual(field.text, text)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNotePresentationSurvivesPersonalPersistenceRenameAndArchive
    /// @brief      Retain Note choices in local active and archived content
    /// @details    Uses an isolated defaults suite and checks list defaults, bookmark IDs, and
    ///             renaming
    ///
    /// @return     (Void) records persistence/retention assertion failures
    ///
    /// @throws     Defaults setup, persistence, or Codable errors
    ///
    func testNotePresentationSurvivesPersonalPersistenceRenameAndArchive() throws
    {
        let suite    = "Plenact.NotePersistenceTests.\(UUID().uuidString)"      /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        var collection = PersonalCollection(            /* Synthetic collection fixture */
            title: "Synthetic ideas", kind: .list)      /* Collection state under verification */

        collection.lists[0].newItemPresentation = .note

        let note = collection.lists[0].makeItem(                                /* Note content record */
            id: 20, title: "Synthetic thought", description: "Retain body")     /* Newly created Note value */

        collection.lists[0].cards = [note]
        collection.savedCardIDs = [note.id]

        collection.lists[0].archiveCard(id: note.id)

        collection.rename(to: "Renamed ideas")

        XCTAssertEqual(collection.lists[0].newItemPresentation, .note)
        XCTAssertEqual(collection.lists[0].archivedCards[0].presentation, .note)
        XCTAssertEqual(collection.lists[0].archivedCards[0].listTitle, "Renamed ideas")

        try PersonalCollectionStore.saveChecked([collection], to: defaults)

        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), [collection])


        var restored = collection.lists[0]      /* Restored value under verification */

        restored.restoreArchivedCard(id: note.id)

        XCTAssertEqual(restored.cards[0].presentation, .note)
        XCTAssertEqual(restored.cards[0].attachments, note.attachments)
        XCTAssertEqual(collection.savedCardIDs, [note.id])

        let week = PersonalCollection.archivedWeekBoard(                /* Synthetic week fixture */
            lists: [restored], savedCardIDs: [note.id])         /* Archived weekly-board fixture    */
        let decoded = try JSONDecoder().decode(                         /* Decoded input value    */
            PersonalCollection.self, from: JSONEncoder().encode(week))          /* Decoded archived-week collection */

        XCTAssertEqual(decoded.lists[0], restored)
        XCTAssertEqual(restored.cards[0].createdAt, note.createdAt)
        XCTAssertNotNil(restored.cards[0].createdAt)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalListsDefaultNewItemsToNotesWithoutConvertingExistingRecords
    /// @brief      Use Note defaults for personal Lists while retaining existing content
    /// @details    Covers new and legacy List defaults, preserved Card records, and unchanged
    ///             personal Board defaults
    ///
    /// @return     (Void) records assertion failures for defaults and retained content
    ///
    func testPersonalListsDefaultNewItemsToNotesWithoutConvertingExistingRecords()
    {
        var collection = PersonalCollection(                                    /* Synthetic collection fixture */
            title: "Synthetic ideas", kind: .list)      /* Personal List receiving its default              */
        let existingCard = KanbanCard(                                          /* Existing card                */
            id: 20, word: "Keep this Card", listTitle: collection.title)        /* Existing Card content that must remain unchanged */

        XCTAssertEqual(collection.lists[0].newItemPresentation, .note)

        collection.lists[0].cards = [existingCard]
        collection.lists[0].newItemPresentation = .card

        collection.useNoteDefaultsForPersonalLists()

        XCTAssertEqual(collection.lists[0].newItemPresentation, .note)
        XCTAssertEqual(collection.lists[0].cards, [existingCard])
        XCTAssertEqual(collection.lists[0].makeItem(id: 21, title: "New thought").presentation, .note)

        var board = PersonalCollection(                 /* Board state under review */
            title: "Synthetic board", kind: .board)     /* Multi-list collection preserving configurable defaults */

        board.lists[0].newItemPresentation = .card

        board.useNoteDefaultsForPersonalLists()

        XCTAssertEqual(board.lists[0].newItemPresentation, .card)
    }
}


/// @section Purpose
///     Cover inline Note images and deferred writing saves with hosted synthetic editors
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testInlineNoteImageRoundTripsAtCursorWithOwnedMedia
    /// @brief      Verify image paste preserves cursor placement, owned attachments, and the
    ///             encoded Note body
    /// @details    Uses `try await verifyInlinePhoto(in: .note)`
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testInlineNoteImageRoundTripsAtCursorWithOwnedMedia() async throws
    {
        try await verifyInlinePhoto(in: .note)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInlineCardPhotoLayout
    /// @brief      Verify inline card photo layout
    /// @details    Uses `try await verifyInlinePhoto(in: .card)`
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testInlineCardPhotoLayout() async throws
    {
        try await verifyInlinePhoto(in: .card)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInlinePhotoMetadata
    /// @brief      Verify inline photo metadata
    /// @details    Checks `PlanRichText.runs`, `restored.alignment` and `restored.fraction` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testInlinePhotoMetadata() throws
    {
        let legacy = PlanInlineImageAttachment(fileName: "legacy.png")
        let old = PlanRichText.encode(legacy.richValue)
        XCTAssertNil(PlanRichText.runs(old)?.first?.imageWidth)
        let photo = PlanInlineImageAttachment(fileName: "legacy.png", fraction: 0.37, alignment: "right")
        let rich = NSMutableAttributedString(attributedString: legacy.richValue)
        rich.append(NSAttributedString(string: "\n"))
        rich.append(photo.richValue)
        let text = PlanRichText.attributed(PlanRichText.encode(rich))
        let restored = try XCTUnwrap(text.attribute(.attachment, at: 2, effectiveRange: nil) as? PlanInlineImageAttachment)
        XCTAssertEqual(restored.alignment, "right")
        XCTAssertEqual(restored.fraction, 0.37)
        restored.fit(width: 200)
        XCTAssertEqual(restored.bounds.width, 74, accuracy: 0.01)
        restored.fit(width: 400)
        XCTAssertEqual(restored.bounds.width, 148, accuracy: 0.01)
        XCTAssertNil((text.attribute(.attachment, at: 0, effectiveRange: nil) as? PlanInlineImageAttachment)?.fraction)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.verifyInlinePhoto(in:)
    /// @brief      Verify inline photo
    /// @details    Uses `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`
    ///             and `window.makeKeyAndVisible`
    ///
    /// @param[in]  presentation  Presentation (ItemPresentation)
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in verifyInlinePhoto
    ///
    @MainActor
    private func verifyInlinePhoto(in presentation: ItemPresentation) async throws
    {
        let note = KanbanCard(id: 905, word: "Image paste test", listTitle: "Test", checklists: [],
                              descriptionOverride: "Before after", presentation: presentation)
        var saved = note
        let host = UIHostingController(rootView: CardDetailView(card: note, onTitleToggle: { saved = $0 }))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
            try? CardAttachmentStore.removeDeletedFiles(Set((saved.attachments ?? []).flatMap(\.storedFileNames)), keeping: [])
        }
        try await Task.sleep(for: .milliseconds(300))
        host.view.layoutIfNeeded()

        ///
        /// @fcn        PlenactBoardDocumentTests.verifyInlinePhoto.findBody(in:)
        /// @brief      Find the hosted rich-text editor used for inline-image assertions
        /// @details    Uses `view.subviews.compactMap`
        ///
        /// @param[in]  view  Root native view to inspect or use for gesture coordinates
        ///
        /// @return     (PlanRichTextView?) Rich-text editor, or nil when it is not present in the
        ///             hierarchy
        ///
        func findBody(in view: UIView) -> PlanRichTextView?
        {
            if let body = view as? PlanRichTextView, body.pasteImages != nil { return body }
            return view.subviews.compactMap { findBody(in: $0) }.first
        }


        let editor = try XCTUnwrap(findBody(in: host.view))
        let board = UIPasteboard.withUniqueName()
        editor.imagePasteboard = board
        let image = UIGraphicsImageRenderer(size: CGSize(width: 500, height: 100)).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 500, height: 100))
        }
        board.image = image
        editor.becomeFirstResponder()
        editor.selectedRange = NSRange(location: 7, length: 0)
        XCTAssertTrue(editor.canPerformAction(#selector(UIResponderStandardEditActions.paste(_:)), withSender: nil))
        editor.paste(nil)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(PlanRichText.plain(saved.descriptionOverride ?? ""), "Before [Image]after")
        let file = try XCTUnwrap(PlanRichText.runs(saved.descriptionOverride ?? "")?.compactMap(\.imageFileName).first)
        XCTAssertTrue(saved.attachments?.contains(where: { $0.fileName == file }) == true)
        let reopened = PlanRichText.attributed(saved.descriptionOverride ?? "")
        let attachment = try XCTUnwrap(reopened.attribute(.attachment, at: 7, effectiveRange: nil) as? PlanInlineImageAttachment)
        XCTAssertEqual(attachment.fileName, file)
        XCTAssertNotNil(attachment.image)
        XCTAssertEqual(editor.selectedRange.location, 8)
        let undo = try XCTUnwrap(editor.undoManager)
        if presentation == .card
        {
            ///
            /// @fcn        PlenactBoardDocumentTests.verifyInlinePhoto.waitForPresentation(_:)
            /// @brief      Handle wait for presentation for verifyInlinePhoto
            /// @details    Uses `host.presentedViewController` and `Task.sleep`
            ///
            /// @param[in]  visible  Visible (Bool)
            ///
            /// @return     (Void) No return value
            ///
            /// @throws     Propagates errors from the throwing calls in waitForPresentation
            ///
            func waitForPresentation(_ visible: Bool) async throws
            {
                for _ in 0..<100
                {
                    if let controller = host.presentedViewController
                    {
                        if visible, !controller.isBeingPresented, controller.transitionCoordinator == nil,
                           controller.viewIfLoaded?.window != nil { return }
                    }
                    else if !visible { return }
                    try await Task.sleep(for: .milliseconds(50))
                }
                XCTFail("Photo presentation did not settle")
            }


            editor.editPhoto(at: 7)
            try await waitForPresentation(true)
            let panel = try XCTUnwrap(host.presentedViewController)
            XCTAssertTrue(panel.view.window === window)
            host.dismiss(animated: false)
            try await waitForPresentation(false)
            editor.chooseInlinePhoto()
            try await waitForPresentation(true)
            let picker = try XCTUnwrap(host.presentedViewController as? PHPickerViewController)
            editor.picker(picker, didFinishPicking: [])
            try await waitForPresentation(false)
            XCTAssertNil(host.presentedViewController)
            XCTAssertEqual(PlanRichText.plain(saved.descriptionOverride ?? ""), "Before [Image]after")
            editor.becomeFirstResponder()
            editor.updatePhoto(at: 7, fraction: 0.35, alignment: "center")
            try await Task.sleep(for: .milliseconds(200))
            let encoded = try XCTUnwrap(saved.descriptionOverride)
            XCTAssertEqual(PlanRichText.plain(encoded), "Before \n[Image]\nafter")
            let body = PlanRichText.attributed(encoded)
            let photo = try XCTUnwrap(body.attribute(.attachment, at: 8, effectiveRange: nil) as? PlanInlineImageAttachment)
            XCTAssertEqual(photo.fileName, file)
            XCTAssertEqual(photo.fraction, 0.35)
            XCTAssertEqual(photo.alignment, "center")
            photo.fit(width: 200)
            XCTAssertEqual(photo.bounds.height, 14, accuracy: 0.1)
            editor.layoutIfNeeded()
            let rect = editor.layoutManager.boundingRect(forGlyphRange: NSRange(location: 8, length: 1),
                                                        in: editor.textContainer)
            XCTAssertEqual(editor.photoIndex(at: CGPoint(x: rect.midX, y: rect.midY + editor.textContainerInset.top)), 8)
            editor.updatePhoto(at: 8, fraction: nil, alignment: nil, remove: true)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertFalse(PlanRichText.plain(saved.descriptionOverride ?? "").contains("[Image]"))
            XCTAssertTrue(saved.attachments?.contains(where: { $0.fileName == file }) == true)
            undo.undo()
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(PlanRichText.plain(saved.descriptionOverride ?? ""), "Before \n[Image]\nafter")
            return
        }
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(PlanRichText.plain(saved.descriptionOverride ?? ""), "Before after")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInlineImagePasteFailurePreservesTextAndSelection
    /// @brief      Verify a rejected image paste preserves the Note's original writing and cursor
    ///             selection
    /// @details    Checks that `requested` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testInlineImagePasteFailurePreservesTextAndSelection() throws
    {
        let editor = PlanRichTextView()
        editor.attributedText = NSAttributedString(string: "Keep 😀 this")
        let selection = NSRange(location: 8, length: 0)
        editor.selectedRange = selection
        let board = UIPasteboard.withUniqueName()
        board.image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        editor.imagePasteboard = board
        var requested = false
        editor.pasteImages = { _, body, range in
            requested = true
            XCTAssertEqual(body.string, "Keep 😀 this")
            XCTAssertEqual(range, selection)
            return nil
        }
        editor.paste(nil)
        XCTAssertTrue(requested)
        XCTAssertEqual(editor.text, "Keep 😀 this")
        XCTAssertEqual(editor.selectedRange, selection)
    }
}


/// @section Purpose
///     Cover inline Note images and deferred writing saves with hosted synthetic editors
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTextSaveSchedulerFlushCancelAndFailureRetry
    /// @brief      Verify explicit text-save flush, cancellation, and retry after a rejected save
    /// @details    Checks that `values.isEmpty` is true and `saves.hasPending` is false
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testTextSaveSchedulerFlushCancelAndFailureRetry() async throws
    {
        let saves = TextEditSaveScheduler(quietDelay: .seconds(10), maximumDelay: .seconds(20))
        defer { saves.cancel() }
        var values: [String] = []
        saves.schedule { values.append("old"); return true }
        saves.schedule { values.append("latest"); return true }
        XCTAssertTrue(values.isEmpty)
        XCTAssertTrue(saves.flush())
        XCTAssertEqual(values, ["latest"])
        XCTAssertFalse(saves.hasPending)
        saves.schedule { values.append("must not resurrect a deleted item"); return true }
        saves.cancel()
        XCTAssertTrue(saves.flush())
        XCTAssertEqual(values, ["latest"])
        var accepts = false
        saves.schedule { if accepts { values.append("retried") }; return accepts }
        XCTAssertFalse(saves.flush())
        XCTAssertTrue(saves.hasPending)
        accepts = true
        XCTAssertTrue(TextEditSaveScheduler.flushAll())
        XCTAssertEqual(values, ["latest", "retried"])
        XCTAssertFalse(saves.hasPending)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTextSaveSchedulerQuietPeriodAndContinuousTypingCheckpoint
    /// @brief      Verify both quiet-period saving and checkpoints during continuous typing
    /// @details    Checks that `committed.isEmpty` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testTextSaveSchedulerQuietPeriodAndContinuousTypingCheckpoint() async throws
    {
        let saves = TextEditSaveScheduler(quietDelay: .milliseconds(100),
                                         maximumDelay: .milliseconds(250))
        defer { saves.cancel() }
        var committed: [Int] = []
        for value in 0..<3
        {
            saves.schedule { committed.append(value); return true }
            try await Task.sleep(for: .milliseconds(15))
        }
        XCTAssertTrue(committed.isEmpty)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(committed, [2])
        for value in 0..<12
        {
            saves.schedule { committed.append(value + 10); return true }
            try await Task.sleep(for: .milliseconds(35))
        }
        XCTAssertGreaterThan(committed.count, 1, "Continuous typing must checkpoint before stopping")
        XCTAssertTrue(saves.flush())
        XCTAssertEqual(committed.last, 21)
        let count = committed.count
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(committed.count, count, "Flushed timers must not publish stale snapshots")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNoteBodyTypingBatchesUpdatesAndFlushesWhenEditorLeaves
    /// @brief      Verify Note typing is batched and pending writing is flushed when the editor
    ///             leaves
    /// @details    Checks that `accepted.isEmpty` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testNoteBodyTypingBatchesUpdatesAndFlushesWhenEditorLeaves() async throws
    {
        let note = KanbanCard(id: 909, word: "Typing", listTitle: "Test", checklists: [],
                              descriptionOverride: "", subtitleOverride: "", presentation: .note)
        var accepted: [KanbanCard] = []
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: AnyView(
            CardDetailView(card: note, onTitleToggle: { accepted.append($0) })))
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(200))

        ///
        /// @fcn        PlenactBoardDocumentTests.testNoteBodyTypingBatchesUpdatesAndFlushesWhenEditorLeaves.find(_:)
        /// @brief      Find the hosted text input needed for this editing regression
        /// @details    Uses `view.subviews.compactMap`
        ///
        /// @param[in]  view  Root native view to inspect or use for gesture coordinates
        ///
        /// @return     (PlanRichTextView?) Matching text input, or nil when absent
        ///
        func find(_ view: UIView) -> PlanRichTextView?
        {
            if let editor = view as? PlanRichTextView, editor.pasteImages != nil { return editor }
            return view.subviews.compactMap(find).first
        }


        let body = try XCTUnwrap(find(host.view))
        for text in ["H", "He", "Hello"]
        {
            body.attributedText = NSAttributedString(string: text)
            body.delegate?.textViewDidChange?(body)
            try await Task.sleep(for: .milliseconds(35))
        }
        XCTAssertTrue(accepted.isEmpty, "Typing must not submit full records per character")
        host.rootView = AnyView(Color.clear)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(accepted.count, 1)
        XCTAssertEqual(PlanRichText.plain(accepted.last?.descriptionOverride ?? ""), "Hello")
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(accepted.count, 1)
    }
}


/// @section Purpose
///     Cover inline Note images and deferred writing saves with hosted synthetic editors
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testContinuousTypingCheckpointsShareRevisionWithoutMergingCompletion
    /// @brief      Verify continuous writing shares a revision while completion remains a separate
    ///             action
    /// @details    Checks `second.revisions.count` and `completed.revisions.count` against the
    ///             expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testContinuousTypingCheckpointsShareRevisionWithoutMergingCompletion() throws
    {
        let time = Date()
        var initial = KanbanCard(id: 1, word: "Draft", listTitle: "Test", checklists: [],
                                 descriptionOverride: "")
        initial.isTitleChecked = false
        var first = initial
        first.descriptionOverride = "First checkpoint"
        first = first.recordingEdits(from: initial, at: time)
        var second = first
        second.descriptionOverride = "Second checkpoint"
        second = second.recordingEdits(from: first, at: time.addingTimeInterval(2.25))
        XCTAssertEqual(second.revisions.count, 1)
        var completed = second
        completed.isTitleChecked = true
        completed = completed.recordingEdits(from: second, at: time.addingTimeInterval(2.5))
        XCTAssertEqual(completed.revisions.count, 2)
    }
}


/// @section Purpose
///     Cover inline Note images and deferred writing saves with hosted synthetic editors
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testChecklistItemTypingBatchesAndFlushesOnExit
    /// @brief      Verify checklist-item writing is batched and flushed when its editor exits
    /// @details    Checks that `accepted.isEmpty` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testChecklistItemTypingBatchesAndFlushesOnExit() async throws
    {
        var card = KanbanCard(id: 910, word: "Checklist typing", listTitle: "Test",
            checklists: [KanbanChecklist(title: "Steps", items: ["Initial"])],
            descriptionOverride: "", subtitleOverride: "")
        card.sectionLayout = CardSectionLayout(order: [.checklists],
            hidden: [.quickActions, .media, .details, .description, .activity])
        var accepted: [KanbanCard] = []
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: AnyView(
            CardDetailView(card: card, onTitleToggle: { accepted.append($0) })))
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(250))

        ///
        /// @fcn        PlenactBoardDocumentTests.testChecklistItemTypingBatchesAndFlushesOnExit.find(_:)
        /// @brief      Find the hosted text input needed for this editing regression
        /// @details    Uses `view.subviews.compactMap`
        ///
        /// @param[in]  view  Root native view to inspect or use for gesture coordinates
        ///
        /// @return     (UITextField?) Matching text input, or nil when absent
        ///
        func find(_ view: UIView) -> UITextField?
        {
            if let field = view as? UITextField, field.text == "Initial" { return field }
            return view.subviews.compactMap(find).first
        }


        let field = try XCTUnwrap(find(host.view))
        for text in ["N", "Ne", "New step"]
        {
            field.text = text
            field.sendActions(for: .editingChanged)
            try await Task.sleep(for: .milliseconds(35))
        }
        XCTAssertTrue(accepted.isEmpty)
        host.rootView = AnyView(Color.clear)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(accepted.count, 1)
        XCTAssertEqual(accepted.last?.checklists.first?.items.first?.title, "New step")
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(accepted.count, 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testChecklistTypingGroupsRevisionsWithoutGroupingCheckmarks
    /// @brief      Verify checklist writing revisions coalesce without grouping independent
    ///             checkmark changes
    /// @details    Checks `second.hasOnlyWritingChanges`, `second.revisions.count` and
    ///             `checked.hasOnlyWritingChanges` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testChecklistTypingGroupsRevisionsWithoutGroupingCheckmarks() throws
    {
        let now = Date()
        let initial = KanbanCard(id: 1, word: "List", listTitle: "Test",
            checklists: [KanbanChecklist(title: "Steps", items: ["Initial"])])

        ///
        /// @fcn        PlenactBoardDocumentTests.testChecklistTypingGroupsRevisionsWithoutGroupingCheckmarks.replacing(_:title:completed:)
        /// @brief      Return a Card with the fixture checklist title and completion state replaced
        /// @details    Sets `result`, `old` and `item` before returning
        ///
        /// @param[in]  card       Complete Card or Note record
        /// @param[in]  title      Replacement fixture checklist title
        /// @param[in]  completed  Replacement checklist-item completion state
        ///
        /// @return     (KanbanCard) Updated fixture Card with the requested checklist values
        ///
        func replacing(_ card: KanbanCard, title: String, completed: Bool) -> KanbanCard
        {
            var result = card
            let old = card.checklists[0]
            var item = old.items[0]
            item.title = title
            item.isCompleted = completed
            result.checklists = [KanbanChecklist(id: old.id, title: old.title, items: [item])]
            return result
        }


        let first = replacing(initial, title: "First", completed: false)
            .recordingEdits(from: initial, at: now)
        let second = replacing(first, title: "Second", completed: false)
            .recordingEdits(from: first, at: now.addingTimeInterval(2.25))
        XCTAssertTrue(second.hasOnlyWritingChanges(from: first))
        XCTAssertEqual(second.revisions.count, 1)
        let checked = replacing(second, title: "Second", completed: true)
            .recordingEdits(from: second, at: now.addingTimeInterval(2.5))
        XCTAssertFalse(checked.hasOnlyWritingChanges(from: second))
        XCTAssertEqual(checked.revisions.count, 2)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionLegacyAndRoundTrip
    /// @brief      Verify legacy checked items never receive an invented completion timestamp on
    ///             decode
    /// @details    Checks that `card.currentCompletion` is nil and
    ///             `card.currentCompletion?.completedAt` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionReflectionLegacyAndRoundTrip() throws
    {
        var card = KanbanCard(id: 501, word: "Synthetic", listTitle: "Today", isTitleChecked: true,
                              checklists: [])
        let legacy = try JSONEncoder().encode(card)
        XCTAssertFalse(String(decoding: legacy, as: UTF8.self).contains("completionEvents"))
        card = try JSONDecoder().decode(KanbanCard.self, from: legacy)
        XCTAssertNil(card.currentCompletion)
        XCTAssertTrue(card.setCompletionReflection(eventID: nil, rating: 4, text: "  Felt good  "))
        XCTAssertNil(card.currentCompletion?.completedAt)
        XCTAssertEqual(card.currentCompletion?.reflection, "Felt good")
        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self,
                                               from: JSONEncoder().encode(card)), card)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionReopenRetainsEarlierExperience
    /// @brief      Verify completion cycles remain distinct and movement preserves every retained
    ///             experience
    /// @details    Checks that `first.completedAt` is present and `card.currentCompletion` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionReflectionReopenRetainsEarlierExperience() throws
    {
        var card = KanbanCard(id: 502, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let first = try XCTUnwrap(card.currentCompletion)
        XCTAssertNotNil(first.completedAt)
        XCTAssertTrue(card.setCompletionReflection(eventID: first.id, rating: 5, text: "Finished"))
        card.isTitleChecked = true
        XCTAssertEqual(card.completionEvents?.count, 1)
        card.isTitleChecked = false
        XCTAssertNil(card.currentCompletion)
        XCTAssertEqual(card.completionEvents?.first?.reflection, "Finished")
        card.isTitleChecked = true
        let second = try XCTUnwrap(card.currentCompletion)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertNil(second.rating)
        XCTAssertNil(second.reflection)
        XCTAssertFalse(card.setCompletionReflection(eventID: first.id, rating: 1, text: "Stale"))
        XCTAssertEqual(card.replacingLocation(id: 900, listTitle: "Elsewhere").completionEvents,
                       card.completionEvents)
        let list = KanbanList(id: 1, title: "Today", cards: [card])
        let (undo, cleared) = ListCheckmarkReset.reset(list)
        var resetList = list
        resetList.cards = cleared
        let restored = try XCTUnwrap(undo.restoring(resetList)?.first)
        XCTAssertEqual(restored.completionEvents, card.completionEvents)
        XCTAssertTrue(restored.isTitleChecked)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionValidationAndClearing
    /// @brief      Optional rating and text are independent; locked, invalid, and stale drafts are
    ///             rejected
    /// @details    Checks that `card.currentCompletion?.rating` is nil and
    ///             `card.currentCompletion?.reflection` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionReflectionValidationAndClearing() throws
    {
        var card = KanbanCard(id: 503, word: "Synthetic", listTitle: "Today", checklists: [])
        XCTAssertFalse(card.setCompletionReflection(eventID: nil, rating: 4, text: "Not completed"))
        card.isTitleChecked = true
        let event = try XCTUnwrap(card.currentCompletion)
        XCTAssertFalse(card.setCompletionReflection(eventID: event.id,
                                                    rating: 0, text: "Bad rating"))
        XCTAssertFalse(card.setCompletionReflection(eventID: event.id,
                                                    rating: 6, text: "Bad rating"))
        XCTAssertFalse(card.setCompletionReflection(eventID: event.id, rating: nil,
                                                    text: String(repeating: "x", count: 2_001)))
        XCTAssertTrue(card.setCompletionReflection(eventID: event.id, rating: nil, text: "A note"))
        XCTAssertNil(card.currentCompletion?.rating)
        card.isEditingLocked = true
        XCTAssertFalse(card.setCompletionReflection(eventID: event.id, rating: 2, text: "Locked"))
        card.isEditingLocked = false
        XCTAssertTrue(card.setCompletionReflection(eventID: event.id, rating: 3, text: " "))
        XCTAssertNil(card.currentCompletion?.reflection)
        XCTAssertTrue(card.setCompletionReflection(eventID: event.id, rating: nil, text: ""))
        XCTAssertEqual(card.currentCompletion?.completedAt, event.completedAt)
        XCTAssertEqual(card.currentCompletion?.id, event.id)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionRejectsCorruptRating
    /// @brief      Invalid persisted ratings are rejected instead of silently normalized
    /// @details    Checks `JSONDecoder` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionReflectionRejectsCorruptRating() throws
    {
        let event = ItemCompletionEvent(completedAt: .now)
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(event))
                               as? [String: Any])
        raw["rating"] = 9
        XCTAssertThrowsError(try JSONDecoder().decode(ItemCompletionEvent.self,
            from: JSONSerialization.data(withJSONObject: raw)))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionTemplateStartsFresh
    /// @brief      Captured routines must not copy completion feedback, even through revision
    ///             payloads
    /// @details    Checks that `copied.isTitleChecked` is false and `copied.completionEvents` is
    ///             nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionReflectionTemplateStartsFresh() throws
    {
        let date = Date.now
        var week = DatedPlanningWeek.make(for: date)
        let id = try XCTUnwrap(week.dayListIDs[PlanningDate.key(date)])
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == id })
        let original = KanbanCard(id: 504, word: "Synthetic", listTitle: "Today", checklists: [])
        var card = original
        card.isTitleChecked = true
        XCTAssertTrue(card.setCompletionReflection(eventID: card.currentCompletion?.id,
                                                    rating: 4, text: "Private experience"))
        card = card.recordingEdits(from: original)
        week.collection.lists[index].cards = [card]
        let template = try PlanningRoutineTemplate.capture(name: "Synthetic", week: week,
                                                           calendar: .current)
        let copied = try XCTUnwrap(template.collection.lists.flatMap(\.cards).first)
        XCTAssertFalse(copied.isTitleChecked)
        XCTAssertNil(copied.completionEvents)
        XCTAssertNil(copied.editHistory)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(template), as: UTF8.self)
            .contains("Private experience"))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionDetailSaveAndFailure
    /// @brief      The real detail save boundary preserves other fields and propagates owner save
    ///             failures
    /// @details    Checks that `saved` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletionReflectionDetailSaveAndFailure() throws
    {
        var card = KanbanCard(id: 505, word: "Synthetic Note", listTitle: "Today", checklists: [],
                              descriptionOverride: "Retained body", presentation: .note)
        card.isTitleChecked = true
        let event = try XCTUnwrap(card.currentCompletion)
        var saved: KanbanCard?
        let editor = CardDetailView(card: card, onSaveChecked: { saved = $0; return true })
        XCTAssertFalse(editor.saveCompletionReflection(event.id, 4, "Not approved"))
        XCTAssertNil(saved)
        editor.completedEditingSession.approve()
        XCTAssertTrue(editor.saveCompletionReflection(event.id, 4, "A good experience"))
        let result = try XCTUnwrap(saved)
        XCTAssertEqual(result.currentCompletion?.rating, 4)
        XCTAssertEqual(result.currentCompletion?.id, event.id)
        XCTAssertEqual(result.currentCompletion?.completedAt, event.completedAt)
        XCTAssertEqual(result.descriptionOverride, card.descriptionOverride)
        XCTAssertEqual(result.presentation, .note)
        let accepted = result.recordingEdits(from: card)
        XCTAssertEqual(accepted.editHistory, result.editHistory)
        let failed = CardDetailView(card: card, onSaveChecked: { _ in false })
        failed.completedEditingSession.approve()
        XCTAssertFalse(failed.saveCompletionReflection(event.id, 2, "Keep my draft"))
        XCTAssertEqual(failed.lastSavedHistoryCard, card)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionReflectionPortableHistoryPreservesContext
    /// @brief      The existing opaque history payload preserves reflections without adding a
    ///             schema field
    /// @details    Checks that `reopened.editHistory` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletionReflectionPortableHistoryPreservesContext() throws
    {
        var card = KanbanCard(id: 506, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let raw = try JSONSerialization.jsonObject(with: JSONEncoder().encode(card))
        XCTAssertNoThrow(try MigrationContentGuard.check(raw, type: "KanbanCard"))
        let object = try XCTUnwrap(raw as? [String: Any])
        XCTAssertNil(object["completionEvents"])
        let history = try XCTUnwrap(card.persistedHistory())
        for _ in 0..<10 { XCTAssertEqual(try card.persistedHistory(), history) }
        XCTAssertEqual(history.last?.changes.first?.field, "plenact.completionEvents.v1")
        let portable = try PortableEditedExport.historyValue(history)
        XCTAssertFalse(portable is NSNull)
        let identity = UUID().uuidString.lowercased()
        let bridge = try PortableEditableContent(records: [[
            "id": identity, "workspace_id": UUID().uuidString.lowercased(),
            "record_type": "card", "user_data_model_version": "1.0"
        ]], assetFiles: [:])
        var reconstructed = object
        reconstructed["editHistory"] = try bridge.history(portable)
        let reopened = try JSONDecoder().decode(KanbanCard.self,
            from: JSONSerialization.data(withJSONObject: reconstructed))
        XCTAssertEqual(reopened, card)
        XCTAssertNil(reopened.editHistory)
        card.editHistory = []
        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self,
                                                from: JSONEncoder().encode(card)), card)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionSuggestionRequiresNewAcceptedCompletion
    /// @brief      Existing checkmarks, unchecked items, dividers, and locked items do not raise
    ///             invitations
    /// @details    Checks `CompletionReflectionRequest` and `request.id` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionSuggestionRequiresNewAcceptedCompletion() throws
    {
        let before = KanbanCard(id: 701, word: "Synthetic", listTitle: "Today", checklists: [])
        var after = before
        XCTAssertNil(CompletionReflectionRequest(before: before, after: after, listID: 1))
        after.isTitleChecked = true
        let request = try XCTUnwrap(CompletionReflectionRequest(before: before, after: after, listID: 1))
        XCTAssertEqual(request.id, after.currentCompletion?.id)
        XCTAssertNil(CompletionReflectionRequest(before: after, after: after, listID: 1))
        XCTAssertNil(CompletionReflectionRequest(before: after, after: before, listID: 1))
        after.isEditingLocked = true
        XCTAssertNil(CompletionReflectionRequest(before: before, after: after, listID: 1))
        after.isEditingLocked = false
        after.isDivider = true
        XCTAssertNil(CompletionReflectionRequest(before: before, after: after, listID: 1))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionSuggestionMergesLiveContentAndRejectsStaleRequest
    /// @brief      An invitation merges into current content and rejects a newer completion or
    ///             missing item
    /// @details    Checks `request.save`, `lists` and `request.card` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletionSuggestionMergesLiveContentAndRejectsStaleRequest() throws
    {
        let before = KanbanCard(id: 702, word: "Synthetic", listTitle: "Today", checklists: [])
        var after = before
        after.isTitleChecked = true
        let request = try XCTUnwrap(CompletionReflectionRequest(before: before, after: after, listID: 2))
        var lists = [KanbanList(id: 2, title: "Today", cards: [after])]
        lists[0].cards[0].word = "Latest title"
        XCTAssertTrue(request.save(in: &lists, eventID: request.id, rating: 4, text: "Went well"))
        XCTAssertEqual(lists[0].cards[0].word, "Latest title")
        XCTAssertEqual(lists[0].cards[0].currentCompletion?.reflection, "Went well")
        lists[0].cards[0].isTitleChecked = false
        XCTAssertNil(request.card(in: lists)?.currentCompletion)
        let unchecked = lists
        XCTAssertFalse(request.save(in: &lists, eventID: request.id, rating: 2, text: "Stale"))
        XCTAssertEqual(lists, unchecked)
        lists[0].cards[0].isTitleChecked = true
        let repeated = lists
        XCTAssertFalse(request.save(in: &lists, eventID: request.id, rating: 2, text: "Stale"))
        XCTAssertEqual(lists, repeated)
        XCTAssertNil(request.card(in: []))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionSuggestionRejectsReadOnlyOwnerBinding
    /// @brief      A failed owner binding cannot report a successful reflection save
    /// @details    Checks `request.save` and `original` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletionSuggestionRejectsReadOnlyOwnerBinding() throws
    {
        let before = KanbanCard(id: 703, word: "Synthetic", listTitle: "Today", checklists: [])
        var after = before
        after.isTitleChecked = true
        let request = try XCTUnwrap(CompletionReflectionRequest(before: before, after: after, listID: 3))
        let original = [KanbanList(id: 3, title: "Today", cards: [after])]
        XCTAssertFalse(request.save(in: .constant(original), eventID: request.id,
                                     rating: 5, text: "Keep draft"))
        XCTAssertNil(original[0].cards[0].currentCompletion?.rating)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCombinedCompletionUndoRetainsReflectionAndInvalidatesInvitation
    /// @brief      Undo from the combined notice changes completion only and retains its recorded
    ///             experience
    /// @details    Checks `request.save`, `undo.undo` and `lists` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCombinedCompletionUndoRetainsReflectionAndInvalidatesInvitation() throws
    {
        let before = KanbanCard(id: 801, word: "Synthetic", listTitle: "Today", checklists: [])
        var completed = before
        completed.isTitleChecked = true
        let request = try XCTUnwrap(CompletionReflectionRequest(
            before: before, after: completed, listID: 8))
        var lists = [KanbanList(id: 8, title: "Today", cards: [completed])]
        var undo = FocusCompletionUndoHistory()
        undo.record(before, listID: 8)
        XCTAssertTrue(request.save(in: &lists, eventID: request.id, rating: 4, text: "Went well"))
        XCTAssertTrue(undo.undo(in: &lists))
        XCTAssertFalse(lists[0].cards[0].isTitleChecked)
        XCTAssertNil(request.card(in: lists)?.currentCompletion)
        XCTAssertEqual(lists[0].cards[0].completionEvents?.last?.reflection, "Went well")
        let retained = lists
        undo.expire()
        XCTAssertEqual(lists, retained)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityCompletionReflectionsUseSavedEventsWithoutDuplicates
    /// @brief      Activity shows saved feedback once per completion, newest first, even after
    ///             reopening
    /// @details    Checks that `card.completionReflections.isEmpty` is true and
    ///             `reopened.currentCompletion` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testActivityCompletionReflectionsUseSavedEventsWithoutDuplicates() throws
    {
        var card = KanbanCard(id: 901, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        XCTAssertTrue(card.completionReflections.isEmpty)
        let first = try XCTUnwrap(card.currentCompletion)
        XCTAssertTrue(card.setCompletionReflection(eventID: first.id, rating: 4, text: "Went well"))
        XCTAssertTrue(card.setCompletionReflection(eventID: first.id, rating: 5, text: "Updated context"))
        XCTAssertEqual(card.completionReflections.count, 1)
        XCTAssertEqual(card.completionReflections.first?.completedAt, first.completedAt)
        card.isTitleChecked = false
        card.isTitleChecked = true
        let second = try XCTUnwrap(card.currentCompletion)
        XCTAssertTrue(card.setCompletionReflection(eventID: second.id, rating: nil, text: "Text only"))
        card.isTitleChecked = false
        let reopened = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(reopened.completionReflections.map(\.id), [second.id, first.id])
        XCTAssertEqual(reopened.completionReflections.first?.reflection, "Text only")
        XCTAssertEqual(reopened.completionReflections.last?.rating, 5)
        XCTAssertEqual(reopened.completionReflections.last?.reflection, "Updated context")
        XCTAssertEqual(reopened.completionReflections.last?.completedAt, first.completedAt)
        XCTAssertNil(reopened.currentCompletion)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testUncheckingCompletionRecordsActivityWithoutLosingReflection
    /// @brief      Each uncheck is dated, retained with its completion, and shown once in Activity
    /// @details    Checks that `card.currentCompletion?.reopenedAt` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUncheckingCompletionRecordsActivityWithoutLosingReflection() throws
    {
        var card = KanbanCard(id: 902, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let first = try XCTUnwrap(card.currentCompletion)
        XCTAssertTrue(card.setCompletionReflection(eventID: first.id, rating: 4, text: "Went well"))
        card.isTitleChecked = false
        let reopenedAt = try XCTUnwrap(card.completionEvents?.last?.reopenedAt)
        card.isTitleChecked = false
        XCTAssertEqual(card.completionEvents?.last?.reopenedAt, reopenedAt)
        XCTAssertEqual(card.completionActivity.map(\.kind), [.markedIncomplete, .reflection])
        XCTAssertEqual(card.completionActivity.first?.timestamp, reopenedAt)
        XCTAssertEqual(card.completionActivity.last?.event.reflection, "Went well")
        XCTAssertEqual(card.completionActivity.last?.timestamp, first.completedAt)
        card.isTitleChecked = true
        XCTAssertNil(card.currentCompletion?.reopenedAt)
        card.isTitleChecked = false
        let restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(restored, card)
        XCTAssertEqual(restored.completionActivity.map(\.kind),
                       [.markedIncomplete, .completed, .markedIncomplete, .reflection])
        XCTAssertEqual(Set(restored.completionActivity.map(\.id)).count, 4)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLegacyUncheckActivityKeepsUnknownCompletionTime
    /// @brief      Unchecking an old checked item records the current uncheck without inventing
    ///             completion time
    /// @details    Checks that `card.completionEvents?.last?.completedAt` is nil and
    ///             `card.completionEvents?.last?.reopenedAt` is present
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLegacyUncheckActivityKeepsUnknownCompletionTime() throws
    {
        var card = KanbanCard(id: 903, word: "Legacy", listTitle: "Today", isTitleChecked: true,
                              checklists: [])
        card.isTitleChecked = false
        XCTAssertNil(card.completionEvents?.last?.completedAt)
        XCTAssertNotNil(card.completionEvents?.last?.reopenedAt)
        XCTAssertEqual(card.completionActivity.count, 1)
        XCTAssertEqual(card.completionActivity.first?.kind, .markedIncomplete)
        XCTAssertTrue(card.completionReflections.isEmpty)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityIncludesUnratedCompletionAndRetainsRowIdentity
    /// @brief      Completion appears immediately without feedback; adding/removing feedback
    ///             updates that same row
    /// @details    Checks `card.completionActivity.count`, `row.kind` and `row.timestamp` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testActivityIncludesUnratedCompletionAndRetainsRowIdentity() throws
    {
        var card = KanbanCard(id: 904, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let event = try XCTUnwrap(card.currentCompletion)
        let row = try XCTUnwrap(card.completionActivity.first)
        XCTAssertEqual(card.completionActivity.count, 1)
        XCTAssertEqual(row.kind, .completed)
        XCTAssertEqual(row.timestamp, event.completedAt)
        XCTAssertTrue(card.setCompletionReflection(eventID: event.id, rating: 4, text: "Went well"))
        XCTAssertEqual(card.completionActivity.count, 1)
        XCTAssertEqual(card.completionActivity.first?.id, row.id)
        XCTAssertEqual(card.completionActivity.first?.kind, .reflection)
        XCTAssertTrue(card.setCompletionReflection(eventID: event.id, rating: nil, text: ""))
        let restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(restored.completionActivity.count, 1)
        XCTAssertEqual(restored.completionActivity.first?.id, row.id)
        XCTAssertEqual(restored.completionActivity.first?.kind, .completed)
        XCTAssertEqual(restored.completionActivity.first?.timestamp, event.completedAt)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testHidingCompletionActivityPreservesHistoryAndUsesStableIdentity
    /// @brief      Hidden rows stay hidden across edits/reloads, while completion and reflection
    ///             remain intact
    /// @details    Checks that `card.visibleCompletionActivity.isEmpty` is true and
    ///             `card.isTitleChecked` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testHidingCompletionActivityPreservesHistoryAndUsesStableIdentity() throws
    {
        var card = KanbanCard(id: 905, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let event = try XCTUnwrap(card.currentCompletion)
        let entry = try XCTUnwrap(card.completionActivity.first)
        XCTAssertTrue(card.setCompletionActivityHidden(entry.id, hidden: true))
        XCTAssertTrue(card.visibleCompletionActivity.isEmpty)
        XCTAssertTrue(card.isTitleChecked)
        XCTAssertEqual(card.completionEvents?.count, 1)
        XCTAssertTrue(card.setCompletionReflection(eventID: event.id, rating: 4, text: "Retained"))
        let reopened = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertTrue(reopened.visibleCompletionActivity.isEmpty)
        XCTAssertEqual(reopened.currentCompletion?.reflection, "Retained")
        XCTAssertEqual(reopened.completionReflections.count, 1)
        card.isTitleChecked = false
        XCTAssertEqual(card.visibleCompletionActivity.map(\.kind), [.markedIncomplete])
        let uncheck = try XCTUnwrap(card.visibleCompletionActivity.first)
        XCTAssertTrue(card.setCompletionActivityHidden(uncheck.id, hidden: true))
        XCTAssertTrue(card.visibleCompletionActivity.isEmpty)
        XCTAssertTrue(card.setCompletionActivityHidden(entry.id, hidden: false))
        XCTAssertEqual(card.visibleCompletionActivity.map(\.kind), [.reflection])
        card.isTitleChecked = true
        XCTAssertEqual(card.visibleCompletionActivity.first?.kind, .completed)
        card.isEditingLocked = true
        XCTAssertFalse(card.setCompletionActivityHidden(entry.id, hidden: true))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHideCompletionActivityRespectsCheckedSaveFailure
    /// @brief      Checked owner failures leave the visible entry and live editor dismissal state
    ///             unchanged
    /// @details    Checks that `saved.visibleCompletionActivity.isEmpty` is true and
    ///             `saved.isTitleChecked` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testHideCompletionActivityRespectsCheckedSaveFailure() throws
    {
        var card = KanbanCard(id: 906, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let entry = try XCTUnwrap(card.completionActivity.first)
        var accepted: KanbanCard?
        let editor = CardDetailView(card: card, onSaveChecked: { accepted = $0; return true })
        editor.completedEditApproved = true
        XCTAssertTrue(editor.hideCompletionActivity(entry.id))
        let saved = try XCTUnwrap(accepted)
        XCTAssertTrue(saved.visibleCompletionActivity.isEmpty)
        XCTAssertEqual(saved.completionEvents, card.completionEvents)
        XCTAssertTrue(saved.isTitleChecked)
        let failed = CardDetailView(card: card, onSaveChecked: { _ in false })
        failed.completedEditApproved = true
        XCTAssertFalse(failed.hideCompletionActivity(entry.id))
        XCTAssertEqual(failed.lastSavedHistoryCard, card)
        XCTAssertEqual(failed.dismissedActivityIDs, card.dismissedActivityIDs)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testRestoreCompletionActivityKeepsOtherHiddenEntries
    /// @brief      Restoring completion visibility keeps unrelated generated Activity dismissals
    ///             intact
    /// @details    Checks `card.setCompletionActivityHidden`, `restored.dismissedActivityIDs` and
    ///             `restored.visibleCompletionActivity.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testRestoreCompletionActivityKeepsOtherHiddenEntries() throws
    {
        var card = KanbanCard(id: 907, word: "Synthetic", listTitle: "Today", checklists: [])
        card.isTitleChecked = true
        let entry = try XCTUnwrap(card.completionActivity.first)
        XCTAssertTrue(card.setCompletionActivityHidden(entry.id, hidden: true))
        card.dismissedActivityIDs.insert("addedCard")
        var accepted: KanbanCard?
        let editor = CardDetailView(card: card, onSaveChecked: { accepted = $0; return true })
        editor.completedEditApproved = true
        editor.restoreCompletionActivity()
        let restored = try XCTUnwrap(accepted)
        XCTAssertEqual(restored.dismissedActivityIDs, ["addedCard"])
        XCTAssertEqual(restored.visibleCompletionActivity.count, 1)
        XCTAssertEqual(restored.completionEvents, card.completionEvents)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedCardEmptySectionsArePresentationOnly
    /// @brief      Completing hides only empty sections; reopening or disabling restores the
    ///             configured layout
    /// @details    Checks `CompletedCardSectionPolicy.sections`, `card.checklists` and
    ///             `card.descriptionOverride` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletedCardEmptySectionsArePresentationOnly() throws
    {
        var card = KanbanCard(id: 908, word: "Synthetic", listTitle: "Today", checklists: [],
                              descriptionOverride: "  ")
        var layout = CardSectionLayout()
        layout.order = [.checklists, .description, .activity, .details, .media, .quickActions]
        let original = card
        XCTAssertEqual(CompletedCardSectionPolicy.sections(
            for: card, layout: layout, enabled: true),
                       layout.sections)
        card.isTitleChecked = true
        XCTAssertEqual(CompletedCardSectionPolicy.sections(
            for: card, layout: layout, enabled: true),
                       [.activity])
        XCTAssertEqual(CompletedCardSectionPolicy.sections(
            for: card, layout: layout, enabled: false),
                       layout.sections)
        card.isTitleChecked = false
        XCTAssertEqual(CompletedCardSectionPolicy.sections(
            for: card, layout: layout, enabled: true),
                       layout.sections)
        XCTAssertEqual(card.checklists, original.checklists)
        XCTAssertEqual(card.descriptionOverride, original.descriptionOverride)
        XCTAssertEqual(layout.hidden, [])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedCardSectionsRetainContentAndExplicitLayout
    /// @brief      Populated sections, defined checklist groups, and Activity restore controls
    ///             remain
    /// @details    Checks that `card.visibleCompletionActivity.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletedCardSectionsRetainContentAndExplicitLayout() throws
    {
        var card = KanbanCard(id: 909, word: "Synthetic", listTitle: "Today", checklists: [
            KanbanChecklist(title: "Defined group", items: [])
        ], descriptionOverride: "Retained description")
        card.startDate = .now
        card.attachments = [KanbanAttachment(fileName: "synthetic.png", mediaKind: .photo)]
        card.isTitleChecked = true
        let activity = try XCTUnwrap(card.completionActivity.first)
        XCTAssertTrue(card.setCompletionActivityHidden(activity.id, hidden: true))
        var layout = CardSectionLayout()
        layout.hidden = [.description]
        let visible = CompletedCardSectionPolicy.sections(for: card, layout: layout, enabled: true)
        XCTAssertEqual(visible, [.media, .details, .checklists, .activity])
        XCTAssertTrue(card.visibleCompletionActivity.isEmpty)
        XCTAssertFalse(visible.contains(.description))
        XCTAssertFalse(visible.contains(.quickActions))
        card.presentation = .note
        XCTAssertEqual(CompletedCardSectionPolicy.sections(
            for: card, layout: layout, enabled: true),
                       layout.sections)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedCardSectionPreferencePersistsAndIsBackedUp
    /// @brief      The global preference defaults on, persists explicit choices, and is backed up
    /// @details    Checks `CompletedCardSectionPolicy.isEnabled`, `defaults.object` and `values`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletedCardSectionPreferencePersistsAndIsBackedUp() throws
    {
        let domain = "Plenact.CompletedSections.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        XCTAssertTrue(CompletedCardSectionPolicy.isEnabled(in: defaults))
        XCTAssertNil(defaults.object(forKey: CompletedCardSectionPolicy.key))
        defaults.set(false, forKey: CompletedCardSectionPolicy.key)
        XCTAssertFalse(CompletedCardSectionPolicy.isEnabled(in: defaults))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let backup = try LegacyWorkspaceExport.capture(
            defaults: defaults, domain: domain, root: root)
        let bytes = try XCTUnwrap(
            backup.files.fileWrappers?["Preferences.plist"]?.regularFileContents)
        let values = try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil)
                                  as? [String: Any])
        XCTAssertEqual(values[CompletedCardSectionPolicy.key] as? Bool, false)
        defaults.set(true, forKey: CompletedCardSectionPolicy.key)
        XCTAssertTrue(CompletedCardSectionPolicy.isEnabled(in: defaults))
    }
}


/// @section Purpose
///     Exercise detail construction after completion and reopening, including retained reflections
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCustomCardDetailReopensAfterRepeatedCompletionCycles
    /// @brief      Mount Card/Note detail and reflection views after checked/unchecked round trips
    /// @details    Checks that `card.isTitleChecked` is false and `card.currentCompletion` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic card serialization or native scene discovery fails
    ///
    @MainActor
    func testCustomCardDetailReopensAfterRepeatedCompletionCycles() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        for presentation in [ItemPresentation.card, .note]
        {
            var card = KanbanCard(id: 987, word: "My custom Card", listTitle: "Monday",
                checklists: [KanbanChecklist(title: "My steps", items: [
                    KanbanChecklistItem(title: "One small step")])],
                descriptionOverride: "My own description", subtitleOverride: "A personal plan",
                presentation: presentation)
            for cycle in 0..<3
            {
                card.isTitleChecked = true
                if cycle > 0
                {
                    XCTAssertTrue(card.setCompletionReflection(eventID: card.currentCompletion?.id,
                        rating: 4, text: "It went well"))
                }
                card.isTitleChecked = false
                card = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
                XCTAssertFalse(card.isTitleChecked)
                XCTAssertNil(card.currentCompletion)
                XCTAssertEqual(card.completionActivity.count, (cycle + 1) * 2)
                XCTAssertEqual(Set(card.completionActivity.map(\.id)).count, (cycle + 1) * 2)
                let detail = UIHostingController(rootView: CardDetailView(card: card,
                    onTitleToggle: { _ in }, onSaveChecked: { _ in true }))
                window.rootViewController = detail
                window.makeKeyAndVisible()
                try await Task.sleep(for: .milliseconds(200))
                detail.view.layoutIfNeeded()
                XCTAssertGreaterThan(detail.view.bounds.height, 0)
                let reflection = UIHostingController(rootView:
                    CompletionReflectionSheet(card: card, onSave: { _, _, _ in true }))
                window.rootViewController = reflection
                try await Task.sleep(for: .milliseconds(100))
                reflection.view.layoutIfNeeded()
                XCTAssertGreaterThan(reflection.view.bounds.height, 0)
                window.rootViewController = nil
            }
        }
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testMissedCardAndNoteOpenWithoutChangingStatus
    /// @brief      Verify missed card and note open without changing status
    /// @details    Checks `emitted.allSatisfy` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testMissedCardAndNoteOpenWithoutChangingStatus() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        for presentation in [ItemPresentation.card, .note]
        {
            var item = KanbanCard(id: 1, word: "Church", listTitle: "Sunday", presentation: presentation)
            item.setMissedNote("Home chores")
            var emitted: [KanbanCard] = []
            let host = UIHostingController(rootView: NavigationStack {
                CardDetailView(card: item, onTitleToggle: { emitted.append($0) })
            })
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(400))
            host.view.layoutIfNeeded()
            XCTAssertTrue(emitted.allSatisfy { $0.missedNote == "Home chores" && !$0.isTitleChecked })
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInactiveCardAndUnlabeledNoteRenderActivationWithoutLosingState
    /// @brief      Verify inactive card and unlabeled note render activation without losing state
    /// @details    Checks `emissions.allSatisfy` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testInactiveCardAndUnlabeledNoteRenderActivationWithoutLosingState() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        for presentation in [ItemPresentation.card, .note]
        {
            let card = KanbanCard(id: 1, word: "An earlier template item", listTitle: "Saturday",
                checklists: [], presentation: presentation, isInactive: true)
            var emissions: [KanbanCard] = []
            let host = UIHostingController(rootView: NavigationStack
            {
                CardDetailView(card: card, onTitleToggle: { emissions.append($0) })
            })
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(400))
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("plenact-inactive-\(presentation.rawValue).png")
            try image.pngData()?.write(to: url)
            print("INACTIVE_DETAIL_RENDER", url.path)
            XCTAssertTrue(emissions.allSatisfy(\.isInactive))
        }
    }
}

///
/// Plenact schedule tests
///
/// @section    Purpose
///     Exercise Plenact schedule with `testAnchoredWindowsAndOpenIntentions` and
///     `testBoundariesAndFrozenMeaning`
///
final class PlenactScheduleTests: XCTestCase {
    ///
    /// @fcn        PlenactScheduleTests.calendar
    /// @brief      Resolve calendar for PlenactScheduleTests
    /// @details    Sets `cal`, `cal.timeZone` and `cal.firstWeekday` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Chicago")!
        cal.firstWeekday = 2
        return cal
    }

    ///
    /// @fcn        PlenactScheduleTests.testAnchoredWindowsAndOpenIntentions
    /// @brief      Verify anchored windows and open intentions
    /// @details    Checks that `timing.isValid` is true and `timing.start` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testAnchoredWindowsAndOpenIntentions() throws {
        let day = try XCTUnwrap(PlanningDate.date("2026-12-19", calendar: calendar))
        for (expression, start, end) in [
            (PlenactSchedule.Expression.laterToday, "2026-12-19", "2026-12-19"),
            (.tomorrow, "2026-12-20", "2026-12-20"), (.thisWeek, "2026-12-19", "2026-12-20"),
            (.weekend, "2026-12-19", "2026-12-20"), (.nextWeek, "2026-12-21", "2026-12-27"),
            (.month, "2026-12-19", "2026-12-31")
        ] {
            let timing = PlenactSchedule.Timing.resolve(expression, on: day, calendar: calendar)
            XCTAssertTrue(timing.isValid)
            XCTAssertEqual(timing.start, start)
            XCTAssertEqual(timing.end, end)
            XCTAssertEqual(timing.placementDay(calendar: calendar) != nil, start == end)
            XCTAssertTrue(timing.includes(try XCTUnwrap(PlanningDate.date(end, calendar: calendar)), calendar: calendar))
            XCTAssertFalse(timing.includes(day.addingTimeInterval(40 * 86400), calendar: calendar))
        }
        for expression in [PlenactSchedule.Expression.soon, .whenFree, .someday] {
            let timing = PlenactSchedule.Timing.resolve(expression, on: day, calendar: calendar)
            XCTAssertNil(timing.start)
            XCTAssertTrue(timing.isValid)
            XCTAssertFalse(timing.includes(day, calendar: calendar))
        }
    }


    ///
    /// @fcn        PlenactScheduleTests.testBoundariesAndFrozenMeaning
    /// @brief      Verify boundaries and frozen meaning
    /// @details    Checks `value.start`, `value.label` and `PlenactSchedule.Timing.resolve` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testBoundariesAndFrozenMeaning() throws {
        for (key, expected) in [("2028-02-28","2028-02-29"), ("2026-12-31","2027-01-01"),
                                ("2026-03-08","2026-03-09"), ("2026-11-01","2026-11-02")] {
            let day = try XCTUnwrap(PlanningDate.date(key, calendar: calendar))
            let value = PlenactSchedule.Timing.resolve(.tomorrow, on: day, calendar: calendar)
            XCTAssertEqual(value.start, expected)
            XCTAssertNotEqual(value.label(now: day.addingTimeInterval(172800), calendar: calendar), "Tomorrow")
        }
        let day = try XCTUnwrap(PlanningDate.date("2026-12-20", calendar: calendar))
        XCTAssertEqual(PlenactSchedule.Timing.resolve(.weekend, on: day, calendar: calendar).start, "2026-12-20")
        var sunday = calendar
        sunday.firstWeekday = 1
        XCTAssertEqual(PlenactSchedule.Timing.resolve(.nextWeek, on: day, calendar: sunday).start, "2026-12-27")
    }


    ///
    /// @fcn        PlenactScheduleTests.testCaptureMoveRestoreAndUndo
    /// @brief      Verify capture move restore and undo
    /// @details    Checks that `card.startDate` is nil and `card.dueDate` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCaptureMoveRestoreAndUndo() throws {
        let day = try XCTUnwrap(PlanningDate.date("2026-12-19", calendar: calendar))
        let exact = KanbanCard(id: 3, word: "Coffee", listTitle: "Saturday", startDate: day, startDateKind: .dateAndTime)
        let oldData = try JSONEncoder().encode(exact)
        XCTAssertFalse(String(decoding: oldData, as: UTF8.self).contains("startIntent"))
        var card = try JSONDecoder().decode(KanbanCard.self, from: oldData)
        XCTAssertEqual(card.startDate, day)
        var draft = QuickCaptureSchedule(start: nil, stop: nil)
        draft.startIntent.when = .resolve(.laterToday, on: day, calendar: calendar)
        draft.startIntent.period = .afterWork
        draft.startIntent.context = "Keep private"
        draft.startIntent.importance = .mild
        draft.stopIntent.when = .resolve(.soon, on: day, calendar: calendar)
        draft.apply(to: &card, calendar: calendar)
        XCTAssertNil(card.startDate)
        XCTAssertNil(card.dueDate)
        XCTAssertTrue(card.hasWindow(on: day, calendar: calendar))
        XCTAssertTrue(TodayFocusEntry(card: card, sectionID: nil, heading: nil).isUpNext(at: day, calendar: calendar))
        XCTAssertNil(card.startSchedule.intent.templateCopy.context)
        XCTAssertFalse(card.startDateLabel.contains("Keep private"))
        XCTAssertTrue(card.startDateLabel.contains("After Work"))
        card.showsDueDateInList = true
        XCTAssertEqual(card.scheduleBadges(on: day).count, 2)
        let moved = card.replacingLocation(id: 9, listTitle: "On the Table")
        let roundTrip = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(moved))
        XCTAssertEqual(roundTrip.startSchedule, card.startSchedule)
        XCTAssertEqual(roundTrip.finishSchedule, card.finishSchedule)
        let changed = card.recordingEdits(from: exact)
        let restored = try XCTUnwrap(changed.revisions.last).undo(on: changed)
        XCTAssertEqual(restored.startSchedule, exact.startSchedule)
        XCTAssertEqual(restored.finishSchedule, exact.finishSchedule)
    }


    ///
    /// @fcn        PlenactScheduleTests.testRemindersNeedExplicitDayAndTime
    /// @brief      Verify reminders need explicit day and time
    /// @details    Checks `StartReminderRules.isValid` and `events` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRemindersNeedExplicitDayAndTime() throws {
        let day = try XCTUnwrap(PlanningDate.date("2026-12-19", calendar: calendar))
        var reminder = PlanItemReminder()
        reminder.startReminderMinutes = [0, 10]
        reminder.dateOnlyTimeMinutes = 1080
        XCTAssertFalse(StartReminderRules.isValid(reminder, kind: .date, owningDay: day, flexible: true))
        reminder.timeOnlyDay = day
        XCTAssertTrue(StartReminderRules.isValid(reminder, kind: .date, owningDay: nil, flexible: true))
        var card = KanbanCard(id: 2, word: "Coffee", listTitle: "Saturday")
        card.startSchedule.intent.when = .resolve(.soon, on: day, calendar: calendar)
        var prefs = PlanReminderPreferences()
        prefs.enabled = true

        ///
        /// @fcn        PlenactScheduleTests.testRemindersNeedExplicitDayAndTime.events
        /// @brief      Resolve events
        /// @details    Uses `PlanReminderPlanner.events`
        ///
        /// @return     ([PlanReminderEvent]) events
        ///
        func events() -> [PlanReminderEvent] {
            let item = PlanReminderItem(source: PlanningSearchResult(weekKey: nil, collectionID: UUID(),
                collectionTitle: "List", listID: 1, listTitle: "Saturday", card: card), day: nil)
            return PlanReminderPlanner.events(items: [item], preferences: prefs, now: day, calendar: calendar)
        }


        XCTAssertTrue(events().isEmpty)
        card.planReminder = reminder
        XCTAssertTrue(events().contains { calendar.component(.hour, from: $0.date) == 18 })
    }
}


extension PlenactScheduleTests {
    ///
    /// @fcn        PlenactScheduleTests.testTemplateReanchorsOnlyNewOccurrences
    /// @brief      Verify template reanchors only new occurrences
    /// @details    Checks that `result.startSchedule.intent.context` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTemplateReanchorsOnlyNewOccurrences() throws {
        let sourceDay = try XCTUnwrap(PlanningDate.date("2026-12-19", calendar: calendar))
        let next = try XCTUnwrap(PlanningDate.date("2026-12-26", calendar: calendar))
        var card = KanbanCard(id: 1, word: "Coffee", listTitle: "Routine", presentation: .note)
        card.startSchedule.intent.when = .resolve(.tomorrow, on: sourceDay, calendar: calendar)
        card.startSchedule.intent.context = "Private"
        var source = PersonalCollection(title: "Routine", kind: .list)
        source.lists[0].cards = [card]
        let template = PlanningRoutineTemplate(name: "Routine", kind: .day,
            anchorKey: "2026-12-19", timeZoneID: calendar.timeZone.identifier,
            firstWeekday: 2, collection: source, weekdays: [7: source.lists[0].id])
        let applied = try PlanningTemplateApplication.apply(template,
            to: DatedPlanningWeek.make(for: next, calendar: calendar),
            date: next, calendar: calendar, mode: .add, now: next)
        let result = try XCTUnwrap(applied.collection.lists.flatMap(\.cards).first { $0.word == "Coffee" })
        XCTAssertEqual(result.startSchedule.intent.when?.start, "2026-12-27")
        XCTAssertNil(result.startSchedule.intent.context)
        XCTAssertEqual(card.startSchedule.intent.when?.start, "2026-12-20")
    }


    ///
    /// @fcn        PlenactScheduleTests.testInvalidTimingRejectedAndLegacyClockUnchanged
    /// @brief      Verify invalid timing rejected and legacy clock unchanged
    /// @details    Checks that `card.startSchedule.intent.when` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInvalidTimingRejectedAndLegacyClockUnchanged() throws {
        var card = KanbanCard(id: 5, word: "Coffee", listTitle: "Plans")
        card.startSchedule.intent.when = .resolve(.tomorrow, on: .now, calendar: calendar)
        card.startSchedule.intent.importance = .mild
        let data = try JSONEncoder().encode(card)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var intent = try XCTUnwrap(object["startIntent"] as? [String: Any])
        intent["version"] = "1.1"
        object["startIntent"] = intent
        XCTAssertThrowsError(try JSONDecoder().decode(KanbanCard.self, from: JSONSerialization.data(withJSONObject: object)))
        card.startDate = Date(timeIntervalSince1970: 1_800_000_000)
        card.startDateKind = .time
        XCTAssertNil(card.startSchedule.intent.when)
        XCTAssertEqual(card.startSchedule.intent.importance, .mild)
        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)).startSchedule, card.startSchedule)
    }


    ///
    /// @fcn        PlenactScheduleTests.testFlexibleSheetOpensWithoutSaving
    /// @brief      Verify flexible sheet opens without saving
    /// @details    Checks `host.view.bounds.width` and `saves` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testFlexibleSheetOpensWithoutSaving() async throws {
        var saves = 0
        var info = PlenactSchedule.Intent()
        info.when = .resolve(.laterToday, on: .now, calendar: calendar)
        info.period = .afterWork
        let sheet = CardDateEditorSheet(title: "Start date", date: nil, kind: .date,
            intent: info, onSchedule: { _, _ in saves += 1; return true })
        let host = UIHostingController(rootView: sheet.environment(\.calendar, calendar))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        XCTAssertGreaterThan(host.view.bounds.width, 0)
        XCTAssertEqual(saves, 0)
    }
}
