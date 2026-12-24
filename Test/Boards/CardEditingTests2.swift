// -------------------------------------------------------------------------------------------------
// @file       CardEditingTests2.swift
// @brief      Card Editing regression tests2
// @details    Verifies related workspace behavior with synthetic fixtures and the shared
//             PlenactBoardDocumentTests helpers. Retains original test identities and checked
//             assertions while separating this coverage from unrelated feature tests
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import AVFoundation
import PencilKit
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
    /// @fcn        PlenactBoardDocumentTests.testHostedNoteToolbarLayoutPreservesContent
    /// @brief      Verify the hosted Note toolbar layout does not mutate the Note
    /// @details    Captures portrait, landscape, and accessibility-text layouts using an in-memory
    ///             Note with synthetic attachment data
    ///
    /// @return     (Void) succeeds when hosting emits no Note changes and all layouts render
    ///
    /// @throws     XCTest unwrap failure when no window scene is available
    ///
    @MainActor
    func testHostedNoteToolbarLayoutPreservesContent() async throws
    {
        var note = KanbanCard(                                                          /* Note value under verification */
            id: 93, word: "Synthetic toolbar Note", listTitle: "Synthetic ideas",
            descriptionOverride: "A calm writing area with attachments below.",
            presentation: .note,
            createdAt: Date(timeIntervalSince1970: 1_791_422_000),
            appearance: ItemAppearance(accent: .teal, icon: .notes, background: .green)
        )
        let cover = KanbanAttachment(exampleImage: .garden)     /* Selected Card cover */

        note.attachments = [
            cover,
            KanbanAttachment(exampleImage: .camping, caption: "Our next adventure"),
            KanbanAttachment(exampleImage: .mountains, caption: "Room to explore")
        ]
        note.coverAttachmentID = cover.id

        let scene = try XCTUnwrap(                                      /* Owning window scene             */
            UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)                                                   /* Active scene for UI hosting     */
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Previously focused window       */
        let window   = UIWindow(windowScene: scene)                     /* Temporary window for UI hosting */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
        }


        let layouts: [(String, CGSize, DynamicTypeSize)] = [            /* Hosted layout configurations */
            ("portrait", CGSize(width: 393, height: 852), .large),
            ("landscape", CGSize(width: 852, height: 393), .large),
            ("large-text", CGSize(width: 393, height: 852), .accessibility3)
        ]

        for (name, size, textSize) in layouts
        {
            var emitted: [KanbanCard] = []                      /* Captured callback results */
            let controller            = UIHostingController(    /* Native view controller    */
                rootView: NavigationStack
                {                                               /* Hosted controller for layout assertions */
                    CardDetailView(card: note, onTitleToggle:
                        {
                            emitted.append($0)
                        })
                    .environment(\.dynamicTypeSize, textSize)
                })

            window.frame = CGRect(origin: .zero, size: size)
            window.rootViewController = controller

            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(200))

            XCTAssertTrue(emitted.isEmpty, "Toolbar/gallery layout must not rewrite the Note")

            let image = UIGraphicsImageRenderer(size: size).image       /* Image used by this operation */
            {
            _ in                                                                        /* Synthetic two-color crop source */
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }

            let attachment = XCTAttachment(image: image)        /* Attachment fixture under test */

            attachment.name = "Note-toolbar-\(name)"
            attachment.lifetime = .keepAlways

            add(attachment)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNoteSharingIncludesOnlyWrittenTextAndAttachedWebLinks
    /// @brief      Verify Note sharing includes written content and attached web links only
    /// @details    Uses synthetic Note text and mixed attachment kinds to ensure media is excluded
    ///             and the original Note record remains unchanged
    ///
    /// @return     (Void) succeeds when the share payload contains only allowed Note content
    ///
    /// @throws     XCTest unwrap failure when the synthetic web-link URL is invalid
    ///
    func testNoteSharingIncludesOnlyWrittenTextAndAttachedWebLinks() throws
    {
        var note = SampleData.lists[0].cards[0]         /* Note value under verification */

        note.word = "Synthetic shared note"
        note.presentation = .note
        note.descriptionOverride = "First line\n\nSecond line  "

        let link = try XCTUnwrap(URL(string: "https://example.com/synthetic-note"))     /* Synthetic link target */

        note.attachments = [
            KanbanAttachment(fileName: "synthetic-private-photo.jpg", mediaKind: .photo),
            KanbanAttachment(fileName: "synthetic-private-video.mov", mediaKind: .video),
            KanbanAttachment(url: link),
            KanbanAttachment(exampleImage: .garden)
        ]

        let original = note     /* Pre-operation value for preservation checks */

        XCTAssertEqual(
            NoteTextSharing.text(for: note),
            """
            Synthetic shared note

            First line

            Second line\u{20}\u{20}

            https://example.com/synthetic-note
            """
        )
        XCTAssertEqual(note, original, "Preparing a share must not change the saved record")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNoteSharingDoesNotFillEmptyBodyWithGeneratedDescription
    /// @brief      Verify sharing does not synthesize text for an empty Note body
    /// @details    Confirms the title is shared alone and whitespace-only body content is retained
    ///             rather than replaced with generated descriptive text
    ///
    /// @return     (Void) succeeds when the share payload reflects only explicitly written text
    ///
    func testNoteSharingDoesNotFillEmptyBodyWithGeneratedDescription()
    {
        var note = KanbanCard(                                                                          /* Note content record */
            id: 92, word: "Empty synthetic Note", listTitle: "Private list", presentation: .note)       /* Note value under verification */

        XCTAssertEqual(NoteTextSharing.text(for: note), "Empty synthetic Note")

        note.descriptionOverride = ""

        XCTAssertEqual(NoteTextSharing.text(for: note), "Empty synthetic Note")

        note.descriptionOverride = " \n "

        XCTAssertEqual(NoteTextSharing.text(for: note), "Empty synthetic Note\n\n \n ")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNewPersonalNoteDraftSavesOnlyToSelectedList
    /// @brief      Verify a new Note is saved only to its selected personal List
    /// @details    Checks destination selection has no side effects before save and that the
    ///             persisted Note retains its body, type, List, and original draft timestamp
    ///
    /// @return     (Void) succeeds when exactly the selected collection receives the Note
    ///
    /// @throws     XCTest unwrap failure when the persisted synthetic Note cannot be found
    ///
    func testNewPersonalNoteDraftSavesOnlyToSelectedList() throws
    {
        let initial = PersonalCollection(                                               /* Initial operation state             */
            title: "Initial ideas", kind: .list)        /* Initial destination collection to preserve   */
        let selected = PersonalCollection(                                              /* Current selection                   */
            title: "Selected ideas", kind: .list)       /* Selected destination collection for the Note */
        var collections          = [initial, selected]                                  /* Saved personal-collection state     */
        var draft                = PersonalListNoteDraft(destinationID: initial.id)     /* Uncommitted draft under test        */
        let originalCreationDate = draft.createdAt                                      /* Timestamp retained by the operation */

        draft.title = "  New idea  "
        draft.body = "First line\n\nSecond line  "
        draft.destinationID = selected.id

        XCTAssertEqual(collections, [initial, selected],
            "Selecting a List must not create or move content"
        )
        XCTAssertEqual(draft.destination(in: collections), selected)

        var saves = 0           /* Save-callback invocation count */

        try draft.save(in: collections)
        {
            destinationID, title, body, createdAt in

            saves += 1

            XCTAssertEqual(createdAt, originalCreationDate)

            let index = try XCTUnwrap(          /* Element position */
                collections.firstIndex
                {
                    $0.id == destinationID
                })                              /* Selected collection index */

            try collections[index].addNote(title: title, body: body, createdAt: createdAt)
        }


        XCTAssertEqual(saves, 1)
        XCTAssertEqual(collections[0], initial)
        XCTAssertEqual(collections[1].lists[0].cards.count, 1)

        let note = try XCTUnwrap(collections[1].lists[0].cards.first)           /* Note value under verification */

        XCTAssertEqual(note.word, "New idea")
        XCTAssertEqual(note.descriptionOverride, draft.body)
        XCTAssertEqual(note.listTitle, selected.title)
        XCTAssertEqual(note.presentation, .note)
        XCTAssertEqual(note.createdAt, originalCreationDate)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNewPersonalNoteDraftRejectsUnavailableDestinationsAndBlankTitle
    /// @brief      Verify invalid Note destinations and blank titles cannot be saved
    /// @details    Covers Board collections, archived collections, collections without active
    ///             Lists, unknown identities, and whitespace-only titles
    ///
    /// @return     (Void) succeeds when invalid drafts are rejected before persistence is called
    ///
    func testNewPersonalNoteDraftRejectsUnavailableDestinationsAndBlankTitle()
    {
        let active = PersonalCollection(                /* Active operation state    */
            title: "Active ideas", kind: .list)         /* Active personal collection used as an invalid target */
        let board = PersonalCollection(                 /* Board state under review  */
            title: "Projects", kind: .board)    /* Board state under verification                       */
        var archived = PersonalCollection(              /* Archived records or state */
            title: "Archived ideas", kind: .list)       /* Archived value for restoration checks                */

        archived.isArchived = true

        var empty = PersonalCollection(title: "No active list", kind: .list)    /* Empty collection fixture */

        empty.lists[0].isArchived = true

        let collections = [active, board, archived, empty]      /* Saved personal-collection state */

        XCTAssertEqual(PersonalListNoteDraft.destinations(in: collections), [active])

        for id in [board.id, archived.id, empty.id, UUID()]
        {
            let draft = PersonalListNoteDraft(                          /* Local editing draft */
                destinationID: id, title: "Idea", body: "Unsaved body")         /* Uncommitted draft under test */

            XCTAssertFalse(draft.canSave(in: collections))
            XCTAssertThrowsError(
                try draft.save(in: collections)
                {
                    _, _, _, _ in
                    XCTFail("An unavailable destination must not reach persistence")
                })
        }


        let blank = PersonalListNoteDraft(                                      /* Empty initial value */
            destinationID: active.id, title: " \n ", body: "Unsaved body")      /* Blank Note fixture */

        XCTAssertFalse(blank.canSave(in: collections))
        XCTAssertThrowsError(
            try blank.save(in: collections)
            {
                _, _, _, _ in
                XCTFail("A blank title must not reach persistence")
            })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNewPersonalNoteDraftPreservesSelectionAndTextAfterFailedSave
    /// @brief      Verify a failed Note save preserves the draft for retry
    /// @details    Makes the synthetic persistence callback fail, confirms the destination, title,
    ///             body, and creation timestamp remain intact, then verifies a retry can succeed
    ///
    /// @return     (Void) succeeds when failed persistence does not discard editable draft state
    ///
    /// @throws     XCTest unwrap failure when the retry callback receives unexpected values
    ///
    func testNewPersonalNoteDraftPreservesSelectionAndTextAfterFailedSave() throws
    {
        let initial = PersonalCollection(                                               /* Initial operation state             */
            title: "Initial ideas", kind: .list)        /* Initial destination collection to preserve   */
        let selected = PersonalCollection(                                              /* Current selection                   */
            title: "Selected ideas", kind: .list)       /* Selected destination collection for the Note */
        let collections          = [initial, selected]                                  /* Saved personal-collection state     */
        var draft                = PersonalListNoteDraft(destinationID: initial.id)     /* Uncommitted draft under test        */
        let originalCreationDate = draft.createdAt                                      /* Timestamp retained by the operation */

        draft.title = "  Retry idea  "
        draft.body = "Retained body\n  "
        draft.destinationID = selected.id

        XCTAssertThrowsError(
            try draft.save(in: collections)
            {
                id, title, body, createdAt in

                XCTAssertEqual(createdAt, originalCreationDate)
                XCTAssertEqual(id, selected.id)
                XCTAssertEqual(title, "Retry idea")
                XCTAssertEqual(body, draft.body)
                throw CocoaError(.fileWriteNoPermission)
            })

        XCTAssertEqual(draft.destinationID, selected.id)
        XCTAssertEqual(draft.title, "  Retry idea  ")
        XCTAssertEqual(draft.body, "Retained body\n  ")
        XCTAssertEqual(collections, [initial, selected])
        XCTAssertTrue(draft.canSave(in: collections))

        var saves = 0           /* Save-callback invocation count */

        try draft.save(in: collections)
        {
            id, _, _, createdAt in

            XCTAssertEqual(id, selected.id)
            XCTAssertEqual(createdAt, originalCreationDate)

            saves += 1
        }


        XCTAssertEqual(saves, 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalNoteMovePreservesContentAndResolvesCollectionLocalIDCollision
    /// @brief      Move a Note across personal Lists without losing content or bookmarks
    /// @details    Reassigns only a colliding destination-local ID and leaves unrelated/archived
    ///             destination records and invalid move snapshots unchanged
    ///
    /// @return     (Void) records cross-collection move assertions
    ///
    /// @throws     Fixture setup, decoding, or checked creation errors propagate to XCTest
    ///
    func testPersonalNoteMovePreservesContentAndResolvesCollectionLocalIDCollision() throws
    {
        let attachment = KanbanAttachment(                              /* Owned attachment content      */
            fileName: "synthetic-moved-note.jpg", mediaKind: .photo)    /* Attachment fixture under test */
        var note = KanbanCard(                                          /* Note value under verification */
            id: 4, word: "Beach idea", listTitle: "Ideas",
            checklists: [KanbanChecklist(title: "Keep", items: ["Discuss"])],
            descriptionOverride: "First paragraph\n\nSecond paragraph",
            presentation: .note,
            createdAt: Date(timeIntervalSince1970: 1_791_422_000)
        )

        note.attachments = [attachment]
        note.coverAttachmentID = attachment.id
        note.labelIDs = ["keep-this-label"]
        note.comments = [KanbanComment(author: "Synthetic", body: "Keep this comment")]

        var source = PersonalCollection(title: "Ideas", kind: .list)    /* Source state before the operation */

        source.lists[0].cards = [note]
        source.savedCardIDs = [note.id]

        var destination = PersonalCollection(title: "Someday", kind: .list)     /* Target location for the move */

        destination.lists[0].cards = [
            KanbanCard(id: 4, word: "ID collision", listTitle: "Someday", checklists: [])
        ]
        destination.lists[0].archivedCards = [
            KanbanCard(id: 9, word: "Archived ID", listTitle: "Someday", checklists: [])
        ]
        destination.savedCardIDs = [4]

        var collections = [source, destination]                                         /* Saved personal-collection state       */
        let moved       = try PersonalCollectionNoteMovement.move(                      /* Note after relocation to another List */
            noteID: note.id, from: source.id, to: destination.id, in: &collections
        )

        let expected = note.replacingLocation(          /* Expected operation result */
            id: 10, listTitle: destination.title)       /* Expected result for comparison */

        XCTAssertEqual(moved, expected)
        XCTAssertEqual(moved.createdAt, note.createdAt)
        XCTAssertNotNil(moved.createdAt)
        XCTAssertTrue(collections[0].lists[0].cards.isEmpty)
        XCTAssertFalse(collections[0].savedCardIDs.contains(note.id))
        XCTAssertEqual(
            collections[1].lists[0].cards,
            [
                destination.lists[0].cards[0], expected
            ])
        XCTAssertEqual(collections[1].lists[0].archivedCards, destination.lists[0].archivedCards)
        XCTAssertEqual(collections[1].savedCardIDs, [4, expected.id])

        let beforeInvalidMove = collections     /* Collection snapshot before invalid movement */

        XCTAssertThrowsError(
            try PersonalCollectionNoteMovement.move(
                noteID: expected.id, from: source.id, to: UUID(), in: &collections
            ))
        XCTAssertEqual(collections, beforeInvalidMove)

        let board = PersonalCollection(                         /* Board state under review       */
            title: "Not a destination List", kind: .board)      /* Board state under verification */
        var boardMove       = [source, board]                   /* Board movement result          */
        let beforeBoardMove = boardMove                         /* Board snapshot before movement */

        XCTAssertThrowsError(
            try PersonalCollectionNoteMovement.move(
                noteID: note.id, from: source.id, to: board.id, in: &boardMove
            ))
        XCTAssertEqual(boardMove, beforeBoardMove)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalNoteMovePreservesNonconflictingID
    /// @brief      Keep the Note's local ID when its destination has no collision
    /// @details    Moves the original Note record and updates only its containing List title
    ///
    /// @return     (Void) records stable-ID and source-removal assertions
    ///
    /// @throws     Fixture setup, decoding, or checked creation errors propagate to XCTest
    ///
    func testPersonalNoteMovePreservesNonconflictingID() throws
    {
        var source = PersonalCollection(title: "Ideas", kind: .list)                                    /* Source state before the operation */
        var note   = KanbanCard(                                                                        /* Note content record               */
            id: 14, word: "Read later", listTitle: "Ideas", checklists: [], presentation: .note)        /* Note value under verification     */

        note.descriptionOverride = "Synthetic body"
        source.lists[0].cards = [note]

        let destination = PersonalCollection(title: "Someday", kind: .list)     /* Target location for the move    */
        var collections = [source, destination]                                 /* Saved personal-collection state */

        let moved = try PersonalCollectionNoteMovement.move(                            /* Note after relocation to another List */
            noteID: note.id, from: source.id, to: destination.id, in: &collections
        )

        XCTAssertEqual(moved.id, note.id)
        XCTAssertEqual(moved.listTitle, destination.title)
        XCTAssertEqual(moved.descriptionOverride, note.descriptionOverride)
        XCTAssertTrue(collections[0].lists[0].cards.isEmpty)
        XCTAssertEqual(collections[1].lists[0].cards, [moved])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedNoteBodyEditsEmitCompleteRetainedSnapshots
    /// @brief      Exercise the actual hosted writing field and its canonical update callback
    /// @details    Edits synthetic body text through the native text-view delegate and checks that
    ///             layout is read-only and hidden checklist/completion state survives
    ///
    /// @return     (Void) records editor/persistence callback assertion failures
    ///
    /// @throws     Native editor lookup or layout delay failures
    ///
    @MainActor
    func testHostedNoteBodyEditsEmitCompleteRetainedSnapshots() async throws
    {
        var note = SampleData.lists[0].cards[0]         /* Note value under verification */

        note.appearance = ItemAppearance(accent: .blue, icon: .heart, background: .rose)
        note.presentation = .note
        note.descriptionOverride = "Synthetic note body"
        note.isTitleChecked = false // Completed Notes open in reading mode until editing is approved.

        let scene = try XCTUnwrap(                                      /* Owning window scene             */
            UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)                                                   /* Active scene for UI hosting     */
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Previously focused window       */
        let window   = UIWindow(windowScene: scene)                     /* Temporary window for UI hosting */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testHostedNoteBodyEditsEmitCompleteRetainedSnapshots.textViews(in:)
        /// @brief      Find native multiline editors in the hosted Note
        /// @details    Recurses through view children without changing the hierarchy
        ///
        /// @param[in]  view  Root to inspect
        ///
        /// @return     ([UITextView]) native multiline text fields
        ///
        func textViews(in view: UIView) -> [UITextView]
        {
            (view as? UITextView).map
            {
                [$0]
            }
            ?? view.subviews.flatMap
            {
                textViews(in: $0)
            }
        }


        let emptyNote = KanbanCard(                                                             /* Note with an empty body */
            id: 91, word: "Empty", listTitle: "Synthetic", checklists: [], presentation: .note,
            createdAt: Date(timeIntervalSince1970: 1_791_422_000)
        )

        for fixture in [note, emptyNote]
        {
            var emitted: [KanbanCard] = []      /* Captured callback results */

            let controller = UIHostingController(       /* Native view controller */
                rootView: CardDetailView(               /* Hosted controller for layout assertions */
                    card: fixture, onTitleToggle:
                    {
                        emitted.append($0)
                    }
                ))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = controller

            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()

            try await Task.sleep(for: .milliseconds(150))

            XCTAssertTrue(emitted.isEmpty,
                "Opening and laying out a Note must not save or rewrite it"
            )

            let titleEditor = try XCTUnwrap(            /* Title editor */
                textViews(in: controller.view).first
                {
                    $0.text == fixture.word
                })                              /* Hosted title editor */

            titleEditor.text = "Updated synthetic title"

            titleEditor.delegate?.textViewDidChange?(titleEditor)

            try await Task.sleep(for: .milliseconds(150))
            XCTAssertTrue(TextEditSaveScheduler.flushAll())

            var expected = fixture      /* Expected result for comparison */

            expected.word = titleEditor.text

            let titleHistory = try XCTUnwrap(emitted.last?.editHistory)         /* Accepted title-edit history */

            XCTAssertEqual(titleHistory.flatMap(\.changes).map(\.field),
                (fixture.editHistory ?? []).flatMap(\.changes).map(\.field) + ["word"])

            expected.editHistory = titleHistory

            XCTAssertEqual(
                emitted.last, expected,
                    "Title edits must not fill an unwritten Note body with generated copy"
                )

            let editor = try XCTUnwrap(                 /* Active editing surface */
                textViews(in: controller.view).first
                {
                    $0.text == (fixture.descriptionOverride ?? "")
                })                                                      /* Editor state under test */

            editor.text = "Edited synthetic body\nSecond paragraph"

            editor.delegate?.textViewDidChange?(editor)

            try await Task.sleep(for: .milliseconds(150))
            XCTAssertTrue(TextEditSaveScheduler.flushAll())

            expected.descriptionOverride = editor.text
            expected.editHistory = try XCTUnwrap(emitted.last?.editHistory)

            XCTAssertEqual(expected.editHistory?.flatMap(\.changes).map(\.field),
                (fixture.editHistory ?? []).flatMap(\.changes).map(\.field)
                    + ["word", "descriptionOverride"])
            XCTAssertEqual(emitted.last, expected)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekRootRequestPopsCardDetailWithoutChangingContent
    /// @brief      Return from a hosted Card Detail to the Week Board without changing records
    /// @details    Opens a synthetic card through canonical routing, then changes the explicit root
    ///             request and checks the real navigation controller stack and retained data
    ///
    /// @return     (Void) records assertion failures for navigation or content regressions
    ///
    /// @throws     Fixture or navigation-controller unwrap failures and task cancellation
    ///
    @MainActor
    func testWeekRootRequestPopsCardDetailWithoutChangingContent() async throws
    {
        try await verifyWeekRowSelection(in: SampleData.lists)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekRowOpensNoteWithStepsAfterReturningToBoard
    /// @brief      Verify week row opens note with steps after returning to board
    /// @details    Exercises `KanbanChecklist`, `KanbanCard` and `KanbanList` in the test fixture
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWeekRowOpensNoteWithStepsAfterReturningToBoard() async throws
    {
        let steps = KanbanChecklist(title: "Steps", style: .steps, items: ["Review", "Publish"])
        let note = KanbanCard(id: 10, word: "Release notes", listTitle: "Friday",
                              checklists: [steps], descriptionOverride: "Keep me", presentation: .note)
        try await verifyWeekRowSelection(in: [KanbanList(id: 4, title: "Friday", cards: [note])])
    }


    #if DEBUG
    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekCardActionMenuStack
    /// @brief      Exercise real Week mounting, including the action menu that overflowed on iPhone
    /// @details    Checks `peak` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWeekCardActionMenuStack() async throws
    {
        var peak = 0
        KanbanCardView.actionMenuProbe = { id in
            guard id == 10 else { return }
            var marker = 0
            let address = withUnsafePointer(to: &marker) { Int(bitPattern: $0) }
            peak = max(peak, Int(bitPattern: pthread_get_stackaddr_np(pthread_self())) - address)
        }
        defer { KanbanCardView.actionMenuProbe = nil }
        let card = KanbanCard(id: 10, word: "Morning", listTitle: "Friday")
        for _ in 0..<PerformanceFixture.level.cycles {
            try await verifyWeekRowSelection(in: [KanbanList(id: 4, title: "Friday", cards: [card])])
        }
        print("WEEK_MENU_DEPTH", peak)
        StackBudget.verify(peak)
        #if arch(arm64)
        XCTAssertLessThan(peak, 512 * 1024)
        #endif
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardHeadingStackFromWeekAndStandaloneList
    /// @brief      Catch deep SwiftUI construction even when the simulator has enough stack to
    ///             survive it
    /// @details    Checks `peak` and `lists` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCardHeadingStackFromWeekAndStandaloneList() async throws
    {
        let week = try XCTUnwrap(PlanningRoutineLibrary.seeded.templates.first { $0.id == PlanningRoutineLibrary.jmrID })
        var card = try XCTUnwrap(week.collection.lists.flatMap(\.cards).first { $0.headerAttachment != nil })
        card.labelIDs = ["day-work"]
        card.word = String(repeating: "Review my plans ", count: 8)
        let original = [KanbanList(id: 4, title: card.listTitle, cards: [card])]
        var lists = original
        let cardID = card.id
        var samples: [Int] = []
        CardDetailView.headingProbe = { id in
            guard id == cardID else { return }
            var marker = 0
            let address = withUnsafePointer(to: &marker) { Int(bitPattern: $0) }
            samples.append(Int(bitPattern: pthread_get_stackaddr_np(pthread_self())) - address)
        }
        defer { CardDetailView.headingProbe = nil }

        ///
        /// @fcn        PlenactBoardDocumentTests.testCardHeadingStackFromWeekAndStandaloneList.checkDepth(_:)
        /// @brief      Check depth
        /// @details    Uses `samples.max`, `StackBudget.verify` and `samples.removeAll`
        ///
        /// @param[in]  route  Route (String)
        ///
        /// @return     (Void) No return value
        ///
        /// @throws     Propagates errors from the throwing calls in checkDepth
        ///
        func checkDepth(_ route: String) throws
        {
            let peak = try XCTUnwrap(samples.max(), "No Card heading rendered from " + route)
            print("CARD_HEADING_DEPTH", route, peak)
            StackBudget.verify(peak)
            // The affected build exceeded 1 MiB on arm64. Leave room for framework variation.
            #if arch(arm64)
            XCTAssertLessThan(peak, 512 * 1024, route)
            #endif
            samples.removeAll()
        }


        try await verifyWeekRowSelection(in: original)
        try checkDepth("Week")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        for attempt in 1...2
        {
            var list = TodayListDetailView(
                lists: Binding(get: { lists }, set: { lists = $0 }), reservedLists: [],
                labelLibrary: .constant(.starter), savedCardIDs: .constant([cardID]),
                listID: 4, currentUserName: "Synthetic", onClose: {}, onOpenWeek: {},
                onPermanentDelete: { _ in XCTFail("Opening must not delete"); return false })
            list.seedDetailForTesting(card)
            let controller = UIHostingController(rootView: list)
            window.rootViewController = controller
            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(600))
            try checkDepth("List " + String(attempt))
            XCTAssertEqual(lists, original)
            window.rootViewController = nil
        }
    }
    #endif

    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekRowOpensCardWithArtworkAndLabels
    /// @brief      Verify week row opens card with artwork and labels
    /// @details    Checks `MemoryLayout` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWeekRowOpensCardWithArtworkAndLabels() async throws
    {
        let week = try XCTUnwrap(PlanningRoutineLibrary.seeded.templates.first { $0.id == PlanningRoutineLibrary.jmrID })
        var card = try XCTUnwrap(week.collection.lists.flatMap(\.cards).first { $0.headerAttachment != nil })
        card.labelIDs = ["day-work"]
        // Keep the header modifier from carrying an entire Card through layout again.
        XCTAssertLessThan(MemoryLayout<CardHeaderPhotoBackground>.size, MemoryLayout<KanbanCard>.size)
        try await verifyWeekRowSelection(in: [KanbanList(id: 4, title: card.listTitle, cards: [card])])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.verifyWeekRowSelection(in:)
    /// @brief      Verify week row selection
    /// @details    Uses `controller.children.compactMap`,
    ///             `UIApplication.shared.connectedScenes.compactMap` and `scene.windows.first`
    ///
    /// @param[in]  initialLists  Initial lists ([KanbanList])
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in verifyWeekRowSelection
    ///
    @MainActor
    private func verifyWeekRowSelection(in initialLists: [KanbanList]) async throws
    {
        var lists = initialLists
        let original = lists                    /* Pre-operation value for preservation checks              */
        let card     = try XCTUnwrap(           /* Synthetic card fixture                                   */
            lists[0].cards.first
            {
                !$0.isSectionDivider
            })                                  /* Card value under verification                            */
        var targetList: Int? = lists[0].id      /* List identity selected before returning to the Week root */
        var targetCard: Int? = card.id          /* Card identity selected before returning to the Week root */
        var saved: Set<Int>  = [card.id]        /* Persisted value under verification                       */


        ///
        /// @fcn        PlenactBoardDocumentTests.verifyWeekRowSelection.board(_:)
        /// @brief      Construct the same Board identity with a new root request
        /// @details    Reuses fixture bindings so hosting updates preserve navigation state
        ///
        /// @param[in]  request  Explicit Board-root request value
        ///
        /// @return     (ContentView) synthetic Board with canonical navigation bindings
        ///
        func board(_ request: Int) -> ContentView
        {
            ContentView(
                lists: Binding(get:
                    {
                        lists
                    }, set:
                    {
                        lists = $0
                    }),
                boardTargetListID: Binding(get:
                    {
                        targetList
                    }, set:
                    {
                        targetList = $0
                    }),
                boardTargetCardID: Binding(get:
                    {
                        targetCard
                    }, set:
                    {
                        targetCard = $0
                    }),
                boardRootRequest: request,
                savedCardIDs: Binding(get:
                    {
                        saved
                    }, set:
                    {
                        saved = $0
                    }),
                onListsChanged:
                {
                    _ in
                    XCTFail("Returning to Week must not save or edit records")
                },
                retainedAttachmentLists:
                {
                    []
                }
            )
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.verifyWeekRowSelection.navigation(in:)
        /// @brief      Locate the hosted Board's native navigation controller
        /// @details    Recursively searches child controllers without altering their hierarchy
        ///
        /// @param[in]  controller  Root controller to inspect
        ///
        /// @return     (UINavigationController?) first navigation controller found
        ///
        func navigation(in controller: UIViewController) -> UINavigationController?
        {
            if let navigation = controller
            as? UINavigationController          /* Navigation controller found in the hosted hierarchy */
            {
                return navigation
            }


            return controller.children.compactMap
            {
                navigation(in: $0)
            } .first
        }


        let controller = UIHostingController(rootView: board(0))        /* Hosted controller for layout assertions */
        let scene      = try XCTUnwrap(                                 /* Owning window scene                     */
            UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)                                                   /* Active scene for UI hosting     */
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Previously focused window               */
        let window   = UIWindow(windowScene: scene)                     /* Temporary window for UI hosting         */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
        }


        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = controller

        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()

        try await Task.sleep(for: .milliseconds(600))

        let stack = try XCTUnwrap(navigation(in: controller))           /* Navigation stack under test */

        XCTAssertEqual(stack.viewControllers.count, 2, "The fixture must actually open Card Detail")

        controller.rootView = board(1)

        try await Task.sleep(for: .milliseconds(600))

        XCTAssertEqual(stack.viewControllers.count, 1, "An explicit Week tap must pop Card Detail")
        // A direct target bypasses the native link. Exercise a visible Week row as well.

        ///
        /// @fcn        PlenactBoardDocumentTests.verifyWeekRowSelection.visibleRows(_:)
        /// @brief      Resolve visible rows for verifyWeekRowSelection
        /// @details    Uses `view.subviews.flatMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UICollectionViewCell]) visible rows
        ///
        func visibleRows(_ view: UIView) -> [UICollectionViewCell]
        {
            if let collection = view as? UICollectionView { return collection.visibleCells }
            return view.subviews.flatMap(visibleRows)
        }


        let cell = try XCTUnwrap(visibleRows(controller.view).first { cell in
            cell.contentView.interactions.contains { ($0 as? UIDragInteraction)?.delegate is BoardCardDragSource.Coordinator }
        })
        let collection = try XCTUnwrap(sequence(first: cell.superview, next: { $0?.superview })
            .prefix(while: { $0 != nil }).compactMap { $0 as? UICollectionView }.first)
        let center = cell.contentView.convert(CGPoint(x: cell.contentView.bounds.midX, y: cell.contentView.bounds.midY), to: window)
        let hit = try XCTUnwrap(window.hitTest(center, with: nil))
        XCTAssertTrue(hit.isDescendant(of: cell.contentView), "Week touch missed the drag surface: \(hit)")
        let lifts = (cell.contentView.gestureRecognizers ?? []).compactMap { $0 as? UILongPressGestureRecognizer }
        XCTAssertTrue(lifts.contains { $0.isEnabled && $0.minimumPressDuration == 0.22 && $0.allowableMovement == 18 }, "Lift configuration \(lifts.map { ($0.isEnabled, $0.minimumPressDuration, $0.allowableMovement) })")
        let row = try XCTUnwrap(collection.indexPath(for: cell))
        collection.delegate?.collectionView?(collection, didSelectItemAt: row)
        try await Task.sleep(for: .milliseconds(850))
        XCTAssertEqual(stack.viewControllers.count, 2, "A Week row selection must open one detail")
        XCTAssertEqual(lists, original)
        XCTAssertEqual(saved, [card.id])
        XCTAssertNil(targetList)
        XCTAssertNil(targetCard)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayViewNativeDragReordersCanonicalNotesAndPreservesCancelledDrags
    /// @brief      Exercise the focused Day view's actual native drag and drop callbacks
    /// @details    Checks append, divider boundaries, cancellation, and outside drops against the
    ///             canonical binding without changing record content
    ///
    /// @return     (Void) records assertion failures for interaction installation or row layout
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    @MainActor
    func testDayViewNativeDragReordersCanonicalNotesAndPreservesCancelledDrags() async throws
    {
        let note = KanbanCard(                                                                          /* Note content record        */
            id: 10, word: "Synthetic Note", listTitle: "Thursday",
            checklists: [], descriptionOverride: "Retained body", presentation: .note)
        let divider  =                                                                                  /* Structural section divider */
            KanbanCard(id: 11, word: "--", listTitle: "Thursday", isDivider: true, checklists: [])
        let card     =                                                                                  /* Synthetic card fixture     */
            KanbanCard(id: 12, word: "Synthetic Card", listTitle: "Thursday", checklists: [])
        var lists    =                                                                                  /* Ordered List records       */
            [KanbanList(id: 4, title: "Thursday", cards: [note, divider, card])]
        let original = lists                                                                            /* Baseline before changes    */
        let scene    =                                                                                  /* Owning window scene        */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                                        /* Prior key window           */
        let window   = UIWindow(windowScene: scene)                                                     /* Synthetic scene window     */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testDayViewNativeDragReordersCanonicalNotesAndPreservesCancelledDrags.collectionView(in:)
        /// @brief      Find collection view in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UICollectionView. Returns the first
        ///             qualifying match, or nil when none is present
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (UICollectionView?) matching or resolved value, or nil when unavailable
        ///
        func collectionView(in view: UIView) -> UICollectionView?
        {
            if let collection = view as? UICollectionView
            {
                return collection
            }

            return view.subviews.compactMap
            {
                collectionView(in: $0)
            } .first
        }


        let controller = UIHostingController(           /* Native view controller */
            rootView: TodayListDetailView(
                lists: Binding(get:
                    {
                        lists
                    }, set:
                    {
                        lists = $0
                    }), reservedLists: [],
                labelLibrary: .constant(.starter), savedCardIDs: .constant([note.id]),
                listID: 4, currentUserName: "Synthetic", onClose:
                {
                }, onOpenWeek:
                {
                },
                onPermanentDelete:
                {
                    _ in
                    XCTFail("Dragging must not delete");
                    return false
                }
            ))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = controller

        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(250))

        TransferConfirmationPresenter.shared.showUndo(
            TransferConfirmation(title: "Other section", destination: "Another day")
        )
        {
            true
        }

        defer
        {
            TransferConfirmationPresenter.shared.dismiss()
        }

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(scene.windows.contains
            {
                !$0.isHidden && $0.windowLevel > .alert
            })

        let collection =                                                                /* Synthetic collection fixture    */
            try XCTUnwrap(collectionView(in: controller.view))
        let noteCell   =                                                                /* Note cell                       */
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)))
        let source     = try XCTUnwrap(                                                 /* Source value for this operation */
            noteCell.contentView.interactions.compactMap
            {
                ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator
            } .first)

        XCTAssertEqual(collection.numberOfItems(inSection: 0), 4)

        let receiver =                                                                  /* Receiver comparison fixture */
            try XCTUnwrap(collection.dropDelegate as? BoardCardDropSurface.Coordinator)
        let item     =                                                                  /* Item under consideration    */
            UIDragItem(itemProvider: source.begin(at: noteCell.convert(CGPoint(x: 30, y: 30), to: window)))

        item.localObject = source

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(receiver.accepts([item]))
        XCTAssertFalse(receiver.perform([item], at: CGPoint(x: -100, y: -100)))
        source.finish()
        XCTAssertEqual(lists, original, "An outside drop must not mutate canonical records")

        let secondItem =        /* Second item */
            UIDragItem(itemProvider: source.begin(at: noteCell.convert(CGPoint(x: 30, y: 30), to: window)))

        secondItem.localObject = source

        try await Task.sleep(for: .milliseconds(100))

        let addCell  =                                                                  /* Add cell  */
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 3, section: 0)))
        let endPoint =                                                                  /* End point */
            addCell.convert(CGPoint(x: 30, y: addCell.bounds.midY), to: window)

        XCTAssertTrue(receiver.perform([secondItem], at: endPoint))
        source.finish()
        XCTAssertEqual(lists[0].cards, [1, 2, 0].map { original[0].cards[$0] })
        XCTAssertEqual(Set(lists[0].cards.map(\.id)), Set(original[0].cards.map(\.id)))

        try await Task.sleep(for: .milliseconds(150))

        let currentCell   =                                                             /* Current cell   */
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 2, section: 0)))
        let currentSource = try XCTUnwrap(                                              /* Current source */
            currentCell.contentView.interactions.compactMap
            {
                ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator
            } .first)

        _ = currentSource.begin(at: currentCell.convert(CGPoint(x: 30, y: 30), to: window))

        currentSource.finish()
        XCTAssertEqual(lists[0].cards, [1, 2, 0].map { original[0].cards[$0] },
            "Cancelled drags retain order and content"
        )

        let returnItem = UIDragItem(            /* Return item */
            itemProvider: currentSource.begin(
                at: currentCell.convert(CGPoint(x: 30, y: 30), to: window)
            ))

        returnItem.localObject = currentSource

        try await Task.sleep(for: .milliseconds(100))

        let dividerCell     =                                                           /* Divider cell     */
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 0, section: 0)))
        let firstPoint      =                                                           /* First point      */
            dividerCell.convert(CGPoint(x: 30, y: 1), to: window)
        let currentReceiver =                                                           /* Current receiver */
            try XCTUnwrap(collection.dropDelegate as? BoardCardDropSurface.Coordinator)

        XCTAssertTrue(currentReceiver.perform([returnItem], at: firstPoint))
        currentSource.finish()
        XCTAssertEqual(lists, original,
            "Dragging before a divider must restore the original complete records"
        )

        try await Task.sleep(for: .milliseconds(150))

        let movableDividerCell =                                                        /* Movable divider cell */
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 1, section: 0)))
        let dividerSource      = try XCTUnwrap(                                         /* Divider source       */
            movableDividerCell.contentView.interactions.compactMap
            {
                ($0 as? UIDragInteraction)?.delegate as? BoardCardDragSource.Coordinator
            } .first)
        let dividerItem = UIDragItem(                                                   /* Divider item         */
            itemProvider: dividerSource.begin(
                at: movableDividerCell.convert(CGPoint(x: 30, y: 10), to: window)
            ))

        dividerItem.localObject = dividerSource

        try await Task.sleep(for: .milliseconds(100))

        let dividerReceiver =                                                           /* Divider receiver */
            try XCTUnwrap(collection.dropDelegate as? BoardCardDropSurface.Coordinator)
        let tailCell        =                                                           /* Tail cell        */
            try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 3, section: 0)))

        XCTAssertTrue(
            dividerReceiver.perform(
                [dividerItem],
                at: tailCell.convert(
                    CGPoint(x: 30, y: tailCell.bounds.midY), to: window
                )))
        dividerSource.finish()
        XCTAssertEqual(lists[0].cards, [0, 2, 1].map { original[0].cards[$0] })
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testHeaderLabelsWrapForNarrowWidthsAndLargeText
    /// @brief      Verify header labels wrap for narrow widths and large text
    /// @details    Checks `many.width`, `many.height` and `accessible.height` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testHeaderLabelsWrapForNarrowWidthsAndLargeText() throws
    {
        let labels = LabelLibrary.starter.includingDayAreas.labels.prefix(8).map { $0 }
        let single = UIHostingController(rootView: CardHeaderLabels(labels: [labels[0]], canEdit: true, onEdit: {}))
        let wrapped = UIHostingController(rootView: CardHeaderLabels(labels: labels, canEdit: true, onEdit: {}))
        let large = UIHostingController(rootView: CardHeaderLabels(labels: labels, canEdit: false, onEdit: {})
            .environment(\.dynamicTypeSize, .accessibility3))
        let limit = CGSize(width: 220, height: 3000)
        let one = single.sizeThatFits(in: limit)
        let many = wrapped.sizeThatFits(in: limit)
        let accessible = large.sizeThatFits(in: limit)
        XCTAssertLessThanOrEqual(many.width, limit.width)
        XCTAssertGreaterThan(many.height, one.height)
        XCTAssertGreaterThan(accessible.height, many.height)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedEditingPermissionIsSessionOnlyAndDoesNotUnlockLocks
    /// @brief      Verify completed editing permission is session only and does not unlock locks
    /// @details    Checks `CompletedItemEditingPolicy.requiresConfirmation` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testCompletedEditingPermissionIsSessionOnlyAndDoesNotUnlockLocks()
    {
        XCTAssertTrue(CompletedItemEditingPolicy.requiresConfirmation(completed: true, approved: false, locked: false))
        XCTAssertFalse(CompletedItemEditingPolicy.requiresConfirmation(completed: true, approved: true, locked: false))
        XCTAssertFalse(CompletedItemEditingPolicy.requiresConfirmation(completed: false, approved: false, locked: false))
        XCTAssertFalse(CompletedItemEditingPolicy.requiresConfirmation(completed: true, approved: false, locked: true))
        XCTAssertFalse(CompletedItemEditingPolicy.requiresConfirmation(completed: true, approved: false, locked: false, divider: true))
        // New visits begin unapproved; granting permission does not change completion or persistent locks.
        XCTAssertTrue(CompletedItemEditingPolicy.requiresConfirmation(completed: true, approved: false, locked: false))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedCardAndNoteMountReadingSurfaceWithoutWriting
    /// @brief      Verify completed card and note mount reading surface without writing
    /// @details    Checks that `detail.requiresCompletedEditConfirmation` is true and
    ///             `card.isEditingLocked` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletedCardAndNoteMountReadingSurfaceWithoutWriting() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }

        ///
        /// @fcn        PlenactBoardDocumentTests.testCompletedCardAndNoteMountReadingSurfaceWithoutWriting.descendants(_:)
        /// @brief      Resolve descendants
        /// @details    Returns `[view] + view.subviews.flatMap(descendants)`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UIView]) descendants
        ///
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }


        for presentation in ItemPresentation.allCases
        {
            var card = KanbanCard(id: 912, word: "Completed synthetic item", listTitle: "Sunday",
                checklists: [KanbanChecklist(title: "Steps", items: ["Retained step"])],
                descriptionOverride: "Retained writing", presentation: presentation)
            card.isTitleChecked = true
            var emissions: [KanbanCard] = []
            let detail = CardDetailView(card: card, onTitleToggle: { emissions.append($0) })
            XCTAssertTrue(detail.requiresCompletedEditConfirmation)
            XCTAssertFalse(card.isEditingLocked)
            let host = UIHostingController(rootView: detail)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()
            XCTAssertFalse(descendants(host.view).contains { ($0 as? UITextField)?.isEnabled == true })
            XCTAssertFalse(descendants(host.view).contains { ($0 as? UITextView)?.isEditable == true })
            XCTAssertTrue(emissions.isEmpty, "Reading a completed item must not write or reopen it")
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("plenact-completed-\(presentation.rawValue).png")
            try image.pngData()?.write(to: url)
            print("Completed item preview: \(url.path)")
            window.rootViewController = nil
            try await Task.sleep(for: .milliseconds(50))
            XCTAssertTrue(emissions.isEmpty, "Leaving without approval must not save an edit")
        }
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDeletingEarlierCompletionPreservesCurrentStateAndRoundTrips
    /// @brief      Verify deleting earlier completion preserves current state and round trips
    /// @details    Checks that `card.isTitleChecked` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDeletingEarlierCompletionPreservesCurrentStateAndRoundTrips() throws
    {
        var card = KanbanCard(id: 920, word: "Synthetic", listTitle: "Today")
        card.isTitleChecked = true
        XCTAssertTrue(card.setCompletionReflection(eventID: card.currentCompletion?.id, rating: 4, text: "Earlier experience"))
        card.isTitleChecked = false
        card.isTitleChecked = true
        XCTAssertTrue(card.setCompletionReflection(eventID: card.currentCompletion?.id, rating: 5, text: "Current experience"))
        let earlier = try XCTUnwrap(card.completionEvents?.first)
        let current = try XCTUnwrap(card.currentCompletion)
        card.dismissedActivityIDs = ["completion/\(earlier.id.uuidString)/completion", "unrelated"]
        XCTAssertTrue(card.removeEarlierCompletion(earlier))
        XCTAssertTrue(card.isTitleChecked)
        XCTAssertEqual(card.currentCompletion, current)
        XCTAssertEqual(card.completionEvents, [current])
        XCTAssertEqual(card.dismissedActivityIDs, ["unrelated"])
        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)), card)
        XCTAssertFalse(card.removeEarlierCompletion(current), "Current completion must never be deletable here")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDeletingEarlierCompletionRejectsLockedMissingAndChangedEvents
    /// @brief      Verify deleting earlier completion rejects locked missing and changed events
    /// @details    Checks `locked.removeEarlierCompletion`, `locked` and
    ///             `card.removeEarlierCompletion` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDeletingEarlierCompletionRejectsLockedMissingAndChangedEvents() throws
    {
        var card = KanbanCard(id: 921, word: "Synthetic", listTitle: "Today")
        card.isTitleChecked = true
        card.isTitleChecked = false
        card.isTitleChecked = true
        let earlier = try XCTUnwrap(card.completionEvents?.first)
        var locked = card
        locked.isEditingLocked = true
        let lockedBaseline = locked
        XCTAssertFalse(locked.removeEarlierCompletion(earlier))
        XCTAssertEqual(locked, lockedBaseline)
        let baseline = card
        XCTAssertFalse(card.removeEarlierCompletion(ItemCompletionEvent(completedAt: .now)))
        XCTAssertEqual(card, baseline)
        card.completionEvents?[0].reflection = "A newer edit"
        let changed = card
        XCTAssertFalse(card.removeEarlierCompletion(earlier))
        XCTAssertEqual(card, changed)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEarlierCompletionDeletionMergesLiveOwnerAndRespectsRejectedBinding
    /// @brief      Verify earlier completion deletion merges live owner and respects rejected
    ///             binding
    /// @details    Checks `request.deleteEarlier` and `lists` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testEarlierCompletionDeletionMergesLiveOwnerAndRespectsRejectedBinding() throws
    {
        var before = KanbanCard(id: 922, word: "Synthetic", listTitle: "Today")
        before.isTitleChecked = true
        before.isTitleChecked = false
        let earlier = try XCTUnwrap(before.completionEvents?.first)
        var completed = before
        completed.isTitleChecked = true
        let request = try XCTUnwrap(CompletionReflectionRequest(before: before, after: completed, listID: 2))
        var lists = [KanbanList(id: 2, title: "Today", cards: [completed])]
        lists[0].cards[0].word = "Latest writing"
        let baseline = lists
        let rejected = Binding(get: { lists }, set: { _ in })
        XCTAssertFalse(request.deleteEarlier(in: rejected, event: earlier))
        XCTAssertEqual(lists, baseline)
        let accepted = Binding(get: { lists }, set: { lists = $0 })
        XCTAssertTrue(request.deleteEarlier(in: accepted, event: earlier))
        XCTAssertEqual(lists[0].cards[0].word, "Latest writing")
        XCTAssertEqual(lists[0].cards[0].currentCompletion?.id, request.id)
        XCTAssertEqual(lists[0].cards[0].completionEvents?.count, 1)
        lists[0].cards[0].isTitleChecked = false
        let reopened = lists
        XCTAssertFalse(request.deleteEarlier(in: &lists, event: earlier))
        XCTAssertEqual(lists, reopened)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testEarlierCompletionDeletionUsesCheckedDetailSaveAndPermission
    /// @brief      Verify earlier completion deletion uses checked detail save and permission
    /// @details    Checks that `saved` is nil and `editor.requiresCompletedEditConfirmation` is
    ///             true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testEarlierCompletionDeletionUsesCheckedDetailSaveAndPermission() throws
    {
        var card = KanbanCard(id: 923, word: "Synthetic", listTitle: "Today")
        card.isTitleChecked = true
        card.isTitleChecked = false
        card.isTitleChecked = true
        let earlier = try XCTUnwrap(card.completionEvents?.first)
        let current = card.currentCompletion
        var saved: KanbanCard?
        let editor = CardDetailView(card: card, onSaveChecked: { saved = $0; return true })
        XCTAssertFalse(editor.deleteEarlierCompletion(earlier))
        XCTAssertNil(saved)
        editor.completedEditingSession.approve()
        XCTAssertTrue(editor.deleteEarlierCompletion(earlier))
        XCTAssertEqual(saved?.currentCompletion, current)
        XCTAssertEqual(saved?.completionEvents?.count, 1)
        XCTAssertTrue(saved?.isTitleChecked == true)
        var rejectedWrites = 0
        let failed = CardDetailView(card: card, onSaveChecked: { _ in rejectedWrites += 1; return false })
        failed.completedEditingSession.approve()
        XCTAssertFalse(failed.deleteEarlierCompletion(earlier))
        XCTAssertEqual(rejectedWrites, 1)
        XCTAssertEqual(failed.lastSavedHistoryCard, card)
        editor.completedEditingSession.reset()
        XCTAssertTrue(editor.requiresCompletedEditConfirmation)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekDividerRowOpensEditorWithoutChangingSection
    /// @brief      Verify week divider row opens editor without changing section
    /// @details    Uses `try await checkDividerRow(inDay: false)`
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWeekDividerRowOpensEditorWithoutChangingSection() async throws
    {
        try await checkDividerRow(inDay: false)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayDividerRowHitAreas
    /// @brief      Verify day divider row hit areas
    /// @details    Uses `try await checkDividerRow(inDay: true)`
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDayDividerRowHitAreas() async throws
    {
        try await checkDividerRow(inDay: true)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayMyWeekDividerAboveWorkHitArea
    /// @brief      Verify day my week divider above work hit area
    /// @details    Checks `list.cards` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDayMyWeekDividerAboveWorkHitArea() async throws
    {
        let calendar = Calendar.current
        let day = try XCTUnwrap(PlanningDate.date("2026-12-23", calendar: calendar))
        let afternoon = try XCTUnwrap(calendar.date(bySettingHour: 16, minute: 32, second: 0, of: day))
        let week = try PlanningTemplateApplication.apply(
            PlanningRoutineLibrary.jmr, to: DatedPlanningWeek.make(for: day, calendar: calendar),
            date: day, calendar: calendar, mode: .replace, now: afternoon)
        let id = try XCTUnwrap(week.dayListIDs[PlanningDate.key(day, calendar: calendar)])
        let list = try XCTUnwrap(week.collection.lists.first { $0.id == id })
        let work = try XCTUnwrap(list.cards.firstIndex { $0.word == "Work" })
        guard work >= 2 else { return XCTFail("Missing morning routine") }
        XCTAssertEqual(list.cards[work - 2].word, "Morning Starbucks Pow-wow")
        XCTAssertTrue(list.cards[work - 1].isSectionDivider)
        try await checkDividerRow(inDay: true, routine: list, day: day, index: work - 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.checkDividerRow(inDay:routine:day:index:)
    /// @brief      Check divider row
    /// @details    Uses `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`
    ///             and `previous?.makeKeyAndVisible`
    ///
    /// @param[in]  inDay    In day (Bool)
    /// @param[in]  routine  Routine (KanbanList?)
    /// @param[in]  date     Date used for the operation
    /// @param[in]  index    Position in the collection
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in checkDividerRow
    ///
    @MainActor
    private func checkDividerRow(inDay: Bool, routine: KanbanList? = nil, day date: Date = .now, index: Int = 0) async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }

        ///
        /// @fcn        PlenactBoardDocumentTests.checkDividerRow.find(_:in:)
        /// @brief      Find for checkDividerRow
        /// @details    Uses `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  type  Type (T.Type)
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (T?) find when available
        ///
        func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
            if let match = view as? T { return match }
            return view.subviews.lazy.compactMap { find(type, in: $0) }.first
        }


        let examples = routine.map { [$0] } ?? ["---", "--- Morning"].map { title in
            var list = KanbanList(id: 4, title: "Friday", cards: [])
            list.cards = [list.makeItem(id: 1, title: title), list.makeItem(id: 2, title: "Breakfast")]
            return list
        }
        for list in examples
        {
            let divider = list.cards[index]
            let host: UIViewController
            if inDay {
                var day = TodayListDetailView(
                    lists: Binding(get: { [list] }, set: { XCTAssertTrue($0 == [list], "Opening a divider changed the list") }), reservedLists: [],
                    labelLibrary: .constant(.starter), savedCardIDs: .constant([]),
                    listID: list.id, currentUserName: "Synthetic", onClose: {}, onOpenWeek: {},
                    onPermanentDelete: { _ in XCTFail("Opening must not delete"); return false })
                day.representedDate = date
                host = UIHostingController(rootView: day)
            } else {
                host = UIHostingController(rootView: ContentView(
                    lists: .constant([list]), onListsChanged: { _ in XCTFail("Opening a divider changed the list") },
                    retainedAttachmentLists: { [] }))
            }
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(500))
            let rows = try XCTUnwrap(find(UICollectionView.self, in: host.view))
            let dividerRow = IndexPath(item: index + 1, section: 0)
            let cell = try XCTUnwrap(rows.cellForItem(at: dividerRow))
            let bounds = cell.contentView.bounds
            if inDay { XCTAssertGreaterThanOrEqual(bounds.height, 44) }
            for y in [bounds.midY - 16, bounds.midY, bounds.midY + 16] {
                let point = cell.contentView.convert(CGPoint(x: bounds.midX, y: y), to: window)
                let hit = try XCTUnwrap(window.hitTest(point, with: nil))
                XCTAssertTrue(hit.isDescendant(of: cell.contentView))
            }
            // Day uses a direct button. DayDividerTap.sh exercises the actual touch.
            if inDay { continue }
            XCTAssertNotEqual(rows.delegate?.collectionView?(rows, shouldSelectItemAt: dividerRow), false)
            rows.delegate?.collectionView?(rows, didSelectItemAt: dividerRow)
            try await Task.sleep(for: .milliseconds(650))
            let toggle = try XCTUnwrap(find(UISwitch.self, in: host.view), "Did not open the divider editor for " + divider.word)
            XCTAssertEqual(toggle.isOn, divider.isSectionHeader)
        }
    }
}
