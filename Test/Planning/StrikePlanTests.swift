// -------------------------------------------------------------------------------------------------
// @file       StrikePlanTests.swift
// @brief      Strike Plan storage, links and rendering checks
// @details    Exercise synthetic objectives, isolated preferences and checked workspace callbacks.
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import SwiftUI
import XCTest


///
/// Protect the daily board and the original items it links to
///
/// @section    Purpose
///     Protect the daily board and the original items it links to
///
@MainActor
final class StrikePlanTests: XCTestCase
{
    #if DEBUG
    ///
    /// @fcn        StrikePlanTests.testNativeStagingImport
    /// @brief      Reopen a received Note and apply a Card revision
    /// @details    Preserve the numeric identity and unrelated content and refuse locked edits
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Local encoding or decoding failure
    ///
    func testNativeStagingImport() throws {
        let id = UUID()
        var lists = [KanbanList(id: 1, title: "Friday", cards: [])]
        XCTAssertTrue(NativePreview.apply(id, title: "Test", details: "Café\n🌿", kind: .note,
            destination: 1, lists: &lists, archived: []))
        let library = LabelLibraryStore.load()
        let label = try XCTUnwrap(library.labels.first { candidate in candidate.parentID == nil && library.labels.filter({ item in item.name == candidate.name }).count == 1 })
        let plan = PreviewPlan(start: "2026-12-25", due: "2026-12-26", outcome: .skipped, labels: [label.name],
            checklists: [.init(id: UUID().uuidString, title: "Packing", items: [.init(id: UUID().uuidString, title: "Lunch", completed: true)])])
        XCTAssertTrue(plan.merge(&lists[0].cards[0], library: library))
        let local = try XCTUnwrap(lists[0].cards.first)
        XCTAssertEqual(local.presentation, .note)
        lists[0].cards[0].subtitleOverride = "Local"
        lists = try JSONDecoder().decode([KanbanList].self, from: JSONEncoder().encode(lists))
        XCTAssertEqual(lists[0].cards.first?.descriptionOverride, "Café\n🌿")
        XCTAssertTrue(NativePreview.apply(id, title: "Updated", details: "Revised", kind: .card,
            destination: nil, lists: &lists, archived: []))
        XCTAssertEqual(lists[0].cards.count, 1)
        XCTAssertEqual(lists[0].cards[0].id, local.id)
        XCTAssertEqual(lists[0].cards[0].word, "Updated")
        XCTAssertEqual(lists[0].cards[0].presentation, .card)
        XCTAssertEqual(lists[0].cards[0].subtitleOverride, "Local")
        var timed = plan
        let action = PreviewPlan.Action(id: UUID().uuidString.lowercased(), title: "Map", completed: true, url: "https://example.com/packing")
        timed = PreviewPlan(start: "2026-12-25T16:00:00.000-06:00", due: "2026-12-25T18:00:00.000-06:00",
            outcome: .missed, labels: [], checklists: [.init(id: UUID().uuidString, title: "Test", items: [action])],
            extra: .init(zone: "America/Chicago", expected: true, missed: "Travel"))
        var sample = local
        XCTAssertTrue(timed.merge(&sample, library: library))
        XCTAssertNotNil(sample.expectedWindow)
        XCTAssertEqual(sample.missedNote, "Travel")
        let copied = try XCTUnwrap(PreviewPlan.capture(sample, library: library))
        XCTAssertEqual(copied.extra?.expected, true)
        XCTAssertEqual(copied.checklists.first?.items.first?.url, action.url)
        var decoded = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(sample))
        XCTAssertTrue(copied.merge(&decoded, library: library))
        XCTAssertEqual(decoded.startDate, sample.startDate)
        var intent = PlenactSchedule.Intent()
        intent.when = .init(kind: .open, expression: .soon, anchor: nil, start: nil, end: nil)
        let flexible = PreviewPlan(start: "", due: "", outcome: .missed, labels: [], checklists: [],
            extra: .init(startIntent: intent, missed: "Later"))
        XCTAssertTrue(flexible.merge(&decoded, library: library))
        XCTAssertNil(decoded.expectedWindow)
        XCTAssertEqual(decoded.startSchedule.intent.when?.expression, .soon)
        XCTAssertEqual(decoded.missedNote, "Later")
        let restored = try XCTUnwrap(PreviewPlan.capture(lists[0].cards[0], library: library))
        XCTAssertEqual(restored.start, plan.start)
        XCTAssertEqual(restored.due, plan.due)
        XCTAssertEqual(restored.outcome, .skipped)
        XCTAssertEqual(restored.labels, plan.labels)
        XCTAssertEqual(restored.checklists.first?.items.first?.completed, true)
        XCTAssertEqual(restored.checklists.first?.id, plan.checklists[0].id.lowercased())
        lists[0].cards[0].isEditingLocked = true
        XCTAssertFalse(NativePreview.apply(id, title: "Blocked", details: nil, kind: .note,
            destination: 1, lists: &lists, archived: []))
        XCTAssertEqual(lists[0].cards[0].word, "Updated")
    }
    #endif


    ///
    /// @fcn        StrikePlanTests.testContinuityCardIdentity
    /// @brief      Preserve the same portable UUID through native edits and a collection move
    /// @details    Check owner collisions, stale moves, imported bindings and disk recovery
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Invalid identity or storage failure
    ///
    func testContinuityCardIdentity() throws {
        let workspace = UUID()
        let owner = UUID()
        let stamp = Date(timeIntervalSince1970: 1792843200)
        var card = KanbanCard(id: 12, word: "Lunch", listTitle: "Today", createdAt: stamp)
        let source = try ContinuityCardIndex.source(owner: owner, id: card.id, created: card.createdAt)
        var index = ContinuityCardIndex(workspace: workspace)
        var journal = MigrationIdentityJournal()
        let id = try journal.resolve(source)
        XCTAssertEqual(try index.bind(source, portable: id), id)
        card.word = "Lunch with Percy"
        let edited = try ContinuityCardIndex.source(owner: owner, id: card.id, created: card.createdAt)
        XCTAssertEqual(try index.bind(edited), id)
        let other = try ContinuityCardIndex.source(owner: UUID(), id: 12, created: stamp)
        XCTAssertThrowsError(try index.bind(other, portable: id))
        XCTAssertNotEqual(try index.bind(other), id)
        XCTAssertThrowsError(try index.move(id, from: source, to: other))
        let next = try ContinuityCardIndex.source(owner: UUID(), id: 22, created: stamp)
        try index.move(id, from: source, to: next)
        XCTAssertThrowsError(try index.move(id, from: source, to: other))
        let path = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        try index.save(at: path, expected: nil)
        XCTAssertThrowsError(try index.save(at: path, expected: nil))
        let bytes = try Data(contentsOf: path)
        XCTAssertThrowsError(try ContinuityCardIndex(workspace: workspace).save(at: path, expected: bytes))
        XCTAssertEqual(try Data(contentsOf: path), bytes)
        var reopened = try ContinuityCardIndex.restore(bytes, workspace: workspace)
        XCTAssertEqual(try reopened.bind(next), id)
        XCTAssertThrowsError(try reopened.bind(next, portable: UUID()))
        XCTAssertThrowsError(try ContinuityCardIndex.restore(bytes, workspace: UUID()))
        XCTAssertThrowsError(try ContinuityCardIndex.restore(Data(), workspace: workspace))
        XCTAssertThrowsError(try ContinuityCardIndex.source(owner: owner, id: 12, created: nil))
        let reused = try ContinuityCardIndex.source(owner: owner, id: 12, created: stamp.addingTimeInterval(1))
        XCTAssertNotEqual(try reopened.bind(reused), id)
        XCTAssertTrue(try ContinuityCardIndex.checkLocalIdentity())
    }


    ///
    /// @fcn        StrikePlanTests.testPortableStrikePlans
    /// @brief      Export saved synthetic objectives and a qualified link for desktop preview
    /// @details    Reopen isolated storage and require stable bytes without changes to the original
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Invalid storage, identity or preview data
    ///
    func testPortableStrikePlans() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let day = "2026-10-24"
        let owner = UUID()
        let stamp = Date(timeIntervalSince1970: 1792843200)
        let card = KanbanCard(id: 155, word: "Workshop", listTitle: "Today", createdAt: stamp)
        let source = PlanningSearchResult(weekKey: nil, collectionID: owner, collectionTitle: "Ideas",
                                          listID: 1, listTitle: "Today", card: card)
        let first = StrikeObjective(id: try XCTUnwrap(UUID(uuidString: "a0000000-0000-4000-8000-000000000008")),
                                    title: "Walk • café", importance: 3, outcome: .completed)
        let second = StrikeObjective(id: try XCTUnwrap(UUID(uuidString: "a0000000-0000-4000-8000-000000000009")),
                                     title: "Workshop", importance: 1, origin: first.id,
                                     link: DailyPlanPriority(source), outcome: .missed, note: "Plans changed")
        try StrikeBook.save([first, second], day: day, replacing: [], to: defaults)
        let book = try StrikeBook.load(from: defaults)
        XCTAssertThrowsError(try book.portablePlans { _ in nil })
        let collection = try XCTUnwrap(UUID(uuidString: "20000000-0000-4000-8000-000000000002"))
        let portable = try XCTUnwrap(UUID(uuidString: "20000000-0000-4000-8000-000000000004"))
        let workspace = try XCTUnwrap(UUID(uuidString: "20000000-0000-4000-8000-000000000001"))
        var index = ContinuityCardIndex(workspace: workspace)
        let key = try ContinuityCardIndex.source(owner: owner, id: card.id, created: card.createdAt)
        _ = try index.bind(key, portable: portable)
        let saved = try ContinuityCardIndex.restore(JSONEncoder().encode(index), workspace: workspace)
        let data = try book.portablePlans { link in
            guard link.ownerID == owner, let target = saved.card(for: link) else { return nil }
            return (collection, target)
        }
        XCTAssertEqual(try StrikeBook.load(from: defaults), book)
        XCTAssertEqual(try book.portablePlans { _ in (collection, portable) }, data)
        let plans = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let rows = try XCTUnwrap(plans.first?["objectives"] as? [[String: Any]])
        XCTAssertEqual(rows.compactMap { $0["title"] as? String }, [first.title, second.title])
        XCTAssertThrowsError(try StrikeBook(days: ["2026-02-30": []]).portablePlans { _ in nil })
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "StrikePlans.json"
        attachment.lifetime = .keepAlways
        add(attachment)
    }


    ///
    /// @fcn        StrikePlanTests.testSettingsAndRollback
    /// @brief      Verify the default and first-run profile preset
    /// @details    A canceled settings transaction retains the previous options
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Isolated preferences unavailable
    ///
    func testSettingsAndRollback() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertFalse(StrikeSettings.load(nil).enabled)
        #if DEBUG
        for name in ["Alan", " alan  Kowaleski "] {
            XCTAssertTrue(StrikeSettings.selection(name: name, isNew: true, draft: nil).enabled)
            XCTAssertFalse(StrikeSettings.selection(name: name, isNew: true, draft: StrikeSettings()).enabled)
        }
        #endif
        let draft = StrikeSettings(enabled: true, importance: false)
        XCTAssertTrue(LocalProfileStore.commit(nil, preferences: .init(), strike: draft, to: defaults))
        XCTAssertFalse(LocalProfileStore.commit(nil, preferences: .init(), strike: StrikeSettings(), to: defaults, finish: { false }))
        XCTAssertEqual(StrikeSettings.load(defaults.data(forKey: StrikeSettings.key)), draft)
    }


    ///
    /// @fcn        StrikePlanTests.testBoardOrderAndHistory
    /// @brief      Verify history, carry forward, removal and rejection of stale changes
    /// @details    Check an unreadable record cannot be overwritten by a new board
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Storage setup or verified writing fails
    ///
    func testBoardOrderAndHistory() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = StrikeObjective(title: "Walk", importance: 1, avoided: true, note: "Rain")
        let second = StrikeObjective(title: "Call", importance: 3, outcome: .completed)
        let prior = "2026-12-23"
        let day = "2026-12-24"
        try StrikeBook.save([first, second], day: prior, replacing: [], to: defaults)
        var next = first.carried()
        XCTAssertFalse(next.avoided)
        XCTAssertTrue(next.note.isEmpty)
        XCTAssertEqual(next.origin, first.id)
        XCTAssertNotEqual(next.id, first.id)
        next.outcome = .completed
        try StrikeBook.save([next], day: day, replacing: [], to: defaults)
        XCTAssertThrowsError(try StrikeBook.save([], day: day, replacing: [], to: defaults))
        try StrikeBook.save([], day: day, replacing: [next], to: defaults)
        XCTAssertEqual(try StrikeBook.load(from: defaults).days[prior], [first, second])
        let damaged = Data("incomplete".utf8)
        defaults.set(damaged, forKey: StrikeBook.key)
        XCTAssertThrowsError(try StrikeBook.save([first], day: day, replacing: [], to: defaults))
        XCTAssertEqual(defaults.data(forKey: StrikeBook.key), damaged)
    }


    ///
    /// @fcn        StrikePlanTests.testLinkedOutcomes
    /// @brief      Update an exact Note and Week Card across colliding identifiers
    /// @details    Reject stale sources and locked originals and preserve other edits
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Missing synthetic item
    ///
    func testLinkedOutcomes() throws {
        let card = KanbanCard(id: 155, word: "Workshop", listTitle: "Today", createdAt: .now)
        var week = DatedPlanningWeek.make(for: .now, calendar: .current)
        week.collection.lists[0].cards = [card]
        var library = PersonalCollection(title: "Ideas", kind: .list)
        var note = card
        note.presentation = .note
        library.lists[0].cards = [note]
        var access = PlanningCalendarAccess(document: PlanningCalendarDocument(
            currentWeekKey: week.startKey, firstWeekday: Calendar.current.firstWeekday, weeks: [week]),
            library: [library], saveWeek: { week = $0; return true }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { library = $0; return true })
        access.resolveStepLibrary = { _ in library }
        access.resolveWeek = { id in id == week.id ? week : nil }
        let source = try XCTUnwrap(access.searchableItems.first { $0.collectionID == library.id })
        let row = StrikeObjective(title: "Workshop", link: DailyPlanPriority(source))
        XCTAssertTrue(StrikeBook.apply(.completed, note: "", source: source, access: access))
        XCTAssertTrue(library.lists[0].cards[0].isTitleChecked)
        XCTAssertFalse(week.collection.lists[0].cards[0].isTitleChecked)
        XCTAssertFalse(StrikeBook.apply(.missed, note: "Stale", source: source, access: access))
        access.library = [library]
        XCTAssertEqual(row.refreshed(in: access.searchableItems).outcome, .completed)
        let other = try XCTUnwrap(access.searchableItems.first { $0.collectionID == week.id && $0.card.id == card.id })
        XCTAssertTrue(StrikeBook.apply(.missed, note: "Chores", source: other, access: access))
        XCTAssertEqual(week.collection.lists[0].cards[0].missedNote, "Chores")
        library.lists[0].cards[0].isEditingLocked = true
        let live = try XCTUnwrap(row.link?.resolve(in: access.searchableItems))
        XCTAssertFalse(StrikeBook.apply(.open, note: "", source: live, access: access))
        XCTAssertTrue(library.lists[0].cards[0].isTitleChecked)
        access.saveLibrary = { _ in false }
        library.lists[0].cards[0].isEditingLocked = false
        XCTAssertFalse(StrikeBook.apply(.open, note: "", source: live, access: access))
        XCTAssertTrue(library.lists[0].cards[0].isTitleChecked)
    }


    ///
    /// @fcn        StrikePlanTests.testTrayTravelAndRelease
    /// @brief      Check both directions and limits of the Today preview
    /// @details    Exercise partial pulls, flicks and large type without changing objectives
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    func testTrayTravelAndRelease() {
        XCTAssertEqual(StrikeRoll.height(full: 120, rolledUp: true, travel: 30), 30)
        XCTAssertEqual(StrikeRoll.height(full: 120, rolledUp: false, travel: -30), 90)
        XCTAssertEqual(StrikeRoll.height(full: 120, rolledUp: false, travel: -300), 0)
        XCTAssertEqual(StrikeRoll.height(full: 120, rolledUp: true, travel: 300), 120)
        XCTAssertTrue(StrikeRoll.destination(full: 200, rolledUp: false, travel: -20, projected: -90))
        XCTAssertFalse(StrikeRoll.destination(full: 400, rolledUp: true, travel: 70, projected: 72))
        XCTAssertFalse(StrikeRoll.destination(full: 120, rolledUp: false, travel: -8, projected: -12))
        XCTAssertTrue(StrikeRoll.destination(full: 40, rolledUp: true, travel: -50, projected: -70))
        XCTAssertFalse(StrikeRoll.destination(full: 40, rolledUp: true, travel: 22, projected: 22))
    }


    ///
    /// @fcn        StrikePlanTests.testUnrolledPlanGrowsBeyondFourObjectives
    /// @brief      Verify that each additional objective extends the unrolled board
    /// @details    Compare consecutive rendered heights at a fixed width and text size
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     SwiftUI cannot render the preview
    ///
    func testUnrolledPlanGrowsBeyondFourObjectives() throws {
        var rows: [StrikeObjective] = []
        var previous: CGFloat = 0
        var fourRows: CGFloat = 0
        for number in 1...12 {
            rows.append(StrikeObjective(title: "Objective \(number)", importance: 1))
            let preview = StrikePreview(settings: StrikeSettings(enabled: true), rows: rows,
                                        unreadable: false, rolledUp: .constant(false), expanded: .constant(true)) {}
            let renderer = ImageRenderer(content: preview.frame(width: 360).dynamicTypeSize(.xxLarge))
            let height = try XCTUnwrap(renderer.uiImage).size.height
            XCTAssertGreaterThan(height, previous, "Objective \(number) should add a row")
            previous = height
            if number == 4 { fourRows = height }
            let initial = StrikePreview(settings: StrikeSettings(enabled: true), rows: rows,
                                        unreadable: false, rolledUp: .constant(false), expanded: .constant(false)) {}
            let compact = ImageRenderer(content: initial.frame(width: 360).dynamicTypeSize(.xxLarge))
            XCTAssertEqual(try XCTUnwrap(compact.uiImage).size.height, number <= 4 ? height : fourRows, accuracy: 1)
        }
    }


    ///
    /// @fcn        StrikePlanTests.testWhiteboardAtLargerText
    /// @brief      Render populated, ordered boards at large text sizes
    /// @details    Use an isolated domain and verify presentation makes no edits
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Window or snapshot setup fails
    ///
    func testWhiteboardAtLargerText() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let day = PlanningDate.key(.now)
        let rows = [StrikeObjective(title: "Morning reflection", importance: 3, outcome: .completed),
                    StrikeObjective(title: "Prepare for patients", importance: 2),
                    StrikeObjective(title: "Call community partner", importance: 1, avoided: true, note: "Try after lunch"),
                    StrikeObjective(title: "Sketch the workshop outline", importance: 3),
                    StrikeObjective(title: "Walk the dog", importance: 2),
                    StrikeObjective(title: "Review tomorrow’s plan", importance: 1)]
        try StrikeBook.save(rows, day: day, replacing: [], to: defaults)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let settings = StrikeSettings(enabled: true)
        let screens = [AnyView(VStack(spacing: 16) {
                           StrikePreview(settings: settings, rows: rows, unreadable: false, rolledUp: .constant(false), expanded: .constant(false)) {}
                           StrikePreview(settings: settings, rows: rows, unreadable: false, rolledUp: .constant(false), expanded: .constant(true)) {}
                           StrikePreview(settings: settings, rows: rows, unreadable: false, rolledUp: .constant(true), expanded: .constant(false)) {}
                       }.padding().background(Color.gray.opacity(0.15))),
                       AnyView(StrikeBoard(defaults: defaults, settings: settings)),
                       AnyView(StrikeBoard(defaults: defaults, settings: settings).dynamicTypeSize(.accessibility3))]
        for (index, screen) in screens.enumerated() {
            let host = UIHostingController(rootView: screen)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(450))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Strike Plan \(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertEqual(try StrikeBook.load(from: defaults).days[day], rows)
        }
    }
}
