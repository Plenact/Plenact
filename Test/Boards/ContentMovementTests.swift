// -------------------------------------------------------------------------------------------------
// @file       ContentMovementTests.swift
// @brief      Content Movement regression tests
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
/// ContentMovement regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testVisibleReorderingMapsPastCollapsedContentAndRevealsTheMovedCard
    /// @brief      Verify visible reordering maps past collapsed content and reveals the moved card
    /// @details    Exercises `DaySections.visibleMove`, `DaySections.reordered`,
    ///             `DaySections.reveal`. Checks `XCTAssertEqual(move.id, 5)`;
    ///             `XCTAssertEqual(move.index, 3)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testVisibleReorderingMapsPastCollapsedContentAndRevealsTheMovedCard() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testVisibleReorderingMapsPastCollapsedContentAndRevealsTheMovedCard.card(_:_:)
        /// @brief      Prepare card for the enclosing regression test
        /// @details    Supplies the local fixture for visible Reordering Maps Past Collapsed
        ///             Content And Reveals The Moved Card
        ///
        /// @param[in]  id     Starting numeric card ID or owner-local content identity
        /// @param[in]  title  Display title or proposed title text
        ///
        /// @return     (KanbanCard) result described by this operation's contract
        ///
        func card(_ id: Int, _ title: String) -> KanbanCard
        {
            KanbanCard(id: id, word: title, listTitle: "Day", checklists: [])
        }


        var heading = card(1, "--- Morning")    /* Section heading text */

        heading.appearance = ItemAppearance(accent: .orange, sectionCollapsed: true)

        let cards = [           /* Card records under consideration */
            card(0, "Before"), heading, card(2, "Hidden"), card(3, "--- Evening"), card(4, "Visible"), card(5,
                "Last"
            )
        ]
        let move = try XCTUnwrap(       /* Move comparison fixture */
            DaySections.visibleMove(cards, sourceOffsets: IndexSet(integer: 4), destinationOffset: 2))

        XCTAssertEqual(move.id, 5)
        XCTAssertEqual(move.index, 3)

        var result =                                                            /* Accumulated output value */
            DaySections.reordered(cards, itemID: move.id, to: move.index)

        DaySections.reveal(move.id, in: &result)
        XCTAssertEqual(result.map(\.id), [0, 1, 2, 5, 3, 4])
        XCTAssertEqual(DaySections.visible(result).map(\.id), result.map(\.id))
        XCTAssertEqual(Set(result.map(\.id)), Set(cards.map(\.id)))
        XCTAssertEqual(result.first
            {
                $0.id == 2
            }, cards[2], "Hidden content remains intact")

        var lists = [KanbanList(id: 1, title: "Day", cards: cards)]     /* Ordered List records */

        XCTAssertTrue(try BoardCardMovement.move(5, to: 1, before: 3, in: &lists))
        XCTAssertEqual(lists[0].cards.map(\.id), [0, 1, 2, 5, 3, 4])
        XCTAssertEqual(lists[0].cards.first
            {
                $0.id == 1
            }?.appearance?.sectionCollapsed, false)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSingleListViewModePersistsWithoutConvertingOrReorderingContent
    /// @brief      Verify single list view mode persists without converting or reordering content
    /// @details    Exercises `list.setSingleListViewMode`, `anotherDay.setSingleListViewMode`.
    ///             Checks `XCTAssertEqual(list.singleListViewMode, .cards)`;
    ///             `XCTAssertEqual(restored.singleListViewMode, .noteList)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testSingleListViewModePersistsWithoutConvertingOrReorderingContent() throws
    {
        var list = KanbanList(          /* Synthetic list fixture */
            id: 4, title: "Wednesday",
            cards: [
                KanbanCard(
                    id: 1, word: "Task", listTitle: "Wednesday", isTitleChecked: true,
                    checklists: [
                        KanbanChecklist(title: "Steps", items: [KanbanChecklistItem(title: "Done", isCompleted: true)])
                    ]),
                KanbanCard(
                    id: 2, word: "A note", listTitle: "Wednesday", checklists: [],
                    descriptionOverride: "Keep this writing", presentation: .note)
            ])

        list.appearance = ItemAppearance(icon: .tasks)

        let original = list     /* Baseline before changes */

        XCTAssertEqual(list.singleListViewMode, .cards)
        list.setSingleListViewMode(.noteList)

        let restored =                                                                  /* Recovered state under review */
            try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

        XCTAssertEqual(restored.singleListViewMode, .noteList)
        XCTAssertEqual(restored.cards, original.cards)
        XCTAssertEqual(restored.archivedCards, original.archivedCards)
        XCTAssertEqual(restored.appearance?.icon, original.appearance?.icon)
        list.setSingleListViewMode(.cards)
        XCTAssertEqual(list.cards, original.cards)
        XCTAssertEqual(list.singleListViewMode, .cards)
        XCTAssertFalse(ItemAppearance(listViewMode: .noteList).isEmpty)
        XCTAssertNil(try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8)).listViewMode)

        var anotherDay = KanbanList(id: 5, title: "Thursday", cards: [])        /* Another day */

        XCTAssertEqual(anotherDay.singleListViewMode, .cards)
        anotherDay.setSingleListViewMode(.noteList)
        XCTAssertEqual(anotherDay.singleListViewMode, .noteList)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testKeepTomorrowDecisionPersistsWithoutCopyingOrRetimingTheTableItem
    /// @brief      Verify keep tomorrow decision persists without copying or retiming the table
    ///             item
    /// @details    Exercises `DatedPlanningWeek.make`, `.now.addingTimeInterval`,
    ///             `TodayReviewSelection.items`. Checks
    ///             `XCTAssertEqual(restored.eveningReview?.decisions.first?.action,
    ///             .keepTomorrow)`; `XCTAssertTrue(TodayReviewSelection.pending(items, review:
    ///             restored.eveningReview).isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testKeepTomorrowDecisionPersistsWithoutCopyingOrRetimingTheTableItem() throws
    {
        let suite    = "ReviewCarryTests." + UUID().uuidString          /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let week  = DatedPlanningWeek.make(for: .now)                   /* Synthetic week fixture     */
        var table =                                                     /* Table content under review */
            PersonalCollection(title: "On the Table", kind: .list)
        var card  = KanbanCard(                                         /* Synthetic card fixture     */
            id: 0, word: "Go to the grocery store", listTitle: table.title, checklists: [], createdAt: .now)

        card.dueDate = .now.addingTimeInterval(-3600)
        table.lists[0].cards = [card]

        let access = PlanningCalendarAccess(                                                    /* Scoped workspace operations     */
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [table],
            saveWeek:
            {
                _ in
                XCTFail("Keep must not save/move the source");
                return false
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
                XCTFail("Keep must not save/move the source");
                return false
            })
        var plan  = DailyPlan(date: .now)                                                       /* Daily planning record           */
        let items = TodayReviewSelection.items(                                                 /* Items being processed           */
            plan: plan, date: .now, access: access, referenceLabelIDs: [], calendar: .current)
        let source =                                                                            /* Source value for this operation */
            DailyPlanPriority(try XCTUnwrap(items.first))
        var review = DailyEveningReview()                                                       /* Review record being inspected   */

        review.decisions = [DailyReviewDecision(source: source, result: source, action: .keepTomorrow)]
        plan.eveningReview = review

        try DailyReviewTransaction.perform(in: defaults)
        {
            _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)
        }

        let restored =                                                          /* Recovered state under review */
            try XCTUnwrap(DailyPlanStore.load(from: defaults).plans[plan.id])

        XCTAssertEqual(restored.eveningReview?.decisions.first?.action, .keepTomorrow)
        XCTAssertTrue(TodayReviewSelection.pending(items, review: restored.eveningReview).isEmpty)
        XCTAssertEqual(TodayReviewSelection.pending(items, review: nil).count, 1,
            "Tomorrow gets a fresh decision"
        )
        XCTAssertEqual(access.library[0], table)
        XCTAssertEqual(access.library[0].lists[0].cards[0].dueDate, card.dueDate)
        XCTAssertEqual(
            try JSONDecoder().decode(DailyReviewAction.self, from: JSONEncoder().encode(DailyReviewAction.table)),
            .table)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWholeListMoveRejectsUnavailableOrSameBoardWithoutMutation
    /// @brief      Verify whole list move rejects unavailable or same board without mutation
    /// @details    Exercises `CrossBoardListMovement.move`. Checks `XCTAssertThrowsError(try
    ///             CrossBoardListMovement.move(listID: 4, from: source.id, to: destination,
    ///             collections: &boards))`; `XCTAssertEqual(boards, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testWholeListMoveRejectsUnavailableOrSameBoardWithoutMutation() throws
    {
        var source =                                            /* Source value for this operation */
            PersonalCollection(title: "Source", kind: .board)

        source.lists = [KanbanList(id: 4, title: "List", cards: [])]

        var archived =                                          /* Archived records or state */
            PersonalCollection(title: "Archived", kind: .board)

        archived.isArchived = true

        var boards   = [source, archived]       /* Boards lookup entries   */
        let original = boards                   /* Baseline before changes */

        for destination in [source.id, archived.id, UUID()]
        {
            XCTAssertThrowsError(
                try CrossBoardListMovement.move(listID: 4, from: source.id, to: destination, collections: &boards))
            XCTAssertEqual(boards, original)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTransferConfirmationsNameDestinationAndDistinguishCopies
    /// @brief      Verify transfer confirmations name destination and distinguish copies
    /// @details    Checks `XCTAssertEqual(TransferConfirmation(title: "Garden path", destination:
    ///             "Garden / Ideas").message, "Moved ‘Garden path’ to Garden / Ideas.")`;
    ///             `XCTAssertEqual(TransferConfirmation(title: "My note", destination:
    ///             "Journal").message, "Moved ‘My note’ to Journal.")`
    ///
    /// @return     (Void) no return value
    ///
    func testTransferConfirmationsNameDestinationAndDistinguishCopies()
    {
        XCTAssertEqual(
            TransferConfirmation(title: "Garden path", destination: "Garden / Ideas").message,
            "Moved ‘Garden path’ to Garden / Ideas.")
        XCTAssertEqual(
            TransferConfirmation(title: "My note", destination: "Journal").message,
            "Moved ‘My note’ to Journal.")
        XCTAssertEqual(
            TransferConfirmation(title: "Ideas", destination: "Home", action: .copied).message,
            "Copied ‘Ideas’ to Home.")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCrossBoardMoveReservesArchivedIdentitiesAndPreservesFormat
    /// @brief      Verify cross board move reserves archived identities and preserves format
    /// @details    Exercises `CrossBoardCardMovement.move`, `original.replacingLocation`,
    ///             `saved.contains`. Checks `XCTAssertNotEqual(moved.id, original.id)`;
    ///             `XCTAssertEqual(moved, original.replacingLocation(id: moved.id, listTitle:
    ///             "Monday"))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCrossBoardMoveReservesArchivedIdentitiesAndPreservesFormat() throws
    {
        var original = SampleData.lists[0].cards[0]     /* Baseline before changes */

        original.displayFormat = .picture

        var week = [KanbanList(id: 10, title: "Monday", cards: [])]     /* Synthetic week fixture */

        week[0].archivedCards = [original]

        var library =                                           /* Retained library contents */
            PersonalCollection(title: "Ideas", kind: .list)

        library.lists = [KanbanList(id: 20, title: "Ideas", cards: [original])]
        library.savedCardIDs = [original.id]

        var collections = [library]     /* Retained personal collections */
        var saved       = Set<Int>()    /* Saved state under review      */

        let result = try CrossBoardCardMovement.move(
            original, from: library.id,
            to: CardMoveDestination(collectionID: nil, listID: 10, title: "Monday", group: "Week"),
            week: &week, collections: &collections, saved: &saved)

        let moved = try XCTUnwrap(week[0].cards.first)          /* Item after transfer */

        XCTAssertEqual(result, moved)
        XCTAssertNotEqual(moved.id, original.id)
        XCTAssertEqual(moved, original.replacingLocation(id: moved.id, listTitle: "Monday"))
        XCTAssertEqual(week[0].archivedCards, [original])
        XCTAssertTrue(saved.contains(moved.id))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMovedCardSavesEditsAtDestinationAndRejectsReusedIdentity
    /// @brief      Verify moved card saves edits at destination and rejects reused identity
    /// @details    Follow-up edits use the moved Card's owner and identity even when another owner
    ///             shares its ID Follow-up edits use the moved Card's owner and identity even when
    ///             another owner shares its ID
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testMovedCardSavesEditsAtDestinationAndRejectsReusedIdentity() throws
    {
        let date = Date(timeIntervalSince1970: 1_793_016_000)
        var week = DatedPlanningWeek.make(for: date)
        let list = week.collection.lists[0].id
        let moved = KanbanCard(id: 14, word: "Moved", listTitle: week.collection.lists[0].title, createdAt: date)
        var other = PersonalCollection(title: "Other", kind: .list)

        week.collection.lists[0].cards = [moved]
        other.lists[0].cards = [moved]

        let result = CardMoveResult(card: moved, ownerID: week.id, listID: list, isSaved: false, day: date)
        var savedWeek: DatedPlanningWeek?
        let access = PlanningCalendarAccess(
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [other],
            saveWeek: { savedWeek = $0; return true }, openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in XCTFail("The editor must save to the destination Week"); return false })

        XCTAssertTrue(result.saveChange(using: access)
        {
            owner, list, item in
            owner.lists[list].cards[item].word = "Edited after moving"
        })
        XCTAssertEqual(savedWeek?.collection.lists[0].cards.first?.word, "Edited after moving")
        XCTAssertEqual(savedWeek?.collection.lists[0].cards.first?.id, moved.id)

        var staleAccess = access
        let replacement = KanbanCard(id: moved.id, word: "Replacement", listTitle: moved.listTitle,
            createdAt: date.addingTimeInterval(60))
        week.collection.lists[0].cards = [replacement]
        staleAccess.document.weeks = [week]
        savedWeek = nil

        XCTAssertFalse(result.saveChange(using: staleAccess) { _, _, _ in XCTFail(
            "A reused ID must not receive edits"
        ) })
        XCTAssertNil(savedWeek)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCrossBoardMoveRejectsUnavailableDestinationWithoutMutation
    /// @brief      Verify cross board move rejects unavailable destination without mutation
    /// @details    Exercises `CrossBoardCardMovement.move`. Checks `XCTAssertEqual(week, before)`;
    ///             `XCTAssertEqual(saved, [card.id])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCrossBoardMoveRejectsUnavailableDestinationWithoutMutation() throws
    {
        let card            = SampleData.lists[0].cards[0]              /* Synthetic card fixture        */
        var week            =                                           /* Synthetic week fixture        */
            [KanbanList(id: 10, title: "Monday", cards: [card])]
        let before          = week                                      /* State before the operation    */
        var collections     = [PersonalCollection]()                    /* Retained personal collections */
        var saved: Set<Int> = [card.id]                                 /* Saved state under review      */

        XCTAssertThrowsError(
            try CrossBoardCardMovement.move(
                card, from: nil,
                to: CardMoveDestination(collectionID: UUID(), listID: 20, title: "Missing", group:
                    "Library"
                ),
                week: &week, collections: &collections, saved: &saved))
        XCTAssertEqual(week, before)
        XCTAssertEqual(saved, [card.id])
        XCTAssertTrue(collections.isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMixedDisplayFormatsPersistMoveRenameAndArchiveWithIndependentDefaults
    /// @brief      Verify mixed display formats persist move rename and archive with independent
    ///             defaults
    /// @details    Exercises `ItemDisplayFormat.allCases.enumerated().map`,
    ///             `ItemDisplayFormat.allCases.enumerated`, `lists[0].makeItem`. Checks
    ///             `XCTAssertTrue(editBoardList(1, title: "Ideas", subtitle: "",
    ///             newItemPresentation: .note, in: &lists))`; `XCTAssertEqual(lists[0].cards,
    ///             cards)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testMixedDisplayFormatsPersistMoveRenameAndArchiveWithIndependentDefaults() async throws
    {
        let suite    =                                          /* Isolated preference domain  */
            "PlenactTests.DisplayFormats.\(UUID().uuidString)"
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let photo =                                                     /* Photo selection or source        */
            KanbanAttachment(fileName: "mixed-display-example.jpg")
        let cards =                                                     /* Card records under consideration */
            ItemDisplayFormat.allCases.enumerated().map
        {
            index, format in

            var card = KanbanCard(                                                      /* Synthetic card fixture */
                id: index + 1, word: "Example \(format.title)", listTitle: "Ideas",
                attachments: [photo], coverAttachmentID: photo.id, descriptionOverride:
                    "Retained body"
                )

            card.displayFormat = format

            return card
        }

        var lists =     /* Ordered List records */
            [KanbanList(id: 1, title: "Ideas", cards: cards), KanbanList(id: 2, title: "Next", cards: [])]

        XCTAssertTrue(editBoardList(1, title: "Ideas", subtitle: "", newItemPresentation: .note, in: &lists))
        XCTAssertEqual(lists[0].cards, cards)
        XCTAssertEqual(lists[0].makeItem(id: 10, title: "New writing").displayFormat, .note)

        let picture = try XCTUnwrap(cards.first         /* Picture comparison fixture */
            {
                $0.displayFormat == .picture
            })

        try BoardCardMovement.move(picture.id, to: 2, before: nil, in: &lists)
        XCTAssertEqual(lists[1].cards.first?.displayFormat, .picture)
        lists[1].archiveCard(id: picture.id)

        var collection =                                        /* Synthetic collection fixture */
            PersonalCollection(title: "Ideas", kind: .list)

        collection.lists = lists

        collection.rename(to: "Plans")

        collection.lists[0].newItemPresentation = .card

        try PersonalCollectionStore.saveChecked([collection], to: defaults)
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), [collection])
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults) [0].lists[0].newItemPresentation, .card)
        try KanbanBoardPersistence.saveListsChecked(collection.lists, suiteName: suite)

        let restored =                                                                  /* Recovered state under review */
            await KanbanBoardPersistence.loadListsInBackground(suiteName: suite)

        XCTAssertEqual(restored, collection.lists)

        var archivedList = try XCTUnwrap(restored.last)         /* Archived list */

        archivedList.restoreArchivedCard(id: picture.id)
        XCTAssertEqual(archivedList.cards.first?.displayFormat, .picture)
        XCTAssertEqual(archivedList.cards.first?.attachments, [photo])
        XCTAssertEqual(CardAttachmentStore.fileNames(in: collection.lists), [
            "mixed-display-example.jpg"])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListCopyAllocatesIDsAndPreservesContentAndInternalLinks
    /// @brief      Verify list copy allocates I ds and preserves content and internal links
    /// @details    Exercises `.linkedCard`, `ListCopying.copy`, `copy.allCards.map`. Checks
    ///             `XCTAssertEqual(copy.id, 9)`; `XCTAssertEqual(copy.allCards.map(\.id), [21,
    ///             22])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testListCopyAllocatesIDsAndPreservesContentAndInternalLinks() throws
    {
        var first = KanbanCard(                                                         /* First comparison value */
            id: 1, word: "First", listTitle: "Source", descriptionOverride: "Keep",
            sectionLayout: CardSectionLayout(hidden: [.details]))

        first.checklists = [
            KanbanChecklist(
                title: "Links",
                items: [
                    KanbanChecklistItem(title: "Internal", content: .linkedCard(cardID: 2)),
                    KanbanChecklistItem(title: "External", content: .linkedCard(cardID: 99))
                ])
        ]

        let archived =                                                  /* Archived records or state       */
            KanbanCard(id: 2, word: "Archived", listTitle: "Source")
        var source   = KanbanList(                                      /* Source value for this operation */
            id: 1, title: "Source", cards: [first], archivedCards: [archived], newItemPresentation: .note)

        source.subtitleOverride = "Subtitle"

        let destination = [     /* Destination for the operation */
            KanbanList(id: 8, title: "Other", cards: [KanbanCard(id: 20, word: "Existing", listTitle:
                "Other"
            )])
        ]
        let copy =                                                              /* Independent working copy */
            ListCopying.copy(source, into: destination, crossBoard: true)

        XCTAssertEqual(copy.id, 9)
        XCTAssertEqual(copy.allCards.map(\.id), [21, 22])
        XCTAssertEqual(copy.cards.first?.descriptionOverride, "Keep")
        XCTAssertEqual(copy.cards.first?.creationHistory?.context?.origin, .copy(first.word))
        XCTAssertEqual(copy.cards.first?.creationHistory?.timestamp, copy.cards.first?.createdAt)
        XCTAssertEqual(copy.cards.first?.sectionLayout, first.sectionLayout)
        XCTAssertEqual(copy.newItemPresentation, .note)
        XCTAssertEqual(copy.subtitleOverride, "Subtitle")
        XCTAssertEqual(copy.cards[0].checklists[0].items[0].content, .linkedCard(cardID: 22))
        XCTAssertEqual(copy.cards[0].checklists[0].items[1].content, .standard)
        XCTAssertEqual(source.cards[0].checklists[0].items[0].content, .linkedCard(cardID: 2))
        XCTAssertEqual(try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(copy)), copy)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPermanentListDeletionRemovesNestedArchivesAndPreservesRemainingOrder
    /// @brief      Remove complete list content and its bookmarks from either partition
    /// @details    Checks empty-board encoding and leaves unrelated cards/bookmarks unchanged
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     JSON encoding or decoding failures
    ///
    func testPermanentListDeletionRemovesNestedArchivesAndPreservesRemainingOrder() throws
    {
        let first = KanbanList(                         /* First comparison value                */
            id: 1, title: "First",
            cards: [                                                                    /* First value in the comparison */
                KanbanCard(id: 10, word: "Active", listTitle: "First", checklists: [])
            ],
            archivedCards: [
                KanbanCard(id: 11, word: "Archived", listTitle: "First", checklists: [])
            ])
        let second = KanbanList(                        /* Second comparison value               */
            id: 2, title: "Keep",
            cards: [                                                                    /* Second value in the comparison */
                KanbanCard(id: 12, word: "Keep", listTitle: "Keep", checklists: [])
            ])
        var snapshot            = [first, second]       /* Persisted snapshot under verification */
        var bookmarks: Set<Int> = [10, 11, 12]          /* Saved-card bookmarks before deletion  */

        BoardContentDeletion.list(1, in: &snapshot, savedCardIDs: &bookmarks)

        // Retain only the deleted identities. All surviving List content must still match.
        var expected = second
        expected.retiredCardIDs = [10, 11]
        XCTAssertEqual(snapshot, [expected])
        XCTAssertEqual(bookmarks, [12])

        BoardContentDeletion.list(2, in: &snapshot, savedCardIDs: &bookmarks)

        XCTAssertTrue(snapshot.isEmpty)
        XCTAssertTrue(bookmarks.isEmpty)
        XCTAssertEqual(try JSONDecoder().decode([KanbanList].self, from: JSONEncoder().encode(snapshot)), [])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListReorderingMovesRestoredMondayToFirstWithoutChangingContent
    /// @brief      Move an existing list without replacing its records
    /// @details    Checks moves to both ends and JSON round-trip equality of the resulting order
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Board encoding or decoding errors
    ///
    func testListReorderingMovesRestoredMondayToFirstWithoutChangingContent() throws
    {
        var lists  = SampleData.lists           /* Board lists under verification        */
        let monday = lists.removeFirst()        /* Restored Monday List after reordering */

        lists.append(monday)

        XCTAssertTrue(BoardListReordering.move(monday.id, to: 0, in: &lists))
        XCTAssertEqual(lists, SampleData.lists)
        XCTAssertTrue(BoardListReordering.move(monday.id, to: lists.count - 1, in: &lists))
        XCTAssertEqual(lists.last, monday)

        let restored = try JSONDecoder().decode(                        /* Recovered state under review */
            [KanbanList].self, from: JSONEncoder().encode(lists))       /* Restored value under verification */

        XCTAssertEqual(restored, lists)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListReorderingRejectsMissingAndOutOfBoundsMoves
    /// @brief      Leave list order unchanged for invalid or redundant moves
    /// @details    Exercises missing IDs, both bounds, and the current position
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    func testListReorderingRejectsMissingAndOutOfBoundsMoves()
    {
        var lists    = SampleData.lists         /* Board lists under verification              */
        let original = lists                    /* Pre-operation value for preservation checks */

        XCTAssertFalse(BoardListReordering.move(999, to: 0, in: &lists))
        XCTAssertFalse(BoardListReordering.move(lists[0].id, to: -1, in: &lists))
        XCTAssertFalse(BoardListReordering.move(lists[0].id, to: lists.count, in: &lists))
        XCTAssertFalse(BoardListReordering.move(lists[0].id, to: 0, in: &lists))
        XCTAssertEqual(lists, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardReorderingClampsDestinationsAndRejectsMissingOrNoOpMoves
    /// @brief      Keep card reorder behavior bounded and unchanged for invalid requests
    /// @details    Verifies clamped insertion at the first position, missing identity rejection,
    ///             and unchanged-order rejection without losing any records
    ///
    /// @return     (Void) records assertion failures for invalid reorder requests
    ///
    func testCardReorderingClampsDestinationsAndRejectsMissingOrNoOpMoves()
    {
        let cardsBeforeMove = SampleData.lists[0].cards         /* Original complete card sequence */
        var cards           = cardsBeforeMove                   /* Mutable card-order copy         */

        guard let lastCardID = cards.last?.id else
        {                                                               /* Stable identity moved to the first position */
            XCTFail("Expected a sample card for reorder coverage")
            return
        }


        XCTAssertTrue(BoardCardReordering.move(lastCardID, to: -10, in: &cards))
        XCTAssertEqual(cards.first?.id, lastCardID)

        let reorderedCards = cards      /* Expected unchanged value for rejected operations */

        XCTAssertFalse(BoardCardReordering.move(999_999, to: 0, in: &cards))
        XCTAssertFalse(BoardCardReordering.move(lastCardID, to: 0, in: &cards))
        XCTAssertEqual(cards, reorderedCards)
        XCTAssertNotEqual(cards, cardsBeforeMove)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMovementPreservesCompleteRecordAndRetainedArchives
    /// @brief      Transfer the complete card while keeping bookmarks and archived records intact
    /// @details    Checks insertion and a Codable round trip with synthetic media and dates
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    func testCardMovementPreservesCompleteRecordAndRetainedArchives() throws
    {
        var card = try XCTUnwrap(               /* Synthetic card fixture */
            SampleData.lists[0].cards.first
            {
                !$0.isSectionDivider
            })                          /* Card value under verification */

        card.attachments = [KanbanAttachment(fileName: "synthetic-drag.jpg", mediaKind: .photo)]

        try card.useLibraryCover(.music)

        card.comments = [KanbanComment(author: "Synthetic", body: "Keep this note")]
        card.members = [.manual("Example")]
        card.labelIDs = ["synthetic-label"]
        card.startDate = Date(timeIntervalSince1970: 1234)
        card.dueDate = Date(timeIntervalSince1970: 5678)
        card.descriptionOverride = "Retain every field"

        let retained = KanbanCard(                                                              /* State retained for recovery    */
            id: 901, word: "Archived", listTitle: "Source")     /* Archived Card retained by its source List */
        var lists = [                                                                           /* Board lists under verification */
            KanbanList(id: 1, title: "Source", cards: [card], archivedCards: [retained]),
            KanbanList(
                id: 2, title: "Destination",
                cards: [
                    KanbanCard(id: 902, word: "First", listTitle: "Destination"),
                    KanbanCard(id: 903, word: "Last", listTitle: "Destination")
                ])
        ]
        let savedIDs: Set<Int> = [card.id]      /* Saved Card IDs preserved during movement */

        XCTAssertTrue(try BoardCardMovement.move(card.id, to: 2, before: 903, in: &lists))

        var expected = card     /* Expected result for comparison */

        expected.listTitle = "Destination"

        XCTAssertEqual(lists[1].cards, [lists[1].cards[0], expected, lists[1].cards[2]])
        XCTAssertEqual(lists[1].cards.map(\.id), [902, card.id, 903])
        XCTAssertTrue(lists[0].cards.isEmpty)
        XCTAssertEqual(lists[0].archivedCards, [retained])
        XCTAssertEqual(lists.flatMap(\.cards).filter
            {
                savedIDs.contains($0.id)
            }, [expected])
        XCTAssertEqual(try JSONDecoder().decode([KanbanList].self, from: JSONEncoder().encode(lists)), lists)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMovementSupportsEmptyListsAndSameListInsertionBoundaries
    /// @brief      Verify empty-list transfers and same-list insertion boundaries
    /// @details    Checks moves before another card, appends, self/current-position no-ops, and
    ///             destination list-title updates using synthetic records
    ///
    /// @return     (Void) records assertion failures for incorrect movement or no-op results
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    func testCardMovementSupportsEmptyListsAndSameListInsertionBoundaries() throws
    {
        let cards = (1 ... 4).map       /* Card records under consideration */
        {
            KanbanCard(id: $0, word: "Card \($0)", listTitle: "A")
        }                                                               /* Card records under inspection  */

        var lists = [                                           /* Ordered List records */
            KanbanList(id: 10, title: "A", cards: cards),       /* Board lists under verification */
            KanbanList(id: 20, title: "Empty", cards: [])
        ]

        XCTAssertTrue(try BoardCardMovement.move(1, to: 10, before: 4, in: &lists))
        XCTAssertEqual(lists[0].cards.map(\.id), [2, 3, 1, 4])
        XCTAssertTrue(try BoardCardMovement.move(4, to: 10, before: 2, in: &lists))
        XCTAssertEqual(lists[0].cards.map(\.id), [4, 2, 3, 1])
        XCTAssertFalse(try BoardCardMovement.move(2, to: 10, before: 3, in: &lists))
        XCTAssertFalse(try BoardCardMovement.move(2, to: 10, before: 2, in: &lists))
        XCTAssertTrue(try BoardCardMovement.move(2, to: 10, in: &lists))
        XCTAssertEqual(lists[0].cards.map(\.id), [4, 3, 1, 2])
        XCTAssertTrue(try BoardCardMovement.move(2, to: 20, in: &lists))
        XCTAssertEqual(lists[1].cards.map(\.id), [2])
        XCTAssertEqual(lists[1].cards[0].listTitle, "Empty")
        XCTAssertFalse(try BoardCardMovement.move(2, to: 20, in: &lists))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMovementRejectsStaleArchivedAndAmbiguousSourcesAtomically
    /// @brief      Verify invalid card movements leave every list unchanged
    /// @details    Exercises missing identities, stale boundaries, archived content, and duplicate
    ///             source cards; compares the complete snapshot after each rejected operation
    ///
    /// @return     (Void) records assertion failures for invalid moves or partial mutations
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    func testCardMovementRejectsStaleArchivedAndAmbiguousSourcesAtomically() throws
    {
        let card    = KanbanCard(id: 1, word: "Card", listTitle: "A")                   /* Card value under verification */
        let divider = KanbanCard(id: 2, word: "", listTitle: "A", isDivider: true)      /* Section-divider fixture       */
        let archive = KanbanCard(id: 3, word: "Retained", listTitle: "A")               /* Archived-card snapshot        */
        var lists   = [                                                                 /* Ordered List records          */
            KanbanList(
                id: 10, title: "A", cards: [card, divider], archivedCards: [archive]),          /* Board lists under verification */
            KanbanList(id: 20, title: "B", cards: [])
        ]
        let original = lists    /* Pre-operation value for preservation checks */

        for (id, destination, before) in [(999, 20, nil), (1, 999, nil), (1, 20, 999), (3, 20, nil)]
        as [(Int, Int, Int?)]
        {
            XCTAssertThrowsError(try BoardCardMovement.move(id, to: destination, before: before, in: &lists))
            XCTAssertEqual(lists, original)
        }

        lists[1].isArchived = true

        let archivedDestination = lists         /* List receiving the archived Card */

        XCTAssertThrowsError(try BoardCardMovement.move(1, to: 20, in: &lists))
        XCTAssertEqual(lists, archivedDestination)

        lists = original
        lists[0].isArchived = true

        let archivedSource = lists      /* List originally containing the Card */

        XCTAssertThrowsError(try BoardCardMovement.move(1, to: 20, in: &lists))
        XCTAssertEqual(lists, archivedSource)

        lists = original
        lists[1].cards = [card]

        let duplicate = lists           /* Duplicate Card fixture */

        XCTAssertThrowsError(try BoardCardMovement.move(1, to: 20, in: &lists))
        XCTAssertEqual(lists, duplicate)

        lists = original

        lists[0].cards.append(card)

        let sameListDuplicate = lists           /* Same-List duplicate fixture */

        XCTAssertThrowsError(try BoardCardMovement.move(1, to: 20, in: &lists))
        XCTAssertEqual(lists, sameListDuplicate)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardMovementPersistsInWeekAndPersonalBoardWithoutChangingOtherBoards
    /// @brief      Verify Week and personal Board movement round trips independently
    /// @details    Uses an isolated preference suite for background Week saving and personal
    ///             collection persistence; checks bookmarks and an unchanged separate Board, then
    ///             removes the fixture domain
    ///
    /// @return     (Void) records assertion failures for changed records or persistence isolation
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    @MainActor
    func testCardMovementPersistsInWeekAndPersonalBoardWithoutChangingOtherBoards() async throws
    {
        let suite    = "Plenact.CardMovementTests.\(UUID().uuidString)"         /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        var lists = SampleData.lists                            /* Board lists under verification */
        let card  = try XCTUnwrap(lists[0].cards.first          /* Synthetic card fixture         */
            {
                !$0.isSectionDivider
            })                          /* Card value under verification */
        let destination = lists[1].id                           /* Target location for the move   */

        try BoardCardMovement.move(card.id, to: destination, in: &lists)
        KanbanBoardPersistence.enqueueSave(lists, suiteName: suite)

        let reloaded =                                          /* Stored reloaded snapshot */
            await KanbanBoardPersistence.loadListsInBackground(
                suiteName: suite)                               /* Document loaded after reopening storage */

        XCTAssertEqual(reloaded, lists)

        var personal = PersonalCollection(              /* Personal collection fixture */
            title: "Synthetic Board", kind: .board)     /* Personal List fixture filtered from demo Boards */

        personal.lists = SampleData.lists
        personal.savedCardIDs = [card.id]

        var independent = PersonalCollection(           /* Independent comparison fixture */
            title: "Separate Board", kind: .board)      /* Separate personal Board retained by movement */

        independent.lists = personal.lists

        try BoardCardMovement.move(card.id, to: destination, in: &personal.lists)

        XCTAssertEqual(independent.lists, SampleData.lists)

        let decoded = try JSONDecoder().decode(                                 /* Decoded input value */
            PersonalCollection.self, from: JSONEncoder().encode(personal))      /* Decoded personal collection after persistence */

        XCTAssertEqual(decoded.lists, lists)

        try PersonalCollectionStore.saveChecked([personal, independent], to: defaults)

        let restored = PersonalCollectionStore.load(from: defaults)     /* Restored value under verification */

        XCTAssertEqual(restored.map(\.lists), [personal.lists, independent.lists])
        XCTAssertEqual(restored.first?.savedCardIDs, [card.id])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBackgroundBoardLoadReportsCorruptionWithoutRemovingData
    /// @brief      Report unreadable Week data while retaining its original bytes at load time
    /// @details    Confirms the current sample fallback; does not test protection against
    ///             subsequent saves
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Preference-suite unwrap failures
    ///
    @MainActor
    func testBackgroundBoardLoadReportsCorruptionWithoutRemovingData() async throws
    {
        let suite    = "Plenact.BackgroundBoardTests.\(UUID().uuidString)"      /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
            DatabaseActivity.shared.dismissError()
        }


        let invalidData = Data("not JSON".utf8)         /* Malformed response payload */

        defaults.set(invalidData, forKey: "Plenact.Board.v1")

        let restored =                                          /* Recovered state under review */
            await KanbanBoardPersistence.loadListsInBackground(
                suiteName: suite)                               /* Restored value under verification */

        XCTAssertEqual(restored, SampleData.lists)
        XCTAssertNotNil(DatabaseActivity.shared.errorMessage)
        XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), invalidData)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testListMovePreferenceDefaultsOnAndRetainsOptOut
    /// @brief      Verify list move preference defaults on and retains opt out
    /// @details    Checks `ListMoveConfirmation.isEnabled` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testListMovePreferenceDefaultsOnAndRetainsOptOut() throws
    {
        let domain = "Plenact.ListMoveTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        XCTAssertTrue(ListMoveConfirmation.isEnabled(in: defaults))
        defaults.set(false, forKey: ListMoveConfirmation.key)
        XCTAssertFalse(ListMoveConfirmation.isEnabled(in: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListMoveConfirmationIsDeferredAndPreservesNoteBoundary
    /// @brief      Verify list move confirmation is deferred and preserves note boundary
    /// @details    Checks that `move.offersSchedule` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testListMoveConfirmationIsDeferredAndPreservesNoteBoundary() throws
    {
        let owner = UUID()
        let note = KanbanCard(id: 1, word: "Keep", listTitle: "Ideas", presentation: .note)
        let anchor = KanbanCard(id: 2, word: "Next", listTitle: "Ready")
        let lists = [KanbanList(id: 10, title: "Ideas", cards: [note]),
                     KanbanList(id: 11, title: "Ready", cards: [anchor])]
        let original = lists
        let move = try XCTUnwrap(BoardListMove(cardID: 1, target: .init(listID: 11, beforeCardID: 2),
            lists: lists, owner: owner, day: nil, calendar: .current))
        XCTAssertFalse(move.offersSchedule)
        XCTAssertNil(BoardListMove(cardID: 1, target: .init(listID: 10, beforeCardID: nil),
            lists: lists, owner: owner, day: nil, calendar: .current))
        XCTAssertNil(move.applying(to: lists, owner: UUID(), schedule: nil, chronological: false))
        var changed = lists
        changed[1].cards = []
        XCTAssertNil(move.applying(to: changed, owner: owner, schedule: nil, chronological: false))
        changed = lists
        changed[0].cards[0].startDate = .now
        XCTAssertNil(move.applying(to: changed, owner: owner, schedule: nil, chronological: false))
        let result = try XCTUnwrap(move.applying(to: lists, owner: owner, schedule: nil, chronological: true))
        XCTAssertTrue(result[0].cards.isEmpty)
        XCTAssertEqual(result[1].cards.map(\.id), [1, 2])
        XCTAssertEqual(result[1].cards.first?.presentation, .note)
        XCTAssertEqual(lists, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListMoveScheduleChoicesAcrossDaylightSaving
    /// @brief      Verify list move schedule choices across daylight saving
    /// @details    Checks that `move.offersSchedule` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testListMoveScheduleChoicesAcrossDaylightSaving() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let day = try XCTUnwrap(PlanningDate.date("2026-03-09", calendar: calendar))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 22)))
        var card = KanbanCard(id: 1, word: "Work", listTitle: "Friday")
        card.startDate = start
        card.startDateKind = .dateAndTime
        card.dueDate = start.addingTimeInterval(4 * 3600)
        card.dueDateKind = .dateAndTime
        card.planReminder = PlanItemReminder(mode: .notification, leadMinutes: 15)
        let lists = [KanbanList(id: 1, title: "Friday", cards: [card]), KanbanList(id: 2, title: "Monday", cards: [])]
        let owner = UUID()
        let original = lists
        let move = try XCTUnwrap(BoardListMove(cardID: 1, target: .init(listID: 2, beforeCardID: nil),
            lists: lists, owner: owner, day: day, calendar: calendar))
        XCTAssertTrue(move.offersSchedule)
        let kept = try XCTUnwrap(move.applying(to: lists, owner: owner, schedule: nil, chronological: true))
        XCTAssertEqual(kept[1].cards.first?.startDate, start)
        var draft = try XCTUnwrap(move.shifted)
        let updated = try XCTUnwrap(move.applying(to: lists, owner: owner, schedule: draft, chronological: true))
        let saved = try XCTUnwrap(updated[1].cards.first)
        XCTAssertEqual(calendar.component(.hour, from: try XCTUnwrap(saved.startDate)), 22)
        XCTAssertEqual(calendar.component(.day, from: try XCTUnwrap(saved.dueDate)), 10)
        XCTAssertEqual(saved.planReminder, card.planReminder)
        draft.dueDate = start
        XCTAssertNil(move.applying(to: lists, owner: owner, schedule: draft, chronological: false))
        XCTAssertEqual(lists, original)
    }
}


///
/// List move host
///
/// @section    Purpose
///     Host the list and pending move for the relocation test
///
private struct ListMoveHost: View
{
    let move: BoardListMove
    @Binding var lists: [KanbanList]
    @State private var pending: BoardListMove?

    ///
    /// @fcn        ListMoveHost.body
    /// @brief      Build the list move host interface
    /// @details    Composes `NavigationStack`, `Color` and `BoardListMovePresentation` for
    ///             ListMoveHost
    ///
    /// @return     (some View) list move host content
    ///
    var body: some View {
        NavigationStack {
            Color(.systemGroupedBackground)
                .modifier(BoardListMovePresentation(pending: $pending, lists: $lists, owner: move.owner))
                .onAppear { pending = move }
        }
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testListMovePresentsOnePromptBeforeChangingContent
    /// @brief      Verify list move presents one prompt before changing content
    /// @details    Checks that `modal.presentedViewController` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testListMovePresentsOnePromptBeforeChangingContent() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        let calendar = Calendar.current
        let day = try XCTUnwrap(PlanningDate.date("2026-12-19", calendar: calendar))
        for scheduled in [false, true] {
            var item = KanbanCard(id: 1, word: scheduled ? "Gym" : "Release notes",
                                  listTitle: "Friday", presentation: scheduled ? .card : .note)
            if scheduled {
                item.startDate = calendar.date(byAdding: .hour, value: -7, to: calendar.startOfDay(for: day))
                item.startDateKind = .dateAndTime
            }
            var lists = [KanbanList(id: 1, title: "Friday", cards: [item]),
                         KanbanList(id: 2, title: "Saturday", cards: [])]
            let original = lists
            let move = try XCTUnwrap(BoardListMove(cardID: 1, target: .init(listID: 2, beforeCardID: nil),
                lists: lists, owner: UUID(), day: day, calendar: calendar))
            if scheduled {
                let shifted = try XCTUnwrap(move.shifted?.startDate)
                XCTAssertTrue(calendar.isDate(shifted, inSameDayAs: day))
                XCTAssertEqual(calendar.component(.hour, from: shifted), 17)
            }
            let host = UIHostingController(rootView: ListMoveHost(move: move,
                lists: Binding(get: { lists }, set: { lists = $0 })))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(850))
            let modal = try XCTUnwrap(host.presentedViewController)
            XCTAssertNil(modal.presentedViewController)
            XCTAssertEqual(original, lists)
            let image = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let snapshot = XCTAttachment(image: image)
            snapshot.name = scheduled ? "Scheduled move" : "Simple move"
            snapshot.lifetime = .keepAlways
            add(snapshot)
            host.dismiss(animated: false)
            await Task.yield()
            XCTAssertEqual(original, lists)
        }
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.moveBannerAccess(owner:)
    /// @brief      Move banner access
    /// @details    Uses `PlanningCalendarAccess` and `PlanningCalendarDocument`
    ///
    /// @param[in]  owner  Owner (PersonalCollection)
    ///
    /// @return     (PlanningCalendarAccess) move banner access
    ///
    private func moveBannerAccess(owner: PersonalCollection) -> PlanningCalendarAccess
    {
        PlanningCalendarAccess(document: PlanningCalendarDocument(currentWeekKey: "2026-12-14", weeks: []),
            library: [owner], saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { _ in XCTFail("Revealing a move must not save"); return false })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMovedBannerTargetResolvesSavedIdentity
    /// @brief      Verify moved banner target resolves saved identity
    /// @details    Checks `target.resolve` and `MovedItemTarget` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMovedBannerTargetResolvesSavedIdentity() throws
    {
        var owner = PersonalCollection(title: "Destination", kind: .list)
        let card = KanbanCard(id: 8, word: "Recurring", listTitle: "Destination", createdAt: .now)
        owner.lists[0].cards = [card]
        let listID = owner.lists[0].id
        let target = MovedItemTarget(ownerID: owner.id, listID: listID, card: card)
        let access = moveBannerAccess(owner: owner)
        let reference = WorkspaceListReference(ownerID: owner.id, listID: listID)
        XCTAssertEqual(target.resolve(in: access), reference)
        let result = DailyPlanPriority(try XCTUnwrap(access.searchableItems.first))
        XCTAssertEqual(MovedItemTarget(DailyReviewDecision(source: result, result: result, action: .table))?
            .resolve(in: access), reference)
        XCTAssertNil(MovedItemTarget(DailyReviewDecision(source: result, result: result, action: .archive)))
        XCTAssertNil(MovedItemTarget(ownerID: UUID(), listID: listID, card: card).resolve(in: access))
        XCTAssertNil(MovedItemTarget(ownerID: owner.id, listID: listID + 1, card: card).resolve(in: access))
        var week = DatedPlanningWeek.make(for: .now, calendar: .current)
        var note = card
        note.presentation = .note
        week.collection.lists[0].cards = [note]
        var calendarAccess = access
        calendarAccess.document.weeks = [week]
        let dayID = week.collection.lists[0].id
        XCTAssertEqual(MovedItemTarget(ownerID: week.id, listID: dayID, card: note).resolve(in: calendarAccess),
                       WorkspaceListReference(ownerID: week.id, listID: dayID))
        owner.lists[0].isArchived = true
        XCTAssertNil(target.resolve(in: moveBannerAccess(owner: owner)))
        owner.lists[0].isArchived = false
        owner.lists[0].cards = [KanbanCard(id: 8, word: card.word, listTitle: card.listTitle, createdAt: .distantPast)]
        XCTAssertNil(target.resolve(in: moveBannerAccess(owner: owner)))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMoveToastRoutesOnlyInsideBanner
    /// @brief      Verify move toast routes only inside banner
    /// @details    Checks that `main.isKeyWindow` is true and `banner.isHidden` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testMoveToastRoutesOnlyInsideBanner() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let presenter = TransferConfirmationPresenter.shared
        let previousAnchor = presenter.listPresenter
        let main = UIWindow(windowScene: scene)
        defer {
            presenter.dismiss()
            main.isHidden = true
            main.rootViewController = nil
            presenter.listPresenter = previousAnchor
            previous?.makeKeyAndVisible()
        }
        var owner = PersonalCollection(title: "Destination", kind: .list)
        owner.lists[0].cards = (1...50).map { KanbanCard(id: $0, word: "Item \($0)", listTitle: "Destination", createdAt: .now) }
        let target = MovedItemTarget(ownerID: owner.id, listID: owner.lists[0].id, card: owner.lists[0].cards[39])
        let root = UIHostingController(rootView: Color.clear.background(MovedItemListPresenter())
            .environment(\.planningCalendarAccess, moveBannerAccess(owner: owner)))
        main.rootViewController = root
        main.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(300))
        let editor = UIHostingController(rootView: Text("Open editor"))
        editor.modalPresentationStyle = .fullScreen
        root.present(editor, animated: false)
        try await Task.sleep(for: .milliseconds(200))
        presenter.show(TransferConfirmation(title: "Item 40", destination: "Destination"), target: target)
        try await Task.sleep(for: .milliseconds(400))
        let banner = try XCTUnwrap(scene.windows.compactMap { $0 as? TransferConfirmationWindow }.first { !$0.isHidden })
        let area = banner.touchRegion
        XCTAssertGreaterThan(area.width, 100)
        XCTAssertTrue(main.isKeyWindow)
        XCTAssertNil(banner.hitTest(CGPoint(x: area.midX, y: area.minY - 20), with: nil))
        XCTAssertNotNil(banner.hitTest(CGPoint(x: area.midX, y: area.midY), with: nil))
        let toast = try XCTUnwrap(banner.rootViewController as? UIHostingController<TransferConfirmationToast>)
        try XCTUnwrap(toast.rootView.open)()
        try await Task.sleep(for: .milliseconds(1200))
        XCTAssertTrue(banner.isHidden)
        let destination = try XCTUnwrap(editor.presentedViewController as? UIHostingController<MovedItemListPresenter.Destination>)
        XCTAssertEqual(destination.rootView.target, target)

        ///
        /// @fcn        PlenactBoardDocumentTests.testMoveToastRoutesOnlyInsideBanner.list(in:)
        /// @brief      Resolve list
        /// @details    Uses `list.numberOfItems` and `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UICollectionView?) list when available
        ///
        func list(in view: UIView) -> UICollectionView?
        {
            if let list = view as? UICollectionView, list.numberOfSections > 0,
               list.numberOfItems(inSection: 0) >= 50 { return list }
            return view.subviews.lazy.compactMap { list(in: $0) }.first
        }


        let rows = try XCTUnwrap(list(in: destination.view))
        XCTAssertTrue(rows.indexPathsForVisibleItems.contains { $0.item == 39 })
        let snapshot = XCTAttachment(image: UIGraphicsImageRenderer(size: main.bounds.size)
            .image { _ in main.drawHierarchy(in: main.bounds, afterScreenUpdates: true) })
        snapshot.name = "Moved item destination"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        destination.dismiss(animated: false)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(root.presentedViewController === editor)
        editor.dismiss(animated: false)
        try await Task.sleep(for: .milliseconds(200))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMoveUndoRestoresIdentityAndRejectsConflicts
    /// @brief      Verify move undo restores identity and rejects conflicts
    /// @details    Checks `moved.createdAt`, `before.restore` and `defaults.array` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Reports `DailyPlanStore.Failure.write`
    ///
    @MainActor
    func testMoveUndoRestoresIdentityAndRejectsConflicts() throws
    {
        let suite = "MoveUndo." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var source = PersonalCollection(title: "Source", kind: .list)
        let destination = PersonalCollection(title: "Destination", kind: .list)
        let note = KanbanCard(id: 9, word: "Original", listTitle: "Source", createdAt: .distantPast)
        source.lists[0].cards = [note]
        source.lists[0].cards[0].presentation = .note
        source.savedCardIDs = [note.id]
        let before = MoveWorkspaceState(generation: UUID(), document: nil, lists: [], bookmarks: [],
                                        library: [source, destination])
        var owners = before.library
        let moved = try PersonalCollectionNoteMovement.move(noteID: note.id, from: source.id,
                                                            to: destination.id, in: &owners)
        XCTAssertEqual(moved.createdAt, note.createdAt)
        try PersonalCollectionStore.saveChecked(owners, to: defaults)
        let after = MoveWorkspaceState(generation: before.generation, document: nil, lists: [], bookmarks: [],
                                       library: owners)
        XCTAssertThrowsError(try before.restore(ifCurrent: before, matches: after, suiteName: suite) { XCTFail() })
        defaults.set([7], forKey: "Plenact.SavedCardIDs.v1")
        XCTAssertThrowsError(try before.restore(ifCurrent: after, matches: after, suiteName: suite) {
            defaults.set([8], forKey: "Plenact.SavedCardIDs.v1")
            throw DailyPlanStore.Failure.write
        })
        XCTAssertEqual(defaults.array(forKey: "Plenact.SavedCardIDs.v1") as? [Int], [7])
        XCTAssertEqual(try PersonalCollectionStore.loadChecked(from: defaults), owners)
        try before.restore(ifCurrent: after, matches: after, suiteName: suite) {}
        XCTAssertEqual(try PersonalCollectionStore.loadChecked(from: defaults), before.library)
        XCTAssertNil(defaults.object(forKey: DailyReviewTransaction.key))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMoveUndoRestoresWeekAndBookmarksAfterSorting
    /// @brief      Verify move undo restores week and bookmarks after sorting
    /// @details    Checks `sorted.lists`, `before.restore` and `PlanningCalendarStore.load` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testMoveUndoRestoresWeekAndBookmarksAfterSorting() throws
    {
        let suite = "MoveUndo." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var week = DatedPlanningWeek.make(for: .now, calendar: .current)
        let title = week.collection.lists[0].title
        var late = KanbanCard(id: 1, word: "Late", listTitle: title)
        late.startDate = Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: .now)
        late.startDateKind = .dateAndTime
        var early = KanbanCard(id: 2, word: "Early", listTitle: title)
        early.startDate = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now)
        early.startDateKind = .dateAndTime
        let generation = UUID()

        ///
        /// @fcn        PlenactBoardDocumentTests.testMoveUndoRestoresWeekAndBookmarksAfterSorting.snapshot(_:)
        /// @brief      Resolve snapshot
        /// @details    Uses `MoveWorkspaceState` and `PlanningCalendarDocument`
        ///
        /// @param[in]  value  Input value
        ///
        /// @return     (MoveWorkspaceState) snapshot
        ///
        func snapshot(_ value: DatedPlanningWeek) -> MoveWorkspaceState
        {
            MoveWorkspaceState(generation: generation,
                document: PlanningCalendarDocument(currentWeekKey: value.startKey, weeks: [value]),
                lists: value.collection.lists, bookmarks: value.collection.savedCardIDs, library: [])
        }


        week.collection.lists[0].cards = [late]
        week.collection.savedCardIDs = [1]
        let before = snapshot(week)
        week.collection.lists[0].cards.append(early)
        week.collection.savedCardIDs.insert(2)
        let sorted = snapshot(week).afterDayOrdering()
        XCTAssertEqual(sorted.lists[0].cards.map(\.id), [2, 1])
        XCTAssertThrowsError(try before.restore(ifCurrent: sorted, matches: snapshot(week), suiteName: suite) {})
        try before.restore(ifCurrent: sorted, matches: snapshot(week), suiteName: suite, allowsDayOrdering: true) {}
        XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), before.document)
        XCTAssertEqual(defaults.array(forKey: "Plenact.SavedCardIDs.v1") as? [Int], [1])
        let board = try XCTUnwrap(WorkspacePayload.read("Plenact.Board.v1", in: defaults))
        XCTAssertEqual(try JSONDecoder().decode([KanbanList].self, from: board), before.lists)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMoveUndoIsSeparateAndSingleUse
    /// @brief      Verify move undo is separate and single use
    /// @details    Checks that `third.open` is present and `restored` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testMoveUndoIsSeparateAndSingleUse() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let presenter = TransferConfirmationPresenter.shared
        defer { presenter.dismiss() }
        let card = KanbanCard(id: 9, word: "Morning walk", listTitle: "Saturday", createdAt: .now)
        let target = MovedItemTarget(ownerID: UUID(), listID: 1, card: card)
        var calls = 0
        var restored = false

        ///
        /// @fcn        PlenactBoardDocumentTests.testMoveUndoIsSeparateAndSingleUse.offer
        /// @brief      Offer
        /// @details    Uses `presenter.show`, `Task.sleep` and `scene.windows.compactMap`
        ///
        /// @return     (TransferConfirmationToast) offer
        ///
        /// @throws     Propagates errors from the throwing calls in offer
        ///
        func offer() async throws -> TransferConfirmationToast
        {
            presenter.show(TransferConfirmation(title: card.word, destination: card.listTitle),
                           target: target, undo: { calls += 1; return true })
            try await Task.sleep(for: .milliseconds(400))
            let banner = try XCTUnwrap(scene.windows.compactMap { $0 as? TransferConfirmationWindow }.first { !$0.isHidden })
            let area = banner.touchRegion
            XCTAssertNotNil(banner.hitTest(CGPoint(x: area.maxX - 30, y: area.midY), with: nil))
            let snapshot = XCTAttachment(image: UIGraphicsImageRenderer(size: banner.bounds.size)
                .image { _ in banner.drawHierarchy(in: banner.bounds, afterScreenUpdates: true) })
            snapshot.name = "Undo move"
            snapshot.lifetime = .keepAlways
            add(snapshot)
            return try XCTUnwrap(banner.rootViewController as? UIHostingController<TransferConfirmationToast>).rootView
        }


        let first = try await offer()
        let second = try await offer()
        try XCTUnwrap(first.undo)()
        XCTAssertEqual(calls, 0)
        presenter.bindEditor(ownerID: target.ownerID, card: card, canRestore: { false }, didRestore: { XCTFail() })
        try XCTUnwrap(second.undo)()
        XCTAssertEqual(calls, 0)
        let third = try await offer()
        presenter.bindEditor(ownerID: target.ownerID, card: card, canRestore: { true }, didRestore: { restored = true })
        XCTAssertNotNil(third.open)
        try XCTUnwrap(third.undo)()
        try XCTUnwrap(third.undo)()
        XCTAssertEqual(calls, 1)
        XCTAssertTrue(restored)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testWorkspaceNoticeMeetsToolbarAndPassesNewButtonTouchesThrough
    /// @brief      Verify workspace notice meets toolbar and passes new button touches through
    /// @details    Checks `banner.touchRegion.maxY`, `banner.hitTest` and
    ///             `section.touchRegion.maxY` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWorkspaceNoticeMeetsToolbarAndPassesNewButtonTouchesThrough() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let dock = WorkspaceNoticeDock()
        let presenter = TransferConfirmationPresenter.shared
        let previousAnchor = presenter.listPresenter
        defer {
            presenter.dismiss()
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
            presenter.listPresenter = previousAnchor
        }
        let host = UIHostingController(rootView: Color.clear
            .background(MovedItemListPresenter())
            .environment(\.workspaceNoticeDock, dock))
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(200))
        let frame = CGRect(x: 0, y: window.bounds.height - 120, width: window.bounds.width, height: 74)
        dock.edge = ToolbarNoticeEdge(frame: frame, layout: .phoneRegular)
        host.present(UIViewController(), animated: false)
        presenter.show(message: "Moved Card", undo: { true })
        try await Task.sleep(for: .milliseconds(150))
        host.dismiss(animated: false)
        try await Task.sleep(for: .milliseconds(450))
        let banner = try XCTUnwrap(scene.windows.compactMap { $0 as? TransferConfirmationWindow }.first { !$0.isHidden })
        let top = frame.minY + 28
        let overlap = CGPoint(x: frame.midX, y: top - 6)
        XCTAssertEqual(banner.touchRegion.maxY, top, accuracy: 1)
        XCTAssertNil(banner.hitTest(overlap, with: nil))
        XCTAssertNotNil(banner.hitTest(CGPoint(x: banner.touchRegion.maxX - 30, y: top - 24), with: nil))

        dock.edge = ToolbarNoticeEdge(frame: frame, layout: .phoneCompact)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(banner.touchRegion.maxY, frame.minY, accuracy: 1)
        XCTAssertNotNil(banner.hitTest(CGPoint(x: frame.midX, y: frame.minY - 6), with: nil))

        dock.edge = ToolbarNoticeEdge(frame: frame, layout: .phoneRegular)
        var restored = false
        presenter.show(message: "Hold New and choose “Use Device Text Size”.", displaySettings: true) {
            restored = true
            return true
        }
        try await Task.sleep(for: .milliseconds(350))
        let notice = try XCTUnwrap(scene.windows.compactMap { $0 as? TransferConfirmationWindow }
            .first { !$0.isHidden })
        XCTAssertEqual(notice.touchRegion.maxY, top, accuracy: 1)
        XCTAssertNil(notice.hitTest(overlap, with: nil))
        XCTAssertNotNil(notice.hitTest(CGPoint(x: notice.touchRegion.maxX - 30,
                                               y: notice.touchRegion.midY), with: nil))
        let toast = try XCTUnwrap(notice.rootViewController as? UIHostingController<TransferConfirmationToast>)
        XCTAssertTrue(toast.rootView.displaySettings)
        XCTAssertFalse(restored)
        toast.rootView.undo?()
        XCTAssertTrue(restored)
        XCTAssertTrue(notice.isHidden)

        dock.edge = ToolbarNoticeEdge(frame: frame, layout: .padRegular)
        presenter.showUndo(TransferConfirmation(title: "Morning", destination: "Friday")) { true }
        try await Task.sleep(for: .milliseconds(250))
        let section = try XCTUnwrap(window.subviews.compactMap { $0 as? TransferUndoOverlay }.first)
        XCTAssertEqual(section.touchRegion.maxY, frame.minY + 20, accuracy: 1)
        XCTAssertNil(section.hitTest(CGPoint(x: frame.midX, y: frame.minY + 18), with: nil))
    }
}
