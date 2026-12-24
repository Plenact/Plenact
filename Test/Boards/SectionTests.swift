// -------------------------------------------------------------------------------------------------
// @file       SectionTests.swift
// @brief      Section regression tests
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
/// Section regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionTransferKeepsWholeBlockLinksBookmarksAndUndo
    /// @brief      Verify section transfer keeps whole block links bookmarks and undo
    /// @details    Exercises `.linkedCard`, `.actionDetail`, `watcher.checklists.append`. Checks
    ///             `XCTAssertEqual(owners[0].lists[0].cards.map(\.id), [0, 5, 6])`;
    ///             `XCTAssertEqual(owners[1].lists[0].cards.map(\.word), ["Existing", "---
    ///             Morning", "Breakfast", "---", "Walk"])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testSectionTransferKeepsWholeBlockLinksBookmarksAndUndo() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testSectionTransferKeepsWholeBlockLinksBookmarksAndUndo.card(_:_:)
        /// @brief      Prepare card for the enclosing regression test
        /// @details    Supplies the local fixture for section Transfer Keeps Whole Block Links
        ///             Bookmarks And Undo
        ///
        /// @param[in]  id     Starting numeric card ID or owner-local content identity
        /// @param[in]  title  Display title or proposed title text
        ///
        /// @return     (KanbanCard) result described by this operation's contract
        ///
        func card(_ id: Int, _ title: String) -> KanbanCard
        {
            KanbanCard(id: id, word: title, listTitle: "Source", checklists: [])
        }


        var source   =                                                                          /* Source value for this operation */
            PersonalCollection(title: "Source", kind: .board, icon: .project, color: .blue)
        var target   =                                                                          /* Target under consideration      */
            PersonalCollection(title: "Target", kind: .list, icon: .notes, color: .teal)
        var observer =                                                                          /* Native interaction observer     */
            PersonalCollection(title: "Links", kind: .board, icon: .project, color: .blue)
        var heading  = card(1, "--- Morning")                                                   /* Section heading text            */

        heading.appearance = ItemAppearance(accent: .orange, sectionCollapsed: true)

        var member = card(2, "Breakfast")       /* Member comparison fixture */

        member.attachments = [KanbanAttachment(url: URL(string: "https://example.com/breakfast"), mediaKind: .link)]
        member.isTitleChecked = true

        var internalLink =                                                              /* Internal link */
            KanbanChecklistItem(title: "Inside", content: .linkedCard(cardID: 2))

        internalLink.retainedCardID = 2

        let externalLink =                                                              /* External link */
            KanbanChecklistItem(title: "Outside", content: .linkedCard(cardID: 6))

        member.checklists = [KanbanChecklist(title: "Links", items: [internalLink, externalLink])]

        var watcher = card(8, "Watch")                                                  /* Retained change observer */
        var nested  =                                                                   /* Owned nested content     */
            KanbanChecklistItem(title: "Nested", content: .linkedCard(cardID: 2))

        nested.linkedCollectionID = source.id
        watcher.checklists = [
            KanbanChecklist(
                title: "Outer",
                items: [
                    KanbanChecklistItem(
                        title: "Detail",
                        content: .actionDetail(
                            KanbanChecklistActionDetail(
                                description: "Context", checklists: [KanbanChecklist(title: "Inner", items: [nested])]))
                    )
                ])
        ]

        var hiddenDetail = KanbanChecklistItem(title: "Inactive detail")        /* Hidden detail */

        hiddenDetail.retainedDetail = KanbanChecklistActionDetail(
            description: "Hidden context", checklists: [KanbanChecklist(title: "Retained", items: [nested])])

        watcher.checklists.append(KanbanChecklist(title: "Inactive", items: [hiddenDetail]))

        source.lists = [
            KanbanList(
                id: 10, title: "Source",
                cards: [
                    card(0, "Ungrouped"), heading, member, card(3, "---"), card(4, "Walk"), card(5,
                        "--- Evening"
                    ),
                    card(6, "Dinner")
                ])
        ]
        source.savedCardIDs = [2, 6]
        target.lists = [
            KanbanList(id: 20, title: "Target", cards: [card(2, "Existing")], archivedCards: [card(4,
                "Archived"
            )])
        ]
        observer.lists = [KanbanList(id: 30, title: "Links", cards: [], archivedCards: [watcher])]

        var owners   = [source, target, observer]       /* Qualified record owners      */
        let original = owners                           /* Baseline before changes      */
        let receipt  = try SectionTransfer.move(        /* Saved-operation verification */
            heading: heading,
            source: WorkspaceListReference(ownerID: source.id, listID: 10),
            destination: WorkspaceListReference(ownerID: target.id, listID: 20), owners: &owners)

        XCTAssertEqual(owners[0].lists[0].cards.map(\.id), [0, 5, 6])
        XCTAssertEqual(owners[1].lists[0].cards.map(\.word), ["Existing", "--- Morning", "Breakfast",
            "---",
            "Walk"])

        let relocated =                                         /* Content after changing owner */
            try XCTUnwrap(owners[1].lists[0].cards.first
            {
                $0.word == "Breakfast"
            })

        XCTAssertNotEqual(relocated.id, 2)
        XCTAssertEqual(relocated.attachments, member.attachments)
        XCTAssertEqual(relocated.createdAt, member.createdAt)
        XCTAssertTrue(relocated.isTitleChecked)
        XCTAssertEqual(owners[1].lists[0].cards[1].appearance, heading.appearance)
        XCTAssertEqual(owners[0].savedCardIDs, [6])
        XCTAssertTrue(owners[1].savedCardIDs.contains(relocated.id))
        XCTAssertEqual(relocated.checklists[0].items[0].content, .linkedCard(cardID: relocated.id))
        XCTAssertEqual(relocated.checklists[0].items[0].linkedCollectionID, target.id)
        XCTAssertEqual(relocated.checklists[0].items[1].linkedCollectionID, source.id)
        guard case .actionDetail(let detail) = owners[2].lists[0].archivedCards[0].checklists[0].items[0].content else
        {
            return XCTFail("Missing detail")
        }

        XCTAssertEqual(detail.checklists[0].items[0].content, .linkedCard(cardID: relocated.id))
        XCTAssertEqual(detail.checklists[0].items[0].linkedCollectionID, target.id)

        let retained =                                                                                  /* State retained for recovery */
            try XCTUnwrap(owners[2].lists[0].archivedCards[0].checklists[1].items[0].retainedDetail)

        XCTAssertEqual(retained.checklists[0].items[0].content, .linkedCard(cardID: relocated.id))

        var plan = DailyPlan(date: .now, calendar: .current)    /* Daily planning record */

        plan.priorities = [
            DailyPlanPriority(
                PlanningSearchResult(
                    weekKey: nil, collectionID: source.id, collectionTitle: source.title,
                    listID: 10, listTitle: "Source", card: member))
        ]

        var plans = DailyPlanStore.Document();          /* Saved daily planning records */

        plans.plans[plan.id] = plan

        let updatedPlans = DailyPlanStore.relocatingSection(receipt, in: plans)         /* Updated plans */

        XCTAssertEqual(updatedPlans.plans[plan.id]?.priorities.first?.ownerID, target.id)
        XCTAssertEqual(updatedPlans.plans[plan.id]?.priorities.first?.cardID, relocated.id)
        XCTAssertEqual(updatedPlans.plans[plan.id]?.priorities.first?.sourceCreatedAt, member.createdAt)
        XCTAssertEqual(try receipt.undo(in: owners), original)

        var edited = owners     /* Snapshot after requested edits */

        edited[1].lists[0].cards[0].word = "Edited after moving"

        XCTAssertThrowsError(try receipt.undo(in: edited))
        XCTAssertEqual(edited[1].lists[0].cards[0].word, "Edited after moving")

        var unrelated =                                                                         /* Unrelated comparison fixture */
            PersonalCollection(title: "Unrelated", kind: .board, icon: .project, color: .blue)

        unrelated.lists = []

        XCTAssertEqual(try receipt.undo(in: owners + [unrelated]), original + [unrelated])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionTransferShiftsDatesAcrossDSTAndRejectsInvalidMovesAtomically
    /// @brief      Verify section transfer shifts dates across DST and rejects invalid moves
    ///             atomically
    /// @details    Exercises `PlanningDate.date`, `dated.replacingLocation`,
    ///             `SectionTransfer.move`. Checks
    ///             `XCTAssertTrue(owners[0].lists[0].cards.isEmpty)`;
    ///             `XCTAssertEqual(result.map(\.id), [1, 2, 3])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testSectionTransferShiftsDatesAcrossDSTAndRejectsInvalidMovesAtomically() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!

        let fromDay =                                                                           /* From day                  */
            try XCTUnwrap(PlanningDate.date("2026-10-31", calendar: calendar))
        let toDay   =                                                                           /* To day                    */
            try XCTUnwrap(PlanningDate.date("2026-11-02", calendar: calendar))
        var owner   =                                                                           /* Owning collection or Week */
            PersonalCollection(title: "Week", kind: .board, icon: .project, color: .blue)
        let heading =                                                                           /* Section heading text      */
            KanbanCard(id: 1, word: "--- Build", listTitle: "Saturday", checklists: [])
        var dated   =                                                                           /* Calendar-backed owner     */
            KanbanCard(id: 2, word: "Work", listTitle: "Saturday", checklists: [])

        dated.startDate = calendar.date(bySettingHour: 9, minute: 15, second: 0, of: fromDay)
        dated.startDateKind = .dateAndTime
        dated.dueDate = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: fromDay))
        dated.dueDateKind = .date

        var timed =                                                     /* Timed comparison fixture */
            dated.replacingLocation(id: 3, listTitle: "Saturday");

        timed.startDateKind = .time;

        timed.dueDateKind = .time
        owner.lists = [
            KanbanList(id: 10, title: "Saturday", cards: [heading, dated, timed]),
            KanbanList(id: 11, title: "Monday", cards: [])
        ]

        var owners   = [owner]                                                          /* Qualified record owners         */
        let source   =                                                                  /* Source value for this operation */
            WorkspaceListReference(ownerID: owner.id, listID: 10)
        let target   =                                                                  /* Target under consideration      */
            WorkspaceListReference(ownerID: owner.id, listID: 11)
        let original = owners                                                           /* Baseline before changes         */
        let receipt  = try SectionTransfer.move(                                        /* Saved-operation verification    */
            heading: heading, source: source, destination: target, owners: &owners,
            sourceDay: fromDay, destinationDay: toDay, shiftDates: true, calendar: calendar)

        XCTAssertTrue(owners[0].lists[0].cards.isEmpty)

        let result = owners[0].lists[1].cards           /* Result being assembled */

        XCTAssertEqual(result.map(\.id), [1, 2, 3])
        XCTAssertEqual(calendar.component(.hour, from: try XCTUnwrap(result[1].startDate)), 9)
        XCTAssertEqual(calendar.component(.minute, from: try XCTUnwrap(result[1].startDate)), 15)
        XCTAssertTrue(calendar.isDate(try XCTUnwrap(result[1].startDate), inSameDayAs: toDay))
        XCTAssertEqual(PlanningDate.key(try XCTUnwrap(result[1].dueDate), calendar: calendar),
            "2026-11-03"
        )
        XCTAssertEqual(result[2].startDate, timed.startDate)
        XCTAssertEqual(result[2].dueDate, timed.dueDate)
        XCTAssertEqual(try receipt.undo(in: owners), original)

        owners = original

        XCTAssertThrowsError(
            try SectionTransfer.move(heading: heading, source: source, destination: source, owners: &owners))
        XCTAssertEqual(owners, original)

        let missing =                                           /* Unavailable reference or input */
            WorkspaceListReference(ownerID: UUID(), listID: 11)

        XCTAssertThrowsError(
            try SectionTransfer.move(heading: heading, source: source, destination: missing, owners: &owners))
        XCTAssertEqual(owners, original)

        _ = try SectionTransfer.move(
            heading: heading, source: source, destination: target, owners: &owners, sourceDay: fromDay,
            destinationDay: toDay, shiftDates: false, calendar: calendar)

        XCTAssertEqual(owners[0].lists[1].cards[1].startDate, dated.startDate)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionMoveChooserAndUndoNoticeRenderWithoutMovingAndOnlyNoticeReceivesTouches
    /// @brief      Verify section move chooser and undo notice render without moving and only
    ///             notice receives touches
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `TransferConfirmationPresenter.shared.dismiss`. Checks
    ///             `XCTAssertEqual(moves, 0)`; `XCTAssertFalse(scene.windows.contains {
    ///             !$0.isHidden && $0.windowLevel > .alert }, "Persistent Undo must not create
    ///             another window")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testSectionMoveChooserAndUndoNoticeRenderWithoutMovingAndOnlyNoticeReceivesTouches() async throws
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
            TransferConfirmationPresenter.shared.dismiss();

            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }

        let heading  =                                                                  /* Section heading text             */
            KanbanCard(id: 1, word: "--- Morning", listTitle: "Monday", checklists: [])
        var moves    = 0                                                                /* Moves comparison fixture         */
        let movement = CardMovementAccess(                                              /* Owner-qualified transfer context */
            destinations: [CardMoveDestination(collectionID: UUID(), listID: 2, title:
                "On the Table", group:
                "Plans"
            )],
            moveSection:
            {
                _, _, _, _ in

                moves += 1;

                return true
            },
            moveSectionToDate:
            {
                _, _, _, _ in

                moves += 1;

                return true
            })
        let host = UIHostingController(         /* Synthetic SwiftUI host */
            rootView: SectionMoveSheet(heading: heading).environment(\.cardMovementAccess, movement))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(moves, 0)

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-section-move-chooser.png"
            )

        try XCTUnwrap(image.pngData()).write(to: url);
        print("SECTION_MOVE_RENDER=" + url.path)

        var undoCalls = 0       /* Undo calls */

        TransferConfirmationPresenter.shared.showUndo(TransferConfirmation(title: "Morning", destination:
            "Thursday"
        ))
        {
            undoCalls += 1;

            return true
        }

        try await Task.sleep(for: .milliseconds(200))

        let notice = try XCTUnwrap(window.subviews.first        /* Status or confirmation surface */
            {
                $0.accessibilityIdentifier == "section.move.undo.overlay"
            })

        XCTAssertFalse(
            scene.windows.contains
            {
                !$0.isHidden && $0.windowLevel > .alert
            },
            "Persistent Undo must not create another window")
        XCTAssertTrue(window.isKeyWindow)
        XCTAssertNil(notice.hitTest(CGPoint(x: 10, y: 10), with: nil))

        let hits =                                                                      /* Filtered hits entries */
            stride(from: CGFloat(0), through: notice.bounds.height, by: 10).filter
        {
            notice.hitTest(CGPoint(x: notice.bounds.midX, y: $0), with: nil) != nil
        }

        XCTAssertFalse(hits.isEmpty, "Undo must receive taps")
        XCTAssertLessThan(hits.count, Int(notice.bounds.height / 20),
            "Touches outside the notice pass through"
        )
        XCTAssertEqual(undoCalls, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDaySectionsKeepPlainDividersInsideTheirNamedSection
    /// @brief      Verify day sections keep plain dividers inside their named section
    /// @details    Exercises `DaySections.visible(cards).map`, `DaySections.visible`,
    ///             `DaySections.owner`. Checks
    ///             `XCTAssertEqual(DaySections.visible(cards).map(\.id), [0, 1, 5, 6])`;
    ///             `XCTAssertEqual(DaySections.owner(of: 4, in: cards)?.id, 1)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDaySectionsKeepPlainDividersInsideTheirNamedSection() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testDaySectionsKeepPlainDividersInsideTheirNamedSection.card(_:_:)
        /// @brief      Prepare card for the enclosing regression test
        /// @details    Supplies the local fixture for day Sections Keep Plain Dividers Inside Their
        ///             Named Section
        ///
        /// @param[in]  id     Starting numeric card ID or owner-local content identity
        /// @param[in]  title  Display title or proposed title text
        ///
        /// @return     (KanbanCard) result described by this operation's contract
        ///
        func card(_ id: Int, _ title: String) -> KanbanCard
        {
            KanbanCard(id: id, word: title, listTitle: "Monday", checklists: [])
        }


        var heading = card(1, "--- Morning")    /* Section heading text */

        heading.appearance = ItemAppearance(accent: .orange, sectionCollapsed: true)

        let cards = [                                                                   /* Card records under consideration */
            card(0, "Ungrouped"), heading, card(2, "Breakfast"), card(3, "---"),
            card(4, "Walk"), card(5, "--- Evening"), card(6, "Dinner")
        ]

        XCTAssertEqual(DaySections.visible(cards).map(\.id), [0, 1, 5, 6])
        XCTAssertEqual(DaySections.owner(of: 4, in: cards)?.id, 1)
        XCTAssertNil(DaySections.owner(of: 0, in: cards))

        let decoded =                                                                           /* Decoded input value */
            try JSONDecoder().decode([KanbanCard].self, from: JSONEncoder().encode(cards))

        XCTAssertEqual(decoded, cards)
        XCTAssertTrue(decoded[1].appearance?.sectionCollapsed == true)

        var expanded = cards    /* Expanded comparison fixture */

        DaySections.reveal(4, in: &expanded)
        XCTAssertEqual(DaySections.visible(expanded).map(\.id), cards.map(\.id))
        XCTAssertEqual(expanded[1].appearance?.accent, .orange)
        XCTAssertEqual(cards[1].appearance?.sectionCollapsed, true)

        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.sectionCollapsed)
        XCTAssertTrue(legacy.isEmpty)
        XCTAssertFalse(ItemAppearance(sectionCollapsed: true).isEmpty)

        var preferences =                                               /* Planning and display choices */
            LocalProfilePreferences(todayFocusGroupsBySection: true)

        preferences.todayFocusHidesCompleted = false

        let entries = preferences.todayFocusEntries(in: cards)          /* Entries being processed */

        XCTAssertEqual(entries.first(where:
                {
                    $0.id == 4
                })?.heading, "Morning")
        XCTAssertTrue(entries.contains
            {
                $0.id == 2
            }, "Collapsing Day content does not hide it from Focus")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDaySectionMovementRetainsTheWholeBlockAndItsMetadata
    /// @brief      Verify day section movement retains the whole block and its metadata
    /// @details    Exercises `DaySections.moved`, `moved.map`, `DaySections.moved(cards, sectionID:
    ///             7, offset: -1).map`. Checks `XCTAssertEqual(moved.map(\.id), [0, 5, 6, 1, 2, 3,
    ///             4, 7, 8])`; `XCTAssertEqual(DaySections.moved(moved, sectionID: 1, offset: -1),
    ///             cards)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDaySectionMovementRetainsTheWholeBlockAndItsMetadata() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testDaySectionMovementRetainsTheWholeBlockAndItsMetadata.card(_:_:)
        /// @brief      Prepare card for the enclosing regression test
        /// @details    Supplies the local fixture for day Section Movement Retains The Whole Block
        ///             And Its Metadata
        ///
        /// @param[in]  id     Starting numeric card ID or owner-local content identity
        /// @param[in]  title  Display title or proposed title text
        ///
        /// @return     (KanbanCard) result described by this operation's contract
        ///
        func card(_ id: Int, _ title: String) -> KanbanCard
        {
            KanbanCard(id: id, word: title, listTitle: "Monday", checklists: [])
        }


        var morning = card(1, "--- Morning")    /* Morning comparison fixture */

        morning.appearance = ItemAppearance(accent: .orange, sectionCollapsed: true)

        let cards = [                                                                   /* Card records under consideration */
            card(0, "Before sections"), morning, card(2, "Breakfast"), card(3, "---"),
            card(4, "Walk"), card(5, "--- Midday"), card(6, "Work"), card(7, "--- Night"), card(8,
                "Rest"
            )
        ]
        let moved = DaySections.moved(cards, sectionID: 1, offset: 1)           /* Item after transfer */

        XCTAssertEqual(moved.map(\.id), [0, 5, 6, 1, 2, 3, 4, 7, 8])
        XCTAssertEqual(DaySections.moved(moved, sectionID: 1, offset: -1), cards)
        XCTAssertEqual(DaySections.moved(cards, sectionID: 7, offset: -1).map(\.id), [0, 1, 2, 3, 4, 7, 8, 5, 6])
        XCTAssertEqual(DaySections.moved(cards, sectionID: 1, offset: -1), cards)
        XCTAssertEqual(DaySections.reordered(cards, itemID: 1, to: 8).map(\.id), [0, 5, 6, 7, 8, 1, 2, 3, 4])
        XCTAssertEqual(DaySections.reordered(cards, itemID: 7, to: 0).map(\.id), [0, 7, 8, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(DaySections.moved(cards, sectionID: 7, offset: 1), cards)
        XCTAssertEqual(DaySections.moved(cards, sectionID: 3, offset: 1), cards,
            "A plain line is not a section"
        )
        for item in cards
        {
            XCTAssertEqual(moved.first
                {
                    $0.id == item.id
                }, item)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionExampleUpgradePreservesExistingRoutinesAndStoredBytes
    /// @brief      Verify section example upgrade preserves existing routines and stored bytes
    /// @details    Exercises `library.templates.removeAll`,
    ///             `PlanningRoutineLibrary.sectionExamples.contains`, `PlanningRoutineStore.load`.
    ///             Checks `XCTAssertEqual(Array(upgraded.templates.prefix(original.count)),
    ///             original)`; `XCTAssertEqual(upgraded.defaultWeekID, library.defaultWeekID)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testSectionExampleUpgradePreservesExistingRoutinesAndStoredBytes() throws
    {
        let suite    = "DaySectionExamples." + UUID().uuidString        /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var library = PlanningRoutineLibrary.seeded     /* Retained library contents */

        library.templates.removeAll
        {
            template in
            PlanningRoutineLibrary.sectionExamples.contains
            {
                $0.id == template.id
            }
        }

        library.bundledRoutineRevision = 2
        library.templates[0].name = "My own week"

        let original = library.templates                        /* Baseline before changes */
        let bytes    = try JSONEncoder().encode(library)        /* Encoded record bytes    */

        defaults.set(bytes, forKey: PlanningRoutineStore.key)

        let upgraded =                                          /* Value in the current format */
            try PlanningRoutineStore.load(from: defaults)

        XCTAssertEqual(Array(upgraded.templates.prefix(original.count)), original)
        XCTAssertEqual(upgraded.defaultWeekID, library.defaultWeekID)
        XCTAssertEqual(upgraded.bundledRoutineRevision, 13)
        XCTAssertEqual(
            defaults.data(forKey: PlanningRoutineStore.key), bytes,
                "Loading examples does not write user data"
            )
        try PlanningRoutineStore.validate(upgraded)
        for example in PlanningRoutineLibrary.sectionExamples
        {
            XCTAssertEqual(example.kind, .day)

            let cards =                                                 /* Card records under consideration */
                try XCTUnwrap(example.collection.lists.first).cards

            XCTAssertEqual(cards.filter
                {
                    $0.sectionHeading != nil
                } .count, 3)
            XCTAssertTrue(cards.filter
                {
                    $0.sectionHeading != nil
                } .allSatisfy
                {
                    $0.appearance?.accent != nil
                })
            XCTAssertTrue(cards.allSatisfy
                {
                    !$0.isTitleChecked
                })

            let day     =                                                                               /* Day under consideration       */
                try XCTUnwrap(PlanningDate.date("2026-11-09", calendar: example.calendar))
            let blank   =                                                                               /* Empty initial value           */
                DatedPlanningWeek.make(for: day, calendar: example.calendar)
            let applied = try PlanningTemplateApplication.apply(                                        /* Result after applying changes */
                example, to: blank, date: day, calendar: example.calendar, mode: .add)
            let listID =                                                                                /* Owner-local List identifier   */
                try XCTUnwrap(applied.dayListIDs[PlanningDate.key(day, calendar: example.calendar)])
            let result = try XCTUnwrap(applied.collection.lists.first                                   /* Result being assembled        */
                {
                    $0.id == listID
                }).cards

            XCTAssertEqual(result.map(\.word), cards.map(\.word))
            XCTAssertEqual(result.map(\.appearance), cards.map(\.appearance))
            XCTAssertEqual(Set(result.map(\.id)).count, result.count)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDaySectionRowsRenderWithLargeTextAndWithoutEditingOnAppearance
    /// @brief      Verify day section rows render with large text and without editing on appearance
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(writes, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDaySectionRowsRenderWithLargeTextAndWithoutEditingOnAppearance() async throws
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

        let cards  =            /* Card records under consideration */
            try XCTUnwrap(PlanningRoutineLibrary.sectionExamples.first?.collection.lists.first).cards
        var writes = 0          /* Observed persistence writes      */

        for scheme in [ColorScheme.light, .dark]
        {
            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: NavigationStack
                {
                    List
                    {
                        ForEach(DaySections.visible(cards))
                        {
                            card in
                            if card.isSectionHeader
                            {
                                DaySectionRow(
                                    card: card, cards: cards, onUpdate:
                                    {
                                        _ in

                                        writes += 1
                                    })
                            }
                            else
                            {
                                Text(card.word).padding(12).modifier(DaySectionRail(cardID: card.id, cards: cards))
                            }
                        }
                    } .navigationTitle("A day in chapters")
                } .environment(\.colorScheme, scheme).environment(\.dynamicTypeSize, .accessibility1))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(200))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-day-sections-\(scheme).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("DAY_SECTION_RENDER=" + url.path)
        }

        XCTAssertEqual(writes, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRandomCardCreationColorsAreIndependentAndExcludeNotesAndDividers
    /// @brief      Verify random card creation colors are independent and exclude notes and
    ///             dividers
    /// @details    Exercises `list.makeItem`, `NewCardAppearanceDefaults.headerPalette.contains`,
    ///             `NewCardAppearanceDefaults.backgroundPalette.contains`. Checks
    ///             `XCTAssertEqual(card.appearance?.background != nil, headers)`;
    ///             `XCTAssertEqual(card.appearance?.cardBackground != nil, backgrounds)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testRandomCardCreationColorsAreIndependentAndExcludeNotesAndDividers() throws
    {
        let list = KanbanList(id: 1, title: "Ideas", cards: [])         /* Synthetic list fixture */

        for headers in [false, true]
        {
            for backgrounds in [false, true]
            {
                let preferences = LocalProfilePreferences(                                              /* Planning and display choices */
                    randomizesNewCardHeaders: headers, randomizesNewCardBackgrounds: backgrounds)
                let card = list.makeItem(                                                               /* Synthetic card fixture       */
                    id: 1, title: "New Card", presentationOverride: .card, creationPreferences: preferences)

                XCTAssertEqual(card.appearance?.background != nil, headers)
                XCTAssertEqual(card.appearance?.cardBackground != nil, backgrounds)
                if let header = card.appearance?.background
                {
                    XCTAssertTrue(NewCardAppearanceDefaults.headerPalette.contains(header))
                }

                if let background = card.appearance?.cardBackground
                {
                    XCTAssertTrue(NewCardAppearanceDefaults.backgroundPalette.contains(background))
                }

                var reopened =                                                                  /* Instance reloaded from storage */
                    try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

                XCTAssertEqual(reopened, card)
                NewCardAppearanceDefaults.apply(to: &reopened, preferences: preferences)
                XCTAssertEqual(reopened, card, "A saved color must never reroll")
                let countOnly = ItemAppearance(showsChecklistCompletedCount: true)
                let note = list.makeItem(id: 2, title: "Note", presentationOverride: .note,
                                         creationPreferences: preferences)
                XCTAssertNil(note.appearance?.background)
                XCTAssertNil(note.appearance?.cardBackground)
                XCTAssertEqual(note.appearance?.showsChecklistCompletedCount, true)
                XCTAssertEqual(list.makeItem(id: 3, title: "--- Section", creationPreferences: preferences).appearance, countOnly)
            }
        }

        let enabled =           /* Feature availability flag */
            LocalProfilePreferences(randomizesNewCardHeaders: true, randomizesNewCardBackgrounds: true)
        let batch   =           /* Grouped input operations  */
            list.makeItems(startingAt: 10, titles: "First\nSecond\nThird", creationPreferences: enabled)

        XCTAssertEqual(batch.count, 3)
        XCTAssertTrue(batch.allSatisfy
            {
                $0.appearance?.background != nil && $0.appearance?.cardBackground != nil
            })

        var owner =                                                     /* Owning collection or Week */
            PersonalCollection(title: "Personal Notes", kind: .list)

        try owner.addNote(title: "Choose Card", body: "Writing", presentation: .card, creationPreferences: enabled)
        try owner.addNote(title: "Choose Note", body: "Writing", presentation: .note, creationPreferences: enabled)
        XCTAssertNotNil(owner.lists[0].cards[0].appearance?.cardBackground)
        XCTAssertNil(owner.lists[0].cards[1].appearance?.background)
        XCTAssertNil(owner.lists[0].cards[1].appearance?.cardBackground)
        XCTAssertEqual(owner.lists[0].cards[1].appearance?.showsChecklistCompletedCount, true)

        var custom = batch[0]           /* User-defined configuration */

        custom.appearance = ItemAppearance(icon: .notes, background: .purple, cardBackground: .green)

        let original = custom           /* Baseline before changes */

        NewCardAppearanceDefaults.apply(to: &custom, preferences: enabled)
        XCTAssertEqual(custom, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusShapePreservesSectionsStableTiesAndAllMatchesAfterSorting
    /// @brief      Verify focus shape preserves sections stable ties and all matches after sorting
    /// @details    Exercises `preferences.todayFocusEntries`, `entries.map`,
    ///             `preferences.todayFocusItems(in: cards).map`. Checks
    ///             `XCTAssertEqual(entries.map(\.id), [1, 3, 4, 2, 7, 6, 8])`;
    ///             `XCTAssertEqual(entries[1].heading, "Looking forward to")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusShapePreservesSectionsStableTiesAndAllMatchesAfterSorting() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusShapePreservesSectionsStableTiesAndAllMatchesAfterSorting.item(_:_:_:done:)
        /// @brief      Prepare item for the enclosing regression test
        /// @details    Supplies the local fixture for focus Shape Preserves Sections Stable Ties
        ///             And All Matches After Sorting. Uses `time.map`
        ///
        /// @param[in]  id     Starting numeric card ID or owner-local content identity
        /// @param[in]  title  Display title or proposed title text
        /// @param[in]  time   Time fixture value supplied to the enclosing test
        /// @param[in]  done   Completion state assigned by the fixture
        ///
        /// @return     (KanbanCard) result described by this operation's contract
        ///
        func item(_ id: Int, _ title: String, _ time: Double? = nil, done: Bool = false) -> KanbanCard
        {
            var card =          /* Synthetic card fixture */
                KanbanCard(id: id, word: title, listTitle: "Monday", isTitleChecked: done, checklists: [])

            card.startDate = time.map
            {
                Date(timeIntervalSince1970: $0)
            }

            card.startDateKind = .dateAndTime

            return card
        }


        let firstHeading = KanbanCard(                                                                  /* First heading                    */
            id: 90, word: "--- Looking forward to", listTitle: "Monday", isDivider: true, checklists: [])
        let secondHeading = KanbanCard(                                                                 /* Second heading                   */
            id: 91, word: "--- Must happen", listTitle: "Monday", isDivider: true, checklists: [])
        let repeatedHeading = KanbanCard(                                                               /* Repeated heading                 */
            id: 92, word: "--- Must happen", listTitle: "Monday", isDivider: true, checklists: [])
        let cards = [                                                                                   /* Card records under consideration */
            item(1, "Before sections"), firstHeading, item(2, "Later", 200),
            item(3, "Earlier", 100), item(4, "Same time", 100), item(5, "Done", 50, done: true),
            secondHeading, item(6, "Undated"), item(7, "Another time", 25), repeatedHeading,
            item(8, "Repeated section", 1)
        ]
        let original    = cards                                         /* Baseline before changes      */
        var preferences = LocalProfilePreferences(                      /* Planning and display choices */
            todayFocusItemCount: 0,
            todayFocusOrder: .chronological, todayFocusGroupsBySection: true, keepsDayListsInTimeOrder: false)
        var entries = preferences.todayFocusEntries(in: cards)          /* Entries being processed      */

        XCTAssertEqual(entries.map(\.id), [1, 3, 4, 2, 7, 6, 8])
        XCTAssertEqual(entries[1].heading, "Looking forward to")
        XCTAssertEqual(entries[4].sectionID, 91)
        XCTAssertEqual(entries.last?.sectionID, 92)

        preferences.todayFocusItemCount = 3

        XCTAssertEqual(preferences.todayFocusItems(in: cards).map(\.id), [1, 3, 4, 2, 7, 6, 8])

        preferences.todayFocusItemCount = 0
        preferences.todayFocusGroupsBySection = false

        XCTAssertEqual(preferences.todayFocusItems(in: cards).map(\.id), [8, 7, 3, 4, 2, 1, 6])

        preferences.todayFocusHidesCompleted = false
        entries = preferences.todayFocusEntries(in: cards)

        XCTAssertEqual(entries.map(\.id), [8, 7, 5, 3, 4, 2, 1, 6])
        XCTAssertTrue(entries[2].card.isTitleChecked)

        preferences.todayFocusOrder = .dayList

        XCTAssertEqual(preferences.todayFocusItems(in: cards).map(\.id), [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(cards, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodaySectionSnapOnlyCrossesBoundariesAndRespectsReducedMotion
    /// @brief      Verify today section snap only crosses boundaries and respects reduced motion
    /// @details    Exercises `TodaySectionSnapBehavior.destination`. Checks `XCTAssertEqual(snap(0,
    ///             450), 800)`; `XCTAssertEqual(snap(800, 650), 0)`
    ///
    /// @return     (Void) no return value
    ///
    func testTodaySectionSnapOnlyCrossesBoundariesAndRespectsReducedMotion()
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testTodaySectionSnapOnlyCrossesBoundariesAndRespectsReducedMotion.snap(_:_:enabled:maximum:)
        /// @brief      Prepare snap for the enclosing regression test
        /// @details    Supplies the local fixture for today Section Snap Only Crosses Boundaries
        ///             And Respects Reduced Motion. Uses `TodaySectionSnapBehavior.destination`
        ///
        /// @param[in]  start     Starting horizontal position or original vertical scroll offset in
        ///                       points
        /// @param[in]  proposed  Proposed vertical scroll offset at the end of the gesture
        /// @param[in]  enabled   Whether this optional behavior is enabled
        /// @param[in]  maximum   Largest vertical content offset allowed by the scroll bounds
        ///
        /// @return     (CGFloat?) matching or resolved value, or nil when unavailable
        ///
        func snap(_ start: CGFloat, _ proposed: CGFloat, enabled: Bool = true, maximum: CGFloat = 1200) -> CGFloat?
        {
            TodaySectionSnapBehavior.destination(
                start: start, proposed: proposed, perspectiveTop: 800,
                shortcutsBottom: 700, viewport: 600, maximum: maximum, enabled: enabled)
        }


        XCTAssertEqual(snap(0, 450), 800)
        XCTAssertEqual(snap(800, 650), 0)
        XCTAssertNil(snap(0, 200))
        XCTAssertNil(snap(800, 950))
        XCTAssertEqual(snap(1000, 850), 0)
        XCTAssertNil(snap(700, 690))
        XCTAssertNil(snap(0, 450, enabled: false))
        XCTAssertEqual(snap(0, 450, maximum: 600), 600)
        XCTAssertEqual(snap(450, 400), 0)
        XCTAssertEqual(snap(800, 750), 0)
        XCTAssertEqual(snap(380, 350), 0)
        XCTAssertNil(snap(350, 300))
        XCTAssertNil(snap(450, 440))
        XCTAssertNil(snap(450, 400, enabled: false))
        XCTAssertEqual(snap(600, 550, maximum: 600), 0)
        XCTAssertEqual(snap(600, 300, maximum: 600), 0)
        XCTAssertNil(snap(600, 590, maximum: 600))
        XCTAssertNil(snap(600, 550, enabled: false, maximum: 600))
        XCTAssertNil(
            TodaySectionSnapBehavior.destination(
                start: 0, proposed: 500,
                perspectiveTop: 0, shortcutsBottom: 0, viewport: 600, maximum: 1200, enabled: true))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryDaySectionExamplesSearchIncludesHeadingsAndMemberItems
    /// @brief      Verify library day section examples search includes headings and member items
    /// @details    Exercises `LibraryDaySectionExamples.matches`,
    ///             `LibraryDaySectionExamples.matches(query: "morning").map`,
    ///             `LibraryDaySectionExamples.matches(query: "tools teardown").map`. Checks
    ///             `XCTAssertEqual(LibraryDaySectionExamples.matches(query: "day sections").count,
    ///             3)`; `XCTAssertEqual(LibraryDaySectionExamples.matches(query:
    ///             "morning").map(\.name), ["A day in chapters"])`
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    func testLibraryDaySectionExamplesSearchIncludesHeadingsAndMemberItems()
    {
        XCTAssertEqual(LibraryDaySectionExamples.matches(query: "day sections").count, 3)
        XCTAssertEqual(LibraryDaySectionExamples.matches(query: "morning").map(\.name), [
            "A day in chapters"])
        XCTAssertEqual(LibraryDaySectionExamples.matches(query: "tools teardown").map(\.name), [
            "A build session"])
        XCTAssertEqual(LibraryDaySectionExamples.matches(query: "headphones home").map(\.name), [
            "A workout journey"])
        XCTAssertTrue(LibraryDaySectionExamples.matches(query: "nonexistent example zzz").isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testGalleryGroupsPreserveItemOrderAndDividerIdentity
    /// @brief      Verify gallery groups preserve item order and divider identity
    /// @details    Exercises `list.makeItem`, `BoardGalleryGroup.groups`,
    ///             `groups.flatMap(\.cards).map`. Checks
    ///             `XCTAssertEqual(groups.flatMap(\.cards).map(\.id), [1, 3, 4, 6])`;
    ///             `XCTAssertEqual(groups.compactMap(\.divider).map(\.id), [2, 5])`
    ///
    /// @return     (Void) no return value
    ///
    func testGalleryGroupsPreserveItemOrderAndDividerIdentity()
    {
        var list = KanbanList(id: 3, title: "Plans", cards: [])         /* Synthetic list fixture */

        list.cards = [
            list.makeItem(id: 1, title: "First"), list.makeItem(id: 2, title: "--- Ideas"),
            list.makeItem(id: 3, title: "A note", description: "Writing", presentationOverride: .note),
            list.makeItem(id: 4, title: "A picture"), list.makeItem(id: 5, title: "--- Later"),
            list.makeItem(id: 6, title: "Last")
        ]
        list.cards[3].displayFormat = .picture

        let original = list                                     /* Baseline before changes   */
        let groups   = BoardGalleryGroup.groups(in: list)       /* Groups comparison fixture */

        XCTAssertEqual(groups.flatMap(\.cards).map(\.id), [1, 3, 4, 6])
        XCTAssertEqual(groups.compactMap(\.divider).map(\.id), [2, 5])
        XCTAssertEqual(groups.compactMap
            {
                $0.divider?.sectionHeading
            }, ["Ideas", "Later"])
        XCTAssertEqual(groups.flatMap
            {
                ($0.divider.map
                    {
                        [$0]
                    }
                    ?? []) + $0.cards
            } .map(\.id), list.cards.map(\.id))
        XCTAssertEqual(list, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNamedDividersPreserveIdentityAndLegacySeparators
    /// @brief      Verify named dividers preserve identity and legacy separators
    /// @details    Exercises `list.makeItem`. Checks `XCTAssertTrue(named.isSectionDivider)`;
    ///             `XCTAssertEqual(named.word, "Ideas")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testNamedDividersPreserveIdentityAndLegacySeparators() throws
    {
        let list  = KanbanList(id: 3, title: "Plans", cards: [])        /* Synthetic list fixture   */
        var named = list.makeItem(id: 42, title: "--- Ideas")           /* Named comparison fixture */

        XCTAssertTrue(named.isSectionDivider)
        XCTAssertEqual(named.word, "Ideas")
        XCTAssertEqual(named.sectionHeading, "Ideas")

        named.word = "This week"

        XCTAssertTrue(named.isSectionDivider)
        XCTAssertEqual(named.sectionHeading, "This week")

        let restored =                                                                          /* Recovered state under review */
            try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(named))

        XCTAssertEqual(restored.id, 42)
        XCTAssertTrue(restored.isSectionDivider)
        XCTAssertEqual(restored.sectionHeading, "This week")

        named.word = ""

        XCTAssertTrue(named.isSectionDivider)
        XCTAssertNil(named.sectionHeading)
        XCTAssertNil(list.makeItem(id: 43, title: "---").sectionHeading)
        XCTAssertTrue(list.makeItem(id: 44, title: "——— Later").isSectionDivider)
        XCTAssertFalse(list.makeItem(id: 45, title: "- A regular item").isSectionDivider)

        var converted = list.makeItem(id: 46, title: "Later")           /* Converted portable value */

        converted.displayFormat = .divider

        XCTAssertEqual(converted.sectionHeading, "Later")

        converted.displayFormat = .card

        XCTAssertFalse(converted.isSectionDivider)
        XCTAssertNil(converted.sectionHeading)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDisplayFormatsOverrideLegacyDividersWithoutChangingRetainedContent
    /// @brief      Verify display formats override legacy dividers without changing retained
    ///             content
    /// @details    Exercises `JSONSerialization.jsonObject`, `.manual`,
    ///             `decoded.replacingLocation`. Checks `XCTAssertEqual(legacy.displayFormat,
    ///             .divider)`; `XCTAssertNil(legacyJSON["listDisplayFormat"])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDisplayFormatsOverrideLegacyDividersWithoutChangingRetainedContent() throws
    {
        let legacy =                                                                    /* Earlier-format input */
            KanbanCard(id: 71, word: "---", listTitle: "Ideas", isDivider: true)

        XCTAssertEqual(legacy.displayFormat, .divider)

        let legacyJSON = try XCTUnwrap(                                                         /* Legacy JSON */
            JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])

        XCTAssertNil(legacyJSON["listDisplayFormat"])
        XCTAssertEqual(
            try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(legacy)).displayFormat, .divider)

        let photo    =                                                                          /* Photo selection or source */
            KanbanAttachment(fileName: "display-example.jpg", caption: "Retained caption")
        var original = legacy                                                                   /* Baseline before changes   */

        original.attachments = [photo]
        original.coverAttachmentID = photo.id
        original.descriptionOverride = "Retained writing"
        original.comments = [KanbanComment(author: "Example", body: "Retained comment")]
        original.members = [.manual("Example")]
        original.labelIDs = ["example"]
        original.isTitleChecked = true
        original.startDate = Date(timeIntervalSince1970: 1200)
        original.dueDate = Date(timeIntervalSince1970: 2400)
        original.appearance = ItemAppearance(icon: .heart, background: .rose)

        for format in ItemDisplayFormat.allCases
        {
            var changed = original      /* Value with requested edits */

            changed.displayFormat = format

            let decoded =                                                                       /* Decoded input value */
                try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(changed))

            XCTAssertEqual(decoded, changed)
            XCTAssertEqual(decoded.displayFormat, format)
            XCTAssertEqual(decoded.isSectionDivider, format == .divider)
            XCTAssertEqual(decoded.coverAttachment?.id, format == .divider ? nil : photo.id)

            var restored = decoded      /* Recovered state under review */

            restored.listDisplayFormat = original.listDisplayFormat
            restored.presentation = original.presentation

            XCTAssertEqual(restored, original, "Changing display must retain every content field")

            let relocated =                                             /* Content after changing owner */
                decoded.replacingLocation(id: 72, listTitle: "Next")

            XCTAssertEqual(relocated.displayFormat, format)
            XCTAssertEqual(relocated.attachments, original.attachments)
            XCTAssertEqual(relocated.checklists, original.checklists)
        }

        let explicitNote =                                                                      /* Explicit note */
            KanbanCard(id: 75, word: "---", listTitle: "Ideas", listDisplayFormat: .note)

        XCTAssertEqual(explicitNote.presentation, .note)
        XCTAssertFalse(explicitNote.isSectionDivider)

        let explicitCard = KanbanCard(                                                                  /* Explicit card */
            id: 76, word: "---", listTitle: "Ideas", presentation: .note, listDisplayFormat: .card)

        XCTAssertEqual(explicitCard.presentation, .card)
        XCTAssertFalse(explicitCard.isSectionDivider)

        let invalid =           /* Input expected to be rejected */
            Data(#"{"id":1,"word":"Example","listTitle":"Ideas","listDisplayFormat":"unsupported"}"#.utf8)

        XCTAssertThrowsError(try JSONDecoder().decode(KanbanCard.self, from: invalid))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testKeyboardNeighborsStayWithinActiveListAndSkipDividers
    /// @brief      Verify keyboard neighbors stay within active list and skip dividers
    /// @details    Exercises `CardKeyboardNeighbors.resolve`. Checks
    ///             `XCTAssertNil(CardKeyboardNeighbors.resolve(a, in: lists).previous)`;
    ///             `XCTAssertEqual(CardKeyboardNeighbors.resolve(a, in: lists).next, b)`
    ///
    /// @return     (Void) no return value
    ///
    func testKeyboardNeighborsStayWithinActiveListAndSkipDividers()
    {
        let a       =                                                                                   /* A Card example             */
            KanbanCard(id: 1, word: "A", listTitle: "Today", checklists: [])
        let divider =                                                                                   /* Structural section divider */
            KanbanCard(id: 2, word: "Section", listTitle: "Today", isDivider: true, checklists: [])
        let b       =                                                                                   /* B Card example             */
            KanbanCard(id: 3, word: "B", listTitle: "Today", checklists: [], presentation: .note)
        let lists   = [                                                                                 /* Ordered List records       */
            KanbanList(id: 1, title: "Today", cards: [a, divider, b]), KanbanList(id: 2, title:
                "Other", cards: [])
        ]

        XCTAssertNil(CardKeyboardNeighbors.resolve(a, in: lists).previous)
        XCTAssertEqual(CardKeyboardNeighbors.resolve(a, in: lists).next, b)
        XCTAssertEqual(CardKeyboardNeighbors.resolve(b, in: lists).previous, a)
        XCTAssertNil(CardKeyboardNeighbors.resolve(b, in: lists).next)

        var archived = lists;           /* Archived records or state */

        archived[0].isArchived = true

        XCTAssertNil(CardKeyboardNeighbors.resolve(a, in: archived).next)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardSectionLayoutPersistsWithoutRemovingHiddenContent
    /// @brief      Verify card section layout persists without removing hidden content
    /// @details    Exercises `JSONSerialization.jsonObject`, `legacy.removeValue`,
    ///             `JSONSerialization.data`. Checks `XCTAssertEqual(decoded.sectionLayout,
    ///             layout)`; `XCTAssertEqual(decoded.sectionLayout?.sections, [.activity,
    ///             .quickActions, .media, .details])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCardSectionLayoutPersistsWithoutRemovingHiddenContent() throws
    {
        var layout = CardSectionLayout()        /* Resolved layout configuration */

        layout.order = [.activity, .description, .quickActions, .media, .checklists, .details]
        layout.hidden = [.description, .checklists]

        let original = KanbanCard(                                                              /* Baseline before changes */
            id: 9, word: "Custom", listTitle: "Saturday", descriptionOverride:
                "Keep this description",
            sectionLayout: layout)
        let decoded =                                                                           /* Decoded input value     */
            try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(original))

        XCTAssertEqual(decoded.sectionLayout, layout)
        XCTAssertEqual(decoded.sectionLayout?.sections, [.activity, .quickActions, .media, .details])
        XCTAssertEqual(decoded.descriptionOverride, "Keep this description")
        XCTAssertEqual(decoded.checklists, original.checklists)

        var restored = decoded          /* Recovered state under review */

        restored.sectionLayout = nil

        XCTAssertEqual((restored.sectionLayout ?? CardSectionLayout()).sections, CardSection.allCases)
        XCTAssertEqual(restored.checklists, original.checklists)

        var legacy =    /* Earlier-format input */
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])

        legacy.removeValue(forKey: "sectionLayout")

        let oldCard =           /* Old card */
            try JSONDecoder().decode(KanbanCard.self, from: JSONSerialization.data(withJSONObject: legacy))

        XCTAssertNil(oldCard.sectionLayout)

        let repaired =                                                                  /* Repaired comparison fixture */
            CardSectionLayout(order: [.activity, .activity], hidden: [.details])

        XCTAssertEqual(repaired.sections, [.activity, .quickActions, .media, .description, .checklists])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListNoteDefaultAppliesOnlyToNewNondividerItems
    /// @brief      Verify list note default applies only to new nondivider items
    /// @details    Exercises `list.makeItem`, `card.checklists.map`, `legacyCard.checklists.map`.
    ///             Checks `XCTAssertEqual(card.presentation, .card)`; `XCTAssertEqual(card.word,
    ///             legacyCard.word)`
    ///
    /// @return     (Void) no return value
    ///
    func testListNoteDefaultAppliesOnlyToNewNondividerItems()
    {
        let existing = KanbanCard(                              /* Previously retained value     */
            id: 1, word: "Existing", listTitle: "Ideas")        /* Existing Card retained while applying List defaults */
        var list = KanbanList(                                  /* Synthetic list fixture        */
            id: 1, title: "Ideas", cards: [existing])           /* List state under verification */
        let card = list.makeItem(id: 2, title: "Action")        /* Card value under verification */

        let legacyCard = KanbanCard(id: 2, word: "Action", listTitle: "Ideas")          /* Legacy-format Card fixture */

        XCTAssertEqual(card.presentation, .card)
        XCTAssertEqual(card.word, legacyCard.word)
        XCTAssertEqual(card.descriptionOverride, legacyCard.descriptionOverride)
        XCTAssertEqual(card.checklists.map(\.title), legacyCard.checklists.map(\.title))
        XCTAssertEqual(
            card.checklists.flatMap(\.items).map(\.title), legacyCard.checklists.flatMap(\.items).map(\.title))
        XCTAssertEqual(
            card.checklists.flatMap(\.items).map(\.isCompleted),
            legacyCard.checklists.flatMap(\.items).map(\.isCompleted))

        list.newItemPresentation = .note

        let note    = list.makeItem(id: 3, title: "Thought")    /* Newly created Note value */
        let divider = list.makeItem(id: 4, title: "---")        /* Section-divider fixture  */

        XCTAssertEqual(list.cards, [existing])
        XCTAssertEqual(note.presentation, .note)
        XCTAssertEqual(note.descriptionOverride, "")
        XCTAssertTrue(note.checklists.isEmpty)
        XCTAssertEqual(divider.presentation, .card)
        XCTAssertTrue(divider.isSectionDivider)
        XCTAssertEqual(
            list.makeItem(id: 5, title: "Written", description: "Keep\nspacing").descriptionOverride,
                "Keep\nspacing"
            )

        list.newItemPresentation = .card

        XCTAssertEqual(note.presentation, .note,
            "Changing a default must not convert existing Notes"
        )
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardReorderingMovesDividersAndPreservesCompleteRecords
    /// @brief      Reorder Today and Board rows without altering their retained card content
    /// @details    Moves a section divider between cards and verifies complete records retain their
    ///             stable identities and values
    ///
    /// @return     (Void) records assertion failures for order or content changes
    ///
    func testCardReorderingMovesDividersAndPreservesCompleteRecords()
    {
        let first = KanbanCard(                                                                 /* First comparison value       */
            id: 1, word: "First", listTitle: "Synthetic", descriptionOverride: "Keep this")     /* First retained card fixture  */
        let divider = KanbanCard(                                                               /* Structural section divider   */
            id: 2, word: "", listTitle: "Synthetic", isDivider: true)           /* Movable divider fixture      */
        let last = KanbanCard(                                                                  /* Last Card example            */
            id: 3, word: "Last", listTitle: "Synthetic", isTitleChecked: true)          /* Last retained card fixture   */
        var cards = [first, divider, last]                                                      /* Ordered focused-list records */

        XCTAssertTrue(BoardCardReordering.move(divider.id, to: 2, in: &cards))
        XCTAssertEqual(cards, [first, last, divider])
        XCTAssertEqual(cards.map(\.id), [1, 3, 2])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDividerMovementPreservesRecordsWithinAndBetweenLists
    /// @brief      Verify divider movement preserves records within and between lists
    /// @details    Exercises `BoardCardMovement.move`. Checks `XCTAssertTrue(try
    ///             BoardCardMovement.move(divider.id, to: 10, in: &lists))`;
    ///             `XCTAssertEqual(lists[0].cards, [card, divider])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDividerMovementPreservesRecordsWithinAndBetweenLists() throws
    {
        let divider =                                                                           /* Structural section divider */
            KanbanCard(id: 2, word: "---", listTitle: "A", isDivider: true, checklists: [])
        let card    =                                                                           /* Synthetic card fixture     */
            KanbanCard(id: 1, word: "Synthetic", listTitle: "A", checklists: [])
        var lists   = [                                                                         /* Ordered List records       */
            KanbanList(id: 10, title: "A", cards: [divider, card]),
            KanbanList(id: 20, title: "B", cards: [])
        ]

        XCTAssertTrue(try BoardCardMovement.move(divider.id, to: 10, in: &lists))
        XCTAssertEqual(lists[0].cards, [card, divider])
        XCTAssertFalse(try BoardCardMovement.move(divider.id, to: 10, in: &lists))

        let beforeInvalidMove = lists           /* Before invalid move */

        XCTAssertThrowsError(try BoardCardMovement.move(divider.id, to: 20, before: 999, in: &lists))
        XCTAssertEqual(lists, beforeInvalidMove)
        XCTAssertTrue(try BoardCardMovement.move(divider.id, to: 20, in: &lists))

        var relocated = divider         /* Content after changing owner */

        relocated.listTitle = "B"

        XCTAssertEqual(lists[0].cards, [card])
        XCTAssertEqual(lists[1].cards, [relocated])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testArchivingAndRestoringPreservesFullCardAndDivider
    /// @brief      Retain completed-card content and attachment references through archive/restore
    /// @details    Checks idempotence, divider exclusion, Codable round trip, and restoration at
    ///             the end
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     List encoding or decoding errors
    ///
    func testArchivingAndRestoringPreservesFullCardAndDivider() throws
    {
        var completed = SampleData.lists[0].cards[0]    /* Completed checklist-item fixture */

        completed.isTitleChecked = true
        completed.attachments = [KanbanAttachment(fileName: "synthetic-archive.jpg", mediaKind: .photo)]

        let active  = KanbanCard(id: 500, word: "Active", listTitle: "Monday")                          /* Active Card before archival */
        let divider = KanbanCard(                                                                       /* Structural section divider  */
            id: 501, word: "Divider", listTitle: "Monday", isDivider: true, isTitleChecked: true)       /* Section-divider fixture       */
        var list = KanbanList(                                                                          /* Synthetic list fixture      */
            id: 1, title: "Monday", cards: [completed, divider, active])        /* List state under verification */

        list.archiveCompletedCards()

        XCTAssertEqual(list.cards, [divider, active])
        XCTAssertEqual(list.archivedCards, [completed])
        XCTAssertEqual(Set(list.allCards.compactMap
                {
                    $0.attachments?.first?.fileName
                }), ["synthetic-archive.jpg"])

        list.archiveCompletedCards()

        XCTAssertEqual(list.archivedCards, [completed])

        list = try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

        XCTAssertEqual(list.archivedCards, [completed])

        list.restoreArchivedCard(id: completed.id)

        XCTAssertEqual(list.cards, [divider, active, completed])
        XCTAssertTrue(list.archivedCards.isEmpty)

        list.restoreArchivedCard(id: completed.id)

        XCTAssertEqual(list.cards, [divider, active, completed])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardSearchIncludesEmptyListsAndCardSearchExcludesDividers
    /// @brief      Keep empty lists discoverable without treating dividers as activities
    /// @details    Checks a list-only result has no card ID and divider text produces no
    ///             all-content match
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    func testBoardSearchIncludesEmptyListsAndCardSearchExcludesDividers()
    {
        let divider = KanbanCard(                                               /* Structural section divider     */
            id: 1, word: "Divider", listTitle: "Monday", isDivider: true)       /* Section-divider fixture        */
        let lists = [                                                           /* Board lists under verification */
            KanbanList(id: 0, title: "Monday", cards: [divider]),
            KanbanList(id: 2, title: "Empty list", cards: [])
        ]
        let results = TodaySearchIndex.results(                                 /* Collected operation results */
            query: "Empty", scope: .boards, lists: lists, library: .starter)    /* Decoded API results */

        XCTAssertEqual(results.map(\.listID), [2])
        XCTAssertNil(results.first?.cardID)
        XCTAssertTrue(TodaySearchIndex.results(query: "Divider", scope: .all, lists: lists, library: .starter).isEmpty)
    }
}


/// @section Purpose
///     Verify repeated Today-tab requests move an existing native scroll view back to its beginning
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayTabRequestScrollsExistingContentToTop
    /// @brief      Exercise actual scroll movement for repeated requests with and without reduced
    ///             motion
    /// @details    Checks `scroll.contentOffset.y` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic hosting or scroll-view discovery fails
    ///
    @MainActor
    func testTodayTabRequestScrollsExistingContentToTop() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }

        ///
        /// @fcn        PlenactBoardDocumentTests.testTodayTabRequestScrollsExistingContentToTop.content(_:reduced:)
        /// @brief      Build stable scroll content while changing only its toolbar request value
        /// @details    Uses `Color.clear.frame`
        ///
        /// @param[in]  request  Request (Int)
        /// @param[in]  reduced  Reduced (Bool)
        ///
        /// @return     (AnyView) content
        ///
        func content(_ request: Int, reduced: Bool) -> AnyView
        {
            AnyView(ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 1).id(TodayScrollToTop.topID)
                    ForEach(0..<40) { Text("Row \($0)").frame(height: 70) }
                }
            }
            .modifier(TodayScrollToTop(animation: reduced ? nil : .easeInOut(duration: 0.35)))
            .environment(\.todayScrollToTopRequest, request))
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testTodayTabRequestScrollsExistingContentToTop.scrollView(_:)
        /// @brief      Find the native scrolling surface rendered by the synthetic Today content
        /// @details    Uses `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UIScrollView?) scroll view when available
        ///
        func scrollView(_ view: UIView) -> UIScrollView?
        {
            if let scroll = view as? UIScrollView { return scroll }
            return view.subviews.lazy.compactMap { scrollView($0) }.first
        }


        for reduced in [false, true]
        {
            window.rootViewController = nil
            let host = UIHostingController(rootView: content(0, reduced: reduced))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(scrollView(host.view))
            for request in 1...2
            {
                scroll.setContentOffset(CGPoint(x: 0, y: 600), animated: false)
                XCTAssertGreaterThan(scroll.contentOffset.y, 500)
                host.rootView = content(request, reduced: reduced)
                try await Task.sleep(for: .milliseconds(650))
                XCTAssertLessThanOrEqual(scroll.contentOffset.y + scroll.adjustedContentInset.top, 2)
            }
        }
    }
}


/// @section Purpose
///     Restrict Focus celebrations to actual final check-offs, once per local day
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusCelebrationRequiresFinalAcceptedCompletion
    /// @brief      Ignore partial, failed, empty, historical, and repeated completion attempts
    /// @details    Checks `TodayFocusCelebration.claim` and `defaults.string` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference suite or local-day fixture creation fails
    ///
    func testFocusCelebrationRequiresFinalAcceptedCompletion() throws
    {
        let suite = "Plenact.Focus.Celebration." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let today = try XCTUnwrap(PlanningDate.date("2026-12-04", calendar: calendar))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: today))
        let first = KanbanCard(id: 1, word: "Begin", listTitle: "Friday")
        let last = KanbanCard(id: 2, word: "Finish", listTitle: "Friday")
        var doneFirst = first
        doneFirst.isTitleChecked = true
        var doneLast = last
        doneLast.isTitleChecked = true
        let divider = KanbanCard(id: 3, word: "Section", listTitle: "Friday", isDivider: true)
        XCTAssertFalse(TodayFocusCelebration.claim(before: [first, last],
            after: [doneFirst, last], changedID: 1, date: today, now: today,
            calendar: calendar, defaults: defaults))
        XCTAssertFalse(TodayFocusCelebration.claim(before: [doneFirst, last],
            after: [doneFirst, last], changedID: 2, date: today, now: today,
            calendar: calendar, defaults: defaults))
        XCTAssertFalse(TodayFocusCelebration.claim(before: [], after: [], changedID: 2,
            date: today, now: today, calendar: calendar, defaults: defaults))
        XCTAssertFalse(TodayFocusCelebration.claim(before: [last], after: [doneLast], changedID: 2,
            date: today, now: tomorrow, calendar: calendar, defaults: defaults))
        XCTAssertFalse(TodayFocusCelebration.claim(before: [doneFirst, doneLast],
            after: [doneFirst, doneLast], changedID: 2, date: today, now: today,
            calendar: calendar, defaults: defaults))
        XCTAssertNil(defaults.string(forKey: TodayFocusCelebration.key))
        XCTAssertTrue(TodayFocusCelebration.claim(before: [doneFirst, last, divider],
            after: [doneFirst, doneLast, divider], changedID: 2, date: today, now: today,
            calendar: calendar, defaults: defaults))
        XCTAssertFalse(TodayFocusCelebration.claim(before: [doneFirst, last],
            after: [doneFirst, doneLast], changedID: 2, date: today, now: today,
            calendar: calendar, defaults: defaults))
        XCTAssertTrue(TodayFocusCelebration.claim(before: [last], after: [doneLast], changedID: 2,
            date: tomorrow, now: tomorrow, calendar: calendar, defaults: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusCelebrationPresentationRenders
    /// @brief      Capture the encouragement card without creating or completing any user content
    /// @details    Exercises `UIWindow`, `CGRect` and `UIHostingController` in the test fixture
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic hosting scene setup fails
    ///
    @MainActor
    func testFocusCelebrationPresentationRenders() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        let host = UIHostingController(rootView: Color(.systemGroupedBackground)
            .overlay { TodayFocusCelebrationView() })
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Today Focus - Completion celebration"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}


/// @section Purpose
///     Keep emoji icons compatible with existing saved appearance and image rendering
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testMyIconsRetainsExistingImportsAndExcludesBundledIcons
    /// @brief      Verify my icons retains existing imports and excludes bundled icons
    /// @details    Checks `CustomItemIconLibrary.imported`, `existing.id` and
    ///             `CustomItemIconLibrary.importImage` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testMyIconsRetainsExistingImportsAndExcludesBundledIcons() throws
    {
        let suite = "MyIcons." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(try CustomItemIconLibrary.imported(from: defaults).isEmpty)
        let data = try CustomItemIconLibrary.renderEmoji("🫖")
        let existing = CustomItemIcon(id: UUID(), title: "Custom icon", imageData: data)
        defaults.set(try JSONEncoder().encode([existing]), forKey: CustomItemIconLibrary.key)
        let file = try CustomItemIconLibrary.importImage(data, title: "Teapot", defaults: defaults)
        let photo = try CustomItemIconLibrary.importImage(data, title: "Custom icon", defaults: defaults)
        XCTAssertEqual(try CustomItemIconLibrary.imported(from: defaults), [existing, file, photo])
        XCTAssertNotEqual(existing.id, photo.id)
        let damaged = Data([0xff])
        defaults.set(damaged, forKey: CustomItemIconLibrary.key)
        XCTAssertThrowsError(try CustomItemIconLibrary.importImage(data, title: "Test", defaults: defaults))
        XCTAssertEqual(defaults.data(forKey: CustomItemIconLibrary.key), damaged)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEmojiIconsRenderAndRoundTripAppearance
    /// @brief      Preserve single and joined emoji in bounded transparent PNG icons without new
    ///             schemas
    /// @details    Checks `image.size`, `data.count` and `cg.alphaInfo` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Emoji rendering or appearance encoding fails
    ///
    @MainActor
    func testEmojiIconsRenderAndRoundTripAppearance() throws
    {
        for emoji in ["☀️", "🏃🏽‍♀️", "👨‍👩‍👧‍👦", "🇳🇬", "1️⃣"]
        {
            let data = try CustomItemIconLibrary.renderEmoji(emoji)
            let image = try XCTUnwrap(UIImage(data: data))
            XCTAssertEqual(image.size, CGSize(width: 128, height: 128))
            XCTAssertGreaterThan(data.count, 100)
            let cg = try XCTUnwrap(image.cgImage)
            XCTAssertNotEqual(cg.alphaInfo, .none)
            var appearance = ItemAppearance()
            appearance.customIcon = CustomItemIcon(id: UUID(), title: emoji, imageData: data)
            let restored = try JSONDecoder().decode(ItemAppearance.self,
                from: JSONEncoder().encode(appearance))
            XCTAssertEqual(restored.customIcon, appearance.customIcon)
        }
        for invalid in ["", "Wake", "AB", "🙂🙂", "1"]
        {
            XCTAssertThrowsError(try CustomItemIconLibrary.renderEmoji(invalid))
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEmojiIconSelectorRendersWithoutSelecting
    /// @brief      Capture the emoji chooser while ensuring viewing it does not commit an icon
    /// @details    Exercises `UIWindow`, `CGRect` and `UIHostingController` in the test fixture
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic hosting scene setup fails
    ///
    @MainActor
    func testEmojiIconSelectorRendersWithoutSelecting() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        let host = UIHostingController(rootView: EmojiIconPicker { _ in
            XCTFail("Viewing the chooser must not select an icon")
        })
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Appearance - Emoji icon chooser"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDeferredFocusCelebrationWaitsForFeedbackDismissal
    /// @brief      Praise waits for the notice and editor without consuming the daily claim
    ///             prematurely
    /// @details    Checks `pending.claim` and `defaults.string` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDeferredFocusCelebrationWaitsForFeedbackDismissal() throws
    {
        let domain = "Plenact.DeferredCelebration." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let date = Date.now
        let before = KanbanCard(id: 991, word: "Synthetic", listTitle: "Today", checklists: [])
        var after = before
        after.isTitleChecked = true
        let pending = DeferredFocusCelebration(listID: 9, before: [before], changedID: before.id,
                                              date: date)
        XCTAssertFalse(pending.claim(after: [after], currentListID: 9, noticeIsVisible: true,
                                     editorIsPresented: false, now: date, defaults: defaults))
        XCTAssertFalse(pending.claim(after: [after], currentListID: 9, noticeIsVisible: false,
                                     editorIsPresented: true, now: date, defaults: defaults))
        XCTAssertNil(defaults.string(forKey: TodayFocusCelebration.key))
        XCTAssertTrue(pending.claim(after: [after], currentListID: 9, noticeIsVisible: false,
                                    editorIsPresented: false, now: date, defaults: defaults))
        XCTAssertFalse(pending.claim(after: [after], currentListID: 9, noticeIsVisible: false,
                                     editorIsPresented: false, now: date, defaults: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDeferredFocusCelebrationRevalidatesLiveCompletion
    /// @brief      Undo, changing Lists, added unfinished work, and day rollover prevent stale
    ///             praise
    /// @details    Checks `pending.claim` and `defaults.string` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDeferredFocusCelebrationRevalidatesLiveCompletion() throws
    {
        let domain = "Plenact.DeferredCelebration." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let date = Date.now
        let before = KanbanCard(id: 992, word: "Synthetic", listTitle: "Today", checklists: [])
        var after = before
        after.isTitleChecked = true
        let pending = DeferredFocusCelebration(listID: 9, before: [before], changedID: before.id,
                                              date: date)
        XCTAssertFalse(pending.claim(after: [before], currentListID: 9, noticeIsVisible: false,
                                     editorIsPresented: false, now: date, defaults: defaults))
        XCTAssertFalse(pending.claim(after: [after], currentListID: 10, noticeIsVisible: false,
                                     editorIsPresented: false, now: date, defaults: defaults))
        let extra = KanbanCard(id: 993, word: "Another", listTitle: "Today", checklists: [])
        XCTAssertFalse(pending.claim(after: [after, extra], currentListID: 9, noticeIsVisible: false,
                                     editorIsPresented: false, now: date, defaults: defaults))
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: date))
        XCTAssertFalse(pending.claim(after: [after], currentListID: 9, noticeIsVisible: false,
                                     editorIsPresented: false, now: tomorrow, defaults: defaults))
        XCTAssertNil(defaults.string(forKey: TodayFocusCelebration.key))
        XCTAssertTrue(pending.claim(after: [after], currentListID: 9, noticeIsVisible: false,
                                    editorIsPresented: false, now: date, defaults: defaults))
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPerspectiveEntranceRespectsVisitCooldownAndReduceMotion
    /// @brief      Verify first entry, the five-minute boundary, repeat visits, and Reduce Motion
    /// @details    Checks `TodayPerspectiveEntrance.shouldAnimate` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testPerspectiveEntranceRespectsVisitCooldownAndReduceMotion()
    {
        XCTAssertTrue(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 0, now: 1000, reduceMotion: false))
        XCTAssertFalse(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 1000, now: 1299, reduceMotion: false))
        XCTAssertTrue(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 1000, now: 1300, reduceMotion: false))
        // A return at 1299 restarts the cooldown rather than retaining the first visit's time
        XCTAssertFalse(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 1299, now: 1301, reduceMotion: false))
        XCTAssertFalse(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 0, now: 1000, reduceMotion: true))
        XCTAssertFalse(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 1000, now: 1600, reduceMotion: true))
        XCTAssertFalse(TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: 1000, now: 900, reduceMotion: false))
    }
}


///
/// Perspective retreat probe model
///
/// @section    Purpose
///     Observe real viewport geometry and retreat state with a short, inset lower section
///
private final class PerspectiveRetreatProbeModel: ObservableObject
{
    @Published var isLower = false
    @Published var isHidden = false
}


///
/// Perspective retreat probe
///
/// @section    Purpose
///     Reproduce a lower section whose scroll destination is clamped before its heading reaches top
///
private struct PerspectiveRetreatProbe: View
{
    @ObservedObject var model: PerspectiveRetreatProbeModel

    ///
    /// @fcn        PerspectiveRetreatProbe.body
    /// @brief      Build the perspective retreat probe interface
    /// @details    Includes “A little perspective” in the rendered content
    ///
    /// @return     (some View) perspective retreat probe content
    ///
    var body: some View
    {
        ScrollView
        {
            VStack(spacing: 0)
            {
                Color.clear.frame(height: 700)
                Text("A little perspective")
                .frame(maxWidth: .infinity, minHeight: 500, alignment: .top)
                .modifier(TodayPerspectiveFocusTracking(isInFocus: $model.isLower))
            }
        }
        .safeAreaInset(edge: .top) { Color.clear.frame(height: 100) }
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 80) }
        .modifier(TodayBrowseRetreatTracking(
            isLowerSection: model.isLower, isHidden: $model.isHidden))
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBrowseRetreatUsesVisibleSectionWithScrollInsets
    /// @brief      Verify a clamped lower destination hides browsing and returning to top restores
    ///             it
    /// @details    Checks that `model.isHidden` is false and `model.isLower` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testBrowseRetreatUsesVisibleSectionWithScrollInsets() async throws
    {
        guard #available(iOS 18.0, *) else { return }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let model = PerspectiveRetreatProbeModel()
        let host = UIHostingController(rootView: PerspectiveRetreatProbe(model: model))
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(300))

        ///
        /// @fcn        PlenactBoardDocumentTests.testBrowseRetreatUsesVisibleSectionWithScrollInsets.scrollView(in:)
        /// @brief      Find the hosted native scroll view for exercising real content geometry
        /// @details    Uses `view.subviews.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UIScrollView?) scroll view when available
        ///
        func scrollView(in view: UIView) -> UIScrollView?
        {
            (view as? UIScrollView) ?? view.subviews.compactMap { scrollView(in: $0) }.first
        }


        let scroll = try XCTUnwrap(scrollView(in: host.view))
        XCTAssertFalse(model.isHidden)
        let bottom = scroll.contentSize.height - scroll.bounds.height
            + scroll.adjustedContentInset.bottom
        scroll.setContentOffset(CGPoint(x: 0, y: bottom), animated: true)
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(model.isLower, "The clamped lower section must be recognized onscreen")
        XCTAssertTrue(model.isHidden, "Browsing retreats after scrolling settles")
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: true)
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(model.isLower)
        XCTAssertFalse(model.isHidden, "Returning to planning restores the action")
    }
}


///
/// Today spaces probe model
///
/// @section    Purpose
///     Drive a hosted three-space session without remounting the shared planning editor
///
private final class TodaySpacesProbeModel: ObservableObject
{
    @Published var selection: TodaySpace = .today
}


///
/// Today spaces probe
///
/// @section    Purpose
///     Render the production workspace using isolated planning storage
///
private struct TodaySpacesProbe: View
{
    @ObservedObject var model: TodaySpacesProbeModel
    let defaults: UserDefaults

    ///
    /// @fcn        TodaySpacesProbe.body
    /// @brief      Build the today spaces probe interface
    /// @details    Includes “Existing Today content” in the rendered content
    ///
    /// @return     (some View) today spaces probe content
    ///
    var body: some View
    {
        TodayPlanView(
            defaults: defaults, workspaceSelection: $model.selection,
            centerContent: AnyView(Text("Existing Today content")))
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayIdleReturnOnlyForUntouchedVisits
    /// @brief      Verify today idle return only for untouched visits
    /// @details    Checks that `idle.visit` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testTodayIdleReturnOnlyForUntouchedVisits()
    {
        XCTAssertEqual(TodayReturnDelay.initial.rawValue, 6)
        XCTAssertEqual(TodayReturnDelay.allCases.map(\.rawValue), [0, 4, 6, 8, 10])
        for panel in [TodaySpace.pre, .post] {
            var idle = TodayIdleReturn()
            idle.enter(from: .today, to: panel, allowed: false)
            XCTAssertNil(idle.visit)
            idle.enter(from: panel == .pre ? .post : .pre, to: panel, allowed: true)
            XCTAssertNil(idle.visit)
            idle.enter(from: .today, to: panel, allowed: true)
            guard let first = idle.visit else { return XCTFail("Missing visit") }
            idle.cancel()
            idle.brighten(first)
            XCTAssertFalse(idle.glowing)
            idle.enter(from: .today, to: panel, allowed: true)
            guard let second = idle.visit else { return XCTFail("Missing new visit") }
            idle.brighten(second)
            XCTAssertTrue(idle.glowing)
            XCTAssertFalse(idle.finish(first, from: panel))
            idle.cancel()
            XCTAssertFalse(idle.glowing)
            XCTAssertFalse(idle.finish(second, from: panel))
            idle.enter(from: .today, to: panel, allowed: true)
            guard let third = idle.visit else { return XCTFail("Missing return") }
            idle.brighten(third)
            XCTAssertTrue(idle.finish(third, from: panel))
            idle.enter(from: panel, to: .today, allowed: true)
            idle.enter(from: .today, to: panel, allowed: true)
            XCTAssertNil(idle.visit)
            idle.enter(from: .today, to: panel, allowed: true)
            XCTAssertNotNil(idle.visit)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayIdleReturnSlidesHomeAndRespectsReopening
    /// @brief      Verify today idle return slides home and respects reopening
    /// @details    Checks `model.selection` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testTodayIdleReturnSlidesHomeAndRespectsReopening() async throws
    {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled || UIAccessibility.isVoiceOverRunning,
                      "Automatic return is disabled with these accessibility settings.")
        let domain = "Plenact.Tests.IdleReturn.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let model = TodaySpacesProbeModel()
        let host = UIHostingController(rootView: TodaySpacesProbe(model: model, defaults: defaults)
            .defaultAppStorage(defaults)
            .environment(\.scenePhase, .active))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        try await Task.sleep(for: .milliseconds(400))
        model.selection = .post
        try await Task.sleep(for: .seconds(4))
        XCTAssertEqual(model.selection, .post)
        try await Task.sleep(for: .seconds(4))
        XCTAssertEqual(model.selection, .today)
        model.selection = .post
        try await Task.sleep(for: .seconds(7))
        XCTAssertEqual(model.selection, .post)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodaySpacesRestrictHorizontalNavigationToDeliberateEdgeSwipes
    /// @brief      Route by starting side for both inward and outward swipes, preserving other
    ///             gestures
    /// @details    Checks `target` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testTodaySpacesRestrictHorizontalNavigationToDeliberateEdgeSwipes()
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testTodaySpacesRestrictHorizontalNavigationToDeliberateEdgeSwipes.target(_:_:_:_:keyboard:)
        /// @brief      Resolve target
        /// @details    Uses `TodaySpace.destination`
        ///
        /// @param[in]  page      Page (TodaySpace)
        /// @param[in]  start     Start (CGFloat)
        /// @param[in]  dx        Dx (CGFloat)
        /// @param[in]  dy        Dy (CGFloat)
        /// @param[in]  keyboard  Keyboard (Bool)
        ///
        /// @return     (TodaySpace?) target when available
        ///
        func target(_ page: TodaySpace, _ start: CGFloat, _ dx: CGFloat,
                    _ dy: CGFloat = 0, keyboard: Bool = false) -> TodaySpace?
        {
            TodaySpace.destination(from: page, startX: start, width: 393,
                translation: CGSize(width: dx, height: dy), keyboardVisible: keyboard)
        }


        XCTAssertEqual(target(.today, 100, -100), .pre)
        XCTAssertEqual(target(.today, 293, 100), .post)
        XCTAssertEqual(target(.today, 160, -50), .pre)
        XCTAssertEqual(target(.today, 233, 50), .post)
        XCTAssertEqual(target(.today, 100, 100), .pre)
        XCTAssertEqual(target(.today, 293, -100), .post)
        XCTAssertEqual(target(.today, 1.333, 100, -5), .pre,
                       "The user's inward swipe from the left edge must open Pre")
        XCTAssertEqual(target(.today, 392, -100), .post,
                       "An inward swipe from the right edge must open Post")
        XCTAssertEqual(target(.pre, 385, -100), .today)
        XCTAssertEqual(target(.post, 8, 100), .today)
        XCTAssertNil(target(.pre, 8, 100))
        XCTAssertNil(target(.post, 385, -100))
        XCTAssertNil(target(.today, 180, -150), "A Card swipe must not turn the page")
        XCTAssertNil(target(.today, 100, -30))
        XCTAssertNil(target(.today, 100, -80, 100))
        XCTAssertNil(target(.today, 100, -100, keyboard: true))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodaySpacesScrollLastRowAboveToolbar
    /// @brief      Both sides of Today must scroll the final status row above the overlaid
    ///             workspace toolbar
    /// @details    Checks `bottom` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testTodaySpacesScrollLastRowAboveToolbar() async throws
    {
        let domain = "Plenact.Tests.TodayBottom.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        _ = try DailyPlanStore.save(DailyPlan(date: .now), replacing: nil, to: defaults)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let model = TodaySpacesProbeModel()
        let toolbar = BottomToolbarLayout.phoneRegular.reservedHeight(bottomInset: 34)
        let host = UIHostingController(rootView: TodaySpacesProbe(model: model, defaults: defaults)
            .environment(\.workspaceBottomBarHeight, toolbar)
            .environment(\.dynamicTypeSize, .accessibility1)
            .frame(width: 360, height: 560)
            .overlay(alignment: .bottom) { Color.gray.frame(height: toolbar) })
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }

        ///
        /// @fcn        PlenactBoardDocumentTests.testTodaySpacesScrollLastRowAboveToolbar.visibleForm(_:)
        /// @brief      Resolve visible form
        /// @details    Uses `form.convert` and `view.subviews`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UICollectionView?) visible form when available
        ///
        func visibleForm(_ view: UIView) -> UICollectionView? {
            if let form = view as? UICollectionView, form.numberOfSections > 1,
               form.convert(form.bounds, to: window).contains(CGPoint(x: window.bounds.midX, y: window.bounds.midY)) { return form }
            for child in view.subviews {
                if let form = visibleForm(child) { return form }
            }
            return nil
        }


        for page in [TodaySpace.pre, .post] {
            model.selection = page
            try await Task.sleep(for: .milliseconds(600))
            let form = try XCTUnwrap(visibleForm(host.view))
            let section = form.numberOfSections - 1
            let last = IndexPath(item: form.numberOfItems(inSection: section) - 1, section: section)
            for _ in 0..<2 {
                let end = form.contentSize.height + form.adjustedContentInset.bottom - form.bounds.height
                form.setContentOffset(CGPoint(x: 0, y: end), animated: false)
                try await Task.sleep(for: .milliseconds(150))
            }
            let cell = try XCTUnwrap(form.cellForItem(at: last))
            let bottom = cell.convert(cell.bounds, to: window).maxY
            let toolbarTop = form.convert(form.bounds, to: window).maxY - toolbar
            XCTAssertLessThanOrEqual(bottom + 10, toolbarTop, "\(page) status row is behind the toolbar")
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image
            { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }
            let shot = XCTAttachment(image: image)
            shot.name = "\(page) bottom"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodaySpacesRenderWithoutChangingSavedPlan
    /// @brief      Page browsing retains the saved plan without automatically writing or
    ///             duplicating it
    /// @details    Checks `defaults.data` and `DailyPlanStore.load` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testTodaySpacesRenderWithoutChangingSavedPlan() async throws
    {
        let domain = "Plenact.Tests.TodaySpaces.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        var plan = DailyPlan(date: .now)
        plan.intention = "Make room for one useful step"
        plan.constraints = "Leave a little breathing room"
        plan.concerns = "Keep the plan flexible"
        let saved = try DailyPlanStore.save(plan, replacing: nil, to: defaults)
        let before = defaults.data(forKey: DailyPlanStore.key)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let model = TodaySpacesProbeModel()
        let host = UIHostingController(rootView: TodaySpacesProbe(model: model, defaults: defaults)
            .environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large))
        window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        let cases: [(TodaySpace, ColorScheme, DynamicTypeSize)] = [
            (.today, .light, .large), (.pre, .light, .large), (.post, .light, .large),
            (.pre, .light, .large), (.today, .light, .large),
            (.pre, .dark, .accessibility2), (.post, .dark, .accessibility2)
        ]
        for (page, scheme, textSize) in cases
        {
            host.rootView = TodaySpacesProbe(model: model, defaults: defaults)
                .environment(\.colorScheme, scheme).environment(\.dynamicTypeSize, textSize)
            model.selection = page
            try await Task.sleep(for: .milliseconds(450))
            XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), before)
            XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans[plan.id], saved)
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image
            { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Today space \(page.rawValue) \(scheme) \(textSize)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTodaySunOwnsDragStartsWithoutBlockingNearbySwipes
    /// @brief      Verify today sun owns drag starts without blocking nearby swipes
    /// @details    Checks `coordinator.acceptsStart` and `selection` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testTodaySunOwnsDragStartsWithoutBlockingNearbySwipes() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let previous = scene.windows.first(where: \.isKeyWindow)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var selection: TodaySpace = .today
        let binding = Binding(get: { selection }, set: { selection = $0 })
        let sky = PerspectiveSky(size: CGSize(width: 320, height: 120))

        ///
        /// @fcn        PlenactBoardDocumentTests.testTodaySunOwnsDragStartsWithoutBlockingNearbySwipes.probe(_:)
        /// @brief      Resolve probe
        /// @details    Sets `artwork` before returning
        ///
        /// @param[in]  x  X (CGFloat)
        ///
        /// @return     (AnyView) probe
        ///
        func probe(_ x: CGFloat) -> AnyView
        {
            let artwork = PerspectiveSunArtwork(sky: sky, center: CGPoint(x: x, y: 32),
                lift: 0, changed: { _, _ in }, released: { _ in })
            return AnyView(TodaySpacesView(selection: binding, pre: AnyView(Color.white),
                center: AnyView(artwork), post: AnyView(Color.white)))
        }


        let host = UIHostingController(rootView: probe(60))
        window.rootViewController = host
        window.makeKeyAndVisible()
        for x: CGFloat in [60, 260] {
            host.rootView = probe(x)
            try await Task.sleep(for: .milliseconds(250))
            let coordinator = try XCTUnwrap(window.gestureRecognizers?.compactMap {
                $0.delegate as? TodaySpaceSwipeBridge.Coordinator
            }.first)
            let marker = try XCTUnwrap(coordinator.marker)
            let point = CGPoint(x: marker.bounds.midX + x - 160, y: marker.bounds.midY - 28)
            XCTAssertFalse(coordinator.acceptsStart(at: point))
            XCTAssertFalse(coordinator.acceptsStart(at: CGPoint(x: point.x + sky.targetDiameter / 2 - 2, y: point.y)))
            let nearby = CGPoint(x: point.x, y: point.y + sky.targetDiameter / 2 + 4)
            XCTAssertTrue(coordinator.acceptsStart(at: nearby))
            coordinator.complete(at: CGPoint(x: nearby.x + 65, y: nearby.y))
            XCTAssertEqual(selection, x < 160 ? .pre : .post)
            selection = .today
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayNativeSwipeAttachesOnceAndDetachesWithWorkspace
    /// @brief      Verify actual native registration, state refresh, and cleanup in a hosted window
    /// @details    Checks `observers`, `marker.bounds.width` and
    ///             `coordinator.gestureRecognizerShouldBegin` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testTodayNativeSwipeAttachesOnceAndDetachesWithWorkspace() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        var selection: TodaySpace = .today
        let binding = Binding(get: { selection }, set: { selection = $0 })

        ///
        /// @fcn        PlenactBoardDocumentTests.testTodayNativeSwipeAttachesOnceAndDetachesWithWorkspace.probe(active:keyboard:)
        /// @brief      Exercise production mounting with live activity and keyboard inputs
        /// @details    Returns `AnyView(TodaySpaceSwipeBridge( selection: binding, isActive:
        ///             active, keyboardVisible: keyboard))`
        ///
        /// @param[in]  active    Active (Bool)
        /// @param[in]  keyboard  Keyboard (Bool)
        ///
        /// @return     (AnyView) probe
        ///
        func probe(active: Bool, keyboard: Bool) -> AnyView
        {
            AnyView(TodaySpaceSwipeBridge(
                selection: binding, isActive: active, keyboardVisible: keyboard))
        }


        let host = UIHostingController(rootView: probe(active: true, keyboard: false))
        window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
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
        /// @fcn        PlenactBoardDocumentTests.testTodayNativeSwipeAttachesOnceAndDetachesWithWorkspace.observers
        /// @brief      Find only this feature's native observers, leaving system recognizers alone
        /// @details    Requires `$0.delegate is TodaySpaceSwipeBridge.Coordinator` before
        ///             continuing
        ///
        /// @return     ([UIPanGestureRecognizer]) observers
        ///
        func observers() -> [UIPanGestureRecognizer]
        {
            (window.gestureRecognizers ?? []).compactMap
            {
                guard $0.delegate is TodaySpaceSwipeBridge.Coordinator else { return nil }
                return $0 as? UIPanGestureRecognizer
            }
        }


        XCTAssertEqual(observers().count, 1)
        let pan = try XCTUnwrap(observers().first)
        let coordinator = try XCTUnwrap(pan.delegate as? TodaySpaceSwipeBridge.Coordinator)
        let marker = try XCTUnwrap(coordinator.marker)
        XCTAssertGreaterThan(marker.bounds.width, 0)
        let input = TodayNativeSwipeTestPan()
        input.point = CGPoint(x: -50, y: 0)
        XCTAssertTrue(coordinator.gestureRecognizerShouldBegin(input))
        coordinator.complete(at: input.point)
        XCTAssertEqual(selection, .pre, "A reset pan translation must not erase the measured touch displacement")
        selection = .today
        XCTAssertTrue(coordinator.gestureRecognizerShouldBegin(input))
        input.point = .zero
        coordinator.complete(at: input.point)
        XCTAssertEqual(selection, .today, "Returning to the origin must cancel navigation")
        input.point = CGPoint(x: -10, y: 60)
        XCTAssertFalse(coordinator.gestureRecognizerShouldBegin(input))
        host.rootView = probe(active: true, keyboard: true)
        try await Task.sleep(for: .milliseconds(100))
        input.point = CGPoint(x: -50, y: 0)
        XCTAssertFalse(coordinator.gestureRecognizerShouldBegin(input))
        XCTAssertEqual(observers().count, 1, "Updating must not add duplicate window observers")
        host.rootView = probe(active: false, keyboard: false)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(coordinator.gestureRecognizerShouldBegin(input))
        host.rootView = AnyView(Text("Workspace removed"))
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(observers().isEmpty, "Leaving the workspace must remove native observation")
    }
}


///
/// Today native swipe test pan
///
/// @section    Purpose
///     Supply measured pan deltas to the native delegate without inventing UIKit touch events
///
private final class TodayNativeSwipeTestPan: UIPanGestureRecognizer
{
    var point: CGPoint = .zero

    ///
    /// @fcn        TodayNativeSwipeTestPan.translation(in:)
    /// @brief      Reproduce a recognizer whose translation has reset despite a valid touch
    ///             location
    /// @details    Returns `.zero`
    ///
    /// @param[in]  view  View (UIView?)
    ///
    /// @return     (CGPoint) translation
    ///
    override func translation(in view: UIView?) -> CGPoint { .zero }


    ///
    /// @fcn        TodayNativeSwipeTestPan.location(in:)
    /// @brief      Retain the touch location independently of the reset translation
    /// @details    Returns `point`
    ///
    /// @param[in]  view  View (UIView?)
    ///
    /// @return     (CGPoint) location
    ///
    override func location(in view: UIView?) -> CGPoint { point }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testAddedCardContentRequestsOnlyRelevantSections
    /// @brief      Verify added card content requests only relevant sections
    /// @details    Checks `CardContentExpansionPolicy.sections` and `after.sectionLayout` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testAddedCardContentRequestsOnlyRelevantSections()
    {
        var before = KanbanCard(id: 12, word: "Plan", listTitle: "Monday", checklists: [], descriptionOverride: "")
        before.sectionLayout = CardSectionLayout()
        before.sectionLayout?.hidden = [.details]
        var after = before
        after.checklists = [KanbanChecklist(title: "Steps", items: ["Begin"])]
        after.location = "Home"
        after.comments = [KanbanComment(author: "Me", body: "Ready")]
        XCTAssertEqual(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true),
                       [.checklists, .details, .activity])
        XCTAssertEqual(after.sectionLayout, before.sectionLayout)
        XCTAssertTrue(CardContentExpansionPolicy.sections(before: before, after: after, enabled: false).isEmpty)
        XCTAssertTrue(CardContentExpansionPolicy.sections(before: after, after: before, enabled: true).isEmpty)

        before = after
        let checklist = before.checklists[0]
        after.checklists = [KanbanChecklist(id: checklist.id, title: checklist.title,
                                          items: checklist.items + ["Continue"])]
        XCTAssertEqual(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true), [.checklists])
        before = after
        after.isTitleChecked = true
        XCTAssertEqual(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true), [.activity])
        before = after
        after.isTitleChecked = false
        XCTAssertTrue(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true).isEmpty)
        before = after
        after.word = "Renamed"
        after.checklists.reverse()
        XCTAssertTrue(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true).isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionExpansionPreferenceDefaultsOnAndValidatesBackupType
    /// @brief      Verify section expansion preference defaults on and validates backup type
    /// @details    Checks `CardContentExpansionPolicy.isEnabled`, `LegacyStoreValidation.includes`
    ///             and `LegacyStoreValidation.check` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testSectionExpansionPreferenceDefaultsOnAndValidatesBackupType()
    {
        let name = "Plenact.SectionExpansion.Tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertTrue(CardContentExpansionPolicy.isEnabled(in: defaults))
        defaults.set(false, forKey: CardContentExpansionPolicy.key)
        XCTAssertFalse(CardContentExpansionPolicy.isEnabled(in: defaults))
        XCTAssertTrue(LegacyStoreValidation.includes(CardContentExpansionPolicy.key))
        XCTAssertNil(LegacyStoreValidation.check(key: CardContentExpansionPolicy.key, value: NSNumber(value: false)))
        XCTAssertEqual(LegacyStoreValidation.check(key: CardContentExpansionPolicy.key, value: "false"), "wrong_storage_type")
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionExpansionRecognizesNoteMediaAndDescriptionWithoutOpeningForLogs
    /// @brief      Verify section expansion recognizes note media and description without opening
    ///             for logs
    /// @details    Checks `CardContentExpansionPolicy.sections` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testSectionExpansionRecognizesNoteMediaAndDescriptionWithoutOpeningForLogs()
    {
        var before = KanbanCard(id: 15, word: "Thought", listTitle: "Monday", checklists: [], descriptionOverride: "")
        before.presentation = .note
        let photo = KanbanAttachment(fileName: "synthetic.png", mediaKind: .photo)
        before.attachments = [photo]
        var after = before
        after.coverAttachmentID = photo.id
        after.descriptionOverride = "A useful thought"
        after.startDate = .now
        after = after.recordingEdits(from: before)
        XCTAssertEqual(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true),
                       [.media, .description, .details])
        before = after
        after.word = "A better title"
        after = after.recordingEdits(from: before)
        XCTAssertTrue(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true).isEmpty)
        var legacy = before
        legacy.descriptionOverride = nil
        var renamed = legacy
        renamed.word = "Another title"
        XCTAssertTrue(CardContentExpansionPolicy.sections(before: legacy, after: renamed, enabled: true).isEmpty)
        after.attachments?.append(KanbanAttachment(fileName: "another.png", mediaKind: .photo))
        XCTAssertEqual(CardContentExpansionPolicy.sections(before: before, after: after, enabled: true), [.media])
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPerspectiveArtworkRemainsVisibleWithoutScrollViewportGeometry
    /// @brief      Verify perspective artwork remains visible without scroll viewport geometry
    /// @details    Checks `colored` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testPerspectiveArtworkRemainsVisibleWithoutScrollViewportGeometry() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let root = VStack(spacing: 0)
        {
            TodayPerspectiveSection(completed: [], tomorrowList: nil, onReview: { _ in },
                onSettings: {}, onReflect: {}, onPrepare: {})
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: 393, height: 1400, alignment: .top)
        .background(Color.white)
        .preferredColorScheme(.light)
        let host = UIHostingController(rootView: root)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 1400)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image
        { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }
        let cgImage = try XCTUnwrap(image.cgImage)
        let width = 393, height = 1400
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colored = pixels.withUnsafeMutableBytes
        { bytes -> Int in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return 0 }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            let data = bytes.bindMemory(to: UInt8.self)
            var count = 0
            // The landscape sits immediately beneath the two-line heading, before reflection controls.
            for y in 100..<180
            {
                for x in 30..<360
                {
                    let i = (y * width + x) * 4
                    if Int(data[i + 1]) > Int(data[i]) + 3 && Int(data[i + 2]) <= Int(data[i + 1]) + 3
                    { count += 1 }
                }
            }
            return count
        }
        XCTAssertGreaterThan(colored, 100, "Missing viewport geometry must never hide the teal hills")
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testUntitledSectionBoundariesProgressMovementAndReveal
    /// @brief      Verify untitled section boundaries progress movement and reveal
    /// @details    Checks that `header.isSectionHeader` is false and `header.visibleSectionHeading`
    ///             is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUntitledSectionBoundariesProgressMovementAndReveal() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testUntitledSectionBoundariesProgressMovementAndReveal.item(_:_:)
        /// @brief      Resolve item
        /// @details    Uses `KanbanCard`
        ///
        /// @param[in]  id    Identifier of the target
        /// @param[in]  word  Word (String)
        ///
        /// @return     (KanbanCard) item
        ///
        func item(_ id: Int, _ word: String) -> KanbanCard {
            KanbanCard(id: id, word: word, listTitle: "Monday", checklists: [])
        }


        var header = item(1, "---")
        XCTAssertFalse(header.isSectionHeader)
        header.appearance = ItemAppearance(sectionHeader: true, sectionCollapsed: true)
        var done = item(2, "Walk")
        done.isTitleChecked = true
        var note = item(4, "Reflection")
        note.presentation = .note
        var next = item(6, "--- Evening")
        next.appearance = ItemAppearance(showsSectionTitle: false)
        let cards = [header, done, item(3, "---"), note, item(5, "Work"), next, item(7, "Sleep")]
        XCTAssertNil(header.visibleSectionHeading)
        XCTAssertTrue(next.isSectionHeader)
        XCTAssertNil(next.visibleSectionHeading)
        XCTAssertEqual(next.sectionHeading, "Evening")
        XCTAssertEqual(DaySections.visible(cards).map(\.id), [1, 6, 7])
        XCTAssertEqual(DaySections.owner(of: 5, in: cards)?.id, 1)
        XCTAssertEqual(DaySections.owner(of: 7, in: cards)?.id, 6)
        let progress = DaySections.progress(for: 1, in: cards)
        XCTAssertEqual(progress.completed, 1)
        XCTAssertEqual(progress.total, 2)
        XCTAssertEqual(DaySections.moved(cards, sectionID: 1, offset: 1).map(\.id), [6, 7, 1, 2, 3, 4, 5])
        var decoded = try JSONDecoder().decode([KanbanCard].self, from: JSONEncoder().encode(cards))
        XCTAssertEqual(decoded, cards)
        DaySections.reveal(4, in: &decoded)
        XCTAssertEqual(DaySections.visible(decoded).map(\.id), cards.map(\.id))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSectionCanBecomePlainWithoutLosingItsTitle
    /// @brief      Verify section can become plain without losing its title
    /// @details    Checks that `card.isSectionHeader` is true and `card.isSectionHeader` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSectionCanBecomePlainWithoutLosingItsTitle() throws
    {
        var card = KanbanCard(id: 1, word: "--- Morning", listTitle: "Day")
        XCTAssertTrue(card.isSectionHeader)
        XCTAssertEqual(card.visibleSectionHeading, "Morning")
        card.appearance = ItemAppearance(sectionHeader: false)
        XCTAssertFalse(try XCTUnwrap(card.appearance).isEmpty)
        XCTAssertFalse(card.isSectionHeader)
        XCTAssertNil(card.visibleSectionHeading)
        XCTAssertEqual(card.sectionHeading, "Morning")
        card.appearance?.sectionHeader = true
        XCTAssertEqual(card.visibleSectionHeading, "Morning")
        card.displayFormat = .card
        XCTAssertFalse(card.isSectionHeader)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDividerEditorEnablesUntitledSectionAndRevertsToLine
    /// @brief      Verify divider editor enables untitled section and reverts to line
    /// @details    Checks that `saves.isEmpty` is true and `toggle.isOn` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDividerEditorEnablesUntitledSectionAndRevertsToLine() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        let divider = KanbanList(id: 1, title: "Day", cards: []).makeItem(id: 3, title: "---")
        var saves: [KanbanCard] = []
        let host = UIHostingController(rootView: NavigationStack {
            CardDetailView(card: divider, onTitleToggle: { saves.append($0) })
        })
        window.rootViewController = host
        window.makeKeyAndVisible()

        ///
        /// @fcn        PlenactBoardDocumentTests.testDividerEditorEnablesUntitledSectionAndRevertsToLine.switches(_:)
        /// @brief      Resolve switches
        /// @details    Uses `view.subviews.flatMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UISwitch]) switches
        ///
        func switches(_ view: UIView) -> [UISwitch] {
            if let control = view as? UISwitch { return [control] }
            return view.subviews.flatMap { switches($0) }
        }


        try await Task.sleep(for: .milliseconds(350))
        XCTAssertTrue(saves.isEmpty)
        let toggle = try XCTUnwrap(switches(window).first)
        XCTAssertFalse(toggle.isOn)
        toggle.isOn = true
        toggle.sendActions(for: .valueChanged)
        try await Task.sleep(for: .milliseconds(350))
        let header = try XCTUnwrap(saves.last)
        XCTAssertTrue(header.isSectionHeader)
        XCTAssertNil(header.sectionHeading)
        XCTAssertEqual(switches(window).count, 3)
        toggle.isOn = false
        toggle.sendActions(for: .valueChanged)
        try await Task.sleep(for: .milliseconds(350))
        let line = try XCTUnwrap(saves.last)
        XCTAssertEqual(line.id, divider.id)
        XCTAssertTrue(line.isSectionDivider)
        XCTAssertFalse(line.isSectionHeader)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDividerMenuUsesLiveSectionNeighborsAndIgnoresPlainLines
    /// @brief      Verify divider menu uses live section neighbors and ignores plain lines
    /// @details    Checks `DaySections.position` and `list.cards.map` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testDividerMenuUsesLiveSectionNeighborsAndIgnoresPlainLines()
    {
        var list = KanbanList(id: 2, title: "Day", cards: [])
        var first = list.makeItem(id: 1, title: "---")
        first.appearance = ItemAppearance(sectionHeader: true, sectionCollapsed: true)
        let line = list.makeItem(id: 2, title: "---")
        let last = list.makeItem(id: 3, title: "--- Evening")
        list.cards = [first, line, last]
        XCTAssertNil(DaySections.position(of: line, in: [list]))
        XCTAssertEqual(DaySections.position(of: first, in: [list])?.earlier, false)
        XCTAssertEqual(DaySections.position(of: first, in: [list])?.later, true)
        XCTAssertEqual(DaySections.position(of: last, in: [list])?.later, false)
        list.cards = DaySections.moved(list.cards, sectionID: first.id, offset: 1)
        XCTAssertEqual(list.cards.map(\.id), [3, 1, 2])
        XCTAssertEqual(DaySections.position(of: first, in: [list])?.earlier, true)
        XCTAssertEqual(DaySections.position(of: first, in: [list])?.later, false)
        list.isArchived = true
        XCTAssertNil(DaySections.position(of: first, in: [list]))
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCustomSectionColorRoundTripAndReset
    /// @brief      Verify custom section color round trip and reset
    /// @details    Checks that `style.accent` is nil and `restored.sectionColor` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCustomSectionColorRoundTripAndReset() throws
    {
        var style = ItemAppearance(accent: .rose, sectionHeader: true, sectionCollapsed: true)
        XCTAssertEqual(style.resolvedSectionColor, ItemAccent.rose.color)
        let custom = try XCTUnwrap(ProfileColor(rgbHex: "#21A4DE"))
        style.setSectionColor(custom)
        XCTAssertNil(style.accent)
        XCTAssertFalse(ItemAppearance(sectionColor: custom).isEmpty)
        var restored = try JSONDecoder().decode(ItemAppearance.self, from: JSONEncoder().encode(style))
        XCTAssertEqual(restored.sectionColor?.hexString, "#21A4DE")
        XCTAssertEqual(restored.resolvedSectionColor, custom.color)
        restored.setSectionColor(nil, preset: .green)
        XCTAssertNil(restored.sectionColor)
        XCTAssertEqual(restored.resolvedSectionColor, ItemAccent.green.color)
        restored.setSectionColor(custom)
        restored.setSectionColor(nil)
        XCTAssertNil(restored.resolvedSectionColor)
        XCTAssertEqual(restored, ItemAppearance(sectionHeader: true, sectionCollapsed: true))
    }
}
