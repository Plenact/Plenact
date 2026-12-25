// -------------------------------------------------------------------------------------------------
// @file       PerformanceEndurance.swift
// @brief      Repeated workspace rendering
// @details    Tracks frames during repeated presentation of Today and Week
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

///
/// Performance endurance tests
///
/// @section    Purpose
///     Exercise performance endurance with `testRepeatedTodayWeekRendering`
///
@MainActor
final class PerformanceEnduranceTests: XCTestCase {
    ///
    /// @fcn        PerformanceEnduranceTests.testWeekSelectionSettlesOnce
    /// @brief      Exercise midpoint crossings without changing the active Week list
    /// @details    Cover reversal, skipped columns, removed targets and explicit navigation
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    func testWeekSelectionSettlesOnce() {
        let memory = BoardViewportMemory(owner: UUID().uuidString)
        var changes = [Int?]()
        let active = Binding<Int?>(get: { changes.last ?? 1 }, set: { changes.append($0) })
        let position = memory.weekPosition(active)
        memory.isBoardScrolling = true
        position.wrappedValue = 2
        XCTAssertEqual(position.wrappedValue, 2)
        XCTAssertEqual(active.wrappedValue, 1)
        position.wrappedValue = 1
        memory.isBoardScrolling = false
        memory.settleWeekPosition(active, validIDs: [1, 2])
        XCTAssertTrue(changes.isEmpty)
        memory.isBoardScrolling = true
        position.wrappedValue = 2
        position.wrappedValue = 3
        XCTAssertTrue(changes.isEmpty)
        memory.isBoardScrolling = false
        memory.settleWeekPosition(active, validIDs: [1, 2, 3])
        XCTAssertEqual(changes, [3])
        memory.isBoardScrolling = true
        position.wrappedValue = 2
        memory.isBoardScrolling = false
        memory.settleWeekPosition(active, validIDs: [1, 3])
        XCTAssertEqual(changes, [3])
        memory.isBoardScrolling = true
        position.wrappedValue = 2
        active.wrappedValue = 1
        memory.isBoardScrolling = false
        memory.settleWeekPosition(active, validIDs: [1, 2, 3])
        XCTAssertEqual(changes, [3, 1])
        position.wrappedValue = 2
        XCTAssertEqual(changes, [3, 1, 2])
    }


    ///
    /// @fcn        PerformanceEnduranceTests.testWeekGlideRestoration
    /// @brief      Check Week deceleration and recovery when leaving standard paging
    /// @details    Exercise native attachment, zoom changes, removal and vertical list isolation
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     A window scene is unavailable
    ///
    func testWeekGlideRestoration() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil }
        let controller = UIViewController()
        let scroll = UIScrollView(frame: window.bounds)
        controller.view = scroll
        window.rootViewController = controller
        window.isHidden = false
        let marker = BoardViewportScrollProbe.Marker(frame: .zero)
        scroll.addSubview(marker)
        for horizontal in [true, false] {
            scroll.contentSize = CGSize(width: horizontal ? 2400 : scroll.bounds.width,
                                        height: horizontal ? scroll.bounds.height : 3000)
            let probe = BoardViewportScrollProbe.Coordinator()
            let initial = scroll.decelerationRate
            probe.configure(memory: nil, key: "test", horizontal: horizontal, onReturnToTop: { _ in })
            probe.weekGlide = true
            probe.findScroll(from: marker)
            try await Task.sleep(for: .milliseconds(100))
            if horizontal {
                XCTAssertEqual(scroll.decelerationRate, .fast)
            } else {
                XCTAssertEqual(scroll.decelerationRate, initial)
            }
            probe.weekGlide = false
            XCTAssertEqual(scroll.decelerationRate, initial)
            probe.weekGlide = true
            probe.finish()
            XCTAssertEqual(scroll.decelerationRate, initial)
        }
    }


    ///
    /// @fcn        PerformanceEnduranceTests.testWeekNeighborsBeforeIdle
    /// @brief      Keep distant days deferred during motion while the center and neighbors mount
    /// @details    Wait for offscreen work to resume and verify that all seven days become ready
    ///
    /// @return     (Void) Reports the initial and settled sets of days
    ///
    /// @throws     Window setup or waiting for offscreen content failed
    ///
    func testWeekNeighborsBeforeIdle() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil }
        let memory = BoardViewportMemory(owner: UUID().uuidString)
        memory.isBoardScrolling = true
        var loaded = Set<Int>()
        let slots = HStack {
            ForEach(-3...3, id: \.self) { offset in
                WeekColumnSlot(distance: offset, memory: memory, viewportWidth: 0) {
                    Color.white.onAppear { loaded.insert(offset) }
                }
            }
        }
        window.rootViewController = UIHostingController(rootView: slots)
        window.isHidden = false
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(loaded, [-1, 0, 1])
        memory.isBoardScrolling = false
        for _ in 0..<60 {
            if loaded.count == 7 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(loaded, Set(-3...3))
    }


    ///
    /// @fcn        PerformanceEnduranceTests.testWeekHorizontalPaging
    /// @brief      Traverse populated Week columns in both directions after initial layout
    /// @details    Verify adjacent and multi-list destinations during native animated scrolling
    ///
    /// @return     (Void) Reports assertions and timing observations
    ///
    /// @throws     Scene setup or animated paging failed
    ///
    func testWeekHorizontalPaging() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
            defaults.removePersistentDomain(forName: suite)
        }
        var week = DatedPlanningWeek.make(for: .now)
        let cards = PerformanceFixture().cards(8)
        for index in week.collection.lists.indices {
            let title = week.collection.lists[index].title
            week.collection.lists[index].cards = cards.map {
                $0.replacingLocation(id: index * 100 + $0.id, listTitle: title)
            }
        }
        let lists = week.collection.lists
        let access = PlanningCalendarAccess(
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [],
            saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in false })
        let board = ContentView(lists: .constant(lists),
                                allowsAddingLists: false, retainedAttachmentLists: { [] },
                                viewportOwnerID: week.id, viewportDefaults: defaults)
        let start = CACurrentMediaTime()
        window.rootViewController = UIHostingController(rootView: board.environment(\.planningCalendarAccess, access))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        print("PLPAGEMOUNT \((CACurrentMediaTime() - start) * 1000)")
        PerformanceFixture.checkpoint("weekInitial", 7, "mounted")
        try await Task.sleep(for: .milliseconds(1200))
        PerformanceFixture.checkpoint("weekPaging", 7, "before")
        var queue = [window as UIView]
        var horizontal: UIScrollView?
        while let view = queue.popLast() {
            if let scroll = view as? UIScrollView, scroll.contentSize.width > 4 * window.bounds.width {
                horizontal = scroll
                break
            }
            queue.append(contentsOf: view.subviews)
        }
        let scroll = try XCTUnwrap(horizontal)
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertEqual(scroll.decelerationRate.rawValue, BoardViewportScrollProbe.Coordinator.weekRate.rawValue,
                           accuracy: 0.00001)
        }
        let inset = scroll.adjustedContentInset
        let step = (scroll.contentSize.width + inset.left + inset.right - scroll.bounds.width) / 6
        let monitor = FrameMonitor()
        let link = CADisplayLink(target: monitor, selector: #selector(FrameMonitor.tick(_:)))
        link.add(to: .main, forMode: .common)
        defer { link.invalidate() }
        let adjacent = Array(1...6) + Array((0...5).reversed())
        for (iteration, index) in (adjacent + [4, 1, 6, 0]).enumerated() {
            monitor.longest = 0
            monitor.previous = CACurrentMediaTime()
            let x = CGFloat(index) * step - inset.left
            scroll.setContentOffset(CGPoint(x: x, y: scroll.contentOffset.y), animated: true)
            for _ in 0..<100 {
                try await Task.sleep(for: .milliseconds(20))
                if abs(scroll.contentOffset.x - x) < 1 { break }
            }
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(scroll.contentOffset.x, x, accuracy: 1)
            var columns = [scroll as UIView]
            var populated = false
            while let view = columns.popLast() {
                if let list = view as? UICollectionView, !list.visibleCells.isEmpty,
                   list.convert(list.bounds, to: window).contains(CGPoint(x: window.bounds.midX,
                       y: list.convert(list.bounds, to: window).midY)) {
                    populated = true
                    break
                }
                columns.append(contentsOf: view.subviews)
            }
            XCTAssertTrue(populated, "Missing list at page \(index)")
            // Keep the weekly report's adjacent-page series comparable across releases.
            let metric = iteration < adjacent.count ? "PLPAGE" : "PLJUMP"
            print("\(metric) \(index) \(monitor.longest * 1000)")
        }
        PerformanceFixture.checkpoint("weekPaging", 7, "after")
        XCTAssertGreaterThan(monitor.samples, 12)
    }


    ///
    /// @fcn        PerformanceEnduranceTests.testRepeatedTodayWeekRendering
    /// @brief      Verify repeated today week rendering
    /// @details    Checks that `monitor.previous` is present
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRepeatedTodayWeekRendering() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        let fixture = PerformanceFixture()
        let calendar = Calendar.current
        let day = Date.now
        var week = DatedPlanningWeek.make(for: day, calendar: calendar)
        let dayID = week.prepareDay(day)
        let title = calendar.weekdaySymbols[calendar.component(.weekday, from: day) - 1]
        let lists = [KanbanList(id: dayID, title: title, cards: fixture.cards(12).map {
            $0.replacingLocation(id: $0.id, listTitle: title)
        })]
        let welcome = TodayWelcomeCue()
        let dayIndex = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == dayID })
        week.collection.lists[dayIndex] = lists[0]
        let access = PlanningCalendarAccess(
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [],
            saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in false })
        #if DEBUG
        var peak = 0
        TodayHomeView.dayLookupProbe = {
            var marker = 0
            let address = withUnsafePointer(to: &marker) { Int(bitPattern: $0) }
            peak = max(peak, Int(bitPattern: pthread_get_stackaddr_np(pthread_self())) - address)
        }
        defer { TodayHomeView.dayLookupProbe = nil }
        #endif
        let monitor = FrameMonitor()
        let link = CADisplayLink(target: monitor, selector: #selector(FrameMonitor.tick(_:)))
        link.add(to: .main, forMode: .common)
        defer { link.invalidate() }
        let total = PerformanceFixture.level.transitions
        PerformanceFixture.checkpoint("navigation", total, "before")
        for index in 0..<total {
            try Task.checkCancellation()
            autoreleasepool {
                let today = index.isMultiple(of: 2)
                PerformanceFixture.measure(today ? "todayLayout" : "weekLayout", lists[0].cards.count) {
                    if today {
                        let view = TodayHomeView(lists: .constant(lists), archivedLists: .constant([]),
                            savedCardIDs: .constant([]), profile: LocalProfile(displayName: "Example Tester"),
                            onSaveProfile: { _ in }, onRemoveProfile: {},
                            onAddCard: { _, _, _, _, _, _ in }, onAddCapture: { _ in false },
                            onToggleCardCompletion: { _, _ in }, onOpenBoardList: { _ in },
                            onOpenBoardCard: { _, _ in }, onArchiveCard: { _ in false },
                            onDeleteCard: { _ in false }, onArchiveList: { _ in false },
                            onDeleteList: { _ in false }, quickCreateRequest: 0)
                        window.rootViewController = UIHostingController(rootView: view.environmentObject(welcome)
                            .environment(\.planningCalendarAccess, access))
                    } else {
                        let view = ContentView(lists: .constant(lists), boardTargetListID: .constant(nil),
                            boardTargetCardID: .constant(nil), boardRootRequest: index,
                            savedCardIDs: .constant([]), onListsChanged: { _ in XCTFail("Unexpected write") },
                            retainedAttachmentLists: { [] })
                        window.rootViewController = UIHostingController(rootView: view)
                    }
                    window.makeKeyAndVisible()
                    window.rootViewController?.view.layoutIfNeeded()
                    XCTAssertFalse(window.rootViewController?.view.bounds.isEmpty ?? true)
                }
            }
            if index % 10 == 1 {
                window.rootViewController?.didReceiveMemoryWarning()
            }
            try await Task.sleep(for: .milliseconds(50))
            // A busy simulator can coalesce both quick mounts before the first display tick.
            // Wait for a real timestamp on Today and a subsequent one on Week.
            if index < 2 {
                for _ in 0..<100 {
                    if index == 0 ? monitor.previous != nil : monitor.samples > 0 { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                if index == 0 { XCTAssertNotNil(monitor.previous, "No Today display tick") }
                else { XCTAssertGreaterThan(monitor.samples, 0, "Missing Today to Week display interval") }
            }
        }
        #if DEBUG
        print("TODAY_DEPTH", peak)
        StackBudget.verify(peak)
        #endif
        window.isHidden = true
        window.rootViewController = nil
        previous?.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(500))
        PerformanceFixture.checkpoint("navigation", total, "after")
        print("PLFRAMES \(monitor.samples) \(monitor.longest * 1000)")
        print("PLDONE transitions \(total)")
    }
}


///
/// Frame monitor
///
/// @section    Purpose
///     Observe frame timing during repeated presentation
///
@MainActor
private final class FrameMonitor: NSObject {
    var previous: CFTimeInterval?
    var samples = 0
    var longest: CFTimeInterval = 0

    ///
    /// @fcn        FrameMonitor.tick(_:)
    /// @brief      Handle tick for FrameMonitor
    /// @details    Sets `longest` and `previous` before returning
    ///
    /// @param[in]  link  Link (CADisplayLink)
    ///
    /// @return     (Void) No return value
    ///
    @objc func tick(_ link: CADisplayLink) {
        if let previous {
            longest = max(longest, link.timestamp - previous)
            samples += 1
        }
        previous = link.timestamp
    }
}
