// -------------------------------------------------------------------------------------------------
// @file       ArchiveActionTests.swift
// @brief      Checked Board archive results and source preservation on rejected saves
// @details    Uses isolated stores and real Board callbacks, preserving content and bookmarks
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import SwiftUI
import XCTest


/// @section Purpose
///     Exercise the owner boundary used by archive controls, not only the model array transform
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardArchivesPublishOnlyAfterCheckedSave
    /// @brief      Rejected Card/List archives retain bindings; accepted saves retain complete
    ///             content
    /// @details    Verifies stored bytes, bookmarks, archive partitions, and ordering on both
    ///             outcomes
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated store setup, decoding, or initial persistence fails
    ///
    @MainActor
    func testBoardArchivesPublishOnlyAfterCheckedSave() throws
    {
        let suite = "Plenact.CheckedArchive." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let card = KanbanCard(id: 71, word: "Retain this Note", listTitle: "Ideas",
                              checklists: [KanbanChecklist(title: "Steps", items: [])],
                              descriptionOverride: "Keep the writing", presentation: .note)
        let original = KanbanList(id: 9, title: "Ideas", cards: [card])
        let retainedCard = try XCTUnwrap(original.cards.first)
        var active = [original]
        var archived: [KanbanList] = []
        var bookmarks: Set<Int> = [card.id]
        try KanbanBoardPersistence.saveListsChecked(active, suiteName: suite)
        let originalBytes = defaults.data(forKey: "Plenact.Board.v1")
        var rejectsSave = true
        var attempts = 0
        let board = ContentView(
            lists: Binding(get: { active }, set: { active = $0 }),
            archivedLists: Binding(get: { archived }, set: { archived = $0 }),
            savedCardIDs: Binding(get: { bookmarks }, set: { bookmarks = $0 }),
            onCommitDeletion: { snapshot, saved in
                attempts += 1
                if rejectsSave { throw CocoaError(.fileWriteUnknown) }
                try KanbanBoardPersistence.saveListsChecked(snapshot, suiteName: suite)
                active = snapshot.filter { !$0.isArchived }
                archived = snapshot.filter(\.isArchived)
                bookmarks = saved
            })

        XCTAssertFalse(board.archiveCard(card.id))
        XCTAssertFalse(board.archiveList(with: original.id))
        XCTAssertEqual(active, [original])
        XCTAssertTrue(archived.isEmpty)
        XCTAssertEqual(bookmarks, [card.id])
        XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), originalBytes)
        XCTAssertEqual(attempts, 2)

        rejectsSave = false
        XCTAssertTrue(board.archiveCard(card.id))
        XCTAssertTrue(active[0].cards.isEmpty)
        XCTAssertEqual(active[0].archivedCards, [retainedCard])
        XCTAssertFalse(board.archiveCard(card.id), "A stale action must not report another success")
        XCTAssertEqual(attempts, 3)
        XCTAssertTrue(board.archiveList(with: original.id))
        XCTAssertTrue(active.isEmpty)
        XCTAssertEqual(archived.count, 1)
        XCTAssertEqual(archived[0].archivedCards, [retainedCard])
        XCTAssertEqual(bookmarks, [card.id])
        let stored = try JSONDecoder().decode([KanbanList].self,
            from: XCTUnwrap(defaults.data(forKey: "Plenact.Board.v1")))
        XCTAssertEqual(stored, archived)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testArchiveCandidatesRejectMissingAmbiguousAndDividerTargets
    /// @brief      Invalid/stale requests never produce a candidate to save or mutate the source
    /// @details    Exercises duplicate active identities and previously archived Lists/Cards
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testArchiveCandidatesRejectMissingAmbiguousAndDividerTargets()
    {
        let card = KanbanCard(id: 3, word: "Keep", listTitle: "Ideas", checklists: [])
        let divider = KanbanCard(id: 4, word: "Section", listTitle: "Ideas", isDivider: true)
        let list = KanbanList(id: 8, title: "Ideas", cards: [card, divider])
        let originalCards = list.cards
        var archived = list
        archived.isArchived = true
        XCTAssertNil(BoardContentArchiving.card(404, in: [list]))
        XCTAssertNil(BoardContentArchiving.card(divider.id, in: [list]))
        XCTAssertNil(BoardContentArchiving.card(card.id, in: [archived]))
        XCTAssertNil(BoardContentArchiving.card(card.id, in: [list, list]))
        XCTAssertNil(BoardContentArchiving.list(404, in: [list]))
        XCTAssertNil(BoardContentArchiving.list(list.id, in: [archived]))
        XCTAssertNil(BoardContentArchiving.list(list.id, in: [list, list]))
        XCTAssertEqual(list.cards, originalCards)
    }
}


/// @section Purpose
///     Keep the detail editor's archive acceptance tied to its checked owner callback
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDetailArchiveRequiresAcceptedOwnerResult
    /// @brief      Rejected or unavailable owners cannot authorize closing a Card or Note editor
    /// @details    Exercises the same request method used by the detail menu with both
    ///             presentations
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testDetailArchiveRequiresAcceptedOwnerResult()
    {
        for presentation in [ItemPresentation.card, .note]
        {
            let card = KanbanCard(id: 7, word: "Keep this writing", listTitle: "Ideas",
                                  descriptionOverride: "Retained", presentation: presentation)
            var attempts = 0
            let rejected = CardDetailView(card: card, onArchive: {
                attempts += 1
                return false
            })
            XCTAssertFalse(rejected.archiveCurrentRecord())
            XCTAssertEqual(attempts, 1)
            XCTAssertEqual(rejected.lastSavedHistoryCard, card)
            XCTAssertFalse(CardDetailView(card: card).archiveCurrentRecord())

            let accepted = CardDetailView(card: card, onArchive: {
                attempts += 1
                return true
            })
            XCTAssertTrue(accepted.archiveCurrentRecord())
            XCTAssertEqual(attempts, 2)
        }
    }
}
