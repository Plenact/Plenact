// -------------------------------------------------------------------------------------------------
// @file       BoardInteractionTests2.swift
// @brief      Board Interaction regression tests2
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
/// BoardInteraction regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekTodayFitsCollapsedCardsAndCapture
    /// @brief      Fit Today to its rendered rows while the shortcut tray is closed
    /// @details    Host a short day with two inactive cards, a divider and the inline Add row.
    ///             Check the resting footer, then verify vertical scrolling with 30 cards.
    ///
    /// @return     (Void) Reports layout assertions to XCTest
    ///
    /// @throws     The window scene or rendered list could not be located
    ///
    @MainActor
    func testWeekTodayFitsCollapsedCardsAndCapture() async throws {
        let now = Date.now
        var week = DatedPlanningWeek.make(for: now)
        let target = try XCTUnwrap(week.dayListIDs[PlanningDate.key(now)])
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == target })
        let title = week.collection.lists[index].title
        week.collection.lists[index].cards = [
            KanbanCard(id: 1, word: "Wake", listTitle: title, isInactive: true),
            KanbanCard(id: 2, word: "Coffee", listTitle: title, isInactive: true),
            KanbanCard(id: 3, word: "", listTitle: title, isDivider: true)
        ]
        let access = PlanningCalendarAccess(
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: QuickListNavigation.names.map { DefaultListTutorial.makeStarter(title: $0) },
            saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in false })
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
        let board = ContentView(lists: .constant([week.collection.lists[index]]),
                                boardTargetListID: .constant(target), allowsAddingLists: false,
                                viewportOwnerID: week.id, viewportDefaults: defaults)
        window.rootViewController = UIHostingController(rootView: board.environment(\.planningCalendarAccess, access))
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))
        var queue: [UIView] = [window]
        var collection: UICollectionView?
        while let view = queue.popLast() {
            if let list = view as? UICollectionView, list.visibleCells.count >= 4 {
                collection = list
                break
            }
            queue.append(contentsOf: view.subviews)
        }
        let list = try XCTUnwrap(collection)
        XCTAssertEqual(list.bounds.height, list.contentSize.height, accuracy: 3)

        var longDay = week.collection.lists[index]
        longDay.cards = (1...30).map { KanbanCard(id: $0, word: "Item \($0)", listTitle: title) }
        let longBoard = ContentView(lists: .constant([longDay]), boardTargetListID: .constant(target),
                                    allowsAddingLists: false, viewportOwnerID: UUID(), viewportDefaults: defaults)
        window.rootViewController = UIHostingController(rootView: longBoard.environment(\.planningCalendarAccess, access))
        try await Task.sleep(for: .seconds(1))
        queue = [window]
        collection = nil
        while let view = queue.popLast() {
            if let rows = view as? UICollectionView, rows.contentSize.height > rows.bounds.height * 2 {
                collection = rows
                break
            }
            queue.append(contentsOf: view.subviews)
        }
        let rows = try XCTUnwrap(collection)
        XCTAssertTrue(rows.isScrollEnabled)
        XCTAssertGreaterThan(rows.bounds.height, list.bounds.height)
        let offset = rows.bounds.height / 2
        rows.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertGreaterThan(rows.contentOffset.y, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekShortcutPullRequiresDeliberateTravelAndRelease
    /// @brief      Verify week shortcut pull requires deliberate travel and release
    /// @details    Checks that `pull.isOpen` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testWeekShortcutPullRequiresDeliberateTravelAndRelease()
    {
        let pull = WeekShortcutPull()
        let up = CGPoint(x: 0, y: -120)
        pull.begin(overscroll: 0)
        pull.update(overscroll: -10, translation: up)
        XCTAssertEqual(pull.progress, 0)
        pull.update(overscroll: 22, translation: up)
        XCTAssertEqual(pull.progress, 0.5)
        pull.finish()
        XCTAssertFalse(pull.isOpen)
        pull.begin(overscroll: 20)
        pull.update(overscroll: 50, translation: up)
        pull.finish()
        XCTAssertFalse(pull.isOpen)
        pull.begin(overscroll: 0)
        pull.update(overscroll: 60, translation: CGPoint(x: 100, y: -50))
        XCTAssertEqual(pull.progress, 0)
        pull.update(overscroll: 44, translation: up)
        pull.update(overscroll: 12, translation: up)
        pull.finish()
        XCTAssertFalse(pull.isOpen)
        pull.begin(overscroll: 0)
        pull.update(overscroll: 44, translation: up)
        XCTAssertFalse(pull.isOpen)
        pull.finish()
        XCTAssertTrue(pull.isOpen)
        pull.begin(overscroll: 0)
        pull.update(overscroll: -20, translation: CGPoint(x: 0, y: 20))
        XCTAssertFalse(pull.isOpen)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekShortcutIdleFadeAndInterruption
    /// @brief      Verify week shortcut idle fade and interruption
    /// @details    Checks that `pull.isOpen` is true and `pull.isOpen` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testWeekShortcutIdleFadeAndInterruption() async
    {
        let pull = WeekShortcutPull()
        pull.toggle()
        var waits: [Duration] = []
        await pull.dismissIfIdle(paused: false, reduceMotion: false) { delay in
            waits.append(delay)
            XCTAssertTrue(pull.isOpen)
            XCTAssertEqual(pull.isFading, waits.count == 2)
        }
        XCTAssertEqual(waits, [.seconds(1.5), .milliseconds(300)])
        XCTAssertFalse(pull.isOpen)
        XCTAssertFalse(pull.isFading)

        pull.toggle()
        await pull.dismissIfIdle(paused: false, reduceMotion: false) { delay in
            if delay == .milliseconds(300) { throw CancellationError() }
        }
        await pull.dismissIfIdle(paused: true, reduceMotion: false) { _ in XCTFail("Paused") }
        XCTAssertTrue(pull.isOpen)
        XCTAssertFalse(pull.isFading)
        await pull.dismissIfIdle(paused: false, reduceMotion: true) { delay in
            XCTAssertEqual(delay, .seconds(1.5))
            XCTAssertFalse(pull.isFading)
        }
        XCTAssertFalse(pull.isOpen)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekShortcutsFollowTodayAndBrewContents
    /// @brief      Verify week shortcuts follow today and brew contents
    /// @details    Checks `links` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testWeekShortcutsFollowTodayAndBrewContents() throws
    {
        var library = BrewSpace.includingDestination(QuickListNavigation.names.reversed().map {
            DefaultListTutorial.makeStarter(title: $0)
        })

        ///
        /// @fcn        PlenactBoardDocumentTests.testWeekShortcutsFollowTodayAndBrewContents.links(_:_:)
        /// @brief      Resolve links
        /// @details    Returns `QuickListNavigation.weekShortcuts(isWeek: week, isToday: today, in:
        ///             library)`
        ///
        /// @param[in]  week   Week (Bool)
        /// @param[in]  today  Today (Bool)
        ///
        /// @return     ([WorkspaceListDestination]) links
        ///
        func links(_ week: Bool = true, _ today: Bool = true) -> [WorkspaceListDestination] {
            QuickListNavigation.weekShortcuts(isWeek: week, isToday: today, in: library)
        }


        XCTAssertTrue(links(false, true).isEmpty)
        XCTAssertTrue(links(true, false).isEmpty)
        XCTAssertEqual(links().map(\.owner.title), ["On the Table", "In the Queue", "Scheduled"])
        let i = try XCTUnwrap(library.firstIndex(where: \.isBrew))
        library[i].lists[0].cards = [KanbanCard(id: 1, word: "", listTitle: BrewSpace.title, isDivider: true)]
        XCTAssertEqual(links().last?.owner.title, "Scheduled")
        library[i].lists[0].cards.append(KanbanCard(id: 2, word: "Later", listTitle: BrewSpace.title))
        XCTAssertEqual(links().map(\.owner.title), ["On the Table", "In the Queue", "Up for Brew"])
        XCTAssertEqual(links().last?.reference,
            WorkspaceListReference(ownerID: library[i].id, listID: library[i].lists[0].id))
        library[i].lists[0].cards.removeLast()
        XCTAssertEqual(links().last?.owner.title, "Scheduled")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayShortcutGridRendersTwoRowsWithoutOpeningOrEditing
    /// @brief      Verify today shortcut grid renders two rows without opening or editing
    /// @details    Exercises `(0..<6).map`, `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`. Uses the fixture and assertions below to verify today
    ///             Shortcut Grid Renders Two Rows Without Opening Or Editing
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTodayShortcutGridRendersTwoRowsWithoutOpeningOrEditing() async throws
    {
        var owner =                                             /* Owning collection or Week */
            PersonalCollection(title: "Projects", kind: .board)

        owner.lists = (0 ..< 6).map
        {
            KanbanList(id: $0, title: ["On the Table", "Garden", "Shopping", "Reading", "Ideas",
                "Home"] [$0], cards: [])
        }

        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */
        let host     = UIHostingController(                                     /* Synthetic SwiftUI host */
            rootView: TodayShortcutGrid(
                pinned: WorkspaceBrowseIndex.lists(in: [owner]),
                onOpen:
                {
                    _ in
                    XCTFail("Rendering must not open a list")
                }
            ).padding(20).background(Color(.systemGroupedBackground)))

        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 440)

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        try await Task.sleep(for: .milliseconds(150))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let path =      /* Filesystem or navigation path */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-shortcuts-preview.png"
            )

        try XCTUnwrap(image.pngData()).write(to: path)
        print("Shortcuts preview: " + path.path)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayPlanRendersWithoutChangingStoredPlans
    /// @brief      Verify today plan renders without changing stored plans
    /// @details    Exercises `UserDefaults.standard.dictionaryRepresentation().filter`,
    ///             `UserDefaults.standard.dictionaryRepresentation`, `$0.key.hasPrefix`. Checks
    ///             `XCTAssertEqual(NSDictionary(dictionary: before), NSDictionary(dictionary:
    ///             after))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTodayPlanRendersWithoutChangingStoredPlans() async throws
    {
        let before =                                                    /* State before the operation */
            UserDefaults.standard.dictionaryRepresentation().filter
        {
            $0.key.hasPrefix("Plenact.")
        }

        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */
        let host     = UIHostingController(rootView: TodayPlanView())           /* Synthetic SwiftUI host */

        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        try await Task.sleep(for: .milliseconds(150))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let path =                                                                                      /* Filesystem or navigation path */
            FileManager.default.temporaryDirectory.appendingPathComponent("plenact-today-plan.png")

        try XCTUnwrap(image.pngData()).write(to: path)
        print("Today plan: " + path.path)

        let after =                                                     /* State after the operation */
            UserDefaults.standard.dictionaryRepresentation().filter
        {
            $0.key.hasPrefix("Plenact.")
        }

        XCTAssertEqual(NSDictionary(dictionary: before), NSDictionary(dictionary: after))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLoadingScreenResourcesAndReducedMotionLayout
    /// @brief      Verify loading screen resources and reduced motion layout
    /// @details    Exercises `Bundle.main.url`, `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`. Checks `XCTAssertNotNil(UIImage(named: "LaunchLogo"))`;
    ///             `XCTAssertNotNil(UIImage(named: "LaunchShadow"))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLoadingScreenResourcesAndReducedMotionLayout() async throws
    {
        XCTAssertNotNil(UIImage(named: "LaunchLogo"))
        XCTAssertNotNil(UIImage(named: "LaunchShadow"))
        XCTAssertNotNil(UIColor(named: "LaunchBackground"))
        XCTAssertNotNil(Bundle.main.url(forResource: "PlenactLaunch", withExtension: "storyboardc"))

        let scene =                                                                     /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                        /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                                     /* Synthetic scene window */
        let host     =                                                                  /* Synthetic SwiftUI host */
            UIHostingController(rootView: PlenactLoadingView(animatesLogo: false))

        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKey()
        }

        try await Task.sleep(for: .milliseconds(120))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let data = try XCTUnwrap(image.pngData())       /* Encoded or loaded bytes       */
        let path =                                      /* Filesystem or navigation path */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-loading-preview.png"
            )

        try data.write(to: path)
        print("Loading preview: " + path.path)

        let launch = try XCTUnwrap(                                                                     /* Launch comparison fixture */
            UIStoryboard(name: "PlenactLaunch", bundle: .main).instantiateInitialViewController())

        launch.loadViewIfNeeded()

        launch.view.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        launch.view.layoutIfNeeded()

        let staticImage =                                               /* Static image */
            UIGraphicsImageRenderer(bounds: launch.view.bounds).image
        {
            context in
            launch.view.layer.render(in: context.cgContext)
        }

        let staticPath =                                                        /* Static path */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-static-launch-preview.png")

        try XCTUnwrap(staticImage.pngData()).write(to: staticPath)
        print("Static launch preview: " + staticPath.path)

        for size in [CGSize(width: 393, height: 852), CGSize(width: 852, height: 393)]
        {
            let fitted = host.sizeThatFits(in: size)    /* Fitted comparison fixture */

            XCTAssertTrue(fitted.width.isFinite && fitted.height.isFinite)
            XCTAssertEqual(fitted.width, size.width, accuracy: 1)
            XCTAssertEqual(fitted.height, size.height, accuracy: 1)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekTodayHighlightRendersInPanoramicWithoutChangingCards
    /// @brief      Verify week today highlight renders in panoramic without changing cards
    /// @details    Exercises `DatedPlanningWeek.make`, `PlanningDate.key`,
    ///             `UIApplication.shared.connectedScenes.compactMap`. Checks
    ///             `XCTAssertEqual(access.document.weeks[0], week)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testWeekTodayHighlightRendersInPanoramicWithoutChangingCards() async throws
    {
        let date   = Date.now                                                   /* Date used by this operation */
        let week   = DatedPlanningWeek.make(for: date)                          /* Synthetic week fixture      */
        let target =                                                            /* Target under consideration  */
            try XCTUnwrap(week.dayListIDs[PlanningDate.key(date)])
        let access = PlanningCalendarAccess(                                    /* Scoped workspace operations */
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [],
            saveWeek:
            {
                _ in
                false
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
                false
            })
        let scene =                                                             /* Owning window scene         */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window            */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window      */

        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        let owner = UUID()                                              /* Owning collection or Week */
        let key   = BoardViewportMemory.prefix + owner.uuidString       /* Lookup or persistence key */

        defer
        {
            UserDefaults.standard.removeObject(forKey: key)
        }

        var state = BoardViewportState()        /* Current operation state */

        state.scale = 0.62;
        state.panoramic = true;
        state.presentation = BoardPresentation.standard.rawValue;

        state.visibleListID = target

        UserDefaults.standard.set(try JSONEncoder().encode(state), forKey: key)

        let host = UIHostingController(         /* Synthetic SwiftUI host */
            rootView: ContentView(
                lists: .constant(week.collection.lists), boardTargetListID: .constant(target), onListsChanged:
                {
                    _ in
                },
                viewportOwnerID: owner
            ).environment(\.planningCalendarAccess, access))

        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(400))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-week-today-highlight.png"
            )

        try XCTUnwrap(image.pngData()).write(to: url)
        print("TODAY_HIGHLIGHT_RENDER=\(url.path)")
        XCTAssertEqual(access.document.weeks[0], week)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTabletBoardRendersProportionalLists
    /// @brief      Verify tablet board renders proportional lists
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Uses the fixture and
    ///             assertions below to verify tablet Board Renders Proportional Lists
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTabletBoardRendersProportionalLists() async throws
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

            previous?.makeKeyAndVisible()
        }

        let owner   = UUID()                                    /* Owning collection or Week */
        let fixture =                                           /* Synthetic test workspace  */
            ["Monday", "Tuesday", "Wednesday"].enumerated().map
        {
            index, title in
            KanbanList(
                id: index, title: title,
                cards: (0 ..< 6).map
                {
                    number in
                    KanbanCard(id: index * 10 + number, word: "Take one useful step", listTitle: title, checklists: [])
                })
        }

        let host = UIHostingController(                                         /* Synthetic SwiftUI host */
            rootView: ContentView(lists: .constant(fixture), onListsChanged:
                {
                    _ in
                }, viewportOwnerID: owner))

        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(400))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-tablet-board-scale.png"
            )

        try XCTUnwrap(image.pngData()).write(to: url)
        print("TABLET_BOARD_RENDER=\(url.path)")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTabletStandardZoomPreservesProportionsAndNeighborPreviews
    /// @brief      Verify tablet standard zoom preserves proportions and neighbor previews
    /// @details    Exercises `BoardPresentation.standard.columnWidth`, `BoardTabletSizing.scale`.
    ///             Checks `XCTAssertGreaterThan(scale, 1)`; `XCTAssertEqual(preview, viewport *
    ///             0.05 + 13.5)`
    ///
    /// @return     (Void) no return value
    ///
    func testTabletStandardZoomPreservesProportionsAndNeighborPreviews()
    {
        for viewport: CGFloat in [744, 820, 1180]
        {
            let column =                                                                        /* Column comparison fixture */
                BoardPresentation.standard.columnWidth(viewportWidth: viewport, accessibilitySize: false)
            let scale  = BoardTabletSizing.scale(                                               /* Current layout scale      */
                viewportWidth: viewport, columnWidth: column, isTablet: true, enabled: true)

            XCTAssertGreaterThan(scale, 1)

            let preview =                                       /* Prepared content preview */
                (viewport - column * scale) / 2 - 17 * scale

            XCTAssertEqual(preview, viewport * 0.05 + 13.5, accuracy: 0.01)
            XCTAssertEqual(column * scale / column, scale, accuracy: 0.001)
        }

        XCTAssertEqual(BoardTabletSizing.scale(viewportWidth: 852, columnWidth: 360, isTablet: false, enabled: true), 1)
        XCTAssertEqual(BoardTabletSizing.scale(viewportWidth: 820, columnWidth: 792, isTablet: true, enabled: false), 1)
        XCTAssertEqual(BoardTabletSizing.scale(viewportWidth: 320, columnWidth: 256, isTablet: true, enabled: true), 1)
        XCTAssertEqual(
            BoardTabletSizing.scale(viewportWidth: .infinity, columnWidth: 360, isTablet: true, enabled: true), 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardOptionsPopoverLayoutDoesNotInvokeDestructiveActions
    /// @brief      Verify board options popover layout does not invoke destructive actions
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Uses the fixture and assertions
    ///             below to verify board Options Popover Layout Does Not Invoke Destructive Actions
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testBoardOptionsPopoverLayoutDoesNotInvokeDestructiveActions() async throws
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

            previous?.makeKey()
        }

        for size in [DynamicTypeSize.large, .accessibility3]
        {
            let menu = BoardOptionsPopover(                                     /* Menu comparison fixture */
                canJumpFirst: true, canJumpLast: true, hasAppearance: true,
                canArchive: true, canDelete: true, deleteTitle: "Delete Board", hasGallery: true,
                canResetZoom: true, hasHistory: true, hasRoutine: true, completedHidden: false, panoramic: false
            )
            {
                _ in
                XCTFail("Presenting options must not perform an action")
            }

            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView:
                menu
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
                .padding().environment(\.dynamicTypeSize, size))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host

            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(150))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(size: window.bounds.size).image
            {
                _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }

            let snapshot = XCTAttachment(image: image)          /* Working state snapshot */

            snapshot.name = "BoardOptions-\(size)"
            snapshot.lifetime = .keepAlways

            add(snapshot)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardZoomPresetsResetAfterPinchingFromEitherMode
    /// @brief      Verify board zoom presets reset after pinching from either mode
    /// @details    Exercises `BoardPanoramicZoom.preset`, `BoardPanoramicZoom.scale`. Checks
    ///             `XCTAssertEqual(BoardPanoramicZoom.preset(panoramic: false), 1)`;
    ///             `XCTAssertEqual(BoardPanoramicZoom.preset(panoramic: true), 0.62)`
    ///
    /// @return     (Void) no return value
    ///
    func testBoardZoomPresetsResetAfterPinchingFromEitherMode()
    {
        XCTAssertEqual(BoardPanoramicZoom.preset(panoramic: false), 1)
        XCTAssertEqual(BoardPanoramicZoom.preset(panoramic: true), 0.62)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 1, magnification: 0.5), 0.5)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 1, magnification: 2), 1.25)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.62, magnification: 0.5), 0.31)
        XCTAssertEqual(BoardPanoramicZoom.preset(panoramic: false), 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPanoramicPinchZoomClampsAndReversesAtBothLimits
    /// @brief      Verify panoramic pinch zoom clamps and reverses at both limits
    /// @details    Exercises `BoardPanoramicZoom.scale`, `BoardPanoramicZoom.clamped`,
    ///             `BoardPresentation.standard.columnWidth`. Checks
    ///             `XCTAssertEqual(BoardPanoramicZoom.initial, 0.62)`;
    ///             `XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.62, magnification: 1.5),
    ///             0.93)`
    ///
    /// @return     (Void) no return value
    ///
    func testPanoramicPinchZoomClampsAndReversesAtBothLimits()
    {
        XCTAssertEqual(BoardPanoramicZoom.initial, 0.62)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.62, magnification: 1.5), 0.93, accuracy: 0.001)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.62, magnification: 0.1), 0.25)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.62, magnification: 10), 1.25)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.25, magnification: 2), 0.5)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 1.25, magnification: 0.5), 0.625)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.8, magnification: .nan), 0.8)
        XCTAssertEqual(BoardPanoramicZoom.scale(start: 0.8, magnification: 0), 0.8)
        XCTAssertEqual(BoardPanoramicZoom.clamped(.infinity), BoardPanoramicZoom.initial)
        for viewport: CGFloat in [320, 393, 852]
        {
            let width =         /* Measured layout width */
                BoardPresentation.standard.columnWidth(viewportWidth: viewport, accessibilitySize: false)

            for scale in [BoardPanoramicZoom.minimum, BoardPanoramicZoom.initial, BoardPanoramicZoom.maximum]
            {
                XCTAssertGreaterThan(width * scale, 0)
                XCTAssertTrue((viewport / scale).isFinite)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHeaderSpacingCompactsOnlyWhenIntrinsicTextWouldClip
    /// @brief      Verify header spacing compacts only when intrinsic text would clip
    /// @details    Exercises `WorkspaceHeaderSpacing.gap`. Checks
    ///             `XCTAssertEqual(WorkspaceHeaderSpacing.gap(availableWidth: 360, titleIdealWidth:
    ///             100, controlsWidth: 176, gapCount: 4, regularSpacing: 12), 12)`;
    ///             `XCTAssertEqual(WorkspaceHeaderSpacing.gap(availableWidth: 360, titleIdealWidth:
    ///             150, controlsWidth: 176, gapCount: 4, regularSpacing: 12), 0)`
    ///
    /// @return     (Void) no return value
    ///
    func testHeaderSpacingCompactsOnlyWhenIntrinsicTextWouldClip()
    {
        XCTAssertEqual(
            WorkspaceHeaderSpacing.gap(
                availableWidth: 360, titleIdealWidth: 100,
                controlsWidth: 176, gapCount: 4, regularSpacing: 12), 12)
        XCTAssertEqual(
            WorkspaceHeaderSpacing.gap(
                availableWidth: 360, titleIdealWidth: 150,
                controlsWidth: 176, gapCount: 4, regularSpacing: 12), 0)
        XCTAssertEqual(
            WorkspaceHeaderSpacing.gap(
                availableWidth: 360, titleIdealWidth: 500,
                controlsWidth: 176, gapCount: 4, regularSpacing: 12), 0)
        XCTAssertEqual(
            WorkspaceHeaderSpacing.gap(
                availableWidth: 820, titleIdealWidth: 500,
                controlsWidth: 176, gapCount: 4, regularSpacing: 12), 12)
        XCTAssertEqual(
            WorkspaceHeaderSpacing.gap(
                availableWidth: 360, titleIdealWidth: 136,
                controlsWidth: 176, gapCount: 4, regularSpacing: 12), 12)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testAdaptiveHeaderRetainsControlTargetsAndGivesLongTextTheGapSpace
    /// @brief      Verify adaptive header retains control targets and gives long text the gap space
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks `XCTAssertEqual(try
    ///             XCTUnwrap(frames[id]).width, 44)`; `XCTAssertEqual(try
    ///             XCTUnwrap(frames[id]).height, 44)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testAdaptiveHeaderRetainsControlTargetsAndGivesLongTextTheGapSpace() async throws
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

        var results: [String: [Int: CGRect]] = [:]      /* Collected operation results */

        for (name, title, direction) in [
            ("short", "Day", LayoutDirection.leftToRight),
            ("long", "A long name that needs additional space before the toolbar controls", .leftToRight),
            ("rtl", "A long name that needs additional space before the toolbar controls", .rightToLeft)
        ]
        {
            ///
            /// @fcn        PlenactBoardDocumentTests.testAdaptiveHeaderRetainsControlTargetsAndGivesLongTextTheGapSpace.control(_:)
            /// @brief      Prepare control for the enclosing regression test
            /// @details    Supplies the local fixture for adaptive Header Retains Control Targets
            ///             And Gives Long Text The Gap Space. Uses `Color.blue.frame(width: 44,
            ///             height: 44) .onGeometryChange`, `Color.blue.frame`, `$0.frame`
            ///
            /// @param[in]  id  Starting numeric card ID or owner-local content identity
            ///
            /// @return     (some View) regression fixture view
            ///
            func control(_ id: Int) -> some View
            {
                Color.blue.frame(width: 44, height: 44)
                .onGeometryChange(for: CGRect.self)
                {
                    $0.frame(in: .named("headerFixture"))
                }
                action:
                {
                    results[name, default: [:]] [id] = $0
                }
            }


            let view =                                                                          /* View being rendered */
                AdaptiveWorkspaceHeaderLayout(regularSpacing: 12, layoutDirection: direction)
            {
                control(0)
                Text(title).lineLimit(1).frame(maxWidth: .infinity)
                .onGeometryChange(for: CGRect.self)
                {
                    $0.frame(in: .named("headerFixture"))
                }
                action:
                {
                    results[name, default: [:]] [1] = $0
                }
                .layoutValue(key: WorkspaceHeaderTitleKey.self, value: true)
                control(2);
                control(3);
                control(4)
            } .frame(width: 360).coordinateSpace(name: "headerFixture")
            let host = UIHostingController(rootView: view)              /* Synthetic SwiftUI host */

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(180))
        }

        let short = try XCTUnwrap(results["short"])     /* Short comparison fixture */
        let long  = try XCTUnwrap(results["long"])      /* Long comparison fixture  */
        let rtl   = try XCTUnwrap(results["rtl"])       /* Rtl comparison fixture   */

        for frames in [short, long, rtl]
        {
            for id in [0, 2, 3, 4]
            {
                XCTAssertEqual(try XCTUnwrap(frames[id]).width, 44, accuracy: 0.5)
                XCTAssertEqual(try XCTUnwrap(frames[id]).height, 44, accuracy: 0.5)
            }
        }

        XCTAssertEqual(try XCTUnwrap(short[3]).minX - XCTUnwrap(short[2]).maxX, 12, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(long[3]).minX - XCTUnwrap(long[2]).maxX, 0, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(long[1]).width - XCTUnwrap(short[1]).width, 48, accuracy: 0.5)
        XCTAssertGreaterThan(try XCTUnwrap(rtl[0]).midX, try XCTUnwrap(rtl[4]).midX)
        XCTAssertEqual(try XCTUnwrap(rtl[1]).width, try XCTUnwrap(long[1]).width, accuracy: 0.5)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSlideableHeaderTextScrollsOnlyOverflowAndRetainsReadingPosition
    /// @brief      Verify slideable header text scrolls only overflow and retains reading position
    /// @details    Exercises `PlanPreferencesStore.save`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertTrue(scrolling.isScrollEnabled)`;
    ///             `XCTAssertTrue(overflow.contains(true))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testSlideableHeaderTextScrollsOnlyOverflowAndRetainsReadingPosition() async throws
    {
        let suite    = "HeaderReadingTests." + UUID().uuidString        /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        PlanPreferencesStore.save(LocalProfilePreferences(scrollsOverflowingTitles: true), to: defaults)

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


        ///
        /// @fcn        PlenactBoardDocumentTests.testSlideableHeaderTextScrollsOnlyOverflowAndRetainsReadingPosition.scrolls(_:)
        /// @brief      Find scrolls in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UIScrollView. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIScrollView]) resulting values in the ordering described above
        ///
        func scrolls(_ view: UIView) -> [UIScrollView]
        {
            (view as? UIScrollView).map
            {
                [$0]
            }
            ?? view.subviews.flatMap(scrolls)
        }


        let long =                                      /* Long display text       */
                        """
                        Make room for today because there is more to this title than fits in the \
                        header, and every word should remain readable.
                        """
        var overflow: [Bool] = []                       /* Overflow lookup entries */
        let host             = UIHostingController(     /* Synthetic SwiftUI host  */
            rootView: VStack(spacing: 20)
            {
                SlideableHeaderText(text: long, onTap:
                    {
                    }, onOverflowChange:
                    {
                        overflow.append($0)
                    }).font(.headline)
                SlideableHeaderText(text: "Short").font(.subheadline)
            } .frame(width: 220).padding().defaultAppStorage(defaults))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(200))

        let native    = scrolls(host.view)              /* Native workspace representation */
        let scrolling = try XCTUnwrap(native.first      /* Scrolling comparison fixture    */
            {
                $0.contentSize.width > $0.bounds.width + 1
            })

        XCTAssertTrue(scrolling.isScrollEnabled)
        XCTAssertTrue(overflow.contains(true))
        XCTAssertEqual(scrolling.contentOffset.x, 0, accuracy: 1, "No automatic movement")
        XCTAssertTrue(native.contains
            {
                !$0.isScrollEnabled && $0.contentSize.width <= $0.bounds.width + 1
            })

        let end = max(0, scrolling.contentSize.width - scrolling.bounds.width)          /* Range end */

        scrolling.setContentOffset(CGPoint(x: end, y: 0), animated: false)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(
            scrolling.contentOffset.x, end, accuracy: 1,
                "The full ending is reachable and stays where it was read"
            )
        XCTAssertFalse(scrolling.showsHorizontalScrollIndicator)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLongListAndBoardHeadersExposeIndependentNativeReaders
    /// @brief      Verify long list and board headers expose independent native readers
    /// @details    Exercises `PlanPreferencesStore.save`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertGreaterThanOrEqual(readers.count, 2)`;
    ///             `XCTAssertTrue(reader.isScrollEnabled)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLongListAndBoardHeadersExposeIndependentNativeReaders() async throws
    {
        let suite    = "HeaderReadingTests." + UUID().uuidString        /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        PlanPreferencesStore.save(LocalProfilePreferences(scrollsOverflowingTitles: true), to: defaults)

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


        ///
        /// @fcn        PlenactBoardDocumentTests.testLongListAndBoardHeadersExposeIndependentNativeReaders.scrolls(_:)
        /// @brief      Find scrolls in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UIScrollView. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIScrollView]) resulting values in the ordering described above
        ///
        func scrolls(_ view: UIView) -> [UIScrollView]
        {
            ((view as? UIScrollView).map
                {
                    [$0]
                }
                ?? []) + view.subviews.flatMap(scrolls)
        }


        let title    =                                                                                  /* User-facing title      */
            "On the Table, and all the meaningful possibilities that I want to make room for today"
        let subtitle =                                                                                  /* Supporting item text   */
            """
            Ideas taking shape, plans becoming action, and the rest of this subtitle is readable \
            too
            """
        var list     = KanbanList(id: 8, title: title, cards: [])                                       /* Synthetic list fixture */

        list.subtitleOverride = subtitle

        let header = BoardHeader(                                                               /* Resolved header appearance */
            settings: .constant(BoardDisplaySettings()), presentation: .constant(.standard),
            activeMembers: [], memberColors: [:], onRenameMember:
            {
                _, _ in
            }, onDeleteMember:
            {
                _ in
            },
            onSetMemberColor:
            {
                _, _ in
            }, onOpenCalendar:
            {
            }, title: title, subtitle: subtitle,
            allowsAddingLists: false, onClose:
            {
            }, onViewArchivedLists:
            {
            }, onArchiveBoard: nil,
            onDeleteBoard: nil, deleteBoardTitle: "Delete Board",
            onJumpToFirstList:
            {
                XCTFail("Layout must not navigate")
            },
            onJumpToLastList:
            {
                XCTFail("Layout must not navigate")
            }, onAddList:
            {
            })

        for (name, view) in [
            ("board", AnyView(header.titleSwipeArea.padding(20).background(Color.blue))),
            (
                                "list",
                                AnyView(
                                    TodayListDetailView(
                                        lists: .constant([list]), reservedLists: [], labelLibrary: .constant(.starter),
                                        savedCardIDs: .constant([]), listID: list.id, currentUserName:
                                            "Test", onClose:
                                        {
                                        },
                                        onOpenWeek:
                                        {
                                        }, onPermanentDelete:
                                        {
                                            _ in
                                            false
                                        }))
            )
        ]
        {
            let host =                                                          /* Synthetic SwiftUI host */
                UIHostingController(rootView: view.defaultAppStorage(defaults))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))

            // A top-edge native scroll view can extend into the container safe area;
            // its single-line content height identifies the reader, not its UIKit bounds
            let readers = scrolls(host.view).filter     /* Filtered readers entries */
            {
                $0.contentSize.width > $0.bounds.width + 1 && $0.contentSize.height < 70
            }

            XCTAssertGreaterThanOrEqual(readers.count, 2,
                "Title and subtitle need independent reading positions"
            )
            for reader in readers
            {
                XCTAssertTrue(reader.isScrollEnabled)
            }

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-sliding-header-\(name).png")

            try XCTUnwrap(image.pngData()).write(to: url);
            print("SLIDING_HEADER_RENDER=" + url.path)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedMixedDisplayFormatsAndPicturePlaceholdersDoNotMutateRecords
    /// @brief      Verify hosted mixed display formats and picture placeholders do not mutate
    ///             records
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertEqual(item,
    ///             original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testHostedMixedDisplayFormatsAndPicturePlaceholdersDoNotMutateRecords() async throws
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
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
        }

        for textSize in [DynamicTypeSize.large, .accessibility3]
        {
            for format in ItemDisplayFormat.allCases
            {
                var item = KanbanCard(                                                          /* Item under consideration */
                    id: 73, word: "A long example title for a mixed List", listTitle: "Ideas",
                    descriptionOverride: "Retained writing")

                item.displayFormat = format

                let original = item                     /* Baseline before changes    */
                let sheet    = ItemAppearanceSheet(     /* Active editor presentation */
                    title: item.word, appearance: nil,
                    onOpenLayout:
                    {
                        XCTFail("Presentation must not open Layout")
                    }, displayFormat: format,
                    onSaveDisplay:
                    {
                        _, _ in
                        XCTFail("Layout must not save display");
                        return false
                    }
                )
                {
                    _ in
                    XCTFail("Layout must not save decoration");
                    return false
                }

                let controller =                                                                        /* Native view controller */
                    UIHostingController(rootView: sheet.environment(\.dynamicTypeSize, textSize))

                window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
                window.rootViewController = controller

                window.makeKeyAndVisible()
                controller.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(150))

                let image =                                                     /* Image used by this operation */
                    UIGraphicsImageRenderer(size: window.bounds.size).image
                {
                    _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }

                let attachment = XCTAttachment(image: image)    /* Synthetic test evidence */

                attachment.name = "Display-\(format.rawValue)-\(textSize)"
                attachment.lifetime = .keepAlways

                add(attachment)

                let detail = UIHostingController(       /* Owned action detail */
                    rootView: NavigationStack
                    {
                        CardDetailView(card: item, onTitleToggle:
                            {
                                _ in
                                XCTFail("Layout must not edit this item")
                            })
                        .environment(\.dynamicTypeSize, textSize)
                    })

                window.rootViewController = detail

                detail.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(150))
                if format == .title || format == .text
                {
                    let row = KanbanCardView(           /* Rendered or stored item row */
                        card: item, height: 100, displaySettings: BoardDisplaySettings(), labelLibrary: .starter,
                        onUpdateCard:
                        {
                            _ in
                            XCTFail("Layout must not edit writing")
                        },
                        onDeleteCard:
                        {
                            XCTFail("Layout must not delete")
                        },
                        onArchiveCard:
                        {
                            XCTFail("Layout must not archive")
                        },
                        onToggle:
                        {
                            XCTFail("Writing must not complete")
                        })
                    let host =                          /* Synthetic SwiftUI host      */
                        UIHostingController(rootView: row.padding().environment(\.dynamicTypeSize, textSize))

                    window.rootViewController = host

                    host.view.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(150))

                    let image =                                                 /* Image used by this operation */
                        UIGraphicsImageRenderer(size: window.bounds.size).image
                    {
                        _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }

                    let snapshot = XCTAttachment(image: image)          /* Working state snapshot */

                    snapshot.name = "WritingRow-\(format.rawValue)-\(textSize)"
                    snapshot.lifetime = .keepAlways

                    add(snapshot)
                }

                XCTAssertEqual(item, original)
            }
        }

        for cover in [nil, ExampleCoverImage.garden]
        {
            let photo = cover.map       /* Photo selection or source */
            {
                KanbanAttachment(mediaKind: .photo, exampleImage: $0)
            }

            var picture = KanbanCard(                                                           /* Picture Card example */
                id: 74, word: "Example picture", listTitle: "Ideas", attachments: photo.map
                {
                    [$0]
                },
                coverAttachmentID: photo?.id)

            picture.displayFormat = .picture

            let row = KanbanCardView(           /* Rendered or stored item row */
                card: picture, height: 100, displaySettings: BoardDisplaySettings(), labelLibrary: .starter,
                onUpdateCard:
                {
                    _ in
                    XCTFail("Layout must not edit picture")
                },
                onDeleteCard:
                {
                    XCTFail("Layout must not delete")
                },
                onArchiveCard:
                {
                    XCTFail("Layout must not archive")
                }, onToggle:
                {
                    XCTFail("Layout must not complete")
                }
            )
            let host = UIHostingController(rootView: row)       /* Synthetic SwiftUI host */

            window.rootViewController = host

            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(300))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(size: window.bounds.size).image
            {
                _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }

            let attachment = XCTAttachment(image: image)        /* Synthetic test evidence */

            attachment.name = cover == nil ? "Picture-placeholder" : "Picture-natural-aspect"
            attachment.lifetime = .keepAlways

            add(attachment)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedListEditorPrefillsWithoutMutatingRecords
    /// @brief      Verify hosted list editor prefills without mutating records
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertTrue(fields(in:
    ///             controller.view).contains { $0.text == list.title })`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testHostedListEditorPrefillsWithoutMutatingRecords() async throws
    {
        var list =                                                      /* Synthetic list fixture */
            KanbanList(id: 4, title: "Synthetic plans", cards: [])

        list.subtitleOverride = "A synthetic subtitle"

        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testHostedListEditorPrefillsWithoutMutatingRecords.fields(in:)
        /// @brief      Find fields in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UITextField. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UITextField]) resulting values in the ordering described above
        ///
        func fields(in view: UIView) -> [UITextField]
        {
            (view as? UITextField).map
            {
                [$0]
            }
            ?? view.subviews.flatMap
            {
                fields(in: $0)
            }
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testHostedListEditorPrefillsWithoutMutatingRecords.textViews(in:)
        /// @brief      Find text views in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UITextView. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UITextView]) resulting values in the ordering described above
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


        let controller = UIHostingController(           /* Native view controller */
            rootView: ListInfoEditorSheet(list: list)
            {
                _, _ in
                XCTFail("Opening or dismissing an editor must not save")
                return false
            })

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = controller

        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(fields(in: controller.view).contains
            {
                $0.text == list.title
            })
        XCTAssertTrue(
            textViews(in: controller.view).contains
            {
                $0.text == list.subtitle
            }

            || fields(in: controller.view).contains
            {
                $0.text == list.subtitle
            })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSharedKeyboardAttachesToPlainFieldsAndRendersNarrowAndWide
    /// @brief      Verify shared keyboard attaches to plain fields and renders narrow and wide
    /// @details    Exercises `PlenactKeyboard.shared.install`, `NotificationCenter.default.post`,
    ///             `UIApplication.shared.connectedScenes.compactMap`. Checks
    ///             `XCTAssertTrue(field.inputAccessoryView is PlenactKeyboardToolbar)`;
    ///             `XCTAssertEqual(field.keyboardType, .emailAddress)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testSharedKeyboardAttachesToPlainFieldsAndRendersNarrowAndWide() throws
    {
        PlenactKeyboard.shared.install()

        let field = UITextField();      /* Native input field */

        field.keyboardType = .emailAddress

        NotificationCenter.default.post(name: UITextField.textDidBeginEditingNotification, object: field)
        XCTAssertTrue(field.inputAccessoryView is PlenactKeyboardToolbar)
        XCTAssertEqual(field.keyboardType, .emailAddress)

        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous   = scene.windows.first(where: \.isKeyWindow)              /* Prior key window       */
        let window     = UIWindow(windowScene: scene)                           /* Synthetic scene window */
        let controller = UIViewController();                                    /* Native view controller */

        window.rootViewController = controller;

        window.makeKeyAndVisible()

        let token = UUID()      /* Retained operation token */

        PlenactKeyboard.shared.setContext(
            token, actions: KeyboardCardActions(exit:
                {
                }, previous:
                {
                }, next:
                {
                }, attachment:
                {
                }, checklist:
                {
                }))
        defer
        {
            PlenactKeyboard.shared.removeContext(token);

            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        for width: CGFloat in [320, 393, 820]
        {
            let toolbar = PlenactKeyboardToolbar(                       /* Available editor controls */
                input: field, formatting: KeyboardFormatting(toggle:
                    {
                        _ in
                    }, color:
                    {
                        _ in
                    }, font:
                    {
                        _, _ in
                    }))

            toolbar.frame = CGRect(x: 0, y: 0, width: width, height: 44)

            controller.view.addSubview(toolbar);
            toolbar.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: toolbar.bounds).image
            {
                _ in
                toolbar.drawHierarchy(in: toolbar.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-keyboard-\(Int(width)).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("KEYBOARD_RENDER=" + url.path)
            toolbar.removeFromSuperview()
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalCollectionListWidthReachesTheHostedCardContainer
    /// @brief      Verify the real personal collection adapter widens Standard list and card
    ///             containers
    /// @details    Hosts List and Board collections with isolated presentation preferences and
    ///             compares native card-container widths in portrait and landscape without
    ///             mutations
    ///
    /// @return     (Void) records assertion failures for container width or content changes
    ///
    /// @throws     Fixture or hosted-view unwrap failures and task cancellation
    ///
    @MainActor
    func testPersonalCollectionListWidthReachesTheHostedCardContainer() async throws
    {
        let suite    = "Plenact.CollectionWidthTests.\(UUID().uuidString)"      /* Isolated preferences-suite key  */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences       */
        let scene    = try XCTUnwrap(                                           /* Owning window scene             */
            UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)                                                   /* Active scene for UI hosting     */
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Previously focused window       */
        let window   = UIWindow(windowScene: scene)                             /* Temporary window for UI hosting */

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKey()
            defaults.removePersistentDomain(forName: suite)
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testPersonalCollectionListWidthReachesTheHostedCardContainer.collectionView(in:)
        /// @brief      Locate the rendered list's native card collection
        /// @details    Recursively searches hosted subviews without modifying the hierarchy
        ///
        /// @param[in]  view  Root view to inspect
        ///
        /// @return     (UICollectionView?) first collection found, or nil when absent
        ///
        func collectionView(in view: UIView) -> UICollectionView?
        {
            if let collection = view as? UICollectionView       /* Matched native List collection view */
            {
                return collection
            }


            return view.subviews.compactMap
            {
                collectionView(in: $0)
            } .first
        }


        for width: CGFloat in [393, 852]
        {
            for preset in BoardPresentation.allCases
            {
                defaults.set(preset.rawValue, forKey: BoardPresentation.storageKey)

                var measured: [PersonalCollectionKind: CGFloat] = [:]           /* Measured layout dimensions */

                for kind in [PersonalCollectionKind.list, .board]
                {
                    var fixture = PersonalCollection(                   /* Synthetic test workspace */
                        title: "Synthetic collection", kind: kind)      /* Synthetic collection fixture */

                    fixture.lists = [SampleData.lists[0]]

                    let original = fixture      /* Pre-operation value for preservation checks */

                    let controller = UIHostingController(       /* Native view controller */
                        rootView: PersonalCollectionBoardView(          /* Hosted controller for layout assertions */
                            collection: Binding(get:
                                {
                                    fixture
                                }, set:
                                {
                                    fixture = $0
                                }),
                            boardTargetListID: .constant(nil),
                            boardTargetCardID: .constant(nil),
                            retainedLists: [],
                            availablePersonalLists: [],
                            onArchive:
                            {
                                XCTFail("Layout must not archive")
                            },
                            onDelete:
                            {
                                XCTFail("Layout must not delete")
                            },
                            onCommitDeletion:
                            {
                                _ in
                                XCTFail("Layout must not commit deletion")
                            },
                            onCreateNote:
                            {
                                _, _, _ in
                                XCTFail("Layout must not create an item")
                            },
                            onMoveNote:
                            {
                                _, _, _ in
                                throw CocoaError(.validationMissingMandatoryProperty)
                            },
                            onUpdateMovedNote:
                            {
                                _, _ in
                                XCTFail("Layout must not update a moved Note");
                                return false
                            },
                            onArchiveMovedNote:
                            {
                                _, _ in
                                XCTFail("Layout must not archive a moved Note");
                                return false
                            },
                            onDeleteMovedNote:
                            {
                                _, _ in
                                XCTFail("Layout must not delete a moved Note");
                                return false
                            },
                            onToggleMovedNoteBookmark:
                            {
                                _, _, _ in
                                XCTFail("Layout must not change a moved Note bookmark");
                                return false
                            },
                            registerNewNote:
                            {
                                _ in
                            },
                            viewportDefaults: defaults
                        ).defaultAppStorage(defaults))

                    window.frame = CGRect(x: 0, y: 0, width: width, height: 852)
                    window.rootViewController = controller

                    window.makeKeyAndVisible()
                    controller.view.layoutIfNeeded()

                    try await Task.sleep(for: .milliseconds(100))

                    let cards = try XCTUnwrap(collectionView(in: controller.view))      /* Card records under inspection */

                    measured[kind] = cards.bounds.width

                    XCTAssertGreaterThan(cards.bounds.width, 0)
                    XCTAssertEqual(fixture, original)
                }


                let listWidth          = try XCTUnwrap(measured[.list])         /* Proposed List width       */
                let boardWidth         = try XCTUnwrap(measured[.board])        /* Proposed Board width      */
                let expectedDifference =                                        /* Expected difference       */
                preset == .standard ? max(0, width - 28 - min(360, width - 64)) : 0              /* Expected width difference */

                XCTAssertEqual(listWidth - boardWidth, expectedDifference, accuracy: 1)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRenderedCardsFitContentWithoutQuarterScreenHeights
    /// @brief      Measure compact summaries and accessibility growth
    /// @details    Hosts both presets and rejects layout callbacks that would mutate the card
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    @MainActor
    func testRenderedCardsFitContentWithoutQuarterScreenHeights()
    {
        let card = KanbanCard(                                                  /* Synthetic card fixture */
            id: 100, word: "Prepare a plan", listTitle: "Synthetic list")       /* Card value under verification */


        ///
        /// @fcn        PlenactBoardDocumentTests.testRenderedCardsFitContentWithoutQuarterScreenHeights.measuredHeight(_:size:width:)
        /// @brief      Measure a synthetic card at the requested preset and text size
        /// @details    Proposes ample height so the hosting controller reports content-fitting
        ///             height
        ///
        /// @param[in]  preset  Card presentation preset
        /// @param[in]  size    Dynamic Type environment value
        /// @param[in]  width   Proposed card width in points
        ///
        /// @return     (CGFloat) hosted card height in points
        ///
        func measuredHeight(_ preset: BoardPresentation, size: DynamicTypeSize, width: CGFloat) -> CGFloat
        {
            let view = KanbanCardView(          /* Hosted view under test */
                card: card, height: preset.minimumCardHeight, displaySettings: BoardDisplaySettings(),
                presentation: preset, labelLibrary: .starter,
                onUpdateCard:
                {
                    _ in
                    XCTFail("Layout must not edit a card")
                },
                onDeleteCard:
                {
                    XCTFail("Layout must not delete a card")
                },
                onArchiveCard:
                {
                    XCTFail("Layout must not archive a card")
                },
                onToggle:
                {
                    XCTFail("Layout must not toggle a card")
                }
            )
            .environment(\.dynamicTypeSize, size)

            let controller = UIHostingController(rootView: view)        /* Hosted controller for layout assertions */

            return controller.sizeThatFits(in: CGSize(width: width, height: 10_000)).height
        }


        let standard = measuredHeight(.standard, size: .large, width: 360)      /* Standard Card baseline         */
        let overview = measuredHeight(.overview, size: .large, width: 240)      /* Measured Overview panel height */

        XCTAssertGreaterThanOrEqual(standard, 112)
        XCTAssertLessThan(standard, 160)
        XCTAssertGreaterThanOrEqual(overview, 80)
        XCTAssertLessThan(overview, standard)
        XCTAssertGreaterThan(measuredHeight(.overview, size: .accessibility5, width: 292), overview)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardRelayoutAndPresetChangesDoNotMutateRetainedContent
    /// @brief      Retain the requested list and content through Board re-layout
    /// @details    Varies viewport/preset and compares active lists, archives, bookmarks, and
    ///             visible ID
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Fixture setup failures or cancellation of the layout delay
    ///
    @MainActor
    func testBoardRelayoutAndPresetChangesDoNotMutateRetainedContent() async throws
    {
        let suite    = "Plenact.BoardRelayoutTests.\(UUID().uuidString)"        /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        var lists = SampleData.lists    /* Board lists under verification */

        lists[0].archiveCard(id: lists[0].cards[0].id)

        var archived = SampleData.lists[1]      /* Archived value for restoration checks */

        archived.isArchived = true

        var archives         = [archived]                               /* Archived-card collection               */
        var saved: Set<Int>  = [lists[0].archivedCards[0].id]           /* Persisted value under verification     */
        let focusedListID    = lists[3].id                              /* Focused List identifier                */
        var targetList: Int? = focusedListID                            /* List identity to focus after relayout  */
        var targetCard: Int?                                            /* Card identity to reveal after relayout */
        var visibleListID: Int?                                         /* Visible List identifier                */
        let revealedTarget = expectation(                               /* Revealed target                        */
            description: "Reveal the requested middle list")    /* Card revealed by edge navigation       */
        var didRevealTarget  = false                                    /* Whether navigation revealed its target */
        let originalLists    = lists                                    /* List snapshots before movement         */
        let originalArchives = archives                                 /* Archive snapshots before movement      */
        let originalSaved    = saved                                    /* Saved-card identifiers before movement */
        let view             = ContentView(                             /* Hosted view under test                 */
            lists: Binding(get:
                {
                    lists
                }, set:
                {
                    lists = $0
                }),
            archivedLists: Binding(get:
                {
                    archives
                }, set:
                {
                    archives = $0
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
            savedCardIDs: Binding(get:
                {
                    saved
                }, set:
                {
                    saved = $0
                }),
            onListViewed:
            {
                listID in

                visibleListID = listID

                if listID == focusedListID && !didRevealTarget
                {
                    didRevealTarget = true

                    revealedTarget.fulfill()
                }
            },
            boardTitle: "Synthetic board",
            onListsChanged:
            {
                _ in
                XCTFail("Presentation must not request a Board save")
            },
            retainedAttachmentLists:
            {
                []
            }
        )
        .defaultAppStorage(defaults)

        let controller = UIHostingController(rootView: view)                    /* Hosted controller for layout assertions */
        let scene      = try XCTUnwrap(                                         /* Owning window scene                     */
            UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)                                                           /* Active scene for UI hosting     */
        let previousKeyWindow = scene.windows.first(where: \.isKeyWindow)       /* Previously active key window            */
        let window            = UIWindow(windowScene: scene)                    /* Temporary window for UI hosting         */

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = controller

        window.makeKeyAndVisible()

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previousKeyWindow?.makeKey()
        }


        await fulfillment(of: [revealedTarget], timeout: 2)

        for preset in BoardPresentation.allCases
        {
            defaults.set(preset.rawValue, forKey: BoardPresentation.storageKey)

            for size in [CGSize(width: 393, height: 852), CGSize(width: 852, height: 393)]
            {
                window.frame.size = size
                controller.view.frame = window.bounds

                controller.view.setNeedsLayout()
                controller.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(100))

                XCTAssertEqual(lists, originalLists)
                XCTAssertEqual(archives, originalArchives)
                XCTAssertEqual(saved, originalSaved)
                XCTAssertEqual(visibleListID, focusedListID)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCurrentWeekWithoutDisplayedKeyHidesOnlyPastCapture
    /// @brief      Verify current week without displayed key hides only past capture
    /// @details    Checks `footer.frame.height` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCurrentWeekWithoutDisplayedKeyHidesOnlyPastCapture() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let calendar = Calendar.current
        let now = Date.now

        ///
        /// @fcn        PlenactBoardDocumentTests.testCurrentWeekWithoutDisplayedKeyHidesOnlyPastCapture.rows(_:)
        /// @brief      Resolve rows
        /// @details    Uses `list.numberOfItems` and `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UICollectionView?) rows when available
        ///
        func rows(_ view: UIView) -> UICollectionView? {
            if let list = view as? UICollectionView, list.numberOfSections > 0,
               (3...4).contains(list.numberOfItems(inSection: 0)) { return list }
            return view.subviews.lazy.compactMap { rows($0) }.first
        }


        let suite = "WeekCapture." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for (offset, navigated) in [(-1, false), (0, false), (1, false), (-1, true), (-8, true)] {
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: now))
            var week = DatedPlanningWeek.make(for: date, calendar: calendar)
            let id = week.prepareDay(date)
            var list = try XCTUnwrap(week.collection.lists.first { $0.id == id })
            list.cards = [KanbanCard(id: 1, word: "Walk", listTitle: list.title, checklists: [])]
            week.collection.lists = [list]
            let access = PlanningCalendarAccess(
                document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: offset == -8 ? [] : [week]),
                library: [], saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {},
                openLibraryCard: { _ in }, saveLibrary: { _ in false })
            let key = BoardViewportMemory.prefix + week.id.uuidString
            defer { UserDefaults.standard.removeObject(forKey: key) }
            // Match the root Week tab. Only calendar navigation supplies planningDisplayedWeekKey.
            let host = UIHostingController(rootView: ContentView(lists: .constant([list]),
                onListsChanged: { _ in }, personalCollectionID: navigated ? week.id : nil,
                displayedDayListIDs: offset == -8 ? week.dayListIDs : nil,
                viewportOwnerID: week.id)
                .environment(\.planningCalendarAccess, access)
                .environment(\.planningDisplayedWeekKey, navigated ? week.startKey : nil)
                .defaultAppStorage(defaults))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(450))
            host.view.layoutIfNeeded()
            let collection = try XCTUnwrap(rows(host.view), "Day offset \(offset)")
            let footer = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 2, section: 0)))
            XCTAssertEqual(footer.frame.height <= 16, offset < 0, "Day offset \(offset)")
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListCountDefaultsAndIndependentPreferences
    /// @brief      Verify list count defaults and independent preferences
    /// @details    Checks that `counts.boards` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testListCountDefaultsAndIndependentPreferences() throws
    {
        let suite = "BoardListCounts." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let counts = BoardListCounts(store: store)
        XCTAssertFalse(counts.visible(isWeek: true))
        XCTAssertTrue(counts.visible(isWeek: false))

        counts.week = true
        XCTAssertTrue(counts.boards)
        counts.boards = false
        let saved = BoardListCounts(store: store)
        XCTAssertTrue(saved.visible(isWeek: true))
        XCTAssertFalse(saved.visible(isWeek: false))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekHeaderShortcutsFollowFilterAndActualZoom
    /// @brief      Verify week header shortcuts follow filter and actual zoom
    /// @details    Checks that `board.showsZoom` is true and `board.resetsCurrentPreset` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testWeekHeaderShortcutsFollowFilterAndActualZoom()
    {
        for panoramic in [false, true]
        {
            for scale: CGFloat in [0.25, 0.62, 0.999, 1, 1.25]
            {
                let week = BoardHeaderShortcuts(isWeek: true, scale: scale, panoramic: panoramic)
                XCTAssertFalse(week.showsCompletionFilter(hidden: false))
                XCTAssertTrue(week.showsCompletionFilter(hidden: true))
                XCTAssertEqual(week.showsZoom, scale < 1)
                let restored = BoardPanoramicZoom.preset(panoramic: week.resetsCurrentPreset ? panoramic : !panoramic)
                XCTAssertEqual(restored, 1)

                let board = BoardHeaderShortcuts(isWeek: false, scale: scale, panoramic: panoramic)
                XCTAssertTrue(board.showsCompletionFilter(hidden: false))
                XCTAssertTrue(board.showsZoom)
                XCTAssertFalse(board.resetsCurrentPreset)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekHeaderRecognizesCurrentAndNavigatedWeeksWithoutIncludingPersonalBoards
    /// @brief      Verify week header recognizes current and navigated weeks without including
    ///             personal boards
    /// @details    Checks `ContentView.isWeekBoard` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testWeekHeaderRecognizesCurrentAndNavigatedWeeksWithoutIncludingPersonalBoards()
    {
        XCTAssertTrue(ContentView.isWeekBoard(collectionID: nil, displayedWeekKey: nil))
        XCTAssertTrue(ContentView.isWeekBoard(collectionID: UUID(), displayedWeekKey: "2026-12-14"))
        XCTAssertFalse(ContentView.isWeekBoard(collectionID: UUID(), displayedWeekKey: nil))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardHeaderSwipeAreaFillsAvailableWidth
    /// @brief      Keep short Board titles from shrinking the header swipe target
    /// @details    Measures the actual header title region at several available widths, with and
    ///             without a Library back action, and checks its minimum touch height
    ///
    /// @return     (Void) records assertion failures for a narrow swipe target
    ///
    @MainActor
    func testBoardHeaderSwipeAreaFillsAvailableWidth()
    {
        for hasBackAction in [false, true]
        {
            let header = BoardHeader(                           /* Rendered Board header */
                settings: .constant(BoardDisplaySettings()),
                presentation: .constant(.standard),
                activeMembers: [],
                memberColors: [:],
                onRenameMember:
                {
                    _, _ in
                },
                onDeleteMember:
                {
                    _ in
                },
                onSetMemberColor:
                {
                    _, _ in
                },
                onOpenCalendar:
                {
                    XCTFail("Layout must not open the calendar")
                },
                title: hasBackAction ? "Week" : "Plenact",
                subtitle: "Plan",
                allowsAddingLists: true,
                onClose: hasBackAction ?
                {
                } : nil,
                onViewArchivedLists:
                {
                },
                onArchiveBoard: nil,
                onDeleteBoard: nil,
                deleteBoardTitle: "Delete Board",
                onJumpToFirstList:
                {
                    XCTFail("Layout must not navigate")
                },
                onJumpToLastList:
                {
                    XCTFail("Layout must not navigate")
                },
                isWeekBoard: true,
                onAddList:
                {
                }
            )
            XCTAssertTrue(header.isWeekBoard)
            XCTAssertEqual(header.calendarOnTitle, !hasBackAction)
            let controller = UIHostingController(       /* Native view controller */
                rootView: header.titleSwipeArea)        /* Hosted controller for layout assertions */

            for width in [CGFloat(180), 280, 600]
            {
                let size = controller.sizeThatFits(             /* Content or layout size */
                    in: CGSize(width: width, height: 200))      /* Proposed layout dimensions */

                XCTAssertEqual(size.width, width, accuracy: 0.5,
                    "Blank header space must belong to the swipe area"
                )
                XCTAssertGreaterThanOrEqual(size.height, 44)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardHeaderSwipeMapsDeliberateHorizontalGesturesToBoundaries
    /// @brief      Recognize intentional horizontal header swipes without capturing vertical
    ///             movement
    /// @details    Checks left/right direction, minimum travel, vertical-dominant drags, and
    ///             nonfinite gesture values
    ///
    /// @return     (Void) records assertion failures for swipe classification
    ///
    func testBoardHeaderSwipeMapsDeliberateHorizontalGesturesToBoundaries()
    {
        XCTAssertEqual(BoardListReordering.boundary(forHorizontalSwipe: CGSize(width: -60, height: 8)), .last)
        XCTAssertEqual(BoardListReordering.boundary(forHorizontalSwipe: CGSize(width: 60, height: -8)), .first)
        XCTAssertNil(BoardListReordering.boundary(forHorizontalSwipe: CGSize(width: -47, height: 0)))
        XCTAssertNil(BoardListReordering.boundary(forHorizontalSwipe: CGSize(width: 70, height: 55)))
        XCTAssertNil(BoardListReordering.boundary(forHorizontalSwipe: CGSize(width: CGFloat.infinity, height: 0)))
        XCTAssertNil(BoardListReordering.boundary(forHorizontalSwipe: CGSize(width: 70, height: CGFloat.nan)))
        XCTAssertNil(
            BoardListReordering.boundary(
                forHorizontalSwipe: CGSize(width: 100, height: 0), minimumDistance: CGFloat.infinity
            ))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardDropGeometryUsesMidpointsAndRejectsOutsideViewport
    /// @brief      Verify insertion targeting across row midpoints and viewport boundaries
    /// @details    Uses synthetic offset frames to check empty lists, gaps, nonfinite coordinates,
    ///             missing measurements, and unmeasured trailing rows without moving records
    ///
    /// @return     (Void) records assertion failures for incorrect geometry targets
    ///
    func testCardDropGeometryUsesMidpointsAndRejectsOutsideViewport()
    {
        let lists = [           /* Ordered List records */
            KanbanList(
                id: 10, title: "A",
                cards: [                                                /* Board lists under verification */
                    KanbanCard(id: 1, word: "A", listTitle: "A"),
                    KanbanCard(id: 2, word: "B", listTitle: "A"),
                    KanbanCard(id: 3, word: "C", listTitle: "A")
                ]), KanbanList(id: 20, title: "Empty", cards: [])
        ]
        let listFrames = [                                      /* List frames */
            10: CGRect(x: 100, y: 50, width: 200, height: 600),         /* Rendered List frame map */
            20: CGRect(x: 320, y: 50, width: 180, height: 160)
        ]
        let frames = [                                          /* Frames lookup entries */
            1: CGRect(x: 100, y: 130, width: 200, height: 100),         /* Measured layout frames */
            2: CGRect(x: 100, y: 238, width: 200, height: 100),
            3: CGRect(x: 100, y: 346, width: 200, height: 100)
        ]
        let viewport = CGRect(x: 100, y: 50, width: 400, height: 600)           /* Visible Board viewport */


        ///
        /// @fcn        PlenactBoardDocumentTests.testCardDropGeometryUsesMidpointsAndRejectsOutsideViewport.target(_:_:frames:)
        /// @brief      Resolve a synthetic drop point relative to the fixture viewport
        /// @details    Adds the viewport origin to test coordinates and forwards the selected row
        ///             frames to canonical target resolution
        ///
        /// @param[in]  x       Horizontal test offset from the fixture viewport origin
        /// @param[in]  y       Vertical test offset from the fixture viewport origin
        /// @param[in]  frames  Synthetic card frames used for this target query
        ///
        /// @return     (BoardCardDropTarget?) resolved fixture target, or nil for a rejected point
        ///
        func target(_ x: CGFloat, _ y: CGFloat, frames: [Int: CGRect] = frames) -> BoardCardDropTarget?
        {
            BoardCardMovement.target(
                for: 99, at: CGPoint(x: x + viewport.minX, y: y + viewport.minY), viewport: viewport,
                lists: lists, listFrames: listFrames, cardFrames: frames)
        }


        XCTAssertEqual(target(50, 129), BoardCardDropTarget(listID: 10, beforeCardID: 1))
        XCTAssertEqual(target(50, 130), BoardCardDropTarget(listID: 10, beforeCardID: 2))
        XCTAssertEqual(target(50, 238), BoardCardDropTarget(listID: 10, beforeCardID: 3))
        XCTAssertEqual(target(50, 400), BoardCardDropTarget(listID: 10, beforeCardID: nil))
        XCTAssertEqual(target(250, 100), BoardCardDropTarget(listID: 20, beforeCardID: nil))
        XCTAssertNil(target(210, 100))
        XCTAssertNil(target(-1, 100))
        XCTAssertNil(target(401, 100))
        XCTAssertNil(target(50, 601))
        XCTAssertNil(target(.nan, 100))
        XCTAssertNil(
            BoardCardMovement.target(
                for: 99, at: CGPoint(x: 150, y: 150),
                viewport: CGRect(x: 100, y: 50, width: CGFloat.infinity, height: 600),
                lists: lists, listFrames: listFrames, cardFrames: frames))
        XCTAssertNil(target(50, 100, frames: [:]))
        XCTAssertEqual(
            target(50, 280, frames: [2: frames[2]!]), BoardCardDropTarget(listID: 10, beforeCardID: 3),
            "A long list's viewport edge must not silently append past unmeasured rows")
        XCTAssertEqual(lists[0].cards.map(\.id), [1, 2, 3], "Hovering must not move records")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWholeCardDragSourcesAndInsertionMarkersKeepNativeListRowIdentityAndLayout
    /// @brief      Verify hosted card rows install native drag and one shared list receiver
    /// @details    Checks row count, enabled drag sources, receiver identity, collection
    ///             delegation, and bounds across presentation presets and accessibility text sizes.
    ///             Restores the prior key window after the synthetic layout fixture
    ///
    /// @return     (Void) records assertion failures for interaction installation or row layout
    ///
    /// @throws     Propagates fixture setup, unwrap, or operation errors to XCTest
    ///
    @MainActor
    func testWholeCardDragSourcesAndInsertionMarkersKeepNativeListRowIdentityAndLayout() async throws
    {
        let list = KanbanList(                                          /* Synthetic list fixture          */
            id: 1, title: "Synthetic",
            cards: [                                                                            /* List state under verification */
                KanbanCard(id: 10, word: "A card with a longer title", listTitle: "Synthetic"),
                KanbanCard(id: 11, word: "", listTitle: "Synthetic", isDivider: true),
                KanbanCard(id: 12, word: "Another card", listTitle: "Synthetic")
            ])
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
        /// @fcn        PlenactBoardDocumentTests.testWholeCardDragSourcesAndInsertionMarkersKeepNativeListRowIdentityAndLayout.collectionView(in:)
        /// @brief      Find the first collection view in the hosted synthetic view tree
        /// @details    Returns the current view when it is a collection, otherwise recursively
        ///             searches its subviews in order
        ///
        /// @param[in]  view  Root view to search for the hosted collection
        ///
        /// @return     (UICollectionView?) first collection view found, or nil when none exists
        ///
        func collectionView(in view: UIView) -> UICollectionView?
        {
            if let collection = view as? UICollectionView       /* Matched native List collection view */
            {
                return collection
            }


            return view.subviews.compactMap
            {
                collectionView(in: $0)
            } .first
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testWholeCardDragSourcesAndInsertionMarkersKeepNativeListRowIdentityAndLayout.importanceMarker(in:outcome:)
        /// @brief      Locate a rendered star control's native geometry marker
        /// @details    Searches public view descendants inside the real hosted List cell
        ///
        /// @param[in]  view     Card content subtree to inspect
        /// @param[in]  outcome  Outcome (Bool)
        ///
        /// @return     (ImportanceInteractionRegion.Marker?) first star marker
        ///
        func importanceMarker(in view: UIView, outcome: Bool = false) -> ImportanceInteractionRegion.Marker?
        {
            if let marker = view as? ImportanceInteractionRegion.Marker, marker.isOutcomeControl == outcome {
                return marker
            }
            return view.subviews.compactMap { importanceMarker(in: $0, outcome: outcome) }.first
        }


        for (preset, textSize, width, today, past, height) in [
            (BoardPresentation.standard, DynamicTypeSize.large, 360.0, false, false, 700.0),
            (.overview, .large, 240.0, false, false, 700.0),
            (.standard, .accessibility5, 320.0, false, false, 700.0),
            (.standard, .large, 300.0, true, false, 320.0),
            (.standard, .large, 300.0, true, false, 700.0),
            (.standard, .large, 360.0, false, true, 700.0)
        ]
        {
            var fixture = list
            if past {
                fixture.cards[0].isInactive = true
                fixture.cards[2].isInactive = true
            }
            let pull = WeekShortcutPull()
            let links = QuickListNavigation.weekShortcuts(isWeek: true, isToday: today,
                in: QuickListNavigation.names.map { DefaultListTutorial.makeStarter(title: $0) })
            let view = KanbanListView(                                                          /* Hosted view under test */
                list: fixture, availableListHeight: height, displaySettings: BoardDisplaySettings(),
                presentation: preset, labelLibrary: .starter, toggleCardTitle:
                {
                    _ in
                },
                canMoveEarlier: false, canMoveLater: false, onAddCard:
                {
                    _ in
                    true
                },
                onCopyList:
                {
                }, onMoveList:
                {
                    _ in
                }, onSortList:
                {
                    _ in
                }, onArchiveCompleted:
                {
                },
                archivedCards: .constant([]), onRestoreArchivedCard:
                {
                    _ in
                },
                onDeleteArchivedCard:
                {
                    _ in
                }, onArchiveList:
                {
                    false
                }, onDeleteList:
                {
                },
                onDeleteCard:
                {
                    _ in
                }, onArchiveCard:
                {
                    _ in false
                },
                onUpdateCard:
                {
                    _ in
                    XCTFail("Layout must not update records")
                },
                onMoveCard:
                {
                    _, _ in
                    XCTFail("Layout must not reorder records")
                },
                onListDragChanged:
                {
                    _ in
                }, onListDragEnded:
                {
                },
                draggedCardID: today ? nil : 10, dropBeforeCardID: today ? nil : 12, isCardDropTarget: !today,
                onCardDragChanged:
                {
                    _, _ in
                    XCTFail("Layout must not begin a drag")
                },
                onCardDragEnded:
                {
                    _, _, _ in
                },
                isPastDay: past, isCurrentDay: today, weekShortcuts: links, shortcutPull: pull
            ).environment(\.dynamicTypeSize, textSize)
            .environment(
                \.libraryImportance,
                LibraryImportanceAccess(
                    contains:
                    {
                        $0 == 10
                    }, set:
                    {
                        _, _ in
                    },
                    level:
                    {
                        $0 == 10 ? 3 : 0
                    }))
            let controller = UIHostingController(rootView: view)        /* Hosted controller for layout assertions */

            window.frame = CGRect(x: 0, y: 0, width: width, height: 800)
            window.rootViewController = controller

            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))

            let collection = try XCTUnwrap(                                     /* Synthetic collection fixture */
                collectionView(in: controller.view))                            /* Collection state under verification */
            let itemCount = (0 ..< collection.numberOfSections).reduce(0)       /* Item count                   */
            {                                                                   /* Expected item count          */
                $0 + collection.numberOfItems(inSection: $1)
            }


            XCTAssertEqual(itemCount, 5,
                "No shortcut row or handle should appear before a deliberate pull"
            )

            let guidanceFrame = try XCTUnwrap(collection.layoutAttributesForItem(
                at: IndexPath(item: 0, section: 0))).frame                              /* Hidden guidance row */
            let firstCardFrame = try XCTUnwrap(collection.layoutAttributesForItem(
                at: IndexPath(item: 1, section: 0))).frame                              /* First visible Card row */

            XCTAssertLessThanOrEqual(guidanceFrame.height, 1,
                "Hidden guidance must not reserve a row"
            )
            XCTAssertLessThanOrEqual(firstCardFrame.minY, 6,
                "Cards should begin at the top of the List content"
            )


            let dragSources = collection.visibleCells.flatMap           /* Drag sources */
            {
            cell in                                             /* Registered drag-source views */
                cell.contentView.interactions.compactMap
                {
                    $0 as? UIDragInteraction
                } .filter
                {
                    $0.delegate is BoardCardDragSource.Coordinator
                }
            }


            XCTAssertFalse(dragSources.isEmpty, "Visible card bodies must have a native drag source")

            let starSource = try XCTUnwrap(                                             /* Star source    */
                dragSources.first
                {
                    source in
                    source.view.flatMap
                    {
                        importanceMarker(in: $0)
                    }
                    != nil
                })
            let starContainer = try XCTUnwrap(starSource.view)                          /* Star container */
            let starMarker    = try XCTUnwrap(importanceMarker(in: starContainer))      /* Star marker    */

            XCTAssertGreaterThan(starMarker.bounds.width, 0)

            let starPoint = starMarker.convert(                                                         /* Star point */
                CGPoint(x: starMarker.bounds.midX, y: starMarker.bounds.midY), to: starContainer)
            let dragOwner =                                                                             /* Drag owner */
                try XCTUnwrap(starSource.delegate as? BoardCardDragSource.Coordinator)

            XCTAssertFalse(
                dragOwner.canBegin(at: starPoint, in: starContainer),
                    "Holding the stars must not lift the Card"
                )
            let checkbox = try XCTUnwrap(importanceMarker(in: starContainer, outcome: true))
            let checkboxPoint = checkbox.convert(CGPoint(x: checkbox.bounds.midX, y: checkbox.bounds.midY), to: starContainer)
            XCTAssertFalse(dragOwner.canBegin(at: checkboxPoint, in: starContainer),
                "Holding the outcome menu must not lift the Card")
            XCTAssertTrue(
                dragOwner.canBegin(at: CGPoint(x: starContainer.bounds.midX, y: starContainer.bounds.midY), in: starContainer),
                "The Card body must remain draggable")
            XCTAssertFalse(dragOwner.isDragging)

            let dividerCell =                                                                   /* Divider cell */
                try XCTUnwrap(collection.cellForItem(at: IndexPath(item: 2, section: 0)))

            XCTAssertTrue(
                dividerCell.contentView.interactions.contains
                {
                    ($0 as? UIDragInteraction)?.delegate is BoardCardDragSource.Coordinator
                }, "Divider rows must support the same native drag as Cards and Notes")
            XCTAssertTrue(dragSources.allSatisfy(\.isEnabled))
            XCTAssertEqual(
                collection.interactions.filter
                {
                    ($0 as? UIDropInteraction)?.delegate is BoardCardDropSurface.Coordinator
                } .count, 1, "Visible row probes must share exactly one native list drop receiver")
            XCTAssertTrue(
                collection.dropDelegate is BoardCardDropSurface.Coordinator,
                "The native List collection must forward its drop callbacks to canonical movement")
            XCTAssertGreaterThan(collection.bounds.height, 0)
            XCTAssertLessThanOrEqual(collection.bounds.width, width)
            if height == 700 && textSize == .large && preset == .standard {
                let capture = try XCTUnwrap(collection.layoutAttributesForItem(at: IndexPath(item: 4, section: 0)))
                if past {
                    XCTAssertEqual(collection.bounds.height, capture.frame.maxY, accuracy: 2,
                        "A short past day should end at its drop target")
                    XCTAssertLessThanOrEqual(capture.frame.height, 16, "Past days retain only the drop target")
                } else {
                    XCTAssertGreaterThan(capture.frame.height, 16, "Current and ordinary columns retain inline creation")
                }
            }
            if today {
                let footer = IndexPath(item: 4, section: 0)
                if height == 320 {
                    // No space is held back for shortcuts before the user reaches the bottom.
                    XCTAssertGreaterThan(collection.bounds.height, height - 64 - 24 - 72)
                    XCTAssertGreaterThan(collection.contentSize.height, collection.bounds.height)
                    collection.scrollToItem(at: footer, at: .bottom, animated: false)
                    collection.layoutIfNeeded()
                    try await Task.sleep(for: .milliseconds(100))
                } else {
                    // The entire short column fits at rest, including Add card.
                    XCTAssertLessThanOrEqual(collection.contentSize.height, collection.bounds.height + 1)
                }
                let cell = try XCTUnwrap(collection.cellForItem(at: footer))
                XCTAssertGreaterThanOrEqual(cell.bounds.height, 44 + 8 + 15,
                    "Today keeps extra space below Add card before the shortcut row")
                XCTAssertGreaterThanOrEqual(cell.frame.minY, collection.bounds.minY - 1)
                XCTAssertLessThanOrEqual(cell.frame.maxY, collection.bounds.maxY + 1)
                XCTAssertTrue(collection.alwaysBounceVertical)
                XCTAssertTrue(pull.scroll === collection, "Pull must observe the vertical List, never the Board")
                let up = CGPoint(x: 0, y: -100)
                pull.begin(overscroll: 0)
                pull.update(overscroll: WeekShortcutPull.threshold - 1, translation: up)
                pull.finish()
                XCTAssertFalse(pull.isOpen)
                pull.begin(overscroll: 0)
                pull.update(overscroll: WeekShortcutPull.threshold, translation: up)
                XCTAssertFalse(pull.isOpen, "Wait for release before revealing shortcuts")
                pull.finish()
                try await Task.sleep(for: .milliseconds(550))
                let buttons = IndexPath(item: 5, section: 0)
                let revealed = try XCTUnwrap(collection.cellForItem(at: buttons))
                XCTAssertLessThanOrEqual(revealed.frame.maxY, collection.bounds.maxY + 1)
                if height == 700 {
                    // Exercise the real row task, including removal of the space below Today.
                    try await Task.sleep(for: .seconds(1.8))
                    XCTAssertFalse(pull.isOpen)
                } else {
                    pull.close()
                }
                try await Task.sleep(for: .milliseconds(150))
                XCTAssertEqual(collection.numberOfItems(inSection: 0), 5)
            }
        }
    }
}


///
/// Empty picture deletion fixture
///
/// @section    Purpose
///     Own synthetic Day Cards and bookmarks for empty-Picture deletion and Undo tests
///
@MainActor
private final class EmptyPictureDeletionFixture: ObservableObject
{
    @Published var lists: [KanbanList]
    @Published var bookmarks: Set<Int> = [901]

    ///
    /// @fcn        EmptyPictureDeletionFixture.init(neighbor:)
    /// @brief      Create an empty Picture fixture with an optional neighboring Card
    /// @details    Sets `picture`, `picture.displayFormat` and `cards` before returning
    ///
    /// @param[in]  neighbor  Whether to include a second Card beside the empty Picture
    ///
    /// @return     (EmptyPictureDeletionFixture) Initialized EmptyPictureDeletionFixture
    ///
    init(neighbor: Bool)
    {
        var picture = KanbanCard(id: 901, word: "Empty picture", listTitle: "Test day",
                                 checklists: [], attachments: [], descriptionOverride: "Keep this")
        picture.displayFormat = .picture
        let cards = neighbor
            ? [picture, KanbanCard(id: 902, word: "Neighbor", listTitle: "Test day")]
            : [picture]
        lists = [KanbanList(id: 9, title: "Test day", cards: cards)]
    }


    ///
    /// @fcn        EmptyPictureDeletionFixture.delete(_:)
    /// @brief      Delete the fixture Card and bookmark from its synthetic Day List
    /// @details    Uses `BoardContentDeletion.card` and `lists.flatMap`
    ///
    /// @param[in]  id  Fixture or owner identifier selected by the operation
    ///
    /// @return     (Bool) True after the synthetic Card has been deleted
    ///
    func delete(_ id: Int) -> Bool
    {
        BoardContentDeletion.card(id, in: &lists, savedCardIDs: &bookmarks)
        return !lists.flatMap(\.cards).contains { $0.id == id }
    }
}


///
/// Empty picture deletion day host
///
/// @section    Purpose
///     Host the synthetic Day List with its owner identity and checked deletion callback
///
@MainActor
private struct EmptyPictureDeletionDayHost: View
{
    @ObservedObject var fixture: EmptyPictureDeletionFixture
    let owner: UUID

    ///
    /// @fcn        EmptyPictureDeletionDayHost.body
    /// @brief      Build the empty picture deletion day host interface
    /// @details    Composes `NavigationStack` and `TodayListDetailView` for
    ///             EmptyPictureDeletionDayHost
    ///
    /// @return     (some View) empty picture deletion day host content
    ///
    var body: some View
    {
        NavigationStack
        {
            TodayListDetailView(
                lists: $fixture.lists, reservedLists: [], labelLibrary: .constant(.starter),
                savedCardIDs: $fixture.bookmarks, listID: 9, currentUserName: "Test",
                onClose: {}, onOpenWeek: {}, onPermanentDelete: fixture.delete,
                representedDate: Calendar.current.startOfDay(for: .now))
        }
        .environment(\.cardMovementSource, owner)
    }
}

/// @section Purpose
///     Cover hosted empty-Picture deletion and Undo without blocking the Day interface
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedDayEmptyPictureAnimatedDeletionAndUndoRemainResponsive
    /// @brief      Verify hosted empty-Picture deletion and Undo remain responsive with and without
    ///             a neighbor
    /// @details    Checks that `card.coverAttachment` is nil and `deletion.media.isEmpty` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Template loading or transactional persistence fails
    ///
    @MainActor
    func testHostedDayEmptyPictureAnimatedDeletionAndUndoRemainResponsive() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        for hasNeighbor in [false, true]
        {
            let fixture = EmptyPictureDeletionFixture(neighbor: hasNeighbor)
            let host = UIHostingController(rootView:
                EmptyPictureDeletionDayHost(fixture: fixture, owner: UUID()))
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            var history = ListSwipeUndo()
            defer { history.expire() }
            for _ in 0..<5
            {
                let list = fixture.lists[0]
                let card = try XCTUnwrap(list.cards.first { $0.id == 901 })
                XCTAssertNil(card.coverAttachment)
                history.delete(card, from: list, bookmarks: fixture.bookmarks,
                               reduceMotion: false, cleanMedia: nil, save: fixture.delete)
                try await Task.sleep(for: .milliseconds(400))
                host.view.layoutIfNeeded()
                XCTAssertFalse(fixture.lists[0].cards.contains { $0.id == 901 })
                XCTAssertEqual(fixture.lists[0].cards.count, hasNeighbor ? 1 : 0)
                let deletion = try XCTUnwrap(history.deletions.last)
                XCTAssertTrue(deletion.media.isEmpty)
                history.undo(deletion)
                {
                    guard let restored = $0.restoring(in: fixture.lists,
                                                      bookmarks: fixture.bookmarks) else { return false }
                    fixture.lists = restored.0
                    fixture.bookmarks = restored.1
                    return true
                }
                try await Task.sleep(for: .milliseconds(250))
                XCTAssertEqual(fixture.lists[0].cards.first { $0.id == 901 }, card)
                XCTAssertTrue(fixture.bookmarks.contains(901))
            }
        }
    }
}
