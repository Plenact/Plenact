// -------------------------------------------------------------------------------------------------
// @file       AppReturnTests.swift
// @brief      Monotonic background-return policy, editor protection and native viewport resets
// @details    Uses synthetic clocks, isolated defaults and an automated-Simulator window only
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import XCTest
@testable import Plenact


///
/// Verifies that timeout navigation never replaces open work or changes shared records
///
/// @section    Purpose
///     Exercise five-minute boundaries without real waiting and scroll resets against native views
///
@MainActor
final class AppReturnTests: XCTestCase
{
    #if DEBUG
    ///
    /// @fcn        AppReturnTests.testTodayCardDisplaySettings
    /// @brief      Verify text and controls at the rendered Card heading in Today covers
    /// @details    Exercise Focus and the two pinned list routes using a size distinct from the simulator
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window setup, presentation or heading discovery fails
    ///
    func testTodayCardDisplaySettings() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }

        defer { CardDetailView.displayProbe = nil }
        let week = DatedPlanningWeek.make(for: .now, calendar: .current)
        for (index, title) in ["Focus", "On the Table", "In the Queue"].enumerated() {
            let card = KanbanCard(id: 8000 + index, word: "Read me", listTitle: title, checklists: [])
            let list = KanbanList(id: 71, title: PlanningDate.weekdayTitle(.now), cards: [card])
            var collection = PersonalCollection(title: title, kind: .list)
            collection.lists[0].cards = [card]
            let access = PlanningCalendarAccess(document: PlanningCalendarDocument(
                currentWeekKey: week.startKey, firstWeekday: Calendar.current.firstWeekday, weeks: [week]),
                library: [collection], saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {},
                openLibraryCard: { _ in }, saveLibrary: { _ in false })
            var home = TodayHomeView(
                lists: .constant([list]), archivedLists: .constant([]), savedCardIDs: .constant([]),
                profile: LocalProfile(displayName: "Alan"), onSaveProfile: { _ in }, onRemoveProfile: {},
                onAddCard: { _, _, _, _, _, _ in }, onAddCapture: { _ in false },
                onToggleCardCompletion: { _, _ in }, onOpenBoardList: { _ in },
                onOpenBoardCard: { _, _ in }, onArchiveCard: { _ in false },
                onDeleteCard: { _ in false }, onArchiveList: { _ in false },
                onDeleteList: { _ in false }, quickCreateRequest: 0
            )
            home.seedPresentationForTesting(card: card, shortcut: index == 0 ? nil :
                WorkspaceListReference(ownerID: collection.id, listID: collection.lists[0].id))
            var observed: (DynamicTypeSize, ControlSize)?
            CardDetailView.displayProbe = { id, size, controls in
                if id == card.id { observed = (size, controls) }
            }
            let host = UIHostingController(rootView: home.environmentObject(TodayWelcomeCue())
                .environment(\.planningCalendarAccess, access)
                .environment(\.testPinnedCardID, card.id)
                .environment(\.dynamicTypeSize, .accessibility2)
                .environment(\.controlSize, .large))
            window.rootViewController = host
            window.makeKeyAndVisible()
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(75))
                if observed != nil { break }
            }
            let result = try XCTUnwrap(observed, title)
            XCTAssertEqual(result.0, .accessibility2, title)
            XCTAssertEqual(result.1, .large, title)
            host.dismiss(animated: false)
            window.rootViewController = nil
        }
    }


    ///
    /// @fcn        AppReturnTests.testTodayAccountFitsAtMaximumTextSize
    /// @brief      Keep Account reachable at the largest saved text size
    /// @details    Host Today with a populated Focus list and measure the Account button against the window
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window setup, layout or account discovery fails
    ///
    func testTodayAccountFitsAtMaximumTextSize() async throws
    {
        var account: CGRect?
        TodayHomeView.accountFrameProbe = { account = $0 }
        defer { TodayHomeView.accountFrameProbe = nil }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }

        let list = KanbanList(id: 71, title: PlanningDate.weekdayTitle(.now), cards: [
            KanbanCard(id: 7101, word: "Morning Starbucks Pow-wow", listTitle: PlanningDate.weekdayTitle(.now), checklists: [])
        ])
        let home = TodayHomeView(
            lists: .constant([list]), archivedLists: .constant([]), savedCardIDs: .constant([]),
            profile: LocalProfile(displayName: "Alan"), onSaveProfile: { _ in }, onRemoveProfile: {},
            onAddCard: { _, _, _, _, _, _ in }, onAddCapture: { _ in false },
            onToggleCardCompletion: { _, _ in }, onOpenBoardList: { _ in },
            onOpenBoardCard: { _, _ in }, onArchiveCard: { _ in false },
            onDeleteCard: { _ in false }, onArchiveList: { _ in false },
            onDeleteList: { _ in false }, quickCreateRequest: 0
        ).environmentObject(TodayWelcomeCue())
        let host = UIHostingController(rootView: home.dynamicTypeSize(.accessibility5))
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(600))
        host.view.layoutIfNeeded()
        let frame = try XCTUnwrap(account)
        XCTAssertGreaterThanOrEqual(frame.width, 44)
        XCTAssertGreaterThanOrEqual(frame.height, 44)
        XCTAssertTrue(window.bounds.inset(by: window.safeAreaInsets).contains(frame), "\(frame) in \(window.bounds)")
    }
    #endif


    ///
    /// @fcn        AppReturnTests.testHostedTodayToolbar
    /// @brief      Exercise the selected Today tab in a live SwiftUI hierarchy
    /// @details    Day adds a navigation stack inside the tab and a second tap removes it
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window setup or waiting for SwiftUI updates fails
    ///
    func testHostedTodayToolbar() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }

        let list = KanbanList(id: 71, title: PlanningDate.weekdayTitle(.now), cards: [])
        let home = TodayHomeView(
            lists: .constant([list]), archivedLists: .constant([]), savedCardIDs: .constant([]),
            profile: nil, onSaveProfile: { _ in }, onRemoveProfile: {},
            onAddCard: { _, _, _, _, _, _ in }, onAddCapture: { _ in false },
            onToggleCardCompletion: { _, _ in }, onOpenBoardList: { _ in },
            onOpenBoardCard: { _, _ in }, onArchiveCard: { _ in false },
            onDeleteCard: { _ in false }, onArchiveList: { _ in false },
            onDeleteList: { _ in false }, quickCreateRequest: 0
        ).environmentObject(TodayWelcomeCue())
        let host = UIHostingController(rootView: home.environment(\.todayToolbarRequest, 0))
        window.rootViewController = host
        window.makeKeyAndVisible()

        ///
        /// @fcn        AppReturnTests.testHostedTodayToolbar.stackCount(_:)
        /// @brief      Count native navigation stacks in the mounted tab
        /// @details    Include children owned by SwiftUI containers
        ///
        /// @param[in]  controller  Current container
        ///
        /// @return     (Int) Number of navigation stacks
        ///
        func stackCount(_ controller: UIViewController) -> Int
        {
            (controller is UINavigationController ? 1 : 0) + controller.children.map(stackCount).reduce(0, +)
        }


        try await Task.sleep(for: .milliseconds(400))
        let baseline = stackCount(host)
        XCTAssertGreaterThan(baseline, 0)
        host.rootView = home.environment(\.todayToolbarRequest, 1)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertGreaterThan(stackCount(host), baseline)
        XCTAssertNil(host.presentedViewController)
        host.rootView = home.environment(\.todayToolbarRequest, 2)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(stackCount(host), baseline)
    }


    ///
    /// Hosts a Week with a writable list target
    ///
    /// @section    Purpose
    ///     Mirror the root workspace binding while keeping all changes local to the test
    ///
    private struct ToolbarWeek: View
    {
        let lists: [KanbanList]
        let defaults: UserDefaults
        let viewed: (Int) -> Void
        @State private var target: Int? = 88

        ///
        /// @fcn        AppReturnTests.ToolbarWeek.body
        /// @brief      Mount the Week with isolated viewport settings
        /// @details    Report visible list changes and reject edits
        ///
        /// @return     (some View) the Week under test
        ///
        var body: some View
        {
            ContentView(lists: .constant(lists), boardTargetListID: $target,
                        onListViewed: viewed, onListsChanged: { _ in XCTFail("Unexpected edit") },
                        retainedAttachmentLists: { [] }, viewportDefaults: defaults)
        }
    }


    ///
    /// @fcn        AppReturnTests.testHostedWeekToolbar
    /// @brief      Return from a custom list before opening Day
    /// @details    Change the Week request in place and observe its native presentation
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window setup or waiting for SwiftUI updates fails
    ///
    func testHostedWeekToolbar() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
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

        let today = KanbanList(id: 71, title: PlanningDate.weekdayTitle(.now), cards: [])
        let extra = KanbanList(id: 88, title: "Extra", cards: [])
        var viewed: Int?
        let board = ToolbarWeek(lists: [extra, today], defaults: defaults) { viewed = $0 }
        let host = UIHostingController(rootView: board.environment(\.weekToolbarRequest, 0))
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(viewed, extra.id)
        host.rootView = board.environment(\.weekToolbarRequest, 1)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertNil(host.presentedViewController)
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(viewed, today.id)
        host.rootView = board.environment(\.weekToolbarRequest, 2)
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertNotNil(host.presentedViewController)
    }


    ///
    /// @fcn        AppReturnTests.testTodayToolbarShortcut
    /// @brief      Verify the Today and Day toggle and both side pages
    /// @details    A single tap from either side must stop at the center
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testTodayToolbarShortcut()
    {
        XCTAssertEqual(ToolbarShortcut.today(space: .pre, showingDay: false), .returnHome)
        XCTAssertEqual(ToolbarShortcut.today(space: .post, showingDay: false), .returnHome)
        XCTAssertEqual(ToolbarShortcut.today(space: .today, showingDay: false), .openDay)
        XCTAssertEqual(ToolbarShortcut.today(space: .today, showingDay: true), .returnHome)
    }


    ///
    /// @fcn        AppReturnTests.testWeekToolbarShortcut
    /// @brief      Verify that Week opens Day only for a known centered today
    /// @details    Include extra lists between and after weekdays and missing targets
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testWeekToolbarShortcut()
    {
        let today = 12
        for id in [11, 9001, today, 13, 9002] {
            XCTAssertEqual(ToolbarShortcut.week(centered: id, today: today),
                           id == today ? .openDay : .returnHome)
        }
        XCTAssertEqual(ToolbarShortcut.week(centered: nil, today: today), .returnHome)
        XCTAssertEqual(ToolbarShortcut.week(centered: today, today: nil), .returnHome)
        XCTAssertEqual(ToolbarShortcut.week(centered: nil, today: nil), .returnHome)
    }


    ///
    /// @fcn        AppReturnTests.testManualWeekOpeningUsesLeftmostActiveList
    /// @brief      Verify manual week opening uses leftmost active list
    /// @details    Manual completion follows visual order, not weekday mappings or today's date
    ///             Manual completion follows visual order, not weekday mappings or today's date
    ///
    /// @return     (Void) no return value
    ///
    func testManualWeekOpeningUsesLeftmostActiveList()
    {
        let date = Date(timeIntervalSince1970: 1_793_016_000)           /* Date used by this operation */
        var week =                                                      /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: .current)
        var archived =                                                  /* Archived records or state   */
            KanbanList(id: 9000, title: "Archived", cards: [])

        archived.isArchived = true
        week.collection.lists.insert(KanbanList(id: 9001, title: "Undated first", cards: []), at: 0)
        week.collection.lists.insert(archived, at: 0)

        let opening =                                           /* Prepared explicit Week navigation */
            ManualWeekOpening(week: week, replaced: true)

        XCTAssertEqual(opening.firstListID, 9001)
        XCTAssertEqual(opening.title, "Week replaced")
        XCTAssertNotEqual(opening.firstListID, week.dayListIDs.sorted { $0.key < $1.key }.first?.value)
        week.collection.lists = []
        XCTAssertNil(ManualWeekOpening(week: week, replaced: false).firstListID)
    }


    ///
    /// @fcn        AppReturnTests.testManualWeekCompletionScope
    /// @brief      Verify manual week completion scope
    /// @details    Ordinary additive edits and day templates must not trigger Week completion
    ///             navigation Ordinary additive edits and day templates must not trigger Week
    ///             completion navigation
    ///
    /// @return     (Void) no return value
    ///
    func testManualWeekCompletionScope()
    {
        let week =                                                      /* Synthetic week fixture */
            DatedPlanningWeek.make(for: .now, calendar: .current)

        XCTAssertEqual(ManualWeekOpening.completion(week: week, kind: .week,
            mode: .add, hadBaseline: false)?.title, "Week created")
        XCTAssertEqual(ManualWeekOpening.completion(week: week, kind: .week,
            mode: .replace, hadBaseline: true)?.title, "Week replaced")
        XCTAssertNil(ManualWeekOpening.completion(week: week, kind: .week,
            mode: .add, hadBaseline: true))
        XCTAssertNil(ManualWeekOpening.completion(week: week, kind: .day,
            mode: .replace, hadBaseline: true))
        XCTAssertNil(ManualWeekOpening.completion(week: week, kind: .day,
            mode: .add, hadBaseline: false))
    }


    ///
    /// @fcn        AppReturnTests.testManualWeekOpeningResetsOnlyItsViewport
    /// @brief      Verify manual week opening resets only its viewport
    /// @details    A destination not yet mounted reads the new top position without resetting
    ///             another owner A destination not yet mounted reads the new top position without
    ///             resetting another owner
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testManualWeekOpeningResetsOnlyItsViewport() throws
    {
        let domain =                                                            /* Lookup or storage namespace       */
            "Plenact.Tests.ManualWeek." + UUID().uuidString
        let defaults =                                                          /* Preference store under test       */
            try XCTUnwrap(UserDefaults(suiteName: domain))
        let week =                                                              /* Synthetic week fixture            */
            DatedPlanningWeek.make(for: .now, calendar: .current)
        let opening =                                                           /* Prepared explicit Week navigation */
            ManualWeekOpening(week: week, replaced: true)
        let memory =                                                            /* Owner-scoped viewport state       */
            BoardViewportMemory(owner: week.id.uuidString, defaults: defaults)
        let other =                                                             /* Independent comparison value      */
            BoardViewportMemory(owner: "other", defaults: defaults)

        defer { defaults.removePersistentDomain(forName: domain) }

        memory.record(450, for: "horizontal")
        memory.record(780, for: "list")
        memory.state.gallery = true
        memory.state.scale = 0.65

        memory.flush()
        other.record(333, for: "horizontal")
        other.flush()
        opening.resetViewport(in: defaults)

        let reopened =                                                          /* Instance reloaded from storage */
            BoardViewportMemory(owner: week.id.uuidString, defaults: defaults)
        let retained =                                                          /* State retained for recovery    */
            BoardViewportMemory(owner: "other", defaults: defaults)

        XCTAssertEqual(reopened.state.visibleListID, opening.firstListID)
        XCTAssertTrue(reopened.state.offsets.values.allSatisfy { $0 == 0 })
        XCTAssertFalse(reopened.state.gallery)
        XCTAssertEqual(reopened.state.scale, 0.65)
        XCTAssertEqual(retained.state.offsets["horizontal"], 333)
    }


    ///
    /// @fcn        AppReturnTests.testRootNavigationValueSize
    /// @brief      Verify root navigation value size
    /// @details    Measure root navigation value sizes without mounting or importing a workspace
    ///             Measure root navigation value sizes without mounting or importing a workspace
    ///
    /// @return     (Void) no return value
    ///
    func testRootNavigationValueSize()
    {
        let bodyBytes       = MemoryLayout<AppRootView.Body>.size       /* Root view value size       */
        let navigationBytes =                                           /* Navigation view value size */
            MemoryLayout.size(ofValue: AppRootView().navigationContent)

        print("ROOT_BODY_BYTES", bodyBytes)
        print("ROOT_NAVIGATION_BYTES", navigationBytes)
        // Previously 19,944 and 18,187 bytes, repeatedly copied through the root builders
        XCTAssertLessThan(bodyBytes, 8_192)
        XCTAssertLessThan(navigationBytes, 8_192)
    }


    ///
    /// @fcn        AppReturnTests.testTodayQuickAddPreviewWaitsForRevealAndReturnsAfterIdle
    /// @brief      Verify today quick add preview waits for reveal and returns after idle
    /// @details    Start the quick-add preview after reveal, then return once at 1.5 seconds unless
    ///             cancelled Start the quick-add preview after reveal, then return once at 1.5
    ///             seconds unless cancelled
    ///
    /// @return     (Void) no return value
    ///
    func testTodayQuickAddPreviewWaitsForRevealAndReturnsAfterIdle()
    {
        let now      = ContinuousClock.now      /* Synthetic monotonic time        */
        var overview = DailyWeekOverview()      /* Shared transient preview policy */

        overview.arm(delay: .milliseconds(1500), waitsForCreatedContent: true)
        XCTAssertNil(overview.begin(at: now, contentRevealed: false))

        let visible = now.advanced(by: .seconds(2))                             /* Card has scrolled into view */
        let request = overview.begin(at: visible, contentRevealed: true)!

        XCTAssertFalse(overview.consume(request, at: visible.advanced(by: .milliseconds(1499))))
        XCTAssertTrue(overview.consume(request, at: visible.advanced(by: .milliseconds(1500))))
        XCTAssertFalse(overview.consume(request, at: visible.advanced(by: .seconds(3))))

        overview.arm(delay: .milliseconds(1500), waitsForCreatedContent: true)

        let cancelled = overview.begin(at: now)!

        overview.cancel()
        XCTAssertFalse(overview.consume(cancelled, at: now.advanced(by: .seconds(3))))
        overview.arm()
        XCTAssertFalse(overview.waitsForCreatedContent)
        XCTAssertEqual(overview.returnDelay, DailyWeekOverview.delay)
        XCTAssertNotNil(overview.begin(at: now, contentRevealed: false))
        XCTAssertFalse(overview.consume(cancelled, at: now.advanced(by: .seconds(3))))
    }


    ///
    /// @fcn        AppReturnTests.testDailyOverviewDeadlineAndCancellation
    /// @brief      Verify daily overview deadline and cancellation
    /// @details    Verify visible-time boundaries, permanent cancellation and stale timer rejection
    ///             Verify visible-time boundaries, permanent cancellation and stale timer rejection
    ///
    /// @return     (Void) no return value
    ///
    func testDailyOverviewDeadlineAndCancellation()
    {
        let now      = ContinuousClock.now      /* Current reference instant   */
        var overview = DailyWeekOverview()      /* Overview comparison fixture */

        overview.arm()

        let first = overview.id!        /* First comparison value */

        XCTAssertFalse(overview.consume(first, at: now.advanced(by: .seconds(30))))
        XCTAssertEqual(overview.begin(at: now), first)
        XCTAssertNil(overview.begin(at: now.advanced(by: .seconds(1))))
        XCTAssertFalse(overview.consume(first, at: now.advanced(by: .milliseconds(1249))))
        XCTAssertTrue(overview.consume(first, at: now.advanced(by: .milliseconds(1250))))
        XCTAssertFalse(overview.consume(first, at: now.advanced(by: .seconds(4))))
        overview.arm()
        overview.cancel()
        XCTAssertNil(overview.begin(at: now))
        overview.arm()

        let second = overview.begin(at: now)!           /* Second comparison value */

        XCTAssertFalse(overview.consume(first, at: now.advanced(by: .seconds(4))))
        overview.cancel()
        XCTAssertFalse(overview.consume(second, at: now.advanced(by: .seconds(4))))
    }


    ///
    /// @fcn        AppReturnTests.testDailyOverviewObservesOnlyItsOwnWindow
    /// @brief      Verify daily overview observes only its own window
    /// @details    Observe typing only in the owning scene, then detach without affecting controls
    ///             Observe typing only in the owning scene, then detach without affecting controls
    ///
    /// @return     (Void) no return value
    ///
    func testDailyOverviewObservesOnlyItsOwnWindow()
    {
        let window     =                                                        /* Synthetic scene window */
            UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 600))
        let controller = DailyOverviewProbe.Controller()                        /* Native view controller */

        window.rootViewController = controller
        window.isHidden = false

        defer
        {
            controller.disconnect()

            window.isHidden = true
            window.rootViewController = nil
        }

        let field =                                                             /* Native input field */
            UITextField(frame: CGRect(x: 0, y: 0, width: 100, height: 40))

        controller.view.addSubview(field)

        var interactions = 0    /* Interactions comparison fixture */

        controller.configure(armed: true)
        {
            interactions += 1
        }
        XCTAssertTrue(controller.observer.view === window)
        XCTAssertFalse(controller.observer.cancelsTouchesInView)
        XCTAssertFalse(controller.observer.delaysTouchesBegan)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: UITextField())
        XCTAssertEqual(interactions, 0)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: field)
        XCTAssertEqual(interactions, 1)
        controller.configure(armed: false, interaction: {})
        XCTAssertNil(controller.observer.view)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: field)
        XCTAssertEqual(interactions, 1)
    }


    ///
    /// @fcn        AppReturnTests.testDailyOverviewFadeRespectsReduceMotion
    /// @brief      Verify daily overview fade respects reduce motion
    /// @details    Reduce Motion switches directly and cancellation removes transient visuals
    ///             Reduce Motion switches directly and cancellation removes transient visuals
    ///
    /// @return     (Void) no return value
    ///
    func testDailyOverviewFadeRespectsReduceMotion()
    {
        let fade     = DailyOverviewFade()      /* Fade comparison fixture */
        var selected = false                    /* Current selection       */

        fade.transition(in: nil, reduceMotion: true)
        {
            selected = true
        }
        XCTAssertTrue(selected)
        XCTAssertNil(fade.overlay)
        fade.cancel()
        XCTAssertNil(fade.overlay)
    }


    ///
    /// @fcn        AppReturnTests.testFreshActivationAndShortReturnPreserveContext
    /// @brief      A new process and a short Home-screen interval issue no browsing reset
    /// @details    Checks `session.becameActive` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testFreshActivationAndShortReturnPreserveContext()
    {
        let now     = ContinuousClock.now       /* Current reference instant */
        var session = AppReturnSession()        /* Current operation session */

        XCTAssertFalse(session.becameActive(at: now, protected: false, destination: .lists))
        session.leftForBackground(at: now, protected: false)
        XCTAssertFalse(session.becameActive(
            at: now.advanced(by: .seconds(299)),
            protected: false, destination: .lists))
        XCTAssertFalse(session.becameActive(
            at: now.advanced(by: .seconds(900)),
            protected: false, destination: .lists))
    }


    ///
    /// @fcn        AppReturnTests.testTimeoutIsConsumedOnceAndDuplicateDepartureDoesNotExtendIt
    /// @brief      The five-minute boundary resets exactly once; repeated lifecycle events keep the
    ///             first timestamp
    /// @details    Checks `session.becameActive` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testTimeoutIsConsumedOnceAndDuplicateDepartureDoesNotExtendIt()
    {
        let now     = ContinuousClock.now       /* Current reference instant */
        var session = AppReturnSession()        /* Current operation session */

        session.leftForBackground(at: now, protected: false)
        session.leftForBackground(at: now.advanced(by: .seconds(240)), protected: false)
        XCTAssertTrue(session.becameActive(
            at: now.advanced(by: .seconds(300)),
            protected: false, destination: .lists))
        XCTAssertFalse(session.becameActive(
            at: now.advanced(by: .seconds(360)),
            protected: false, destination: .lists))
        session.leftForBackground(at: now.advanced(by: .seconds(400)), protected: false)
        XCTAssertTrue(session.becameActive(
            at: now.advanced(by: .seconds(1500)),
            protected: false, destination: .lists))
    }


    ///
    /// @fcn        AppReturnTests.testOpenWorkOverridesTimeoutAtEitherLifecycleBoundary
    /// @brief      An open item/editor before or after suspension prevents reset, including long
    ///             absences
    /// @details    Checks `session.becameActive` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testOpenWorkOverridesTimeoutAtEitherLifecycleBoundary()
    {
        let now = ContinuousClock.now           /* Current reference instant */

        for (departure, arrival) in [(true, false), (false, true), (true, true)]
        {
            var session = AppReturnSession()    /* Current operation session */

            session.leftForBackground(at: now, protected: departure)
            XCTAssertFalse(session.becameActive(
                at: now.advanced(by: .seconds(86400)),
                protected: arrival, destination: .lists))
            session.leftForBackground(at: now.advanced(by: .seconds(86401)), protected: false)
            XCTAssertTrue(session.becameActive(
                at: now.advanced(by: .seconds(86701)),
                protected: false, destination: .lists))
        }
    }


    ///
    /// @fcn        AppReturnTests.testTimedReturnPreservesWeekAndTodayButStillResetsOtherTabs
    /// @brief      Background timeouts never turn ordinary Week returns into explicit navigation
    /// @details    Checks the five-minute boundary and longer intervals without real waiting
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testTimedReturnPreservesWeekAndTodayButStillResetsOtherTabs()
    {
        let now = ContinuousClock.now
        for seconds in [300, 900, 3600]
        {
            for destination in [AppDestination.today, .board, .lists, .saved]
            {
                var session = AppReturnSession()
                session.leftForBackground(at: now, protected: false)
                let reset = session.becameActive(at: now.advanced(by: .seconds(seconds)),
                    protected: false, destination: destination)
                XCTAssertEqual(reset, destination == .lists || destination == .saved)
                XCTAssertFalse(session.hasBackgroundDeparture)
                XCTAssertFalse(session.becameActive(at: now.advanced(by: .seconds(seconds + 1)),
                    protected: false, destination: destination))
            }
        }
    }


    ///
    /// @fcn        AppReturnTests.testWeekResetUsesStoredFirstDayBeforeUndatedOrReorderedLists
    /// @brief      Respect Monday/Sunday boundaries and available dated Lists without changing
    ///             content
    /// @details    Checks `AppReturnSession.firstListID` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Missing fixture date or day mapping
    ///
    func testWeekResetUsesStoredFirstDayBeforeUndatedOrReorderedLists() throws
    {
        let date = Date(timeIntervalSince1970: 1793620800)      /* Date used by this operation */

        for firstWeekday in [1, 2]
        {
            var calendar = Calendar(identifier: .gregorian)     /* Date calculation calendar */

            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
            calendar.firstWeekday = firstWeekday

            let week    =                                                       /* Synthetic week fixture   */
                DatedPlanningWeek.make(for: date, calendar: calendar)
            let first   = try XCTUnwrap(week.dayListIDs[week.startKey])         /* First comparison value   */
            let undated =                                                       /* Undated List example     */
                KanbanList(id: 900, title: "Undated", cards: [])
            let visible =                                                       /* Current visibility state */
                [undated] + week.collection.lists.reversed()

            XCTAssertEqual(AppReturnSession.firstListID(in: week, lists: visible), first)

            let remaining = visible.filter { $0.id != first }           /* Entries still to process */

            XCTAssertNotEqual(AppReturnSession.firstListID(in: week, lists: remaining), undated.id)
            XCTAssertEqual(AppReturnSession.firstListID(in: nil, lists: [undated]), undated.id)
            XCTAssertNil(AppReturnSession.firstListID(in: week, lists: []))
        }
    }


    ///
    /// @fcn        AppReturnTests.testDailyOpeningIsOncePerLocalDayAcrossNewStoreInstances
    /// @brief      First eligible opening claims the day; later launches on that day retain normal
    ///             startup behavior
    /// @details    Checks `AppDailyOpening.claim`, `reopened.string` and `reopened.data` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference or date fixture failure
    ///
    func testDailyOpeningIsOncePerLocalDayAcrossNewStoreInstances() throws
    {
        let domain   =                                          /* Lookup or storage namespace */
            "Plenact.DailyOpeningTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        defer { defaults.removePersistentDomain(forName: domain) }

        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        let date   =                                                                    /* Date used by this operation     */
            try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-07T18:00:00Z"))
        let source = Data([0, 255, 1])                                                  /* Source value for this operation */

        defaults.set(source, forKey: "syntheticUserData")
        XCTAssertTrue(AppDailyOpening.claim(at: date, calendar: calendar, protected: false, targetAvailable: true, defaults: defaults))

        let reopened =                                          /* Instance reloaded from storage */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        XCTAssertFalse(AppDailyOpening.claim(at: date.addingTimeInterval(3600), calendar: calendar,
            protected: false, targetAvailable: true, defaults: reopened))
        XCTAssertEqual(reopened.string(forKey: AppDailyOpening.key), "2026-11-07")
        XCTAssertEqual(reopened.data(forKey: "syntheticUserData"), source)
        XCTAssertNotEqual(AppDailyOpening.domain, Bundle.main.bundleIdentifier)
    }


    ///
    /// @fcn        AppReturnTests.testDailyOpeningChangesAtLocalMidnightNotUTCMidnight
    /// @brief      Use the phone's local calendar day and permit exactly one opening after midnight
    /// @details    Checks `AppDailyOpening.claim` and `defaults.string` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference or date fixture failure
    ///
    func testDailyOpeningChangesAtLocalMidnightNotUTCMidnight() throws
    {
        let domain   =                                          /* Lookup or storage namespace */
            "Plenact.DailyBoundaryTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        defer { defaults.removePersistentDomain(forName: domain) }

        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        let formatter = ISO8601DateFormatter()                          /* Date or value formatter    */
        let before    =                                                 /* State before the operation */
            try XCTUnwrap(formatter.date(from: "2026-11-08T05:59:59Z"))
        let after     = before.addingTimeInterval(1)                    /* State after the operation  */

        XCTAssertTrue(AppDailyOpening.claim(at: before, calendar: calendar, protected: false, targetAvailable: true, defaults: defaults))
        XCTAssertEqual(defaults.string(forKey: AppDailyOpening.key), "2026-11-07")
        XCTAssertTrue(AppDailyOpening.claim(at: after, calendar: calendar, protected: false, targetAvailable: true, defaults: defaults))
        XCTAssertEqual(defaults.string(forKey: AppDailyOpening.key), "2026-11-08")
        XCTAssertFalse(AppDailyOpening.claim(at: after.addingTimeInterval(300), calendar: calendar,
            protected: false, targetAvailable: true, defaults: defaults))
    }


    ///
    /// @fcn        AppReturnTests.testProtectedOrUnavailableMorningIsDeferredWithoutClaimingTheDay
    /// @brief      Open work and missing target Lists prevent daily navigation without consuming
    ///             its later opportunity
    /// @details    Checks `AppDailyOpening.claim` and `defaults.object` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference failure
    ///
    func testProtectedOrUnavailableMorningIsDeferredWithoutClaimingTheDay() throws
    {
        let domain   =                                          /* Lookup or storage namespace */
            "Plenact.DeferredDailyTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        defer { defaults.removePersistentDomain(forName: domain) }

        let date = Date(timeIntervalSince1970: 1794074400)      /* Date used by this operation */

        for (protected, available) in [(true, true), (false, false), (true, false)]
        {
            XCTAssertFalse(AppDailyOpening.claim(at: date, calendar: .current,
                protected: protected, targetAvailable: available, defaults: defaults))
            XCTAssertNil(defaults.object(forKey: AppDailyOpening.key))
        }
        XCTAssertTrue(AppDailyOpening.claim(at: date, calendar: .current,
            protected: false, targetAvailable: true, defaults: defaults))
    }


    ///
    /// @fcn        AppReturnTests.testRepeatedDSTHourDoesNotCreateAnotherDailyOpening
    /// @brief      Repeated local clock times during fall-back remain one calendar day
    /// @details    Checks `AppDailyOpening.claim` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference or date fixture failure
    ///
    func testRepeatedDSTHourDoesNotCreateAnotherDailyOpening() throws
    {
        let domain   =                                          /* Lookup or storage namespace */
            "Plenact.DailyDSTTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        defer { defaults.removePersistentDomain(forName: domain) }

        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        let formatter = ISO8601DateFormatter()                          /* Date or value formatter          */
        let first     =                                                 /* First comparison value           */
            try XCTUnwrap(formatter.date(from: "2026-11-01T06:30:00Z"))
        let repeated  =                                                 /* Result of the repeated operation */
            try XCTUnwrap(formatter.date(from: "2026-11-01T07:30:00Z"))

        XCTAssertTrue(AppDailyOpening.claim(at: first, calendar: calendar, protected: false, targetAvailable: true, defaults: defaults))
        XCTAssertFalse(AppDailyOpening.claim(at: repeated, calendar: calendar,
            protected: false, targetAvailable: true, defaults: defaults))
    }


    ///
    /// @fcn        AppReturnTests.testViewportResetPreservesOtherOwnersAndPresentation
    /// @brief      Reset offsets without touching zoom, presentation, another Board or shared user
    ///             data
    /// @details    Checks that `restored.state.panoramic` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference setup failure
    ///
    func testViewportResetPreservesOtherOwnersAndPresentation() throws
    {
        let domain   =                                          /* Lookup or storage namespace */
            "Plenact.ReturnViewportTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))

        defer { defaults.removePersistentDomain(forName: domain) }

        let bytes = Data([0, 1, 255])           /* Serialized or original bytes */

        defaults.set(bytes, forKey: "syntheticUserRecord")

        let memory =                                                    /* Owner-scoped viewport state */
            BoardViewportMemory(owner: "week", defaults: defaults)

        memory.state.scale = 0.7
        memory.state.panoramic = true
        memory.state.presentation = "standard"
        memory.state.visibleListID = 17
        memory.state.offsets = ["horizontal": 470, "list:17": 920]

        memory.flush()

        let other =                                                     /* Independent comparison value */
            BoardViewportMemory(owner: "personal", defaults: defaults)

        other.record(810, for: "horizontal")
        other.flush()

        let retained = defaults.data(forKey: other.key)         /* State retained for recovery */

        memory.resetScrollOffsets()

        let restored =                                                  /* Recovered state under review */
            BoardViewportMemory(owner: "week", defaults: defaults)

        XCTAssertEqual(restored.state.offsets, ["horizontal": 0, "list:17": 0])
        XCTAssertEqual(restored.state.scale, 0.7)
        XCTAssertTrue(restored.state.panoramic)
        XCTAssertEqual(restored.state.presentation, "standard")
        XCTAssertEqual(restored.state.visibleListID, 17)
        XCTAssertEqual(defaults.data(forKey: other.key), retained)
        XCTAssertEqual(defaults.data(forKey: "syntheticUserRecord"), bytes)
    }


    ///
    /// @fcn        AppReturnTests.testResetRepositionsMountedNativeScrollViews
    /// @brief      A reset updates real mounted scrollers, not only their retained offset
    ///             dictionaries
    /// @details    Checks `offset` and `memory.state.offsets` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Scene, scroll-discovery or isolated-storage failure
    ///
    func testResetRepositionsMountedNativeScrollViews() async throws
    {
        let domain   =                                                  /* Lookup or storage namespace */
            "Plenact.ReturnScrollTests." + UUID().uuidString
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))
        let scene    =                                                  /* Owning window scene         */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window            */

        defer
        {
            defaults.removePersistentDomain(forName: domain)
            previous?.makeKeyAndVisible()
        }
        for horizontal in [false, true]
        {
            let memory =        /* Owner-scoped viewport state */
                BoardViewportMemory(owner: horizontal ? "horizontal" : "vertical", defaults: defaults)

            memory.record(470, for: "position")
            memory.flush()

            ///
            /// @fcn        AppReturnTests.testResetRepositionsMountedNativeScrollViews.screen(_:)
            /// @brief      Build the hosted screen used by the navigation regression test
            /// @details    Build the hosted screen used by the navigation regression test
            ///
            /// @param[in]  request  Request supplied to this operation
            ///
            /// @return     (some View) view displaying the current content and controls
            ///
            func screen(_ request: Int) -> some View
            {
                ScrollView(horizontal ? .horizontal : .vertical)
                {
                    Color.gray.frame(width: horizontal ? 2200 : 220, height: horizontal ? 120 : 3000)
                        .background(BoardViewportScrollProbe(memory: memory, key: "position", horizontal: horizontal))
                }
                .frame(width: 260, height: 230)
                .environment(\.appReturnResetRequest, request)
            }


            let host   = UIHostingController(rootView: screen(0))       /* Synthetic SwiftUI host */
            let window = UIWindow(windowScene: scene)                   /* Synthetic scene window */

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host

            window.makeKeyAndVisible()
            defer
            {
                window.isHidden = true
                window.rootViewController = nil
            }
            try await Task.sleep(for: .milliseconds(300))
            host.view.layoutIfNeeded()

            ///
            /// @fcn        AppReturnTests.testResetRepositionsMountedNativeScrollViews.find(_:)
            /// @brief      Find the eligible scroll view in the hosted view hierarchy
            /// @details    Find the eligible scroll view in the hosted view hierarchy
            ///
            /// @param[in]  view  Native view whose hierarchy or gestures are inspected
            ///
            /// @return     (UIScrollView?) result produced from the current inputs and state
            ///
            func find(_ view: UIView) -> UIScrollView?
            {
                if let scroll = view as? UIScrollView,
                   horizontal ? scroll.contentSize.width > scroll.bounds.width + 1 : scroll.contentSize.height > scroll.bounds.height + 1
                {
                    return scroll
                }
                return view.subviews.lazy.compactMap(find).first
            }


            let scroll = try XCTUnwrap(find(host.view))         /* Native scroll view */

            ///
            /// @fcn        AppReturnTests.testResetRepositionsMountedNativeScrollViews.offset
            /// @brief      Read the inset-normalized scroll offset on the selected axis
            /// @details    Read the inset-normalized scroll offset on the selected axis
            ///
            /// @return     (CGFloat) result produced from the current inputs and state
            ///
            func offset() -> CGFloat
            {
                horizontal ? scroll.contentOffset.x + scroll.adjustedContentInset.left
                    : scroll.contentOffset.y + scroll.adjustedContentInset.top
            }


            XCTAssertEqual(offset(), 470, accuracy: 2)
            memory.resetScrollOffsets()

            host.rootView = screen(1)

            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(offset(), 0, accuracy: 2)
            scroll.setContentOffset(horizontal ? CGPoint(x: 530, y: 0) : CGPoint(x: 0, y: 530), animated: false)
            memory.flush()
            XCTAssertEqual(memory.state.offsets["position"] ?? -1, 530, accuracy: 2)
        }
    }


    ///
    /// @fcn        AppReturnTests.testWeekReturnResetsTheActualBoardToFirstListTop
    /// @brief      Retain both axes on ordinary Week return; honor explicit opening resets
    ///             afterward
    /// @details    Checks that `resetsWeek` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Scene, native scroll discovery or fixture failure
    ///
    func testWeekReturnResetsTheActualBoardToFirstListTop() async throws
    {
        let domain   =                                                          /* Lookup or storage namespace */
            "Plenact.ReturnBoardTests." + UUID().uuidString
        let defaults =                                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: domain))
        let owner    = UUID()                                                   /* Owning collection or Week   */
        let memory   =                                                          /* Owner-scoped viewport state */
            BoardViewportMemory(owner: owner.uuidString, defaults: defaults)

        memory.state.scale = 0.62
        memory.state.panoramic = true
        memory.state.presentation = "standard"

        memory.flush()

        let lists = (0..<5).map         /* Ordered List records */
        {
            index in

            KanbanList(id: index, title: "Day " + String(index), cards: (0..<30).map
            {
                KanbanCard(id: index * 100 + $0, word: "Synthetic Card " + String($0), listTitle:
                    "Day "
                 + String(index))
            })
        }
        let scene    =                                                  /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                     /* Synthetic scene window */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            defaults.removePersistentDomain(forName: domain)
            previous?.makeKeyAndVisible()
        }

        ///
        /// @fcn        AppReturnTests.testWeekReturnResetsTheActualBoardToFirstListTop.screen(_:target:)
        /// @brief      Build the hosted screen used by the navigation regression test
        /// @details    Build the hosted screen used by the navigation regression test
        ///
        /// @param[in]  request  Request supplied to this operation
        /// @param[in]  target   Target supplied to this operation
        ///
        /// @return     (some View) view displaying the current content and controls
        ///
        func screen(_ request: Int, target: Int? = nil) -> some View
        {
            ContentView(lists: .constant(lists), boardTitle: "Return test", onListsChanged: { _ in },
                personalCollectionID: owner, viewportDefaults: defaults)
                .environment(\.appReturnResetRequest, request)
                .environment(\.appReturnTargetListID, target)
        }


        ///
        /// @fcn        AppReturnTests.testWeekReturnResetsTheActualBoardToFirstListTop.scrolls(_:)
        /// @brief      Collect native scroll views from the hosted view hierarchy
        /// @details    Collect native scroll views from the hosted view hierarchy
        ///
        /// @param[in]  view  Native view whose hierarchy or gestures are inspected
        ///
        /// @return     ([UIScrollView]) result produced from the current inputs and state
        ///
        func scrolls(_ view: UIView) -> [UIScrollView]
        {
            ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrolls)
        }


        let host = UIHostingController(rootView: screen(0))     /* Synthetic SwiftUI host */

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(600))
        host.view.layoutIfNeeded()

        let horizontal = try XCTUnwrap(scrolls(host.view).first         /* Horizontal scrolling axis */
        {
            !($0 is UICollectionView) && $0.contentSize.width > $0.bounds.width + 100
        })
        let vertical = try XCTUnwrap(scrolls(host.view).first           /* Vertical comparison fixture */
        {
            $0 is UICollectionView && $0.contentSize.height > $0.bounds.height + 100
        })

        vertical.setContentOffset(CGPoint(x: vertical.contentOffset.x, y: 350 - vertical.adjustedContentInset.top), animated: false)
        try await Task.sleep(for: .milliseconds(400))
        horizontal.setContentOffset(CGPoint(x: 420 - horizontal.adjustedContentInset.left, y: horizontal.contentOffset.y), animated: false)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertGreaterThan(horizontal.contentOffset.x + horizontal.adjustedContentInset.left, 300)

        let horizontalBeforeReturn = horizontal.contentOffset.x + horizontal.adjustedContentInset.left
        let verticalBeforeReturn = vertical.contentOffset.y + vertical.adjustedContentInset.top
        var session = AppReturnSession()
        let departure = ContinuousClock.now
        session.leftForBackground(at: departure, protected: false)
        let resetsWeek = session.becameActive(at: departure.advanced(by: .seconds(600)),
            protected: false, destination: .board)
        XCTAssertFalse(resetsWeek)
        host.rootView = screen(resetsWeek ? 1 : 0)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(horizontal.contentOffset.x + horizontal.adjustedContentInset.left,
            horizontalBeforeReturn, accuracy: 4)
        XCTAssertEqual(vertical.contentOffset.y + vertical.adjustedContentInset.top,
            verticalBeforeReturn, accuracy: 4)

        // Daily/manual opening requests retain their explicit reset behavior
        host.rootView = screen(1)

        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(horizontal.contentOffset.x + horizontal.adjustedContentInset.left, 0, accuracy: 4)
        XCTAssertEqual(vertical.contentOffset.y + vertical.adjustedContentInset.top, 0, accuracy: 4)

        host.rootView = screen(2, target: 2)

        try await Task.sleep(for: .milliseconds(600))
        XCTAssertGreaterThan(horizontal.contentOffset.x + horizontal.adjustedContentInset.left, 100)
        XCTAssertEqual(BoardViewportMemory(owner: owner.uuidString, defaults: defaults).state.visibleListID, 2)
        for list in scrolls(host.view) where list is UICollectionView && list.contentSize.height > list.bounds.height + 100
        {
            XCTAssertEqual(list.contentOffset.y + list.adjustedContentInset.top, 0, accuracy: 4)
        }
        XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), nil)
    }


    ///
    /// @fcn        AppReturnTests.testSceneWindowProbeRecognizesPresentedEditors
    /// @brief      The return guard sees modal editors and releases its weak window after teardown
    /// @details    Checks that `reference.hasPresentation` is false and `reference.hasPresentation`
    ///             is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Scene or presentation failure
    ///
    func testSceneWindowProbeRecognizesPresentedEditors() async throws
    {
        let scene     =                                                 /* Owning window scene        */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous  = scene.windows.first(where: \.isKeyWindow)       /* Prior key window           */
        let reference = AppReturnWindow()                               /* Qualified record reference */
        let host      =                                                 /* Synthetic SwiftUI host     */
            UIHostingController(rootView: Color.clear.background(AppReturnWindowProbe(reference: reference)))
        let window    = UIWindow(windowScene: scene)                    /* Synthetic scene window     */

        window.rootViewController = host

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(reference.window === window)
        XCTAssertFalse(reference.hasPresentation)
        await withCheckedContinuation
        {
            continuation in

            host.present(UIViewController(), animated: false)
            {
                continuation.resume()
            }
        }
        XCTAssertTrue(reference.hasPresentation)
        await withCheckedContinuation
        {
            continuation in

            host.dismiss(animated: false)
            {
                continuation.resume()
            }
        }
        XCTAssertFalse(reference.hasPresentation)
    }
}


/// @section Purpose
///     Cover workspace return and navigation behavior with isolated fixtures
extension AppReturnTests
{
    ///
    /// @fcn        AppReturnTests.testLongAbsenceOverridesDailyWeekOnlyBeyondEightHours
    /// @brief      Verify the strict threshold, persisted departure, and once-only daily override
    /// @details    Checks `AppDailyOpening.consumeLongAbsence`, `reopened.object` and
    ///             `AppDailyOpening.claim` against the expected outcome
    ///
    /// @return     (Void) Void; isolated preferences are removed after the test
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLongAbsenceOverridesDailyWeekOnlyBeyondEightHours() throws
    {
        let domain = "Plenact.LongAbsenceTests." + UUID().uuidString            /* Isolated preference domain */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))           /* Test-only preferences      */
        let start = Date(timeIntervalSince1970: 1_794_000_000)                  /* Synthetic departure        */

        defer
        {
            defaults.removePersistentDomain(forName: domain)
        }
        for elapsed in [28799.0, 28800.0, 28801.0, 43200.0]
        {
            AppDailyOpening.recordDeparture(at: start, defaults: defaults)
            AppDailyOpening.recordDeparture(at: start.addingTimeInterval(100), defaults: defaults)

            let reopened = try XCTUnwrap(UserDefaults(suiteName: domain))       /* Fresh store instance */
            let arrival = start.addingTimeInterval(elapsed)                     /* Synthetic return     */

            XCTAssertEqual(AppDailyOpening.consumeLongAbsence(at: arrival,
                protected: false, defaults: reopened), elapsed > 28800)
            XCTAssertNil(reopened.object(forKey: AppDailyOpening.departureKey))
            if elapsed > 28800
            {
                XCTAssertFalse(AppDailyOpening.claim(at: arrival, calendar: .current,
                    protected: false, targetAvailable: true, defaults: reopened))
            }
            XCTAssertFalse(AppDailyOpening.consumeLongAbsence(at: arrival,
                protected: false, defaults: reopened))
        }
    }


    ///
    /// @fcn        AppReturnTests.testLongAbsencePreservesOpenWorkAndHandlesMissingOrFutureDates
    /// @brief      Reject navigation for protected work and absent or future departure evidence
    /// @details    Checks `AppDailyOpening.consumeLongAbsence` and `defaults.object` against the
    ///             expected outcome
    ///
    /// @return     (Void) Void; no workspace preferences are used
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLongAbsencePreservesOpenWorkAndHandlesMissingOrFutureDates() throws
    {
        let domain = "Plenact.LongAbsenceTests." + UUID().uuidString            /* Isolated preference domain */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))           /* Test-only preferences      */
        let now = Date()                                                        /* Synthetic arrival anchor   */

        defer
        {
            defaults.removePersistentDomain(forName: domain)
        }
        XCTAssertFalse(AppDailyOpening.consumeLongAbsence(at: now, protected: false, defaults: defaults))
        AppDailyOpening.recordDeparture(at: now.addingTimeInterval(-43200), defaults: defaults)
        XCTAssertFalse(AppDailyOpening.consumeLongAbsence(at: now, protected: true, defaults: defaults))
        XCTAssertNil(defaults.object(forKey: AppDailyOpening.key))
        XCTAssertNil(defaults.object(forKey: AppDailyOpening.departureKey))
        AppDailyOpening.recordDeparture(at: now.addingTimeInterval(60), defaults: defaults)
        XCTAssertFalse(AppDailyOpening.consumeLongAbsence(at: now, protected: false, defaults: defaults))
    }
}


extension AppReturnTests
{
    ///
    /// @fcn        AppReturnTests.testReadyLaunchOverlayFinishesAfterRecreation
    /// @brief      Verify ready launch overlay finishes after recreation
    /// @details    Exercises `UIHostingController`, `PlenactLaunchFadeOverlay` and
    ///             `PlenactLaunchProgress` in the test fixture
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testReadyLaunchOverlayFinishesAfterRecreation() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for reduceMotion in [false, true]
        {
            let finished = expectation(description: "Ready overlay finishes after recreation")
            finished.assertForOverFulfill = true
            let host = UIHostingController(rootView: PlenactLaunchFadeOverlay(
                fadesShadow: true, progress: PlenactLaunchProgress(stage: .welcome, finished: true),
                isReady: true, reducesMotion: reduceMotion, onFinished: { finished.fulfill() }))
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            await fulfillment(of: [finished], timeout: 3)
            window.isHidden = true
            window.rootViewController = nil
        }
    }
}


extension AppReturnTests
{
    ///
    /// @fcn        AppReturnTests.testListSwipeResetRecreatesNativeRowsAndPreservesScrollPosition
    /// @brief      Verify list swipe reset recreates native rows and preserves scroll position
    /// @details    Checks `nativeList`, `first` and `second.contentOffset.y` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testListSwipeResetRecreatesNativeRowsAndPreservesScrollPosition() async throws
    {
        ///
        /// @fcn        AppReturnTests.testListSwipeResetRecreatesNativeRowsAndPreservesScrollPosition.screen(_:)
        /// @brief      Present screen in
        ///             testListSwipeResetRecreatesNativeRowsAndPreservesScrollPosition
        /// @details    Includes “Delete” in the rendered content
        ///
        /// @param[in]  phase  Phase (ScenePhase)
        ///
        /// @return     (some View) screen view
        ///
        func screen(_ phase: ScenePhase) -> some View
        {
            List(0 ..< 80, id: \.self) { index in
                Text("Synthetic row \(index)").swipeActions { Button("Delete") {} }
            }
            .modifier(ResetListSwipeActions())
            .environment(\.scenePhase, phase)
        }


        ///
        /// @fcn        AppReturnTests.testListSwipeResetRecreatesNativeRowsAndPreservesScrollPosition.nativeList(in:)
        /// @brief      Resolve native list
        /// @details    Uses `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UIScrollView?) native list when available
        ///
        func nativeList(in view: UIView) -> UIScrollView?
        {
            if let scroll = view as? UIScrollView, scroll is UICollectionView || scroll is UITableView
            { return scroll }
            return view.subviews.lazy.compactMap { nativeList(in: $0) }.first
        }


        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let host = UIHostingController(rootView: screen(.active))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        let first = try XCTUnwrap(nativeList(in: host.view))
        first.setContentOffset(CGPoint(x: 0, y: 350), animated: false)
        let navigated = expectation(description: "List cleanup renders before navigation")
        let navigation = ListSwipeNavigation()
        navigation.perform
        {
            XCTAssertFalse(nativeList(in: host.view) === first)
            navigated.fulfill()
        }
        await fulfillment(of: [navigated], timeout: 2)
        try await Task.sleep(for: .milliseconds(100))
        host.view.layoutIfNeeded()
        let second = try XCTUnwrap(nativeList(in: host.view))
        XCTAssertFalse(first === second)
        XCTAssertEqual(second.contentOffset.y, 350, accuracy: 5)
        host.rootView = screen(.inactive)
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        let third = try XCTUnwrap(nativeList(in: host.view))
        XCTAssertFalse(second === third)
        XCTAssertEqual(third.contentOffset.y, 350, accuracy: 5)
    }
}


extension AppReturnTests
{
    ///
    /// @fcn        AppReturnTests.testSwipeCleanupIsRequestedBeforeOnlyLatestNavigationRuns
    /// @brief      Verify swipe cleanup is requested before only latest navigation runs
    /// @details    Checks that `visited.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSwipeCleanupIsRequestedBeforeOnlyLatestNavigationRuns() async throws
    {
        var resets = 0
        var visited: [String] = []
        let observer = NotificationCenter.default.addObserver(forName: .listSwipeActionsShouldReset,
            object: nil, queue: .main) { _ in resets += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        let navigation = ListSwipeNavigation()
        navigation.perform { visited.append("First") }
        navigation.perform { visited.append("Latest") }
        XCTAssertEqual(resets, 2)
        XCTAssertTrue(visited.isEmpty)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(visited, ["Latest"])
    }
}


extension AppReturnTests
{
    ///
    /// @fcn        AppReturnTests.testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList
    /// @brief      Verify focus delete slides closed without deleting or rebuilding list
    /// @details    Checks that `model.exposed` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList() async throws
    {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "Slide motion is intentionally disabled by accessibility settings")

        ///
        /// Model for testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList
        ///
        /// @section    Purpose
        ///     Track swipe exposure and count deletions during the gesture test
        ///
        final class Model: ObservableObject
        {
            @Published var exposed: Int? = 1
            var deletions = 0
        }


        ///
        /// Fixture for testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList
        ///
        /// @section    Purpose
        ///     Host the focus row while observing changes in the shared test model
        ///
        struct Fixture: View
        {
            @ObservedObject var model: Model

            ///
            /// @fcn        AppReturnTests.testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList.Fixture.body
            /// @brief      Build the fixture interface
            /// @details    Includes “Synthetic Focus item” in the rendered content
            ///
            /// @return     (some View) fixture content
            ///
            var body: some View
            {
                List
                {
                    Text("Synthetic Focus item")
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .modifier(SlidingFocusDeleteAction(cardID: 1, exposedID: $model.exposed)
                        { model.deletions += 1 })
                }
                .environment(\.scenePhase, .active)
            }
        }

        ///
        /// @fcn        AppReturnTests.testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList.redPixels(_:)
        /// @brief      Resolve red pixels
        /// @details    Uses `context.draw`
        ///
        /// @param[in]  image  Image (UIImage)
        ///
        /// @return     (Int) red pixels
        ///
        /// @throws     Propagates errors from the throwing calls in redPixels
        ///
        func redPixels(_ image: UIImage) throws -> Int
        {
            let cg = try XCTUnwrap(image.cgImage)
            let width = cg.width, height = cg.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return stride(from: 0, to: pixels.count, by: 4).reduce(0) { total, index in
                total + (pixels[index] > 180 && pixels[index + 1] < 120 && pixels[index + 2] < 120 ? 1 : 0)
            }
        }


        let model = Model()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let host = UIHostingController(rootView: Fixture(model: model))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 400)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        try await Task.sleep(for: .milliseconds(250))

        ///
        /// @fcn        AppReturnTests.testFocusDeleteSlidesClosedWithoutDeletingOrRebuildingList.snapshot(_:)
        /// @brief      Resolve snapshot
        /// @details    Uses `window.drawHierarchy`, `image.pngData` and
        ///             `FileManager.default.temporaryDirectory.appendingPathComponent`
        ///
        /// @param[in]  name  Name to use
        ///
        /// @return     (Int) snapshot
        ///
        /// @throws     Propagates errors from the throwing calls in snapshot
        ///
        func snapshot(_ name: String) throws -> Int
        {
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
            try image.pngData()?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent(name + ".png"))
            return try redPixels(image)
        }


        // Wait for the native List to mount before sending the reset notification.
        // First-frame startup work can outlast the initial fixed presentation delay.
        var before = 0
        for _ in 0 ..< 20
        {
            host.view.layoutIfNeeded()
            before = try snapshot("focus-delete-before")
            if before > 500 { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        NotificationCenter.default.post(name: .listSwipeActionsShouldReset, object: nil)
        // Sample the first changed frame. A busy simulator can still present the
        // original frame at 80 ms. An instantaneous close must still fail below.
        var during = before
        for _ in 0..<8 {
            try await Task.sleep(for: .milliseconds(40))
            during = try snapshot("focus-delete-during")
            if during != before { break }
        }
        var after = during
        for _ in 0..<10 {
            try await Task.sleep(for: .milliseconds(60))
            after = try snapshot("focus-delete-after")
            if after == 0 { break }
        }
        print("FOCUS_DELETE_RED_PIXELS", before, during, after)
        XCTAssertGreaterThan(before, 500)
        XCTAssertGreaterThan(during, 0, "The action should remain visible partway through its closing slide")
        XCTAssertLessThan(during, before)
        XCTAssertEqual(after, 0)
        XCTAssertNil(model.exposed)
        XCTAssertEqual(model.deletions, 0)
    }
}


extension AppReturnTests
{
    ///
    /// @fcn        AppReturnTests.testFocusSwipeReleaseCannotActivateCardCompletionOrDateTap
    /// @brief      Verify focus swipe release cannot activate card completion or date tap
    /// @details    Checks `guardState.allowsTap` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testFocusSwipeReleaseCannotActivateCardCompletionOrDateTap()
    {
        let start = ContinuousClock.now
        var guardState = FocusSwipeTapGuard()
        XCTAssertTrue(guardState.allowsTap(at: start))
        guardState.recordSwipe(at: start)
        XCTAssertFalse(guardState.allowsTap(at: start))
        XCTAssertFalse(guardState.allowsTap(at: start.advanced(by: .milliseconds(249))))
        XCTAssertTrue(guardState.allowsTap(at: start.advanced(by: .milliseconds(250))))
        guardState.recordSwipe(at: start.advanced(by: .seconds(1)))
        XCTAssertFalse(guardState.allowsTap(at: start.advanced(by: .seconds(1))))
    }
}
