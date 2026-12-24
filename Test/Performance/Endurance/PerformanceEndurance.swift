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
