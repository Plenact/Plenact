// -------------------------------------------------------------------------------------------------
// @file       InlineCapturePasteTests.swift
// @brief      Native multiline paste into List-level Card and Note creation fields
// @details    Hosts the actual inline control with a checked synthetic creation owner
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import SwiftUI
import XCTest


///
/// Inline paste owner
///
/// @section    Purpose
///     Retain live owner state and reject a creation without discarding its inline draft
///
@MainActor
private final class InlinePasteOwner: ObservableObject
{
    @Published var list: KanbanList
    @Published var draft = InlineListCaptureDraft()
    var rejectsSave = false
    var attempts = 0
    var composerOpens = 0

    ///
    /// @fcn        InlinePasteOwner.init(title:presentation:)
    /// @brief      Prepare a synthetic destination using its actual Card or Note default
    /// @details    Sets `list` before returning
    ///
    /// @param[in]  title         Destination List title
    /// @param[in]  presentation  Default presentation for new items
    ///
    /// @return     (InlinePasteOwner) Initialized instance
    ///
    init(title: String, presentation: ItemPresentation)
    {
        list = KanbanList(id: 8, title: title, cards: [], newItemPresentation: presentation)
    }


    ///
    /// @fcn        InlinePasteOwner.create(_:)
    /// @brief      Use canonical batch construction only when the checked owner accepts the save
    /// @details    Uses `ListItemCreation.items`, `list.cards.map` and `list.cards.append`
    ///
    /// @param[in]  capture  Complete inline creation request
    ///
    /// @return     (Bool) True only after adding the entire accepted batch to the live List
    ///
    func create(_ capture: QuickCaptureSubmission) -> Bool
    {
        attempts += 1
        guard !rejectsSave,
              let items = ListItemCreation.items(capture, in: list,
                startingAt: (list.cards.map(\.id).max() ?? -1) + 1) else { return false }
        list.cards.append(contentsOf: items)
        return true
    }
}


///
/// Inline paste screen
///
/// @section    Purpose
///     Exercise the production inline field while its binding and owner redraw after creation
///
private struct InlinePasteScreen: View
{
    @ObservedObject var owner: InlinePasteOwner

    ///
    /// @fcn        InlinePasteScreen.body
    /// @brief      Mount the shared Day, Week, and personal List capture control
    /// @details    Composes `InlineListCapture` for InlinePasteScreen
    ///
    /// @return     (some View) inline paste screen content
    ///
    var body: some View
    {
        InlineListCapture(list: owner.list, draft: $owner.draft,
            onCreate: owner.create, onOpenComposer: { owner.composerOpens += 1 })
            .padding(20)
    }
}


///
/// Inline capture paste tests
///
/// @section    Purpose
///     Prevent UIKit from flattening multiline titles before the canonical parser receives them
///
@MainActor
final class InlineCapturePasteTests: XCTestCase
{
    ///
    /// @fcn        InlineCapturePasteTests.nativeInput(in:)
    /// @brief      Find the sole native input in this isolated inline-control fixture
    /// @details    Uses `view.subviews.lazy.compactMap`
    ///
    /// @param[in]  view  Hosted native subtree
    ///
    /// @return     (UIView?) Text input, or nil before mounting completes
    ///
    private func nativeInput(in view: UIView) -> UIView?
    {
        if view is UITextField || view is UITextView { return view }
        return view.subviews.lazy.compactMap { self.nativeInput(in: $0) }.first
    }


    ///
    /// @fcn        InlineCapturePasteTests.paste(_:into:)
    /// @brief      Paste a text provider without accessing the user's clipboard
    /// @details    Uses `input.paste`
    ///
    /// @param[in]  value  Source text, including line separators
    /// @param[in]  field  Native input receiving the provider
    ///
    /// @return     (Void) No return value
    ///
    private func paste(_ value: String, into field: UIView)
    {
        let provider = NSItemProvider(object: value as NSString)
        if let input = field as? UITextField { input.paste(itemProviders: [provider]) }
        if let input = field as? UITextView { input.paste(itemProviders: [provider]) }
    }


    ///
    /// @fcn        InlineCapturePasteTests.testInlinePasteCreatesCardBatchesAndOneNoteInEachDestination
    /// @brief      Create separate Cards or one first-line-titled Note through native paste
    /// @details    Check order, presentation, unique IDs, one batch, and no composer opening
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Hosting or native input discovery fails
    ///
    func testInlinePasteCreatesCardBatchesAndOneNoteInEachDestination() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        for (title, kind) in [("Monday", ItemPresentation.card), ("On the Table", .note),
                              ("In the Queue", .note), ("Scheduled", .note)]
        {
            let owner = InlinePasteOwner(title: title, presentation: kind)
            let window = UIWindow(windowScene: scene)
            let host = UIHostingController(rootView: InlinePasteScreen(owner: owner))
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
            let field = try XCTUnwrap(nativeInput(in: host.view))
            XCTAssertTrue(field.becomeFirstResponder())
            paste(" 1 \r\n2\r\n\r\n3\r\n4\r\n5\r\n", into: field)
            // Native item-provider paste and SwiftUI change delivery are asynchronous
            for _ in 0..<30 where owner.attempts == 0
            {
                try await Task.sleep(for: .milliseconds(50))
            }
            XCTAssertEqual(owner.list.cards.map(\.word), kind == .note ? ["1"] : ["1", "2", "3", "4", "5"], title)
            if kind == .note
            {
                XCTAssertEqual(owner.list.cards.first?.descriptionOverride, "2\r\n\r\n3\r\n4\r\n5\r\n")
            }
            XCTAssertTrue(owner.list.cards.allSatisfy {
                $0.presentation == kind && $0.listTitle == title
            })
            XCTAssertEqual(Set(owner.list.cards.map(\.id)).count, kind == .note ? 1 : 5)
            XCTAssertEqual(owner.attempts, 1)
            XCTAssertEqual(owner.composerOpens, 0)
            XCTAssertEqual(owner.draft.title, "")
        }
    }


    ///
    /// @fcn        InlineCapturePasteTests.testRejectedInlinePasteRetainsDraftAndRetriesOnReturn
    /// @brief      Failed batches remain editable without per-keystroke retries or partial creation
    /// @details    Verifies a deliberate Return retries the full batch after the owner accepts
    ///             saves
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Hosting or native input discovery fails
    ///
    func testRejectedInlinePasteRetainsDraftAndRetriesOnReturn() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let owner = InlinePasteOwner(title: "In the Queue", presentation: .note)
        owner.rejectsSave = true
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: InlinePasteScreen(owner: owner))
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
        let field = try XCTUnwrap(nativeInput(in: host.view))
        XCTAssertTrue(field.becomeFirstResponder())
        paste("1\n2\n3\n4\n5", into: field)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(owner.list.cards.isEmpty)
        XCTAssertEqual(owner.draft.title, "1\n2\n3\n4\n5")
        XCTAssertEqual(owner.attempts, 1)
        if let text = field as? UITextView { text.insertText("X") }
        if let text = field as? UITextField { text.insertText("X") }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(owner.attempts, 1)
        XCTAssertTrue(owner.list.cards.isEmpty)
        owner.rejectsSave = false
        if let text = field as? UITextView { text.insertText("\n") }
        if let text = field as? UITextField { text.insertText("\n") }
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(owner.list.cards.map(\.word), ["1"])
        XCTAssertEqual(owner.list.cards.first?.descriptionOverride, "2\n3\n4\n5X\n")
        XCTAssertEqual(owner.attempts, 2)
        XCTAssertEqual(owner.draft.title, "")
    }
}


extension InlineCapturePasteTests
{
    ///
    /// @fcn        InlineCapturePasteTests.testStructuredCardPasteCreatesOneCardWithBodyAndChecklist
    /// @brief      Verify structured card paste creates one card with body and checklist
    /// @details    Checks `field.becomeFirstResponder`, `owner.attempts` and
    ///             `owner.list.cards.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testStructuredCardPasteCreatesOneCardWithBodyAndChecklist() async throws
    {
        let owner = InlinePasteOwner(title: "Today", presentation: .card)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: InlinePasteScreen(owner: owner))
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        try await Task.sleep(for: .milliseconds(250))
        let field = try XCTUnwrap(nativeInput(in: host.view))
        XCTAssertTrue(field.becomeFirstResponder())
        paste("First line\nFollowing lines\n-list item 1\n-list item 2", into: field)
        for _ in 0..<30 where owner.attempts == 0
        {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(owner.attempts, 1)
        XCTAssertEqual(owner.list.cards.count, 1)
        XCTAssertEqual(owner.list.cards.first?.word, "First line")
        XCTAssertEqual(owner.list.cards.first?.descriptionOverride, "Following lines")
        XCTAssertEqual(owner.list.cards.first?.checklists.first?.items.map(\.title), ["list item 1", "list item 2"])
        XCTAssertEqual(owner.draft.title, "")
    }
}

extension InlineCapturePasteTests
{
    ///
    /// @fcn        InlineCapturePasteTests.testDayAddButtonStylesFitAndDefaultToRaisedTeal
    /// @brief      Verify day add button styles fit and default to raised teal
    /// @details    Checks `DayAddButtonStyle.resolved`, `DayAddButtonStyle.allCases.count` and
    ///             `size.width` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDayAddButtonStylesFitAndDefaultToRaisedTeal() async throws
    {
        XCTAssertEqual(DayAddButtonStyle.resolved(""), .raised)
        XCTAssertEqual(DayAddButtonStyle.resolved("unknown"), .raised)
        XCTAssertEqual(DayAddButtonStyle.allCases.count, 6)
        for style in DayAddButtonStyle.allCases
        {
            XCTAssertEqual(DayAddButtonStyle.resolved(style.rawValue), style)
            for floating in [false, true]
            {
                let controller = UIHostingController(rootView: DayAddButtonArtwork(style: style,
                    isFloating: floating).environment(\.dynamicTypeSize, .accessibility3))
                let size = controller.sizeThatFits(in: CGSize(width: 320, height: 200))
                XCTAssertGreaterThanOrEqual(size.width, 44)
                XCTAssertGreaterThanOrEqual(size.height, 44)
                XCTAssertLessThanOrEqual(size.width, 160)
            }
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let controller = UIHostingController(rootView: VStack(alignment: .leading, spacing: 18)
        {
            ForEach(DayAddButtonStyle.allCases) { style in
                VStack(alignment: .leading) {
                    Text(style.title).font(.headline)
                    HStack(spacing: 20) {
                        DayAddButtonArtwork(style: style, isFloating: false)
                        DayAddButtonArtwork(style: style, isFloating: true)
                    }
                }
            }
        }.padding().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(.systemGroupedBackground)))
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Day Add button styles"
        attachment.lifetime = .keepAlways
        add(attachment)
        try image.pngData()?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("plenact-day-add-styles.png"))
    }
}
