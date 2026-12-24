// -------------------------------------------------------------------------------------------------
// @file       ChecklistMigrationTests.swift
// @brief      Checklist Migration regression tests
// @details    Verifies related workspace behavior with synthetic fixtures and the shared
//             PlenactBoardDocumentTests helpers. Retains original test identities and checked
//             assertions while separating this coverage from unrelated feature tests
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import XCTest
import SwiftUI


///
/// Verifies compatibility between revision 0 checklist strings and stable checklist-item records
///
/// @section    Purpose
///     Protect saved board text, completion state, and identity while the checklist schema evolves
///
final class ChecklistMigrationTests: XCTestCase
{
    ///
    /// Editing model for ChecklistMigrationTests
    ///
    /// @section    Purpose
    ///     Holds synthetic live text so each keystroke redraws the checklist row
    ///
    @MainActor
    private final class EditingModel: ObservableObject
    {
        @Published var text = "Original"        /* Text being processed */
        @Published var location = ""
        @Published var showsChecklist = false
    }


    ///
    /// Editing row for ChecklistMigrationTests
    ///
    /// @section    Purpose
    ///     Hosts the actual row, including its native editor and focus binding
    ///
    private struct EditingRow: View
    {
        @ObservedObject var model: EditingModel         /* Current data model */

        ///
        /// @fcn        ChecklistMigrationTests.EditingRow.body
        /// @brief      Build the editing row interface
        /// @details    Composes `ChecklistItemRow` for EditingRow
        ///
        /// @return     (some View) editing row content
        ///
        var body: some View     /* Editing layout */
        {
            ChecklistItemRow(item: model.text, isCompleted: false,
                onToggle: {}, onUpdate: {
                    model.text = $0
                }, onDelete: {},
                shouldFocus: false, onFocusHandled: {})
        }
    }


    ///
    /// Location checklist focus probe for ChecklistMigrationTests
    ///
    /// @section    Purpose
    ///     Mount a newly requested checklist immediately after editing a custom location
    ///
    private struct LocationChecklistFocusProbe: View
    {
        @ObservedObject var model: EditingModel
        @FocusState private var locationFocused: Bool

        ///
        /// @fcn        ChecklistMigrationTests.LocationChecklistFocusProbe.body
        /// @brief      Build the location checklist focus probe interface
        /// @details    Includes “Location” in the rendered content
        ///
        /// @return     (some View) location checklist focus probe content
        ///
        var body: some View
        {
            VStack
            {
                TextField("Location", text: $model.location).focused($locationFocused)
                if model.showsChecklist
                {
                    ChecklistItemRow(item: model.text, isCompleted: false,
                        onToggle: {}, onUpdate: { model.text = $0 }, onDelete: {},
                        shouldFocus: true, onFocusHandled: {})
                }
            }
            .onAppear { locationFocused = true }
            .onChange(of: model.showsChecklist) { _, _ in locationFocused = false }
        }
    }

    ///
    /// @fcn        ChecklistMigrationTests.testChecklistAutofocusAfterHomeLocationRemainsResponsive
    /// @brief      Checklist auto-focus after location editing must not re-enter the SwiftUI graph
    /// @details    Checks that `field.isFirstResponder` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     A synthetic scene or mounted native checklist editor cannot be found
    ///
    @MainActor
    func testChecklistAutofocusAfterHomeLocationRemainsResponsive() async throws
    {
        let model = EditingModel()
        model.text = ""
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let host = UIHostingController(rootView: LocationChecklistFocusProbe(model: model))
        let window = UIWindow(windowScene: scene)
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
        model.location = "Home"
        model.showsChecklist = true
        try await Task.sleep(for: .milliseconds(300))

        ///
        /// @fcn        ChecklistMigrationTests.testChecklistAutofocusAfterHomeLocationRemainsResponsive.checklistField(_:)
        /// @brief      Resolve checklist field
        /// @details    Uses `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UITextField?) checklist field when available
        ///
        func checklistField(_ view: UIView) -> UITextField?
        {
            if let field = view as? UITextField, field.placeholder == "Item" { return field }
            return view.subviews.lazy.compactMap { checklistField($0) }.first
        }


        let field = try XCTUnwrap(checklistField(host.view))
        // The previous location keyboard may still be resigning on a cold simulator.
        for _ in 0..<20 where !field.isFirstResponder { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(field.isFirstResponder)
        field.insertText("First step")
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(model.text, "First step")
        XCTAssertEqual(model.location, "Home")
        XCTAssertTrue(field.isFirstResponder)
        model.showsChecklist = false
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(field.isFirstResponder, "A removed field must not reclaim focus")
    }


    ///
    /// @fcn        ChecklistMigrationTests.testChecklistTypingKeepsNativeKeyboardFocus
    /// @brief      Keep the same native editor focused through several model-driven redraws
    /// @details    Checks that `selection.isEmpty` is true and `field.isFirstResponder` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Test failure if typing dismisses focus or loses text
    ///
    @MainActor
    func testChecklistTypingKeepsNativeKeyboardFocus() async throws
    {
        let model    = EditingModel()                                   /* Current data model     */
        let host     =                                                  /* Synthetic SwiftUI host */
            UIHostingController(rootView: EditingRow(model: model))
        let scene    =                                                  /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                     /* Synthetic scene window */

        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(500))
        host.view.layoutIfNeeded()

        ///
        /// @fcn        ChecklistMigrationTests.testChecklistTypingKeepsNativeKeyboardFocus.editor(in:)
        /// @brief      Find a text-field editor in a native view hierarchy
        /// @details    Find a text-field editor in a native view hierarchy
        ///
        /// @param[in]  view  Native view whose hierarchy or gestures are inspected
        ///
        /// @return     (UITextField?) result produced from the current inputs and state
        ///
        func editor(in view: UIView) -> UITextField?
        {
            if let field = view as? UITextField
            {
                return field
            }
            return view.subviews.lazy.compactMap { editor(in: $0) }.first
        }


        let field = try XCTUnwrap(editor(in: host.view))        /* Native input field */

        XCTAssertTrue(field.becomeFirstResponder())
        try await Task.sleep(for: .milliseconds(150))

        let selection = try XCTUnwrap(field.selectedTextRange)          /* Current selection state */

        XCTAssertTrue(selection.isEmpty)
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: selection.start),
            (model.text as NSString).length)
        for text in ["A", "AB", "ABC"]
        {
            field.text = text

            field.sendActions(for: .editingChanged)
            try await Task.sleep(for: .milliseconds(150))
            XCTAssertEqual(model.text, text)
            XCTAssertTrue(field.isFirstResponder, "Typing must retain keyboard focus")
            XCTAssertTrue(editor(in: host.view) === field)
        }
        field.resignFirstResponder()
        XCTAssertFalse(field.isFirstResponder)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testLegacyBoardSnapshotDecodesChecklistItems
    /// @brief      Decode checklist actions from a complete revision 0 board snapshot
    /// @details    Exercises migration through list, card, and checklist nesting rather than
    ///             decoding only the checklist value in isolation
    ///
    /// @return     (Void) succeeds when legacy text and completion migrate without loss
    ///
    /// @throws     Decoding or unwrap failures when the legacy snapshot is incompatible
    ///
    func testLegacyBoardSnapshotDecodesChecklistItems() throws
    {
        let legacyJSON =        /* Legacy JSON */
            """
                        [
                          {
                            "id": 7,
                            "title": "Sunday (9/27)",
                            "cards": [
                              {
                                "id": 42,
                                "word": "Laundry Session",
                                "listTitle": "Sunday (9/27)",
                                "isDivider": false,
                                "isTitleChecked": false,
                                "checklists": [
                                  {
                                    "id": "11111111-1111-1111-1111-111111111111",
                                    "title": "Laundry actions",
                                    "items": ["Sort clothes", "Start washer", "Fold clothes"],
                                    "completedItemIndices": [1]
                                  }
                                ],
                                "comments": [],
                                "members": [],
                                "labelIDs": [],
                                "dismissedActivityIDs": []
                              }
                            ]
                          }
                        ]
                        """     /* Revision 0 board fixture */

        let lists     = try JSONDecoder().decode([KanbanList].self, from: Data(legacyJSON.utf8))        /* Migrated board   */
        let checklist = try XCTUnwrap(lists.first?.cards.first?.checklists.first)                       /* Nested checklist */

        XCTAssertEqual(checklist.items.map(\.title), ["Sort clothes", "Start washer", "Fold clothes"])
        XCTAssertEqual(checklist.completedItemIndices, [1])
        XCTAssertFalse(checklist.items[0].isCompleted)
        XCTAssertTrue(checklist.items[1].isCompleted)
        XCTAssertFalse(checklist.items[2].isCompleted)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testLegacyMigrationProducesDeterministicItemIDs
    /// @brief      Verify legacy checklist items receive repeatable identities
    /// @details    Decodes the same revision 0 value twice and compares migrated item UUIDs
    ///
    /// @return     (Void) succeeds when IDs repeat across decodes and remain unique per item
    ///
    /// @throws     Decoding failures when the legacy checklist cannot be migrated
    ///
    func testLegacyMigrationProducesDeterministicItemIDs() throws
    {
        let legacyJSON =        /* Legacy JSON */
            """
                        {
                          "id": "22222222-2222-2222-2222-222222222222",
                          "title": "Actions",
                          "items": ["First", "Second"],
                          "completedItemIndices": []
                        }
                        """     /* Revision 0 checklist fixture */

        let firstDecode = try JSONDecoder().decode(             /* First decode  */
            KanbanChecklist.self, from: Data(legacyJSON.utf8))          /* First migration  */
        let secondDecode = try JSONDecoder().decode(            /* Second decode */
            KanbanChecklist.self, from: Data(legacyJSON.utf8))          /* Repeat migration */

        XCTAssertEqual(firstDecode.items.map(\.id), secondDecode.items.map(\.id))
        XCTAssertNotEqual(firstDecode.items[0].id, firstDecode.items[1].id)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testExplicitCompletionIndicesPreserveItemIDs
    /// @brief      Preserve stable IDs while applying compatibility completion indices
    /// @details    Confirms arbitrary positional completion updates direct item state without
    ///             replacement
    ///
    /// @return     (Void) succeeds when identity is unchanged and completion matches supplied
    ///             positions
    ///
    func testExplicitCompletionIndicesPreserveItemIDs()
    {
        let firstID  = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!        /* First action ID  */
        let secondID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!        /* Second action ID */

        let items = [                                                                   /* Source actions   */
            KanbanChecklistItem(id: firstID, title: "First", isCompleted: true),
            KanbanChecklistItem(id: secondID, title: "Second", isCompleted: false)
        ]

        let checklist = KanbanChecklist(        /* Compatibility result */
            title: "Actions",
            items: items,
            completedItemIndices: [1]
        )

        XCTAssertEqual(checklist.items.map(\.id), [firstID, secondID])
        XCTAssertEqual(checklist.completedItemIndices, [1])
        XCTAssertFalse(checklist.items[0].isCompleted)
        XCTAssertTrue(checklist.items[1].isCompleted)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testCurrentChecklistRoundTripUsesItemRecords
    /// @brief      Round-trip the current stable checklist-item format
    /// @details    Confirms new JSON contains item records, omits the legacy index field, and
    ///             decodes equally
    ///
    /// @return     (Void) succeeds when the current checklist representation round-trips without
    ///             loss
    ///
    /// @throws     Encoding, JSON inspection, decoding, or unwrap failures
    ///
    func testCurrentChecklistRoundTripUsesItemRecords() throws
    {
        let checklist = KanbanChecklist(                                        /* Current checklist */
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            title: "Actions",
            items: [
                KanbanChecklistItem(
                    id: UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!,
                    title: "Go do laundry",
                    isCompleted: true
                )
            ]
        )

        let encoded = try JSONEncoder().encode(checklist)                               /* Current JSON        */
        let object  = try XCTUnwrap(                                                    /* Decoded JSON object */
            JSONSerialization.jsonObject(with: encoded) as? [String: Any])      /* JSON object      */
        let items   = try XCTUnwrap(object["items"] as? [[String: Any]])                /* Encoded actions     */
        let decoded = try JSONDecoder().decode(KanbanChecklist.self, from: encoded)     /* Round-trip value    */

        XCTAssertEqual(items.first? ["title"] as? String, "Go do laundry")
        XCTAssertNil(object["completedItemIndices"])
        XCTAssertEqual(decoded, checklist)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testEarlierStableItemDefaultsToStandardAction
    /// @brief      Decode a stable checklist item written before action content existed
    /// @details    Verifies the absent content field receives standard text behavior
    ///
    /// @return     (Void) succeeds when the earlier item remains readable and standard
    ///
    /// @throws     Decoding failures when the earlier item representation is incompatible
    ///
    func testEarlierStableItemDefaultsToStandardAction() throws
    {
        let earlierItemJSON =           /* Earlier item JSON */
            """
                        {
                          "id": "DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD",
                          "title": "Existing action",
                          "isCompleted": false
                        }
                        """     /* Pre-content item fixture */

        let item = try JSONDecoder().decode(                            /* Item under consideration */
            KanbanChecklistItem.self, from: Data(earlierItemJSON.utf8))         /* Decoded action */

        XCTAssertEqual(item.title, "Existing action")
        XCTAssertEqual(item.content, .standard)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testRichActionContentRoundTrips
    /// @brief      Round-trip linked-card and Action Detail payloads
    /// @details    Protects stable card references and reduced owned content across board saves
    ///
    /// @return     (Void) succeeds when both rich action types round-trip without loss
    ///
    /// @throws     Encoding or decoding failures for rich checklist actions
    ///
    func testRichActionContentRoundTrips() throws
    {
        let detail = KanbanChecklistActionDetail(               /* Reduced detail */
            description: "Prepare the laundry session.",
            checklists: [KanbanChecklist(title: "Steps", items: ["Sort clothes"])],
            comments: [KanbanComment(author: "Plenact Demo", body: "Ready to begin.")]
        )

        let checklist = KanbanChecklist(        /* Rich action checklist */
            title: "Actions",
            items: [
                KanbanChecklistItem(title: "Open laundry card", content: .linkedCard(cardID: 42)),
                KanbanChecklistItem(title: "Prepare details", content: .actionDetail(detail))
            ]
        )

        let encoded = try JSONEncoder().encode(checklist)                               /* Rich JSON       */
        let decoded = try JSONDecoder().decode(KanbanChecklist.self, from: encoded)     /* Round-trip data */

        XCTAssertEqual(decoded, checklist)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testEveryStarterCardDemonstratesRichActions
    /// @brief      Verify every seeded activity card demonstrates linked and detailed actions
    /// @details    Requires one resolvable cross-list card link and two Action Details while
    ///             leaving section-divider cards free of demonstration content
    ///
    /// @return     (Void) succeeds when the complete starter Board meets the demonstration contract
    ///
    func testEveryStarterCardDemonstratesRichActions()
    {
        let cardsByID = Dictionary(                                     /* Starter cards by ID */
            uniqueKeysWithValues: SampleData.lists.flatMap(\.cards).map
            {
                ($0.id, $0)
            }
        )

        for card in SampleData.lists.flatMap(\.cards)
        {
            if card.isSectionDivider
            {
                XCTAssertTrue(card.checklists.flatMap(\.items).allSatisfy
                    {
                        $0.content == .standard
                    })
                continue
            }


            let actions       = card.checklists.flatMap(\.items)        /* Card checklist actions */
            let linkedCardIDs = actions.compactMap                      /* Linked card i ds       */
            {
            item -> Int? in     /* Resolved linked-card target IDs */

                guard case .linkedCard(let cardID /* Linked card ID */) = item.content else
                {
                    return nil
                }


                return cardID
            }


            let detailCount = actions.filter    /* Detail count */
            {
            item in                                             /* Count reduced Action Details     */
                guard case .actionDetail = item.content else
                {
                    return false
                }


                return true
            } .count

            XCTAssertEqual(linkedCardIDs.count, 1, "\(card.word) should demonstrate one card link")
            XCTAssertEqual(detailCount, 2, "\(card.word) should demonstrate two Action Details")

            if let linkedCardID = linkedCardIDs.first
            {                                                   /* First seeded linked-card target */
                let linkedCard = cardsByID[linkedCardID]        /* Resolved sample target          */

                XCTAssertNotNil(linkedCard, "\(card.word) link should resolve")
                XCTAssertNotEqual(linkedCard?.listTitle, card.listTitle,
                    "\(card.word) should link across lists"
                )
            }
        }
    }


    ///
    /// @fcn        ChecklistMigrationTests.testStarterBoardUsesWeekdayPlanningLists
    /// @brief      Verify the starter Board represents a complete planning week
    /// @details    Protects weekday ordering, daily card counts, divider placement, and
    ///             representative planning content from accidental regression
    ///
    /// @return     (Void) succeeds when all seven weekday lists meet the starter contract
    ///
    func testStarterBoardUsesWeekdayPlanningLists()
    {
        let expectedTitles = [                                                                          /* Ordered weekday titles */
                        "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
        ]

        XCTAssertEqual(SampleData.lists.map(\.title), expectedTitles)

        for list in SampleData.lists
        {
            let activityCards = list.cards.filter       /* Activity cards */
            {
                !$0.isSectionDivider
            }                           /* Daily activity cards */

            let dividerCards = list.cards.filter(\.isSectionDivider)    /* Daily dividers       */

            XCTAssertEqual(activityCards.count, 6, "\(list.title) should begin with six activities")
            XCTAssertEqual(dividerCards.count, 1, "\(list.title) should contain one divider")

            XCTAssertTrue(activityCards.allSatisfy
                {
                    $0.listTitle == list.title
                })
        }


        XCTAssertTrue(SampleData.lists[0].cards.contains
            {
                $0.word == "Laundry session"
            })
        XCTAssertTrue(SampleData.lists[6].cards.contains
            {
                $0.word == "Review the upcoming calendar"
            })
    }


    ///
    /// @fcn        ChecklistMigrationTests.testLegacyCardMemberNamesBecomeManualAssignees
    /// @brief      Preserve revision 0 card member strings as manual assignments
    /// @details    Confirms old Board snapshots do not accidentally claim registered identities
    ///
    /// @return     (Void) succeeds when legacy names remain visible and are explicitly manual
    ///
    /// @throws     Decoding failures when the previous card member representation is incompatible
    ///
    func testLegacyCardMemberNamesBecomeManualAssignees() throws
    {
        let legacyJSON =        /* Legacy JSON */
            """
                        {
                          "id": 9,
                          "word": "Plan the week",
                          "listTitle": "Monday",
                          "isDivider": false,
                          "isTitleChecked": false,
                          "members": ["Jim", "Sally"]
                        }
                        """     /* Legacy member fixture */

        let card = try JSONDecoder().decode(KanbanCard.self, from: Data(legacyJSON.utf8))       /* Decoded card */

        XCTAssertEqual(card.members.map(\.displayName), ["Jim", "Sally"])
        XCTAssertTrue(card.members.allSatisfy
            {
                $0.kind == .manual && $0.userID == nil
            })
    }


    ///
    /// @fcn        ChecklistMigrationTests.testRegisteredCardAssigneeRoundTripsStableUserID
    /// @brief      Preserve registered identity separately from its display name
    /// @details    Verifies the Board Codable model stores a stable user ID for an assignee
    ///
    /// @return     (Void) succeeds when the encoded card restores the same registered account link
    ///
    /// @throws     Encoding or decoding failures for the card assignment
    ///
    func testRegisteredCardAssigneeRoundTripsStableUserID() throws
    {
        let userID = "EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE"     /* Stable demo user ID            */
        let card   = KanbanCard(                                /* Card with directory assignment */
            id: 10,
            word: "Prepare the week",
            listTitle: "Monday",
            members: [.registered(userID: userID, displayName: "Jim")]
        )

        let encoded = try JSONEncoder().encode(card)                                    /* Encoded card    */
        let decoded = try JSONDecoder().decode(KanbanCard.self, from: encoded)          /* Round-trip card */

        XCTAssertEqual(decoded.members.count, 1)
        XCTAssertEqual(decoded.members[0].kind, .registeredUser)
        XCTAssertEqual(decoded.members[0].userID, userID)
        XCTAssertEqual(decoded.members[0].displayName, "Jim")
    }
}


/// @section Purpose
///     Cover checklist subtitles and creation-time completed-count defaults across saved copies
extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testChecklistSubtitleRoundTripAndLegacyCompatibility
    /// @brief      Verify checklist subtitle encoding and compatibility with records created before
    ///             subtitles existed
    /// @details    Checks that `old.subtitle` is nil and `cleared.subtitle` is nil
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testChecklistSubtitleRoundTripAndLegacyCompatibility() throws
    {
        let id = UUID()
        let legacy: [String: Any] = ["id": id.uuidString, "title": "Packing", "items": ["Passport"]]
        let old = try JSONDecoder().decode(KanbanChecklist.self,
            from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertNil(old.subtitle)
        let checklist = KanbanChecklist(id: id, title: old.title, subtitle:
            "  Before leaving home  ", items: old.items)
        let reopened = try JSONDecoder().decode(KanbanChecklist.self, from: JSONEncoder().encode(checklist))
        XCTAssertEqual(reopened.subtitle, "Before leaving home")
        XCTAssertEqual(reopened.items, old.items)
        XCTAssertEqual(reopened.id, id)
        let cleared = KanbanChecklist(id: id, title: checklist.title, subtitle: " \n ", items: checklist.items)
        XCTAssertNil(cleared.subtitle)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(cleared)) as? [String: Any])
        XCTAssertNil(raw["subtitle"])
    }


    ///
    /// @fcn        ChecklistMigrationTests.testChecklistSubtitlesSurviveNestedCheckmarkResetAndRestore
    /// @brief      Verify nested checklist subtitles survive completion reset and restoration
    /// @details    Checks `list.cards` and `restored` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testChecklistSubtitlesSurviveNestedCheckmarkResetAndRestore() throws
    {
        let inner = KanbanChecklist(title: "Inner", subtitle: "Nested context", items: ["A"], completed: 1)
        let detail = KanbanChecklistActionDetail(description: "Details", checklists: [inner], comments: [])
        let checklist = KanbanChecklist(title: "Outer", subtitle: "Whole checklist context", showsCompletedCount: false,
            items: [KanbanChecklistItem(title: "Step", isCompleted: true, content: .actionDetail(detail))])
        let card = KanbanCard(id: 42, word: "Card", listTitle: "Today", checklists: [checklist])
        var list = KanbanList(id: 7, title: "Today", cards: [card])
        let (undo, reset) = ListCheckmarkReset.reset(list)
        list.cards = reset
        XCTAssertEqual(list.cards[0].checklists[0].subtitle, checklist.subtitle)
        XCTAssertEqual(list.cards[0].checklists[0].showsCompletedCount, false)
        XCTAssertEqual(list.cards[0].checklists[0].items[0].retainedDetail?.checklists[0].subtitle, inner.subtitle)
        let restored = try XCTUnwrap(undo.restoring(list))
        XCTAssertEqual(restored[0].checklists[0].subtitle, checklist.subtitle)
        XCTAssertTrue(restored[0].checklists[0].items[0].isCompleted)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testTemplateCapturePreservesChecklistSubtitlesAndClearsCompletion
    /// @brief      Verify template capture retains checklist subtitles while clearing completed
    ///             states
    /// @details    Checks `copied.subtitle`, `copied.showsCompletedCount` and `copied.completed`
    ///             against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testTemplateCapturePreservesChecklistSubtitlesAndClearsCompletion() throws
    {
        let date = Date.now
        var week = DatedPlanningWeek.make(for: date)
        let id = try XCTUnwrap(week.dayListIDs[PlanningDate.key(date)])
        let index = try XCTUnwrap(week.collection.lists.firstIndex(where: { $0.id == id }))
        let checklist = KanbanChecklist(title: "Prepare", subtitle: "Before the meeting", showsCompletedCount: false, items: [
            "Agenda"], completed: 1)
        week.collection.lists[index].cards = [KanbanCard(id: 43, word: "Meeting", listTitle: "Today", checklists: [checklist])]
        let template = try PlanningRoutineTemplate.capture(name: "My week", week: week, calendar: .current)
        let copied = try XCTUnwrap(template.collection.lists.flatMap(\.cards).first?.checklists.first)
        XCTAssertEqual(copied.subtitle, checklist.subtitle)
        XCTAssertEqual(copied.showsCompletedCount, false)
        XCTAssertEqual(copied.completed, 0)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testPortableChecklistAcceptsSubtitleAndRejectsUnknownMetadata
    /// @brief      Verify portable checklist accepts subtitle and rejects unknown metadata
    /// @details    Checks `MigrationContentGuard.check` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testPortableChecklistAcceptsSubtitleAndRejectsUnknownMetadata() throws
    {
        let checklist = KanbanChecklist(title: "Steps", subtitle: "Important context", items: ["One"])
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(checklist)) as? [String: Any])
        XCTAssertNoThrow(try MigrationContentGuard.check(raw, type: "KanbanChecklist"))
        raw["unknownAttribute"] = true
        XCTAssertThrowsError(try MigrationContentGuard.check(raw, type: "KanbanChecklist"))
    }
}


/// @section Purpose
///     Cover checklist subtitles and creation-time completed-count defaults across saved copies
extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testLegacyCompletedCountResolutionForInitialCapture
    /// @brief      Verify the most specific legacy count-visibility choice is used during initial
    ///             capture
    /// @details    Checks `ChecklistCompletedCountVisibility.resolve` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testLegacyCompletedCountResolutionForInitialCapture() throws
    {
        XCTAssertTrue(ChecklistCompletedCountVisibility.resolve(app: true))
        XCTAssertFalse(ChecklistCompletedCountVisibility.resolve(app: false))
        XCTAssertTrue(ChecklistCompletedCountVisibility.resolve(app: false, list: true))
        XCTAssertFalse(ChecklistCompletedCountVisibility.resolve(app: true, list: false))
        XCTAssertFalse(ChecklistCompletedCountVisibility.resolve(app: false, list: true, card: false))
        XCTAssertTrue(ChecklistCompletedCountVisibility.resolve(app: true, list: false, card: true))
        XCTAssertTrue(ChecklistCompletedCountVisibility.resolve(app: false, list: true, card: false, checklist: true))
        XCTAssertFalse(ChecklistCompletedCountVisibility.resolve(app: true, list: false, card: true, checklist: false))
        // Legacy nil values are resolved only while capturing the initial snapshot
        var override: Bool? = false
        XCTAssertFalse(ChecklistCompletedCountVisibility.resolve(app: true, checklist: override))
        override = nil
        XCTAssertTrue(ChecklistCompletedCountVisibility.resolve(app: true, checklist: override))
        XCTAssertFalse(ChecklistCompletedCountVisibility.resolve(app: false, checklist: override))
    }


    ///
    /// @fcn        ChecklistMigrationTests.testCompletedCountOverridesRoundTripWithoutLosingExplicitFalse
    /// @brief      Verify count-visibility overrides preserve an explicit false value through
    ///             encoding
    /// @details    Checks that `preferences.showsChecklistCompletedCount` is nil and
    ///             `appearance.isEmpty` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testCompletedCountOverridesRoundTripWithoutLosingExplicitFalse() throws
    {
        var preferences = LocalProfilePreferences()
        XCTAssertNil(preferences.showsChecklistCompletedCount)
        preferences.showsChecklistCompletedCount = false
        let restoredPreferences = try JSONDecoder().decode(LocalProfilePreferences.self,
            from: JSONEncoder().encode(preferences))
        XCTAssertEqual(restoredPreferences.showsChecklistCompletedCount, false)
        var appearance = ItemAppearance()
        XCTAssertTrue(appearance.isEmpty)
        appearance.showsChecklistCompletedCount = false
        XCTAssertFalse(appearance.isEmpty)
        let restoredAppearance = try JSONDecoder().decode(ItemAppearance.self, from: JSONEncoder().encode(appearance))
        XCTAssertEqual(restoredAppearance.showsChecklistCompletedCount, false)
        let checklist = KanbanChecklist(title: "Steps", subtitle: "Context", showsCompletedCount: false, items: [
            "One"])
        let restoredChecklist = try JSONDecoder().decode(KanbanChecklist.self, from: JSONEncoder().encode(checklist))
        XCTAssertEqual(restoredChecklist.showsCompletedCount, false)
        XCTAssertEqual(restoredChecklist.subtitle, "Context")
        let legacy: [String: Any] = ["id": UUID().uuidString, "title": "Old checklist", "items": []]
        let old = try JSONDecoder().decode(KanbanChecklist.self, from: JSONSerialization.data(withJSONObject: legacy))
        XCTAssertNil(old.showsCompletedCount)
        let rawPreferences = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(LocalProfilePreferences())) as? [String: Any])
        XCTAssertNil(rawPreferences["showsChecklistCompletedCount"])
    }
}


/// @section Purpose
///     Cover checklist subtitles and creation-time completed-count defaults across saved copies
extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testCompletedCountDefaultsAreCapturedAtEachCreationBoundary
    /// @brief      Verify count defaults are captured at List, Card, and checklist creation
    ///             boundaries
    /// @details    Checks `list.appearance?.showsChecklistCompletedCount`,
    ///             `card.appearance?.showsChecklistCompletedCount` and
    ///             `card.checklists.first?.showsCompletedCount` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testCompletedCountDefaultsAreCapturedAtEachCreationBoundary() throws
    {
        var app = LocalProfilePreferences(showsChecklistCompletedCount: false)
        var list = KanbanList(id: 80, title: "A List", cards: [], creationPreferences: app)
        XCTAssertEqual(list.appearance?.showsChecklistCompletedCount, false)
        app.showsChecklistCompletedCount = true
        let card = list.makeItem(id: 81, title: "A Card", actions: ["Step"], creationPreferences: app)
        XCTAssertEqual(card.appearance?.showsChecklistCompletedCount, false)
        XCTAssertEqual(card.checklists.first?.showsCompletedCount, false)
        list.cards = [card]
        list.appearance?.showsChecklistCompletedCount = true
        XCTAssertEqual(list.cards[0].appearance?.showsChecklistCompletedCount, false)
        let later = list.makeItem(id: 82, title: "A Note", presentationOverride: .note)
        XCTAssertEqual(later.appearance?.showsChecklistCompletedCount, true)
        var edited = card
        edited.appearance?.showsChecklistCompletedCount = true
        XCTAssertEqual(edited.checklists.first?.showsCompletedCount, false)
        edited.checklists.append(KanbanChecklist(title: "New checklist", items: ["New step"]))
        list.cards = [edited]
        XCTAssertEqual(list.cards[0].checklists[0].showsCompletedCount, false)
        XCTAssertEqual(list.cards[0].checklists[1].showsCompletedCount, true)
        let newList = KanbanList(id: 90, title: "Later List", cards: [], creationPreferences: app)
        XCTAssertEqual(newList.appearance?.showsChecklistCompletedCount, true)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testLegacyCountSnapshotIsStableAcrossParentChangesAndRelaunch
    /// @brief      Verify captured legacy count choices remain stable after parent changes and
    ///             reload
    /// @details    Checks `captured` and `afterParentChange` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testLegacyCountSnapshotIsStableAcrossParentChangesAndRelaunch() throws
    {
        let checklist = KanbanChecklist(title: "Legacy checklist", items: ["Step"])
        let card = KanbanCard(id: 50, word: "Legacy card", listTitle: "Legacy List", checklists: [checklist])
        // Decode a legacy shape to exercise absent settings, rather than the new creation initializer
        let raw: [String: Any] = ["id": 49, "title": "Legacy List", "cards": [
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(card))]]
        let legacy = try JSONDecoder().decode(KanbanList.self, from: JSONSerialization.data(withJSONObject: raw))
        let captured = ChecklistCountCreationDefaults.lists([legacy], parent: false)
        XCTAssertEqual(captured[0].appearance?.showsChecklistCompletedCount, false)
        XCTAssertEqual(captured[0].cards[0].appearance?.showsChecklistCompletedCount, false)
        XCTAssertEqual(captured[0].cards[0].checklists[0].showsCompletedCount, false)
        let reopened = try JSONDecoder().decode([KanbanList].self, from: JSONEncoder().encode(captured))
        let afterParentChange = ChecklistCountCreationDefaults.lists(reopened, parent: true)
        XCTAssertEqual(afterParentChange, reopened)
    }
}


/// @section Purpose
///     Exercise real native paste through the checklist entry and checked Card save callback
extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testMultilinePasteCreatesSeparateChecklistItems
    /// @brief      A pasted list becomes ordered, independent actions without changing prior
    ///             completion
    /// @details    Sends native paste to the actual Add item field and checks the saved Card
    ///             snapshot
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Hosting, editor discovery, or paste assertions fail
    ///
    @MainActor
    func testMultilinePasteCreatesSeparateChecklistItems() async throws
    {
        let prior = KanbanChecklistItem(title: "Already done", isCompleted: true)
        let checklist = KanbanChecklist(title: "My list", items: [prior])
        let card = KanbanCard(id: 91, word: "Paste test", listTitle: "Ideas", checklists: [checklist])
        var saved = card
        var writes = 0
        let host = UIHostingController(rootView: CardDetailView(card: card, onSaveChecked: {
            saved = $0
            writes += 1
            return true
        }))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(350))

        ///
        /// @fcn        ChecklistMigrationTests.testMultilinePasteCreatesSeparateChecklistItems.entry(in:)
        /// @brief      Locate the native multiline Add item editor by its stable identifier
        /// @details    Uses `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  Hosted native subtree
        ///
        /// @return     (UIView?) Matching text view, or nil while the editor has not mounted
        ///
        func entry(in view: UIView) -> UIView?
        {
            if let field = view as? UITextField,
               field.placeholder == "Add item..." { return field }
            if let text = view as? UITextView, !(text is PlanRichTextView),
               (text.accessibilityIdentifier == "checklist.addItem"
                || (text.accessibilityLabel ?? "").isEmpty) { return text }
            return view.subviews.lazy.compactMap { entry(in: $0) }.first
        }


        let field = try XCTUnwrap(entry(in: host.view))
        XCTAssertTrue(field.becomeFirstResponder())
        // Use the native paste pipeline without reading or changing the user's clipboard
        let provider = NSItemProvider(object: "1\n2\n3\n4\n5" as NSString)
        if let text = field as? UITextField { text.paste(itemProviders: [provider]) }
        if let text = field as? UITextView { text.paste(itemProviders: [provider]) }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(saved.checklists[0].items.map(\.title),
                       ["Already done", "1", "2", "3", "4", "5"])
        XCTAssertEqual(saved.checklists[0].items[0], prior)
        XCTAssertEqual(Set(saved.checklists[0].items.map(\.id)).count, 6)
        XCTAssertEqual(writes, 1, "A multiline paste must save one combined batch")
        XCTAssertEqual((field as? UITextField)?.text ?? (field as? UITextView)?.text, "")

        let windowsLines = NSItemProvider(object: " 6 \r\n\r\n 7 \r\n" as NSString)
        if let text = field as? UITextField { text.paste(itemProviders: [windowsLines]) }
        if let text = field as? UITextView { text.paste(itemProviders: [windowsLines]) }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(saved.checklists[0].items.map(\.title),
                       ["Already done", "1", "2", "3", "4", "5", "6", "7"])
        XCTAssertEqual(writes, 2, "CRLF and blank lines must still produce one batch")
        XCTAssertEqual(saved.checklists[0].items[0], prior)

    }
}


extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testNamedPrioritiesFromTitleOrDescription
    /// @brief      Verify named priorities from title or description
    /// @details    Checks `cards.count`, `card.word` and `card.checklists.count` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testNamedPrioritiesFromTitleOrDescription() throws
    {
        let list = KanbanList(id: 1, title: "Sunday", cards: [])
        let priorities = [
            "Get Database online",
            "Begin parallel use of Plenact, gaining confidence in data reliability and security, including demonstrated backup and recovery",
            "Synchronize the Desktop application against that foundation",
            "Transition your daily workflows into Plenact once that confidence is earned",
            "Integrate Intelligence"
        ]
        let footer = "Keep flushing open TODOs as a parallel workstream, prioritizing anything that threatens data integrity or blocks those milestones"
        for separator in ["\n", "\r\n\r\n"]
        {
            let items = priorities.enumerated().map { "\($0.offset + 1). \($0.element)" }
            let input = (["Priorities:"] + items + [footer]).joined(separator: separator)
            for (title, body, expected) in [(input, "", "Priorities"), ("", input, "Priorities"),
                                            ("Release", input, "Release"), ("Release\n" + input, "", "Release")]
            {
                let submitted = CardCreationText.submissionTitle(title, description: body, presentation: .card)
                let cards = list.makeItems(startingAt: 1, titles: submitted, description: body, presentation: .card)
                XCTAssertEqual(cards.count, 1)
                let card = try XCTUnwrap(cards.first)
                XCTAssertEqual(card.word, expected)
                XCTAssertEqual(card.checklists.count, 1)
                let checklist = try XCTUnwrap(card.checklists.first)
                XCTAssertEqual(checklist.title, "Priorities")
                XCTAssertEqual(checklist.style, .numbered)
                XCTAssertEqual(checklist.items.map(\.title), priorities)
                XCTAssertEqual(PlanRichText.plain(card.descriptionOverride ?? ""), footer)
            }
        }
    }


    ///
    /// @fcn        ChecklistMigrationTests.testUnnamedNumberedListUsesChecklistInEitherField
    /// @brief      Verify unnamed numbered list uses checklist in either field
    /// @details    Checks `cards.count`, `card.word` and `checklist.title` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testUnnamedNumberedListUsesChecklistInEitherField() throws
    {
        let list = KanbanList(id: 1, title: "Sunday", cards: [])
        let input = "1. First\n\n2. Last\nKeep this."
        for (title, body, expected) in [(input, "", "Checklist"), (" ", input, "Checklist"), ("My plan", input, "My plan")]
        {
            let submitted = CardCreationText.submissionTitle(title, description: body, presentation: .card)
            let cards = list.makeItems(startingAt: 1, titles: submitted, description: body, presentation: .card)
            XCTAssertEqual(cards.count, 1)
            let card = try XCTUnwrap(cards.first)
            XCTAssertEqual(card.word, expected)
            let checklist = try XCTUnwrap(card.checklists.first)
            XCTAssertEqual(checklist.title, "Checklist")
            XCTAssertEqual(checklist.style, .numbered)
            XCTAssertEqual(checklist.items.map(\.title), ["First", "Last"])
            XCTAssertEqual(PlanRichText.plain(card.descriptionOverride ?? ""), "Keep this.")
        }
    }


    ///
    /// @fcn        ChecklistMigrationTests.testChecklistHeadingRequiresNumberedActionsAndRespectsNotes
    /// @brief      Verify checklist heading requires numbered actions and respects notes
    /// @details    Checks `CardCreationText.submissionTitle`, `result.checklistTitle` and
    ///             `PlanRichText.plain` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testChecklistHeadingRequiresNumberedActionsAndRespectsNotes() throws
    {
        for text in ["Context:\nJust prose", "Context:\n1. Only", "Costs:\n1.50\n2.50"]
        {
            XCTAssertEqual(CardCreationText.submissionTitle("", description: text, presentation: .card), "")
        }
        let input = "Intro\nPriorities:\n1) Write\n2) Read\nAfter"
        XCTAssertEqual(CardCreationText.submissionTitle("", description: input, presentation: .note), "")
        let result = try XCTUnwrap(CardCreationText.fromDescription(input))
        XCTAssertEqual(result.checklistTitle, "Priorities")
        XCTAssertEqual(PlanRichText.plain(result.body), "Intro\nAfter")
        XCTAssertEqual(result.actions, ["Write", "Read"])
    }


    ///
    /// @fcn        ChecklistMigrationTests.testNumberedCardCaptureAndStylePersistence
    /// @brief      Verify numbered card capture and style persistence
    /// @details    Checks `cards.count`, `card.word` and `PlanRichText.plain` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testNumberedCardCaptureAndStylePersistence() throws
    {
        let list = KanbanList(id: 1, title: "Ideas", cards: [])
        let cards = list.makeItems(startingAt: 1, titles: "Release\r\nBefore Friday\r\n1. Test\r\n2. Publish")
        XCTAssertEqual(cards.count, 1)
        let card = try XCTUnwrap(cards.first)
        XCTAssertEqual(card.word, "Release")
        XCTAssertEqual(PlanRichText.plain(card.descriptionOverride ?? ""), "Before Friday")
        var checklist = try XCTUnwrap(card.checklists.first)
        XCTAssertEqual(checklist.style, .numbered)
        XCTAssertEqual(checklist.items.map(\.title), ["Test", "Publish"])
        let first = checklist.items[0].id
        checklist.items[0].isCompleted = true
        checklist.items.swapAt(0, 1)
        for style in KanbanChecklist.Style.allCases
        {
            checklist.style = style
            let data = try JSONEncoder().encode(checklist)
            let copy = try JSONDecoder().decode(KanbanChecklist.self, from: data)
            XCTAssertEqual(copy, checklist)
            XCTAssertEqual(copy.items.last?.id, first)
            XCTAssertEqual(copy.completedItemIndices, [1])
        }
        let body = "First paragraph\n1) Write\n\n2) Read\nAfter"
        let fromBody = list.makeItem(id: 3, title: "Draft", description: body)
        XCTAssertEqual(fromBody.checklists.first?.style, .numbered)
        XCTAssertEqual(fromBody.checklistItems, ["Write", "Read"])
        XCTAssertTrue(PlanRichText.plain(fromBody.descriptionOverride ?? "").contains("After"))
        let only = try XCTUnwrap(CardCreationText.split("1. First\n2. Second"))
        XCTAssertEqual(only.title, "Checklist")
        XCTAssertEqual(only.actions, ["First", "Second"])
        XCTAssertNil(CardCreationText.split("Plan\n1. Heading\nSome prose\n2. Heading"))
        XCTAssertNil(CardCreationText.split("Prices\n1.50\n2.50"))
        XCTAssertEqual(CardCreationText.split("- Apples\n- Pears")?.style, .standard)
        XCTAssertTrue(list.makeItem(id: 4, title: "Note", description: body,
                                   presentationOverride: .note).checklists.isEmpty)
    }


    ///
    /// @fcn        ChecklistMigrationTests.testStepConversionCreatesOneIndependentCardAndKeepsIdentity
    /// @brief      Verify step conversion creates one independent card and keeps identity
    /// @details    Checks that `child.isTitleChecked` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testStepConversionCreatesOneIndependentCardAndKeepsIdentity() throws
    {
        var owner = PersonalCollection(title: "Plans", kind: .list)
        let step = KanbanChecklistItem(title: "Prepare", isCompleted: true)
        let group = KanbanChecklist(title: "Steps", style: .steps, items: [step])
        owner.lists = [KanbanList(id: 4, title: "Plans", cards: [
            KanbanCard(id: 7, word: "Release", listTitle: "Plans", checklists: [group])])]
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let original = owner
        XCTAssertThrowsError(try StepCardCreation.append(" ", to: &owner, list: 0, parent: 0, checklist: 0,
                                                         replacing: step.id, root: root))
        XCTAssertEqual(owner, original)
        let updated = try StepCardCreation.append("Prepare", to: &owner, list: 0, parent: 0, checklist: 0,
                                                  replacing: step.id, root: root)
        XCTAssertEqual(owner.lists[0].cards.count, 2)
        let item = updated.checklists[0].items[0]
        let child = owner.lists[0].cards[1]
        XCTAssertEqual(item.id, step.id)
        XCTAssertEqual(item.linkedCollectionID, owner.id)
        XCTAssertEqual(item.content, .linkedCard(cardID: child.id))
        XCTAssertTrue(child.isTitleChecked)
        owner.lists[0].cards[0].checklists[0].items.removeAll()
        XCTAssertEqual(owner.lists[0].cards[1], child)
    }
}



extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testStepsRenderMixedRowsAndLiveCompletion
    /// @brief      Verify steps render mixed rows and live completion
    /// @details    Checks `steps.linkStep` and `size.height` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testStepsRenderMixedRowsAndLiveCompletion() async throws
    {
        let owner = UUID()
        let child = KanbanCard(id: 8, word: "Review open issues", listTitle: "Work",
                               checklists: [KanbanChecklist(title: "Tests", items: ["One", "Two"], completed: 1)])
        var steps = KanbanChecklist(title: "Prepare for release", style: .steps,
            items: [KanbanChecklistItem(title: "Write release notes", isCompleted: true)])
        XCTAssertTrue(steps.linkStep(child, owner: owner, replacing: nil))
        steps.items.append("Publish to TestFlight")
        let result = PlanningSearchResult(weekKey: nil, collectionID: owner, collectionTitle: "Plans",
                                          listID: 1, listTitle: "Work", card: child)
        let workspace = StepWorkspace(owner: owner, cardID: 7, sources: [result])
        let block = ChecklistBlock(checklist: steps, workspace: workspace, onReplace: { _ in false },
            onCreateStep: { _, _ in false }, linkedCardsByID: [8: child], onDelete: {},
            onAddItem: { _ in }, onToggleItem: { _ in }, onUpdateItem: { _, _ in }, onDeleteItem: { _ in },
            onOpenActionDetail: { _ in }, onRename: { _ in }, onToggleAllItems: {}, onMove: { _ in },
            canMoveUp: false, canMoveDown: false, focusFirstItem: false, onFirstItemFocused: {})
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: block.padding().frame(width: 358))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        try await Task.sleep(for: .milliseconds(350))
        host.view.layoutIfNeeded()
        let size = host.sizeThatFits(in: CGSize(width: 358, height: 800))
        XCTAssertGreaterThan(size.height, 180)
        let image = UIGraphicsImageRenderer(bounds: CGRect(x: host.view.bounds.midX - 179,
            y: host.view.bounds.midY - size.height / 2, width: 358, height: size.height)).image {
            host.view.layer.render(in: $0.cgContext)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Linked Steps"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}


extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testDescriptionLinkFormattingAndNativeRoundTrip
    /// @brief      Verify description link formatting and native round trip
    /// @details    Checks `PlanRichText.plain`, `DescriptionLink.at` and `tapped.label` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDescriptionLinkFormattingAndNativeRoundTrip() throws {
        let text = "☕️ Call Percy tonight"
        let range = (text as NSString).range(of: "Call Percy")
        let original = NSMutableAttributedString(attributedString: PlanRichText.attributed(text))
        original.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 17),
                              range: (text as NSString).range(of: "Percy"))
        let encoded = PlanRichText.encode(original)
        let selection = try XCTUnwrap(DescriptionLink(body: original, range: range))
        let address = "https://example.org/visit?q=1"
        let result = try XCTUnwrap(selection.replacing(in: encoded, with: address))
        let card = KanbanCard(id: 5, word: "Today", listTitle: "Plans", descriptionOverride: result)
        let reloaded = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(PlanRichText.plain(reloaded.descriptionText), text)
        let body = PlanRichText.attributed(reloaded.descriptionText)
        XCTAssertNil(DescriptionLink.at(0, in: body))
        let tapped = try XCTUnwrap(DescriptionLink.at(range.location + 6, in: body))
        XCTAssertEqual(tapped.label, "Call Percy")
        XCTAssertEqual(tapped.destination, address)
        XCTAssertEqual(tapped.replacing(in: result, with: nil), encoded)
        XCTAssertNil(tapped.replacing(in: "Changed", with: nil))
        XCTAssertNil(selection.replacing(in: encoded, with: "javascript:alert(1)"))
        XCTAssertNil(selection.replacing(in: encoded, with: "file:///secret"))
        XCTAssertNil(DescriptionLink(body: original, range: NSRange(location: 0, length: 0)))
    }


    ///
    /// @fcn        ChecklistMigrationTests.testDescriptionLinkCreationAndOwnerIdentity
    /// @brief      Verify description link creation and owner identity
    /// @details    Checks `DescriptionLinkCreation.append`, `owner` and `owner.lists` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDescriptionLinkCreationAndOwnerIdentity() throws {
        var owner = PersonalCollection(title: "Plans", kind: .list)
        let source = "Next, prepare the demo."
        owner.lists = [KanbanList(id: 4, title: "Plans", cards: [
            KanbanCard(id: 7, word: "Release", listTitle: "Plans", descriptionOverride: source)])]
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let original = owner
        let selection = try XCTUnwrap(DescriptionLink(body: PlanRichText.attributed(source),
            range: (source as NSString).range(of: "prepare the demo")))
        XCTAssertThrowsError(try DescriptionLinkCreation.append(" ", selection: selection, to: &owner,
                                                                list: 0, parent: 0, root: root))
        XCTAssertEqual(owner, original)
        let parent = try DescriptionLinkCreation.append("Demo", selection: selection, to: &owner,
                                                        list: 0, parent: 0, root: root)
        XCTAssertEqual(owner.lists[0].cards.count, 2)
        let child = owner.lists[0].cards[1]
        XCTAssertEqual(child.word, "Demo")
        XCTAssertEqual(PlanRichText.plain(parent.descriptionText), source)
        let link = try XCTUnwrap(DescriptionLink.at(7, in: PlanRichText.attributed(parent.descriptionText)))
        let id = try XCTUnwrap(DescriptionLink.itemID(try XCTUnwrap(link.destination)))
        let renamed = KanbanCard(id: child.id, word: "Presentation", listTitle: "Friday")
        let target = PlanningSearchResult(weekKey: nil, collectionID: owner.id, collectionTitle: "Plans",
                                          listID: 9, listTitle: "Friday", card: renamed)
        XCTAssertEqual(id, target.id)
        XCTAssertNotEqual(id, DescriptionLink.itemID(DescriptionLink.item(UUID(), child.id)))
        XCTAssertEqual(link.label, "prepare the demo")
        let saved = owner
        XCTAssertThrowsError(try DescriptionLinkCreation.append("Duplicate", selection: selection, to: &owner,
                                                                list: 0, parent: 0, root: root))
        XCTAssertEqual(owner, saved)
    }
}

extension ChecklistMigrationTests
{
    ///
    /// @fcn        ChecklistMigrationTests.testDescriptionLinkSelectionMenuAndPhotoPreservation
    /// @brief      Verify description link selection menu and photo preservation
    /// @details    Checks `coordinator.textView`, `photo.alignment` and `photo.fraction` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDescriptionLinkSelectionMenuAndPhotoPreservation() throws {
        let body = NSMutableAttributedString(attributedString: PlanRichText.attributed("Visit"))
        body.append(PlanInlineImageAttachment(fileName: "test.png", fraction: 0.4, alignment: "right").richValue)
        let range = NSRange(location: 0, length: 5)
        let editor = RichTextEditor(placeholder: "Description", text: .constant(""), onLink: { _ in })
        let coordinator = editor.makeCoordinator()
        let view = PlanRichTextView()
        view.attributedText = body
        let menu = try XCTUnwrap(coordinator.textView(view, editMenuForTextIn: range, suggestedActions: []))
        XCTAssertEqual((menu.children.first as? UIAction)?.title, "Link…")
        XCTAssertNil(coordinator.textView(view, editMenuForTextIn: NSRange(location: 0, length: 6), suggestedActions: []))
        let selection = try XCTUnwrap(DescriptionLink(body: body, range: range))
        let linked = try XCTUnwrap(selection.replacing(in: PlanRichText.encode(body), with: "https://example.com"))
        let restored = PlanRichText.attributed(linked)
        let photo = try XCTUnwrap(restored.attribute(.attachment, at: 5, effectiveRange: nil) as? PlanInlineImageAttachment)
        XCTAssertEqual(photo.alignment, "right")
        XCTAssertEqual(photo.fraction, 0.4)
        XCTAssertNil(DescriptionLink.at(5, in: restored))
        view.attributedText = restored
        let edit = try XCTUnwrap(coordinator.textView(view, editMenuForTextIn: range, suggestedActions: []))
        XCTAssertEqual((edit.children.first as? UIAction)?.title, "Edit link…")
    }
}
