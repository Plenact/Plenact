// -------------------------------------------------------------------------------------------------
// @file       BoardInteractionTests.swift
// @brief      Board Interaction regression tests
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
    /// @fcn        PlenactBoardDocumentTests.testRandomCardColorPreviewsRenderInLightAndDarkWithoutChangingRecords
    /// @brief      Verify random card color previews render in light and dark without changing
    ///             records
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(cards, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testRandomCardColorPreviewsRenderInLightAndDarkWithoutChangingRecords() async throws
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

        let list  =                                                     /* Synthetic list fixture           */
            KanbanList(id: 1, title: "Color examples", cards: [])
        let cards = [                                                   /* Card records under consideration */
            list.makeItem(
                id: 1, title: "Random header only",
                creationPreferences: LocalProfilePreferences(randomizesNewCardHeaders: true)),
            list.makeItem(
                id: 2, title: "Random background only",
                creationPreferences: LocalProfilePreferences(randomizesNewCardBackgrounds: true)),
            list.makeItem(
                id: 3, title: "Both colors",
                creationPreferences: LocalProfilePreferences(
                    randomizesNewCardHeaders: true, randomizesNewCardBackgrounds: true))
        ]
        let original = cards    /* Baseline before changes */

        for scheme in [ColorScheme.light, .dark]
        {
            let view = VStack(spacing: 12)      /* View being rendered */
            {
                ForEach(cards)
                {
                    card in
                    KanbanCardView(
                        card: card, height: 140, displaySettings: BoardDisplaySettings(), labelLibrary: .starter,
                        onUpdateCard:
                        {
                            _ in
                            XCTFail("Rendering must not edit")
                        }, onDeleteCard:
                        {
                        }, onArchiveCard:
                        {
                        },
                        onToggle:
                        {
                        })
                }

                BoardGalleryTile(card: cards[2])
            } .padding().background(Color(.systemGroupedBackground)).preferredColorScheme(scheme)
            let host = UIHostingController(rootView: view)                                              /* Synthetic SwiftUI host */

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
                    "plenact-random-card-colors-\(scheme).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("RANDOM_CARD_COLORS_RENDER=" + url.path)
            XCTAssertEqual(cards, original)
        }

        let settings = UIHostingController(                             /* Workspace settings snapshot */
            rootView: PlanSettingsView(lists: [list], onSaveProfile:
                {
                    _ in
                    XCTFail("Rendering must not save")
                }))

        window.rootViewController = settings

        try await Task.sleep(for: .milliseconds(200))

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: settings.view.bounds).image
        {
            _ in
            settings.view.drawHierarchy(in: settings.view.bounds, afterScreenUpdates: true)
        }

        let url =                                                               /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-random-card-color-settings.png")

        try XCTUnwrap(image.pngData()).write(to: url)
        print("RANDOM_CARD_COLORS_RENDER=" + url.path)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListHeaderIconDefaultsAndExplicitChoicesPersist
    /// @brief      Verify list header icon defaults and explicit choices persist
    /// @details    Exercises `custom.headerAppearance`, `legacy.headerAppearance`,
    ///             `restored.headerAppearance`. Checks `XCTAssertFalse(custom.showsIconInHeader)`;
    ///             `XCTAssertNil(custom.headerAppearance())`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testListHeaderIconDefaultsAndExplicitChoicesPersist() throws
    {
        var custom =                                            /* User-defined configuration */
            KanbanList(id: 7, title: "Custom list", cards: [])

        custom.appearance = ItemAppearance(icon: .tasks)

        XCTAssertFalse(custom.showsIconInHeader)
        XCTAssertNil(custom.headerAppearance())

        custom.appearance?.showsIconInHeader = true

        XCTAssertEqual(custom.headerAppearance()?.icon, .tasks)

        custom.appearance?.showsIconInHeader = false

        let roundTrip =                                                                         /* Round trip */
            try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(custom))

        XCTAssertFalse(roundTrip.showsIconInHeader)

        let explicitOff = ItemAppearance(showsIconInHeader: false)      /* Explicit off */

        XCTAssertFalse(explicitOff.isEmpty)
        for title in ["On the Table", "In the Queue", "Scheduled"]
        {
            var legacy = KanbanList(id: 1, title: title, cards: [])     /* Earlier-format input */

            XCTAssertTrue(legacy.showsIconInHeader)
            XCTAssertNotNil(legacy.headerAppearance()?.icon)

            legacy.appearance = explicitOff

            let restored =                                                                      /* Recovered state under review */
                try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(legacy))

            XCTAssertTrue(restored.hasFixedHeaderIcon)
            XCTAssertTrue(restored.showsIconInHeader)
            XCTAssertNotNil(restored.headerAppearance())
            XCTAssertTrue(DefaultListTutorial.makeStarter(title: title).lists[0].showsIconInHeader)
        }

        custom.appearance = ItemAppearance(showsIconInHeader: true)

        XCTAssertEqual(custom.headerAppearance(collectionIcon: .upcoming)?.icon, .upcoming)
        XCTAssertEqual(custom.headerAppearance()?.icon, .notes)

        custom.appearance?.showsIconInHeader = false

        XCTAssertNil(custom.headerAppearance(collectionIcon: .upcoming))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testToolbarRevisitMenuRendersWithoutChoosingOrChangingHistory
    /// @brief      Verify toolbar revisit menu renders without choosing or changing history
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(UserDefaults.standard.data(forKey: ActivityRecentStore.key),
    ///             history)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testToolbarRevisitMenuRendersWithoutChoosingOrChangingHistory() async throws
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

        let history =                                                   /* Retained edit history */
            UserDefaults.standard.data(forKey: ActivityRecentStore.key)

        for scheme in [ColorScheme.light, .dark]
        {
            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: ToolbarRevisitMenu
                {
                    _ in
                    XCTFail("Rendering must not navigate")
                }
                .background(.regularMaterial).preferredColorScheme(scheme))

            window.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(200))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let path =          /* Filesystem or navigation path */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-revisit-\(scheme).png"
                )

            try XCTUnwrap(image.pngData()).write(to: path);
            print("REVISIT_RENDER=" + path.path)
        }

        XCTAssertEqual(UserDefaults.standard.data(forKey: ActivityRecentStore.key), history)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayDistributionBannerRendersWithNoPlanWrites
    /// @brief      Verify day distribution banner renders with no plan writes
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(UserDefaults.standard.data(forKey: DailyPlanStore.key), before)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDayDistributionBannerRendersWithNoPlanWrites() async throws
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

        let before   =                                                  /* State before the operation       */
            UserDefaults.standard.data(forKey: DailyPlanStore.key)
        let calendar = Calendar.current                                 /* Date calculation calendar        */
        let day      = calendar.startOfDay(for: .now)                   /* Day under consideration          */
        let cards    = (0 ..< 5).map                                    /* Card records under consideration */
        {
            i in
            KanbanCard(
                id: i, word: "Planned activity", listTitle: "Today", isTitleChecked: i % 2 == 0,
                startDate: day.addingTimeInterval(Double(i + 7) * 3600),
                dueDate: day.addingTimeInterval(Double(i + 8) * 3600),
                labelIDs: [LabelLibrary.dayAreaLabels[i].id], startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
        }

        for (name, items, scheme) in [
            ("populated", cards, ColorScheme.light), ("empty", [], .light), ("dark", cards, .dark),
            ("past", cards, .light), ("past-empty", [], .light), ("past-large", cards, .dark)
        ]
        {
            let renderedItems = items.map
            {
                source in
                var card = source
                if name.hasPrefix("past")
                {
                    card.startDate = source.startDate.flatMap
                        { calendar.date(byAdding: .day, value: -1, to: $0) }
                    card.dueDate = source.dueDate.flatMap
                        { calendar.date(byAdding: .day, value: -1, to: $0) }
                }
                return card
            }
            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: ScrollView
                {
                    DayScheduleOverview(
                        cards: renderedItems, labels: LabelLibrary.starter.includingDayAreas,
                        day: name.hasPrefix("past")
                            ? calendar.date(byAdding: .day, value: -1, to: day)! : day,
                        onOpenPlan: { XCTFail("Rendering must not open the plan") })
                        .padding(16)
                }
                .environment(\.dynamicTypeSize, name == "past-large" ? .accessibility3 : .large)
                .preferredColorScheme(scheme))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-day-distribution-\(name).png")

            try XCTUnwrap(image.pngData()).write(to: url);
            print("DAY_DISTRIBUTION_RENDER=" + url.path)
        }

        XCTAssertEqual(UserDefaults.standard.data(forKey: DailyPlanStore.key), before)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayPerspectiveRendersWithoutMutatingPlansOrLists
    /// @brief      Verify today perspective renders without mutating plans or lists
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(UserDefaults.standard.data(forKey: DailyPlanStore.key),
    ///             beforePlans)`; `XCTAssertEqual(UserDefaults.standard.data(forKey:
    ///             ReviewRhythmStore.dismissalsKey), beforeRhythm)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTodayPerspectiveRendersWithoutMutatingPlansOrLists() async throws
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

        let beforePlans  = UserDefaults.standard.data(forKey: DailyPlanStore.key)       /* Before plans     */
        let beforeRhythm =                                                              /* Before rhythm    */
            UserDefaults.standard.data(forKey: ReviewRhythmStore.dismissalsKey)
        let completed    = [                                                            /* Completion state */
            KanbanCard(id: 1, word: "Make time for family", listTitle: "Today", isTitleChecked: true, checklists: [])
        ]
        let tomorrow = KanbanList(      /* Following local day */
            id: 2, title: "Tomorrow",
            cards: [
                KanbanCard(id: 2, word: "A thoughtful start", listTitle: "Tomorrow", checklists: []),
                KanbanCard(id: 3, word: "A long walk and a little room to think", listTitle:
                    "Tomorrow", checklists: [])
            ])

        for (name, done, next, scheme, width) in [
            ("populated", completed, Optional(tomorrow), ColorScheme.light, CGFloat(393)),
            ("quiet", [], nil, .light, 393),
            ("quiet-dark", [], nil, .dark, 393),
            ("quiet-accessibility", [], nil, .light, 393),
            ("dark-tablet", completed, Optional(tomorrow), .dark, 820)
        ]
        {
            let view = ScrollView       /* View being rendered */
            {
                TodayPerspectiveSection(
                    completed: done, tomorrowList: next,
                    onReview:
                    {
                        _ in
                        XCTFail("Rendering must not open review")
                    },
                    onSettings:
                    {
                        XCTFail("Rendering must not open settings")
                    },
                    onReflect:
                    {
                        XCTFail("Rendering must not open a plan")
                    },
                    onPrepare:
                    {
                        XCTFail("Rendering must not create a plan")
                    }
                )
                .padding(20)
            } .background(Color(.systemGroupedBackground)).preferredColorScheme(scheme)
            .dynamicTypeSize(name == "quiet-accessibility" ? .accessibility3 : .large)
            let host = UIHostingController(rootView: view)                              /* Synthetic SwiftUI host */

            window.frame = CGRect(x: 0, y: 0, width: width, height: 1000)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            // Allow the quiet landscape's welcome to finish before capturing its settled layout
            try await Task.sleep(for: .milliseconds(done.isEmpty ? 2100 : 250))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let path =          /* Filesystem or navigation path */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-perspective-\(name).png"
                )

            try XCTUnwrap(image.pngData()).write(to: path)
            print("PERSPECTIVE_RENDER=" + path.path)
        }

        XCTAssertEqual(UserDefaults.standard.data(forKey: DailyPlanStore.key), beforePlans)
        XCTAssertEqual(UserDefaults.standard.data(forKey: ReviewRhythmStore.dismissalsKey), beforeRhythm)
        XCTAssertTrue(completed[0].isTitleChecked)
        XCTAssertEqual(tomorrow.cards.count, 2)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusOverflowRetainsNativeScrollingToLastMatchingItem
    /// @brief      Verify focus overflow retains native scrolling to last matching item
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(entries.count, 9)`; `XCTAssertTrue(inner.isScrollEnabled)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testFocusOverflowRetainsNativeScrollingToLastMatchingItem() async throws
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

        let cards = (1 ... 9).map       /* Card records under consideration */
        {
            KanbanCard(id: $0, word: "Focus task \($0)", listTitle: "Today", checklists: [])
        }

        let list    = KanbanList(id: 1, title: "Today", cards: cards)           /* Synthetic list fixture   */
        let prefs   = LocalProfilePreferences(todayFocusItemCount: 4)           /* Prefs comparison fixture */
        let entries = prefs.todayFocusEntries(in: cards)                        /* Entries being processed  */

        XCTAssertEqual(entries.count, 9)

        let host = UIHostingController(         /* Synthetic SwiftUI host */
            rootView: ScrollView
            {
                TodayFocusSection(
                    list: list, cards: cards, entries: entries, groupsBySection: false, chronological: false,
                    onToggleCard:
                    {
                        _ in
                        XCTFail("Scrolling must not edit")
                    }, onOpenCard:
                    {
                        _ in
                    },
                    onDeleteCard:
                    {
                        _ in
                        XCTFail("Scrolling must not delete");
                        return false
                    }, onOpenTodayList:
                    {
                    }
                )
                .padding(20)
            })

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(400))
        // Recurse through parent scroll views as well as ordinary containers


        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusOverflowRetainsNativeScrollingToLastMatchingItem.allScrollViews(_:)
        /// @brief      Find all scroll views in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UIScrollView. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIScrollView]) resulting values in the ordering described above
        ///
        func allScrollViews(_ view: UIView) -> [UIScrollView]
        {
            var result = (view as? UIScrollView).map    /* Accumulated output value */
            {
                [$0]
            }
            ?? []

            result += view.subviews.flatMap(allScrollViews)

            return result
        }


        let inner = try XCTUnwrap(              /* Inner comparison fixture */
            allScrollViews(host.view).first
            {
                $0.bounds.height > 0 && $0.bounds.height < 350 && $0.contentSize.height > $0.bounds.height + 100
            })

        XCTAssertTrue(inner.isScrollEnabled)

        let end =                                                                               /* Range end */
            inner.contentSize.height - inner.bounds.height + inner.adjustedContentInset.bottom

        inner.setContentOffset(CGPoint(x: 0, y: end), animated: false)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertGreaterThan(inner.contentOffset.y, 100)

        let settledEnd =                                                                        /* Settled end */
            inner.contentSize.height - inner.bounds.height + inner.adjustedContentInset.bottom

        inner.setContentOffset(CGPoint(x: 0, y: settledEnd), animated: false)
        XCTAssertEqual(inner.contentOffset.y, settledEnd, accuracy: 2)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusShapeRendersDefaultGroupedAndCompletedPreviewsWithoutMutations
    /// @brief      Verify focus shape renders default grouped and completed previews without
    ///             mutations
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(list, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testFocusShapeRendersDefaultGroupedAndCompletedPreviewsWithoutMutations() async throws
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

        var list = KanbanList(id: 1, title: "Monday", cards: [])        /* Synthetic list fixture */

        list.cards = [
            KanbanCard(id: 90, word: "--- Looking forward to", listTitle: "Monday", isDivider: true, checklists: [])
        ]
        list.cards += (1 ... 6).map
        {
            KanbanCard(
                id: $0, word:
                    """
                    \(
                        $0 == 1 ? "Dinner with family" : "Make time for something meaningful"
                    )
                    """,
                listTitle: "Monday", isTitleChecked: $0 == 2, checklists: [])
        }

        list.cards.insert(
            KanbanCard(id: 91, word: "--- Must happen", listTitle: "Monday", isDivider: true, checklists: []), at: 4)

        list.cards[1].startDate = .now

        let original = list     /* Baseline before changes */

        for (name, preference, scheme, width) in [
            ("default", LocalProfilePreferences(), ColorScheme.light, CGFloat(393)),
            (
                                "grouped",
                                LocalProfilePreferences(
                                    todayFocusItemCount: 0, todayFocusOrder: .chronological, todayFocusGroupsBySection: true,
                                    todayFocusHidesCompleted: false), .light, 393
            ),
            (
                                "dark-tablet", LocalProfilePreferences(todayFocusItemCount: 0, todayFocusGroupsBySection: true), .dark,
                                820
            ),
            ("up-next", LocalProfilePreferences(todayFocusIncludesUpNext: true), .light, 393),
            ("filtered-empty", LocalProfilePreferences(todayFocusIncludesImportant: true), .light, 393)
        ]
        {
            let view = ScrollView       /* View being rendered */
            {
                TodayFocusSection(
                    list: list, cards: list.cards.filter
                    {
                        !$0.isSectionDivider
                    },
                    entries: preference.todayFocusEntries(in: list.cards),
                    groupsBySection: preference.todayFocusGroupsBySection,
                    chronological: preference.todayFocusOrder == .chronological,
                    includesImportant: preference.todayFocusIncludesImportant,
                    includesBookmarked: preference.todayFocusIncludesBookmarked,
                    includesUpNext: preference.todayFocusIncludesUpNext,
                    onToggleCard:
                    {
                        _ in
                        XCTFail("Rendering must not toggle")
                    }, onOpenCard:
                    {
                        _ in
                    },
                    onDeleteCard:
                    {
                        _ in
                        XCTFail("Rendering must not delete");
                        return false
                    }, onOpenTodayList:
                    {
                    }
                )
                .padding(20)
            } .background(Color(.systemGroupedBackground)).preferredColorScheme(scheme)
            let host = UIHostingController(rootView: view)                              /* Synthetic SwiftUI host */

            window.frame = CGRect(x: 0, y: 0, width: width, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(300))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-focus-shape-\(name).png"
                )

            try XCTUnwrap(image.pngData()).write(to: url)
            print("FOCUS_SHAPE_RENDER=" + url.path)
            XCTAssertEqual(list, original)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryHelpRendersGuidesWithoutChangingPlanningData
    /// @brief      Verify library help renders guides without changing planning data
    /// @details    Exercises `keys.map`, `UserDefaults.standard.data`,
    ///             `UIApplication.shared.connectedScenes.compactMap`. Checks
    ///             `XCTAssertEqual(keys.map { UserDefaults.standard.data(forKey: $0) }, before)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLibraryHelpRendersGuidesWithoutChangingPlanningData() async throws
    {
        let keys = [    /* Keys used by this operation */
            DailyPlanStore.key, WeeklyReviewStore.key, PeriodicReviewStore.key, PlanningCalendarStore.key,
                            "Plenact.PersonalCollections.v1"
        ]
        let before = keys.map           /* State before the operation */
        {
            UserDefaults.standard.data(forKey: $0)
        }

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

        let article =                                           /* Article comparison fixture   */
            try XCTUnwrap(PlenactHelpCatalog.articles.first
            {
                $0.id == "rhythm"
            })
        let views: [AnyView] = [                                /* Rendered or configured views */
            AnyView(NavigationStack
                {
                    List
                    {
                        LibraryHelpRows(query: "")
                    }
                }),
            AnyView(PlenactHelpArticleView(article: article)),
            AnyView(NavigationStack {
                List { Text("Matching item") }
                    .searchHelp("Help")
                    .searchable(text: .constant("Help"))
                    .navigationTitle("Search")
                    .navigationBarTitleDisplayMode(.inline)
            }),
            AnyView(Form {
                TextField("Find an item", text: .constant("help"))
                    .searchHelp("help", inline: true)
                Text("Matching item")
            })
        ] + PlenactHelpCatalog.schedulingGuides.map { AnyView(PlenactHelpArticleView(article: $0)) }

        for (index, view) in views.enumerated()
        {
            let host = UIHostingController(rootView: view)      /* Synthetic SwiftUI host */

            window.rootViewController = host;
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852);

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(200))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-help-\(index).png"
                )

            try XCTUnwrap(image.pngData()).write(to: url)
            print("HELP_RENDER=\(url.path)")
        }

        XCTAssertEqual(keys.map
            {
                UserDefaults.standard.data(forKey: $0)
            }, before)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPeriodicReviewRendersSetupAndAllStepsWithoutWriting
    /// @brief      Verify periodic review renders setup and all steps without writing
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(defaults.data(forKey: PeriodicReviewStore.key), bytes)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testPeriodicReviewRendersSetupAndAllStepsWithoutWriting() async throws
    {
        let name     =                                          /* Display or lookup name      */
            "PlenactTests.PeriodicRender." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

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

        var baseline: PeriodicReviewRecord?     /* Original state for comparison */

        for step in -1 ... 2
        {
            if step >= 0
            {
                var record =    /* Record being processed */
                baseline
                ?? PeriodicReviewRecord(title: "A meaningful quarter", start: .now, end: .now, calendar: .current)

                record.step = step

                if record.objectives.isEmpty
                {
                    record.objectives = [ReviewObjective(title: "Build a sustainable routine")]
                }

                baseline = try PeriodicReviewStore.save(record, replacing: baseline, to: defaults)
            }

            let bytes = defaults.data(forKey: PeriodicReviewStore.key)          /* Stored preference bytes */
            let host  = UIHostingController(                                    /* Synthetic SwiftUI host  */
                rootView: PeriodicReviewView(
                    calendar: .current, defaults: defaults, initialReviewID: step < 0 ? nil : baseline?.id))

            window.rootViewController = host;
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852);

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(200))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-periodic-\(step).png"
                )

            try XCTUnwrap(image.pngData()).write(to: url)
            print("PERIODIC_RENDER=\(url.path)")
            XCTAssertEqual(defaults.data(forKey: PeriodicReviewStore.key), bytes)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReviewRhythmInvitationsAndSettingsRenderWithoutWritingOrRequestingPermission
    /// @brief      Verify review rhythm invitations and settings render without writing or
    ///             requesting permission
    /// @details    Exercises `Calendar.current.component`, `ReviewRhythmStore.save`,
    ///             `UIApplication.shared.connectedScenes.compactMap`. Checks
    ///             `XCTAssertEqual(defaults.data(forKey: ReviewRhythmStore.key), bytes)`;
    ///             `XCTAssertNil(defaults.object(forKey: DailyPlanStore.key))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testReviewRhythmInvitationsAndSettingsRenderWithoutWritingOrRequestingPermission() async throws
    {
        let suite    = "ReviewRhythmRender." + UUID().uuidString        /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var preferences = ReviewRhythmPreferences();    /* Planning and display choices */

        preferences.dailyMinutes = 0;
        preferences.weeklyMinutes = 0
        preferences.weeklyWeekday = Calendar.current.component(.weekday, from: .now)

        try ReviewRhythmStore.save(preferences, to: defaults)

        let bytes = defaults.data(forKey: ReviewRhythmStore.key)                /* Stored preference bytes */
        let scene =                                                             /* Owning window scene     */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window        */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window  */

        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }

        for scheme in [ColorScheme.light, .dark]
        {
            let view = ScrollView       /* View being rendered */
            {
                ReviewRhythmPanel(
                    onOpen:
                    {
                        _ in
                        XCTFail("Rendering must not open")
                    }, onSettings:
                    {
                    }, defaults: defaults
                )
                .padding(20)
            } .background(Color(.systemGroupedBackground)).preferredColorScheme(scheme)
            let host = UIHostingController(rootView: view)                              /* Synthetic SwiftUI host */

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-review-rhythm-\(scheme).png")

            try XCTUnwrap(image.pngData()).write(to: url);
            print("REVIEW_RHYTHM_RENDER=" + url.path)
        }

        window.rootViewController = UIHostingController(rootView: ReviewRhythmSettingsView())

        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(defaults.data(forKey: ReviewRhythmStore.key), bytes)
        XCTAssertNil(defaults.object(forKey: DailyPlanStore.key))
        XCTAssertNil(defaults.object(forKey: WeeklyReviewStore.key))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailyHistoryRendersCurrentPastAndEmptyDaysWithoutWriting
    /// @brief      Verify daily history renders current past and empty days without writing
    /// @details    Exercises `plan.recordCheckIn`, `date.addingTimeInterval`, `CheckInMood.custom`.
    ///             Checks `XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), bytes)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDailyHistoryRendersCurrentPastAndEmptyDaysWithoutWriting() async throws
    {
        let name     =                                                  /* Display or lookup name      */
            "PlenactTests.DailyHistoryRender." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let calendar  = Calendar.current                                /* Date calculation calendar      */
        let today     = Date.now                                        /* Current local day              */
        let yesterday =                                                 /* Yesterday comparison fixture   */
            calendar.date(byAdding: .day, value: -1, to: today)!
        let missing   =                                                 /* Unavailable reference or input */
            calendar.date(byAdding: .day, value: -2, to: today)!

        for date in [today, yesterday]
        {
            var plan = DailyPlan(date: date)    /* Daily planning record */

            plan.intention = "Leave room for real life"

            plan.recordCheckIn(changed: "A useful start", sources: [], at: date, mood: CheckInMoodChoice.good.mood)
            plan.recordCheckIn(
                changed: "Adjusted my plan", sources: [], at: date.addingTimeInterval(60),
                mood: CheckInMood.custom(emoji: "🌤️", label: "Quietly hopeful"))

            _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)
        }

        let bytes = defaults.data(forKey: DailyPlanStore.key)                   /* Stored preference bytes */
        let scene =                                                             /* Owning window scene     */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window        */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window  */

        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        for (index, date) in [today, yesterday, missing].enumerated()
        {
            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: DailyHistoryReviewView(date: date, calendar: calendar, defaults: defaults))

            window.rootViewController = host;
            window.frame = CGRect(x: 0, y: 0, width: 744, height: 1133);

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(200))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-daily-history-\(index).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("DAILY_HISTORY_RENDER=\(url.path)")
            XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), bytes)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCheckInRendersWithoutSavingOrChangingSources
    /// @brief      Verify check in renders without saving or changing sources
    /// @details    Exercises `DatedPlanningWeek.make`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertEqual(saves, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCheckInRendersWithoutSavingOrChangingSources() async throws
    {
        let week   = DatedPlanningWeek.make(for: .now)                          /* Synthetic week fixture      */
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

        var saves = 0                           /* Number of requested saves */
        let host  = UIHostingController(        /* Synthetic SwiftUI host    */
            rootView: TodayCheckInView(
                plan: .constant(DailyPlan(date: .now)), date: .now,
                onSave:
                {
                    saves += 1;

                    return true
                }
            ).environment(\.planningCalendarAccess, access))

        window.rootViewController = host;
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852);

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(150))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let url =                                                                                       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent("plenact-checkin.png")

        try XCTUnwrap(image.pngData()).write(to: url)
        print("CHECKIN_RENDER=\(url.path)")
        XCTAssertEqual(saves, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEveningReviewRendersAllStepsWithoutSaving
    /// @brief      Verify evening review renders all steps without saving
    /// @details    Exercises `DatedPlanningWeek.make`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertEqual(saves, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testEveningReviewRendersAllStepsWithoutSaving() async throws
    {
        let week   = DatedPlanningWeek.make(for: .now)                          /* Synthetic week fixture      */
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

        var saves = 0           /* Number of requested saves */

        for step in 0 ... 2
        {
            var plan = DailyPlan(date: .now)    /* Daily planning record */

            plan.eveningReview = DailyEveningReview();
            plan.eveningReview?.step = step

            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: TodayReviewView(
                    plan: .constant(plan), date: .now, baseline: nil,
                    onSave:
                    {
                        saves += 1;

                        return true
                    }, onCommitted:
                    {
                        _ in

                        saves += 1
                    }
                ).environment(\.planningCalendarAccess, access))

            window.rootViewController = host;
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852);

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(150))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-review-step-\(step).png"
                )

            try XCTUnwrap(image.pngData()).write(to: url)
            print("REVIEW_RENDER=\(url.path)")
        }

        XCTAssertEqual(saves, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayVisionRendersMorningAndRealityStepsWithoutSaving
    /// @brief      Verify today vision renders morning and reality steps without saving
    /// @details    Exercises `DatedPlanningWeek.make`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertEqual(saves, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTodayVisionRendersMorningAndRealityStepsWithoutSaving() async throws
    {
        let week     = DatedPlanningWeek.make(for: .now)                                /* Synthetic week fixture      */
        let document =                                                                  /* Working calendar document   */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        let access   = PlanningCalendarAccess(                                          /* Scoped workspace operations */
            document: document, library: [], saveWeek:
            {
                _ in
                false
            }, openCurrentWeek:
            {
            }, openToday:
            {
            },
            openLibraryCard:
            {
                _ in
            }, saveLibrary:
            {
                _ in
                false
            })
        let scene =                                                                     /* Owning window scene         */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                        /* Prior key window            */
        let window   = UIWindow(windowScene: scene)                                     /* Synthetic scene window      */

        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        var saves = 0           /* Number of requested saves */

        for step in 0 ... 2
        {
            var plan = DailyPlan(date: .now);           /* Daily planning record */

            plan.visionStep = step
            plan.intention = "One useful step"

            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: TodayVisionView(
                    plan: .constant(plan), date: .now,
                    onSave:
                    {
                        saves += 1;

                        return true
                    }
                ).environment(\.planningCalendarAccess, access))

            window.rootViewController = host
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(150))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-vision-step-\(step).png"
                )

            try XCTUnwrap(image.pngData()).write(to: url)
            print("VISION_RENDER=\(url.path)")
        }

        XCTAssertEqual(saves, 0, "Opening a morning review must not save or move anything")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCreatedContentRevealScrollsLongDayListsInBothLayouts
    /// @brief      Verify created content reveal scrolls long day lists in both layouts
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `CreatedContentReveal.shared.complete`. Checks
    ///             `XCTAssertLessThan(native.contentOffset.y, 100)`;
    ///             `XCTAssertGreaterThan(native.contentOffset.y, 100)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCreatedContentRevealScrollsLongDayListsInBothLayouts() async throws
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
            if let target = CreatedContentReveal.shared.target
            {
                CreatedContentReveal.shared.complete(target)
            }

            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testCreatedContentRevealScrollsLongDayListsInBothLayouts.collection(in:)
        /// @brief      Find collection in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UICollectionView. Returns the first
        ///             qualifying match, or nil when none is present
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (UICollectionView?) matching or resolved value, or nil when unavailable
        ///
        func collection(in view: UIView) -> UICollectionView?
        {
            if let collection = view as? UICollectionView
            {
                return collection
            }

            return view.subviews.lazy.compactMap
            {
                collection(in: $0)
            } .first
        }


        for mode in SingleListViewMode.allCases
        {
            for width: CGFloat in [393, 820]
            {
                let owner = UUID()      /* Owning collection or Week */

                defer
                {
                    UserDefaults.standard.removeObject(
                        forKey: BoardViewportMemory.prefix + owner.uuidString + ".focused.8")
                }

                var list =                                                      /* Synthetic list fixture */
                    KanbanList(id: 8, title: "Creation test", cards: [])

                list.cards = (0 ..< 40).map
                {
                    list.makeItem(id: $0, title: "Item \($0)", presentationOverride: mode == .noteList ? .note : .card)
                }

                list.setSingleListViewMode(mode)

                let target = try XCTUnwrap(list.cards.last)                                             /* Target under consideration */
                let view   = TodayListDetailView(                                                       /* View being rendered        */
                    lists: .constant([list]), reservedLists: [], labelLibrary: .constant(.starter),
                    savedCardIDs: .constant([]), listID: list.id, currentUserName: "Test", onClose:
                    {
                    }, onOpenWeek:
                    {
                    },
                    onPermanentDelete:
                    {
                        _ in
                        false
                    }
                )
                .environment(\.cardMovementSource, owner)
                let host = UIHostingController(rootView: view)          /* Synthetic SwiftUI host */

                window.frame = CGRect(x: 0, y: 0, width: width, height: width < 500 ? 852 : 1180)
                window.rootViewController = host;

                window.makeKeyAndVisible()
                try await Task.sleep(for: .milliseconds(250))

                let native =                                    /* Native workspace representation */
                    try XCTUnwrap(collection(in: host.view))

                XCTAssertLessThan(native.contentOffset.y, 100)
                CreatedContentReveal.shared.request(listID: list.id, card: target)
                try await Task.sleep(for: .milliseconds(1100))
                host.view.layoutIfNeeded()
                XCTAssertGreaterThan(
                    native.contentOffset.y, 100,
                        "New item must be revealed in \(mode), width \(width)"
                    )
                XCTAssertLessThan(native.contentSize.height - native.contentOffset.y - native.bounds.height, 220)
                XCTAssertNil(CreatedContentReveal.shared.target)

                let image =                                                     /* Image used by this operation */
                    UIGraphicsImageRenderer(bounds: host.view.bounds).image
                {
                    _ in
                    host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
                }

                let url =                                                               /* Temporary fixture file URL */
                    FileManager.default.temporaryDirectory.appendingPathComponent(
                        "plenact-created-\(mode.rawValue)-\(Int(width)).png")

                try XCTUnwrap(image.pngData()).write(to: url)
                print("CREATION_REVEAL_RENDER=" + url.path)

                window.rootViewController = nil
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardCardSwipeRoutingUsesTheInitialPhysicalRightQuarter
    /// @brief      Verify the seventy-five percent boundary across preview sizes and positions
    /// @details    Uses actual Card coordinates rather than screen coordinates, with no ownership
    ///             change based on later finger travel. Invalid and out-of-Card starts are rejected
    ///
    /// @return     (Void) records routing assertions
    ///
    func testBoardCardSwipeRoutingUsesTheInitialPhysicalRightQuarter()
    {
        for width: CGFloat in [100, 240, 320, 480]
        {
            let bounds =                                        /* Available layout bounds */
                CGRect(x: 20, y: 10, width: width, height: 80)

            for fraction: CGFloat in [0, 0.25, 0.5, 0.749]
            {
                XCTAssertFalse(
                    BoardCardSwipeRouting.routesToBoard(start: CGPoint(x: 20 + width * fraction, y: 30), bounds: bounds)
                )
            }

            for fraction: CGFloat in [0.75, 0.85, 0.99]
            {
                XCTAssertTrue(
                    BoardCardSwipeRouting.routesToBoard(start: CGPoint(x: 20 + width * fraction, y: 30), bounds: bounds)
                )
            }

            XCTAssertFalse(
                BoardCardSwipeRouting.routesToBoard(start: CGPoint(x: bounds.maxX + 1, y: 30), bounds: bounds))
            XCTAssertFalse(BoardCardSwipeRouting.routesToBoard(start: CGPoint(x: bounds.midX, y: 100), bounds: bounds))
        }

        XCTAssertFalse(BoardCardSwipeRouting.routesToBoard(start: .zero, bounds: .zero))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekAndLibraryBoardsPrioritizeInnerListSwipesWithoutDisablingScrolling
    /// @brief      Verify week and library boards prioritize inner list swipes without disabling
    ///             scrolling
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertGreaterThan(BoardListSwipePriority.install(for: list), 0)`;
    ///             `XCTAssertTrue(list.isScrollEnabled)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testWeekAndLibraryBoardsPrioritizeInnerListSwipesWithoutDisablingScrolling() async throws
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


        ///
        /// @fcn        PlenactBoardDocumentTests.testWeekAndLibraryBoardsPrioritizeInnerListSwipesWithoutDisablingScrolling.collections(in:)
        /// @brief      Find collections in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UICollectionView. Returns all
        ///             collected matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UICollectionView]) resulting values in the ordering described above
        ///
        func collections(in view: UIView) -> [UICollectionView]
        {
            ((view as? UICollectionView).map
                {
                    [$0]
                }
                ?? []) + view.subviews.flatMap
            {
                collections(in: $0)
            }
        }


        for personal in [false, true]
        {
            let owner = UUID()          /* Owning collection or Week */

            defer
            {
                UserDefaults.standard.removeObject(forKey: BoardViewportMemory.prefix + owner.uuidString)
            }

            let cards = [                                                               /* Card records under consideration */
                KanbanCard(id: 1, word: "Card", listTitle: "First", checklists: []),
                KanbanCard(id: 2, word: "Note", listTitle: "First", checklists: [], presentation: .note)
            ]
            let lists =                         /* Ordered List records   */
                [KanbanList(id: 0, title: "First", cards: cards), KanbanList(id: 1, title: "Second", cards: [])]
            let host  = UIHostingController(    /* Synthetic SwiftUI host */
                rootView: ContentView(
                    lists: .constant(lists), allowsAddingLists: false,
                    retainedAttachmentLists:
                    {
                        []
                    }, personalCollectionID: personal ? owner : nil,
                    viewportOwnerID: owner))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))

            // Lazy Boards may mount an empty neighboring List before the populated one.
            // Resolve the collection through an actual Card marker, rather than hierarchy order

            ///
            /// @fcn        PlenactBoardDocumentTests.testWeekAndLibraryBoardsPrioritizeInnerListSwipesWithoutDisablingScrolling.firstMarker(in:)
            /// @brief      Find the first native row-swipe marker in the hosted view hierarchy
            /// @details    Uses `BoardCardSwipeZone.Marker` and `view.subviews.lazy.compactMap`
            ///
            /// @param[in]  view  Root native view to inspect or use for gesture coordinates
            ///
            /// @return     (BoardCardSwipeZone.Marker?) First swipe marker in the view tree, or nil
            ///             if none is attached
            ///
            func firstMarker(in view: UIView) -> BoardCardSwipeZone.Marker?
            {
                if let marker = view as? BoardCardSwipeZone.Marker { return marker }
                return view.subviews.lazy.compactMap { firstMarker(in: $0) }.first
            }


            var cardMarker: BoardCardSwipeZone.Marker?
            for _ in 0 ..< 20
            {
                cardMarker = firstMarker(in: host.view)
                if cardMarker != nil { break }
                try await Task.sleep(for: .milliseconds(25))
            }
            var ancestorOfCard = try XCTUnwrap(cardMarker).superview
            while ancestorOfCard != nil && !(ancestorOfCard is UICollectionView)
            {
                ancestorOfCard = ancestorOfCard?.superview
            }
            let list = try XCTUnwrap(ancestorOfCard as? UICollectionView)
            for _ in 0 ..< 20
            {
                if list.gestureRecognizers?.contains(where: { $0 is BoardCardSwipeGate }) == true
                { break }
                try await Task.sleep(for: .milliseconds(25))
            }

            XCTAssertGreaterThan(BoardListSwipePriority.install(for: list), 0)

            let gate =                                                  /* Operation eligibility guard */
                try XCTUnwrap(list.gestureRecognizers?.compactMap
                {
                    $0 as? BoardCardSwipeGate
                } .first)

            XCTAssertEqual(gate.markers.allObjects.count, 2)
            XCTAssertTrue(gate.markers.allObjects.allSatisfy
                {
                    $0.bounds.width > 0
                })
            var observedSwipes = 0
            for marker in gate.markers.allObjects { marker.onRowSwipe = { observedSwipes += 1 } }
            let rowPan = SimulatedBoardRowPan()
            rowPan.direction = CGPoint(x: 200, y: 0)
            gate.observeNativeRowPan(rowPan)
            rowPan.direction = CGPoint(x: 0, y: 200)
            gate.observeNativeRowPan(rowPan)
            XCTAssertEqual(observedSwipes, 0, "Rightward and vertical motion must not queue cleanup")
            rowPan.direction = CGPoint(x: -200, y: 0)
            gate.observeNativeRowPan(rowPan)
            XCTAssertEqual(observedSwipes, 1, "A native leftward row pan reports its owning List")

            XCTAssertFalse(gate.cancelsTouchesInView)
            XCTAssertTrue(list.isScrollEnabled)
            XCTAssertTrue(list.panGestureRecognizer.isEnabled)

            var ancestor = list.superview       /* Current ancestor in traversal */
            var board: UIScrollView?            /* Board state under review      */

            while let view = ancestor
            {
                if let candidate = view as? UIScrollView, candidate.contentSize.width > candidate.bounds.width + 1
                {
                    board = candidate;

                    break
                }

                ancestor = view.superview
            }

            XCTAssertTrue(try XCTUnwrap(board).isScrollEnabled)
            XCTAssertTrue(try XCTUnwrap(board).panGestureRecognizer.isEnabled)
            XCTAssertTrue(
                gate.gestureRecognizer(
                    gate, shouldRecognizeSimultaneouslyWith: try XCTUnwrap(board).panGestureRecognizer))
            XCTAssertFalse(gate.gestureRecognizer(gate, shouldRecognizeSimultaneouslyWith: list.panGestureRecognizer))
            if personal
            {
                let standalone = UIHostingController(           /* Standalone comparison fixture */
                    rootView: ContentView(
                        lists: .constant([lists[0]]), allowsAddingLists: false,
                        fillsAvailableListWidth: true, retainedAttachmentLists:
                        {
                            []
                        }, personalCollectionID: owner,
                        viewportOwnerID: owner))

                window.rootViewController = standalone

                try await Task.sleep(for: .milliseconds(350))

                let standaloneList =                                            /* Standalone list */
                    try XCTUnwrap(collections(in: standalone.view).first)

                XCTAssertFalse(
                    standaloneList.gestureRecognizers?.contains
                    {
                        $0 is BoardCardSwipeGate
                    }
                    == true,
                    "A standalone List must retain full-width native swipe-to-delete")
            }

            print(
                "BOARD_LIST_NATIVE_PANS="
                + (list.gestureRecognizers ?? []).map
                {
                    String(describing: type(of: $0))
                } .joined(separator: ","))

            window.rootViewController = nil
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSloganManualReadingAllowsOverscrollAndResumesWithoutJumping
    /// @brief      Verify slogan manual reading allows overscroll and resumes without jumping
    /// @details    Exercises `TodaySloganMotion.draggedPosition`, `TodaySloganMotion.position`.
    ///             Checks `XCTAssertEqual(TodaySloganMotion.draggedPosition(start: -100,
    ///             translation: 500, viewport: 300, textWidth: 700), 400)`;
    ///             `XCTAssertEqual(TodaySloganMotion.draggedPosition(start: -100, translation:
    ///             -500, viewport: 300, textWidth: 700), -600)`
    ///
    /// @return     (Void) no return value
    ///
    func testSloganManualReadingAllowsOverscrollAndResumesWithoutJumping()
    {
        XCTAssertEqual(
            TodaySloganMotion.draggedPosition(start: -100, translation: 500, viewport: 300, textWidth: 700), 400)
        XCTAssertEqual(
            TodaySloganMotion.draggedPosition(start: -100, translation: -500, viewport: 300, textWidth: 700), -600)
        XCTAssertEqual(
            TodaySloganMotion.draggedPosition(start: 0, translation: -50, viewport: 300, textWidth: 100), -50)
        XCTAssertEqual(
            TodaySloganMotion.draggedPosition(start: 400, translation: 5000, viewport: 300, textWidth: 700), 5400)
        XCTAssertEqual(
            TodaySloganMotion.draggedPosition(start: -600, translation: -5000, viewport: 300, textWidth: 700), -5600)
        XCTAssertEqual(TodaySloganMotion.position(elapsed: -1, start: -5600, viewport: 300, textWidth: 700), -5600)
        XCTAssertEqual(
            TodaySloganMotion.position(elapsed: 1, start: -5600, viewport: 300, textWidth: 700), 264.9, accuracy: 0.001)
        XCTAssertEqual(
            TodaySloganMotion.position(elapsed: 1, start: 5400, viewport: 300, textWidth: 700), 264.9, accuracy: 0.001)
        // A future resume date produces negative elapsed time throughout the reading pause
        XCTAssertEqual(TodaySloganMotion.position(elapsed: -1, start: -150, viewport: 300, textWidth: 700), -150)
        XCTAssertEqual(TodaySloganMotion.position(elapsed: 0, start: -150, viewport: 300, textWidth: 700), -150)
        XCTAssertEqual(
            TodaySloganMotion.position(elapsed: 1, start: -150, viewport: 300, textWidth: 700), -185.1, accuracy: 0.001)
        // Once the text exits, the next pass enters from the right
        XCTAssertEqual(
            TodaySloganMotion.position(elapsed: 1, start: -700, viewport: 300, textWidth: 700), 264.9, accuracy: 0.001)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCollectionBackgroundPresetsRenderOffline
    /// @brief      Verify collection background presets render offline
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `.flexible`. Uses the fixture and assertions below to
    ///             verify collection Background Presets Render Offline
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCollectionBackgroundPresetsRenderOffline() async throws
    {
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */
        let host     = UIHostingController(                                     /* Synthetic SwiftUI host */
            rootView: LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12)
            {
                ForEach(CollectionBackgroundPreset.allCases.filter
                    {
                        $0 != .photo
                    })
                {
                    preset in
                    CollectionBackgroundSurface(background: CollectionBackground(preset: preset))
                    .frame(height: 160)
                    .overlay(alignment: .bottomLeading)
                    {
                        Text(preset.title).font(.headline).foregroundStyle(.white).padding(12)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            } .padding(16).background(Color(.systemGroupedBackground)))

        host.safeAreaRegions = []
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 560)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKey()
        }

        try await Task.sleep(for: .milliseconds(200))

        host.view.frame = window.bounds;

        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(size: window.bounds.size).image
        {
            _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }

        let attachment = XCTAttachment(image: image);           /* Synthetic test evidence */

        attachment.name = "Personal background presets";

        attachment.lifetime = .keepAlways;

        add(attachment)

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-background-presets.png"
            )

        try image.pngData()?.write(to: url)
        print("BACKGROUND_PRESETS_PATH=\(url.path)")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalBoardBackgroundAndWeekDefaultRenderSeparately
    /// @brief      Verify personal board background and week default render separately
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `.constant`. Uses the fixture and assertions below to
    ///             verify personal Board Background And Week Default Render Separately
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testPersonalBoardBackgroundAndWeekDefaultRenderSeparately() async throws
    {
        let scene =                                                             /* Owning window scene         */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous   = scene.windows.first(where: \.isKeyWindow)              /* Prior key window            */
        let owner      =                                                        /* Owning collection or Week   */
            PersonalCollection(title: "Garden plans", kind: .board)
        var appearance = BoardAppearance()                                      /* Resolved appearance choices */

        appearance.collectionBackground = CollectionBackground(preset: .sage)

        for dated in [false, true]
        {
            let window = UIWindow(windowScene: scene)           /* Synthetic scene window */
            let host   = UIHostingController(                   /* Synthetic SwiftUI host */
                rootView: ContentView(
                    lists: .constant(owner.lists), boardTitle: dated ? "Plenact" : "Garden plans",
                    boardSubtitle: dated ? "This Week" : "Board", onClose:
                    {
                    }, onListsChanged:
                    {
                        _ in
                    },
                    personalCollectionID: dated ? nil : owner.id, boardAppearance: .constant(appearance)))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            defer
            {
                window.isHidden = true;
                window.rootViewController = nil
            }

            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(size: window.bounds.size).image
            {
                _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }

            let attachment = XCTAttachment(image: image);       /* Synthetic test evidence */

            attachment.name = dated ? "Week keeps default" : "Personal Board sage background"
            attachment.lifetime = .keepAlways;

            add(attachment)

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    dated ? "plenact-week-default.png" : "plenact-personal-background.png")

            try image.pngData()?.write(to: url)
            print("BOARD_BACKGROUND_PATH=\(url.path)")
        }

        previous?.makeKey()
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardViewportMemoryRoundTripsAndKeepsOwnersSeparate
    /// @brief      Verify board viewport memory round trips and keeps owners separate
    /// @details    Exercises `first.record`, `first.flush`. Checks `XCTAssertEqual(reopened.state,
    ///             first.state)`; `XCTAssertEqual(other.state.scale, 1)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testBoardViewportMemoryRoundTripsAndKeepsOwnersSeparate() throws
    {
        let suite    = "Plenact.ViewportTests." + UUID().uuidString     /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let first =                                                     /* First comparison value */
            BoardViewportMemory(owner: "first", defaults: defaults)

        first.state.scale = 0.48;
        first.state.panoramic = true;
        first.state.gallery = true
        first.state.presentation = "overview";
        first.state.visibleListID = 8

        first.record(430, for: "horizontal");
        first.record(680, for: "list:8");
        first.flush()

        let reopened =                                                  /* Instance reloaded from storage */
            BoardViewportMemory(owner: "first", defaults: defaults)

        XCTAssertEqual(reopened.state, first.state)

        let other =                                                     /* Independent comparison value */
            BoardViewportMemory(owner: "second", defaults: defaults)

        XCTAssertEqual(other.state.scale, 1)
        XCTAssertTrue(other.state.offsets.isEmpty)
        first.record(510, for: "list:9");
        first.flush()
        XCTAssertEqual(BoardViewportMemory(owner: "first", defaults: defaults).state.offsets[
            "list:8"], 680)
        first.record(.infinity, for: "horizontal")
        XCTAssertEqual(first.state.offsets["horizontal"], 430)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testViewportProbeRestoresNativeOffsetsInBothDirections
    /// @brief      Verify viewport probe restores native offsets in both directions
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertEqual(offset,
    ///             470)`; `XCTAssertEqual(memory.state.offsets["position"], 470)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testViewportProbeRestoresNativeOffsetsInBothDirections() async throws
    {
        let suite    =                                          /* Isolated preference domain  */
            "Plenact.ScrollRestoreTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let scene =                                                             /* Owning window scene */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window    */

        defer
        {
            previous?.makeKey()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testViewportProbeRestoresNativeOffsetsInBothDirections.nativeScroll(_:horizontal:)
        /// @brief      Find native scroll in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UIScrollView. Returns the first
        ///             qualifying match, or nil when none is present
        ///
        /// @param[in]  view        Native view inspected or synchronized by the operation
        /// @param[in]  horizontal  Whether the probe observes the horizontal rather than vertical
        ///                         axis
        ///
        /// @return     (UIScrollView?) matching or resolved value, or nil when unavailable
        ///
        func nativeScroll(_ view: UIView, horizontal: Bool) -> UIScrollView?
        {
            if let scroll = view as? UIScrollView,
            horizontal
            ? scroll.contentSize.width > scroll.bounds.width + 1
            : scroll.contentSize.height > scroll.bounds.height + 1
            {
                return scroll
            }

            for child in view.subviews
            {
                if let found = nativeScroll(child, horizontal: horizontal)
                {
                    return found
                }
            }

            return nil
        }


        for horizontal in [true, false]
        {
            let owner =                                                 /* Owning collection or Week */
                horizontal ? "horizontal-board" : "vertical-list"

            for reopening in [false, true]
            {
                let memory =                                                    /* Owner-scoped viewport state */
                    BoardViewportMemory(owner: owner, defaults: defaults)
                let host   = UIHostingController(                               /* Synthetic SwiftUI host      */
                    rootView: ScrollView(horizontal ? .horizontal : .vertical)
                    {
                        Color.gray.frame(width: horizontal ? 2200 : 220, height: horizontal ? 120 : 3000)
                        .background(
                            BoardViewportScrollProbe(memory: memory, key: "position", horizontal: horizontal))
                    } .frame(width: 260, height: 230))
                let window = UIWindow(windowScene: scene)                       /* Synthetic scene window      */

                window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
                window.rootViewController = host;

                window.makeKeyAndVisible()
                defer
                {
                    window.isHidden = true;
                    window.rootViewController = nil
                }

                try await Task.sleep(for: .milliseconds(250))
                host.view.layoutIfNeeded()

                let scroll =                                                            /* Native scroll view */
                    try XCTUnwrap(nativeScroll(host.view, horizontal: horizontal))

                if reopening
                {
                    let offset =        /* Current position offset */
                    horizontal
                    ? scroll.contentOffset.x + scroll.adjustedContentInset.left
                    : scroll.contentOffset.y + scroll.adjustedContentInset.top

                    XCTAssertEqual(offset, 470, accuracy: 2)
                }
                else
                {
                    scroll.setContentOffset(horizontal ? CGPoint(x: 470, y: 0) : CGPoint(x: 0, y: 470), animated: false)
                    try await Task.sleep(for: .milliseconds(50))
                    memory.flush()
                    XCTAssertEqual(memory.state.offsets["position"], 470)
                }
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testZoomedBoardRestoresItsRealHorizontalViewport
    /// @brief      Verify zoomed board restores its real horizontal viewport
    /// @details    Exercises `UserDefaults.standard.removeObject`, `initial.flush`, `(0..<10).map`.
    ///             Checks `XCTAssertEqual(scroll.contentOffset.x +
    ///             scroll.adjustedContentInset.left, 420)`; `XCTAssertEqual(list.contentOffset.y +
    ///             list.adjustedContentInset.top, 350)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testZoomedBoardRestoresItsRealHorizontalViewport() async throws
    {
        let owner = UUID()                                              /* Owning collection or Week */
        let key   = BoardViewportMemory.prefix + owner.uuidString       /* Lookup or persistence key */

        defer
        {
            UserDefaults.standard.removeObject(forKey: key)
        }

        let initial = BoardViewportMemory(owner: owner.uuidString)      /* Initial operation state */

        initial.state.scale = 0.62;
        initial.state.panoramic = true;
        initial.state.presentation = "standard"

        initial.flush()

        var lists = (0 ..< 10).map      /* Ordered List records */
        {
            KanbanList(id: $0, title: "List \($0)", cards: [])
        }

        lists[0].cards = (0 ..< 30).map
        {
            KanbanCard(id: $0, word: "Card \($0)", listTitle: lists[0].title)
        }

        let scene =                                                             /* Owning window scene */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window    */

        defer
        {
            previous?.makeKey()
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testZoomedBoardRestoresItsRealHorizontalViewport.scrolls(_:)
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


        for reopening in [false, true]
        {
            let window = UIWindow(windowScene: scene)           /* Synthetic scene window */
            let host   = UIHostingController(                   /* Synthetic SwiftUI host */
                rootView: ContentView(
                    lists: .constant(lists), boardTitle: "Viewport test",
                    onListsChanged:
                    {
                        _ in
                    }, personalCollectionID: owner))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(500))
            host.view.layoutIfNeeded()

            let scroll = try XCTUnwrap(         /* Native scroll view */
                scrolls(host.view).first
                {
                    !($0 is UICollectionView) && $0.contentSize.width > $0.bounds.width + 100
                })

            if reopening
            {
                XCTAssertEqual(scroll.contentOffset.x + scroll.adjustedContentInset.left, 420, accuracy: 3)
                scroll.setContentOffset(
                    CGPoint(x: -scroll.adjustedContentInset.left, y: scroll.contentOffset.y), animated: false)
                try await Task.sleep(for: .milliseconds(300))

                let vertical = scrolls(host.view).compactMap    /* Matching vertical entry */
                {
                    $0 as? UICollectionView
                } .first
                {
                    $0.contentSize.height > $0.bounds.height + 100
                }

                let list = try XCTUnwrap(vertical)      /* Synthetic list fixture */

                XCTAssertEqual(list.contentOffset.y + list.adjustedContentInset.top, 350, accuracy: 3)
            }
            else
            {
                let vertical = scrolls(host.view).compactMap    /* Matching vertical entry */
                {
                    $0 as? UICollectionView
                } .first
                {
                    $0.contentSize.height > $0.bounds.height + 100
                }

                let list = try XCTUnwrap(vertical)      /* Synthetic list fixture */

                list.setContentOffset(
                    CGPoint(x: list.contentOffset.x, y: 350 - list.adjustedContentInset.top), animated: false)
                try await Task.sleep(for: .milliseconds(450))
                XCTAssertEqual(
                    BoardViewportMemory(owner: owner.uuidString).state.offsets["list:0"] ?? -1, 350, accuracy: 3)
                scroll.setContentOffset(
                    CGPoint(x: 420 - scroll.adjustedContentInset.left, y: scroll.contentOffset.y), animated: false)
                try await Task.sleep(for: .milliseconds(450))
                XCTAssertEqual(
                    BoardViewportMemory(owner: owner.uuidString).state.offsets["horizontal"] ?? -1, 420, accuracy: 3)
            }

            window.isHidden = true;
            window.rootViewController = nil

            try await Task.sleep(for: .milliseconds(100))
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCustomListPreviewColorsRenderWithoutEditingContent
    /// @brief      Verify custom list preview colors render without editing content
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertEqual(originals,
    ///             [card, note])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCustomListPreviewColorsRenderWithoutEditingContent() async throws
    {
        var card =                                                              /* Synthetic card fixture */
            KanbanCard(id: 92, word: "Plan the garden", listTitle: "Garden")

        card.subtitleOverride = "Choose seeds and make room to grow"

        var note =                                                                                      /* Note content record */
            KanbanCard(id: 93, word: "Garden reflections", listTitle: "Garden", presentation: .note)

        note.descriptionOverride = "A few ideas for next season, with space for something new."

        let originals = [card, note]                                            /* Retained original files */
        let scene     =                                                         /* Owning window scene     */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window        */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window  */
        let host     = UIHostingController(                                     /* Synthetic SwiftUI host  */
            rootView: VStack(spacing: 16)
            {
                ForEach(originals)
                {
                    item in
                    KanbanCardView(
                        card: item, height: 140, displaySettings: BoardDisplaySettings(),
                        titleColor: .teal, supportingTextColor: .plum, labelLibrary: .starter,
                        onUpdateCard:
                        {
                            _ in
                            XCTFail("Colors must not edit content")
                        },
                        onDeleteCard:
                        {
                            XCTFail("Colors must not delete")
                        },
                        onArchiveCard:
                        {
                            XCTFail("Colors must not archive")
                        },
                        onToggle:
                        {
                            XCTFail("Colors must not complete")
                        })
                }
            } .padding(20).background(Color(.systemGroupedBackground)))

        host.safeAreaRegions = []
        window.frame = CGRect(x: 0, y: 0, width: 340, height: 390)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKey()
        }

        try await Task.sleep(for: .milliseconds(200))

        host.view.frame = window.bounds;

        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(size: window.bounds.size).image
        {
            _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }

        let attachment = XCTAttachment(image: image);           /* Synthetic test evidence */

        attachment.name = "Custom List preview text colors";

        attachment.lifetime = .keepAlways;

        add(attachment)

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-list-preview-colors.png"
            )

        try image.pngData()?.write(to: url)
        print("LIST_COLOR_PREVIEW_PATH=\(url.path)")
        XCTAssertEqual(originals, [card, note])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusedListGuidanceStaysOpenWhenFirstCardAppears
    /// @brief      Verify focused list guidance stays open when first card appears
    /// @details    Keep the open guide above the same native List when its first Card is added Keep
    ///             the open guide above the same native List when its first Card is added
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    @MainActor
    func testFocusedListGuidanceStaysOpenWhenFirstCardAppears() async throws
    {
        let scene    = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window   = UIWindow(windowScene: scene)
        let owner    = UUID()                                                   /* Isolate viewport state */
        var list     = KanbanList(id: 4, title: "In the Queue", cards: [])

        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusedListGuidanceStaysOpenWhenFirstCardAppears.focusedView(_:)
        /// @brief      Build the focused List used by the guidance regression test
        /// @details    Build the focused List used by the guidance regression test
        ///
        /// @param[in]  list  List containing the affected item
        ///
        /// @return     (some View) view displaying the current content and controls
        ///
        func focusedView(_ list: KanbanList) -> some View
        {
            TodayListDetailView(lists: .constant([list]), reservedLists: [], labelLibrary: .constant(.starter),
                savedCardIDs: .constant([]), listID: list.id, currentUserName: "Test", onClose: {},
                onOpenWeek: {}, onPermanentDelete: { _ in false })
                .environment(\.cardMovementSource, owner)
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusedListGuidanceStaysOpenWhenFirstCardAppears.collection(in:)
        /// @brief      Find a native collection view in the hosted view hierarchy
        /// @details    Find a native collection view in the hosted view hierarchy
        ///
        /// @param[in]  view  Native view whose hierarchy or gestures are inspected
        ///
        /// @return     (UICollectionView?) result produced from the current inputs and state
        ///
        func collection(in view: UIView) -> UICollectionView?
        {
            if let collection = view as? UICollectionView
            {
                return collection
            }

            return view.subviews.lazy.compactMap { collection(in: $0) }.first
        }


        let host = UIHostingController(rootView: focusedView(list))

        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
            UserDefaults.standard.removeObject(forKey: BoardViewportMemory.prefix + owner.uuidString +
                ".focused.4"
            )
        }

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))

        let native = try XCTUnwrap(collection(in: host.view))
        let closedTop = native.convert(native.bounds, to: window).minY

        try await Task.sleep(for: .milliseconds(2400))
        host.view.layoutIfNeeded()

        let openTop = native.convert(native.bounds, to: window).minY

        XCTAssertGreaterThan(openTop - closedTop, 50, "The guide must expand above the native List")

        list.cards = [KanbanCard(id: 10, word: "First Card", listTitle: list.title)]
        host.rootView = focusedView(list)
        try await Task.sleep(for: .milliseconds(150))
        host.view.layoutIfNeeded()

        let populated = try XCTUnwrap(collection(in: host.view))
        let rowCount  = (0 ..< populated.numberOfSections).reduce(0)
        {
            $0 + populated.numberOfItems(inSection: $1)
        }

        XCTAssertTrue(populated === native)
        XCTAssertEqual(populated.convert(populated.bounds, to: window).minY, openTop, accuracy: 2)
        XCTAssertEqual(rowCount, 2, "Only the Card and capture belong to the native List")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedSessionGuidanceUsesEntrySnapshotAndSurvivesListEdits
    /// @brief      Verify delayed guidance is tied to the visit rather than live emptiness
    /// @details    Hosts the real guidance view, changes its List after reveal, and opens a new
    ///             nonempty visit to check that later deletion cannot trigger guidance there
    ///
    /// @return     (Void) records visit lifecycle assertions
    ///
    /// @throws     Propagates missing scene and asynchronous wait failures
    ///
    @MainActor
    func testHostedSessionGuidanceUsesEntrySnapshotAndSurvivesListEdits() async throws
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

        var list                 =                              /* Synthetic list fixture      */
            KanbanList(id: 4, title: "In the Queue", cards: [])
        let labels               = LabelLibraryStore.load()     /* Available label definitions */
        var reveals              = 0                            /* Reveals comparison fixture  */
        var footerStates: [Bool] = []                           /* Footer states               */
        let host                 = UIHostingController(         /* Synthetic SwiftUI host      */
            rootView: SessionListGuidance(
                list: list, labels: labels, onReveal:
                {
                    reveals += 1
                },
                onPresentationChange:
                {
                    footerStates.append($0)
                }))

        window.rootViewController = host

        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        XCTAssertEqual(reveals, 0)
        try await Task.sleep(for: .milliseconds(1250))
        XCTAssertEqual(reveals, 1)
        XCTAssertEqual(footerStates, [false, true])

        list.cards = [KanbanCard(id: 10, word: "My task", listTitle: list.title)]
        host.rootView = SessionListGuidance(
            list: list, labels: labels, onReveal:
            {
                reveals += 1
            }, onPresentationChange:
            {
                footerStates.append($0)
            })

        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))

        list.cards = []
        host.rootView = SessionListGuidance(
            list: list, labels: labels, onReveal:
            {
                reveals += 1
            }, onPresentationChange:
            {
                footerStates.append($0)
            })

        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(reveals, 1)

        list.cards = [KanbanCard(id: 11, word: "Already here", listTitle: list.title)]

        let nextVisit = UIHostingController(    /* Next visit */
            rootView: SessionListGuidance(
                list: list, labels: labels, onReveal:
                {
                    reveals += 1
                },
                onPresentationChange:
                {
                    footerStates.append($0)
                }))

        window.rootViewController = nextVisit

        nextVisit.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))

        list.cards = []
        nextVisit.rootView = SessionListGuidance(
            list: list, labels: labels, onReveal:
            {
                reveals += 1
            }, onPresentationChange:
            {
                footerStates.append($0)
            })

        nextVisit.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(1250))
        XCTAssertEqual(reveals, 1)

        nextVisit.rootView = SessionListGuidance(
            list: list, labels: labels, onReveal:
            {
                reveals += 1
            }, toggleRequest: 1,
            onPresentationChange:
            {
                footerStates.append($0)
            })

        nextVisit.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(reveals, 2,
            "The header can show guidance even for a visit that opened nonempty"
        )

        nextVisit.rootView = SessionListGuidance(
            list: list, labels: labels, onReveal:
            {
                reveals += 1
            }, toggleRequest: 2,
            onPresentationChange:
            {
                footerStates.append($0)
            })

        nextVisit.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(reveals, 2, "Retraction must not trigger another reveal")
        XCTAssertEqual(footerStates.last, true, "Capture remains available while the guide retracts")

        nextVisit.rootView = SessionListGuidance(
            list: list, labels: labels, onReveal:
            {
                reveals += 1
            }, toggleRequest: 3,
            onPresentationChange:
            {
                footerStates.append($0)
            })

        nextVisit.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(reveals, 3, "Another header tap can reverse an in-progress retraction")
        XCTAssertEqual(Array(footerStates.suffix(3)), [true, true, true])
    }
}


/// @section Purpose
///     Cover slogan presentation, past-day confirmation, and native Board swipe behavior
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSloganArtworkCoversCatalogAndMelodyDecodes
    /// @brief      Verify every slogan has valid artwork and the generated bell phrase decodes as
    ///             expected
    /// @details    Checks that `artwork.caption.isEmpty` is false
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testSloganArtworkCoversCatalogAndMelodyDecodes() throws
    {
        XCTAssertEqual(TodaySloganArtwork.symbols.count, TodaySloganCatalog.slogans.count)
        for slogan in TodaySloganCatalog.slogans
        {
            let artwork = TodaySloganArtwork.forSlogan(slogan)
            XCTAssertNotNil(UIImage(systemName: artwork.symbol), artwork.symbol)
            XCTAssertFalse(artwork.caption.isEmpty)
        }
        let player = try AVAudioPlayer(data: TodaySloganMelody.phrase())
        XCTAssertEqual(player.duration, 6, accuracy: 0.01)
        XCTAssertEqual(player.numberOfChannels, 1)
    }
}


/// @section Purpose
///     Cover slogan presentation, past-day confirmation, and native Board swipe behavior
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPastDayLanguageUsesLocalDayAndNeverAssumesTaskCompletion
    /// @brief      Verify past-day wording uses the local calendar without assuming unfinished
    ///             tasks are complete
    /// @details    Checks that `past.isPast` is true and `past.isToday` is false
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testPastDayLanguageUsesLocalDayAndNeverAssumesTaskCompletion() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let now = try XCTUnwrap(calendar.date(
            from: DateComponents(year: 2026, month: 11, day: 29, hour: 0, minute: 5)))
        let saturday = try XCTUnwrap(calendar.date(byAdding: .minute, value: -10, to: now))
        let past = DayReviewLanguage(day: saturday, now: now, calendar: calendar)
        XCTAssertTrue(past.isPast)
        XCTAssertFalse(past.isToday)
        XCTAssertEqual(past.heading, "Saturday at a glance")
        XCTAssertEqual(past.planTitle, "View Saturday’s plan")
        XCTAssertEqual(past.completion(completed: 2, total: 6), "Completed 2 of 6 tasks")
        XCTAssertEqual(past.completion(completed: 0, total: 0), "Completed 0 of 0 tasks")
        let today = DayReviewLanguage(day: now.addingTimeInterval(3600), now: now, calendar: calendar)
        XCTAssertFalse(today.isPast)
        XCTAssertTrue(today.isToday)
        XCTAssertEqual(today.heading, "The day you’re shaping")
        XCTAssertEqual(today.planTitle, "Open today’s plan")
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: now))
        let future = DayReviewLanguage(day: tomorrow, now: now, calendar: calendar)
        XCTAssertFalse(future.isPast)
        XCTAssertFalse(future.isToday)
        XCTAssertEqual(future.heading, "Your day at a glance")
    }
}


/// @section Purpose
///     Cover slogan presentation, past-day confirmation, and native Board swipe behavior
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPastDayCompletionConfirmationUsesListDayAndOnlyNewCompletions
    /// @brief      Verify confirmation is required only for newly completing an item on a previous
    ///             local day
    /// @details    Checks `PastDayCompletion.needsConfirmation` and `message.contains` against the
    ///             expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testPastDayCompletionConfirmationUsesListDayAndOnlyNewCompletions() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let now = try XCTUnwrap(calendar.date(
            from: DateComponents(year: 2026, month: 11, day: 29, hour: 0, minute: 1)))
        let yesterday = now.addingTimeInterval(-120)
        XCTAssertTrue(PastDayCompletion.needsConfirmation(
            day: yesterday, completed: false, now: now, calendar: calendar))
        XCTAssertFalse(PastDayCompletion.needsConfirmation(
            day: yesterday, completed: true, now: now, calendar: calendar))
        for day in [nil, now, now.addingTimeInterval(3600),
                    calendar.date(byAdding: .day, value: 1, to: now)]
        {
            XCTAssertFalse(PastDayCompletion.needsConfirmation(
                day: day, completed: false, now: now, calendar: calendar))
        }
        let message = PastDayCompletion.message(day: yesterday, calendar: calendar)
        XCTAssertTrue(message.contains("Saturday"))
        XCTAssertTrue(message.contains("28"))
        XCTAssertTrue(message.contains("2026"))
    }
}


/// @section Purpose
///     Cover slogan presentation, past-day confirmation, and native Board swipe behavior
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekPastDayConfirmationResolvesOwnerAndDoesNotToggleNewerCompletion
    /// @brief      Verify Week confirmation respects List identity and never reverses a newer
    ///             completion
    /// @details    Checks `XCTUnwrap` and `lists` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testWeekPastDayConfirmationResolvesOwnerAndDoesNotToggleNewerCompletion() throws
    {
        let day = try XCTUnwrap(PlanningDate.date("2026-11-28"))
        var card = KanbanCard(id: 1, word: "Past task", listTitle: "Saturday")
        card.isTitleChecked = false
        var lists = [KanbanList(id: 10, title: "Saturday", cards: [card]),
                     KanbanList(id: 20, title: "Sunday", cards: [card])]
        let request = PastDayCompletionRequest(cardID: 1, listID: 10, day: day)
        lists.reverse()
        PastDayCompletion.complete(request, in: &lists, representedDay: day)
        XCTAssertTrue(try XCTUnwrap(lists.first { $0.id == 10 }).cards[0].isTitleChecked)
        XCTAssertFalse(try XCTUnwrap(lists.first { $0.id == 20 }).cards[0].isTitleChecked)
        PastDayCompletion.complete(request, in: &lists, representedDay: day)
        XCTAssertTrue(try XCTUnwrap(lists.first { $0.id == 10 }).cards[0].isTitleChecked)
        lists[1].cards[0].isTitleChecked = false
        PastDayCompletion.complete(request, in: &lists, representedDay: nil)
        XCTAssertFalse(lists[1].cards[0].isTitleChecked)
        lists[1].cards[0].isEditingLocked = true
        PastDayCompletion.complete(request, in: &lists, representedDay: day)
        XCTAssertFalse(lists[1].cards[0].isTitleChecked)
        lists.removeAll { $0.id == 10 }
        PastDayCompletion.complete(request, in: &lists, representedDay: day)
        XCTAssertFalse(lists[0].cards[0].isTitleChecked)
    }
}


/// @section Purpose
///     Cover slogan presentation, past-day confirmation, and native Board swipe behavior
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardSwipeCleanupWaitsForSettlingAndPreservesDestinationIdentity
    /// @brief      Verify swipe cleanup waits for settling and resets only the departed List
    /// @details    Checks that `cleanup.generations.isEmpty` is true and `cleanup.pending.isEmpty`
    ///             is true
    ///
    /// @return     (Void) No return value
    ///
    func testBoardSwipeCleanupWaitsForSettlingAndPreservesDestinationIdentity()
    {
        var cleanup = BoardSwipeDismissalState()
        cleanup.left(nil, for: 1)
        cleanup.settle(isScrolling: false)
        XCTAssertTrue(cleanup.generations.isEmpty)
        cleanup.exposed(1)
        cleanup.left(1, for: 2)
        cleanup.settle(isScrolling: true)
        XCTAssertEqual(cleanup.generation(for: 1), 0)
        XCTAssertEqual(cleanup.generation(for: 2), 0)
        cleanup.settle(isScrolling: false)
        XCTAssertEqual(cleanup.generation(for: 1), 1)
        XCTAssertEqual(cleanup.generation(for: 2), 0)
        XCTAssertTrue(cleanup.pending.isEmpty)
        cleanup.settle(isScrolling: false)
        XCTAssertEqual(cleanup.generation(for: 1), 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardSwipeCleanupRetainsRapidNavigationAndReturnRequests
    /// @brief      Verify pending swipe cleanup survives rapid navigation and return to an earlier
    ///             List
    /// @details    Checks that `cleanup.generations.isEmpty` is true and `cleanup.pending.isEmpty`
    ///             is true
    ///
    /// @return     (Void) No return value
    ///
    func testBoardSwipeCleanupRetainsRapidNavigationAndReturnRequests()
    {
        var cleanup = BoardSwipeDismissalState()
        cleanup.exposed(1)
        cleanup.left(1, for: 2)
        cleanup.exposed(2)
        cleanup.left(2, for: 3)
        cleanup.exposed(3)
        cleanup.left(3, for: 1)
        cleanup.settle(isScrolling: true)
        XCTAssertTrue(cleanup.generations.isEmpty)
        cleanup.settle(isScrolling: false)
        XCTAssertEqual(cleanup.generations, [1: 1, 2: 1, 3: 1])
        XCTAssertEqual(cleanup.generation(for: 4), 0)
        cleanup.left(1, for: 1)
        XCTAssertTrue(cleanup.pending.isEmpty)
    }
}


/// @section Purpose
///     Cover slogan presentation, past-day confirmation, and native Board swipe behavior
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testOrdinaryBoardPagingNeverRebuildsCardCollections
    /// @brief      Verify ordinary paging leaves native Card collection identities intact until
    ///             swipe cleanup is needed
    /// @details    Checks that `cleanup.generations.isEmpty` is true and `cleanup.pending.isEmpty`
    ///             is true
    ///
    /// @return     (Void) No return value
    ///
    func testOrdinaryBoardPagingNeverRebuildsCardCollections()
    {
        var cleanup = BoardSwipeDismissalState()
        for id in 1 ... 6
        {
            cleanup.left(id, for: id + 1)
            cleanup.settle(isScrolling: false)
        }
        XCTAssertTrue(cleanup.generations.isEmpty)
        XCTAssertTrue(cleanup.pending.isEmpty)
        cleanup.exposed(2)
        cleanup.left(2, for: 3)
        cleanup.settle(isScrolling: false)
        XCTAssertEqual(cleanup.generations, [2: 1])
        XCTAssertTrue(cleanup.potentiallyExposed.isEmpty)
        cleanup.left(2, for: 3)
        cleanup.settle(isScrolling: false)
        XCTAssertEqual(cleanup.generation(for: 2), 1)
    }
}


///
/// Simulated board row pan
///
/// @section    Purpose
///     Supply deterministic native row-pan direction and location for swipe-gate tests
///
@MainActor
private final class SimulatedBoardRowPan: UIPanGestureRecognizer
{
    var direction = CGPoint.zero

    ///
    /// @fcn        SimulatedBoardRowPan.state
    /// @brief      Resolve state for SimulatedBoardRowPan
    /// @details    Always reports a newly begun gesture and ignores writes from the recognizer
    ///
    /// @return     (UIGestureRecognizer.State) state
    ///
    override var state: UIGestureRecognizer.State
    {
        get { .began }
        set {}
    }

    ///
    /// @fcn        SimulatedBoardRowPan.velocity(in:)
    /// @brief      Supply the fixture's configured pan velocity
    /// @details    Returns `direction`
    ///
    /// @param[in]  view  Root native view to inspect or use for gesture coordinates
    ///
    /// @return     (CGPoint) Configured simulated pan direction
    ///
    override func velocity(in view: UIView?) -> CGPoint { direction }


    ///
    /// @fcn        SimulatedBoardRowPan.translation(in:)
    /// @brief      Supply zero translation for the fixture's began-state pan
    /// @details    Returns `.zero`
    ///
    /// @param[in]  view  Root native view to inspect or use for gesture coordinates
    ///
    /// @return     (CGPoint) Zero translation for the began-state fixture
    ///
    override func translation(in view: UIView?) -> CGPoint { .zero }


    ///
    /// @fcn        SimulatedBoardRowPan.location(in:)
    /// @brief      Report the center of the supplied marker as the simulated pan location
    /// @details    Returns `CGPoint(x: view?.bounds.midX ?? 0, y: view?.bounds.midY ?? 0)`
    ///
    /// @param[in]  view  Root native view to inspect or use for gesture coordinates
    ///
    /// @return     (CGPoint) Center point of the supplied view
    ///
    override func location(in view: UIView?) -> CGPoint
    {
        CGPoint(x: view?.bounds.midX ?? 0, y: view?.bounds.midY ?? 0)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardSwipeActionsResetOnExitWithoutChangingUnexposedLists
    /// @brief      Verify board swipe actions reset on exit without changing unexposed lists
    /// @details    Checks that `cleanup.pending.isEmpty` is true and
    ///             `cleanup.potentiallyExposed.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testBoardSwipeActionsResetOnExitWithoutChangingUnexposedLists()
    {
        var cleanup = BoardSwipeDismissalState()
        cleanup.exposed(1)
        cleanup.exposed(2)
        cleanup.left(1, for: 2)
        cleanup.resetAll()
        XCTAssertEqual(cleanup.generations, [1: 1, 2: 1])
        XCTAssertTrue(cleanup.pending.isEmpty)
        XCTAssertTrue(cleanup.potentiallyExposed.isEmpty)
        cleanup.resetAll()
        cleanup.settle(isScrolling: false)
        XCTAssertEqual(cleanup.generations, [1: 1, 2: 1])
        XCTAssertEqual(cleanup.generation(for: 3), 0)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testListBottomBoundaryOnlyRevealsAfterEndOfOverflowingContent
    /// @brief      Verify list bottom boundary only reveals after end of overflowing content
    /// @details    Checks `cue` and `ListBottomBoundaryGeometry.resolve` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testListBottomBoundaryOnlyRevealsAfterEndOfOverflowingContent()
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testListBottomBoundaryOnlyRevealsAfterEndOfOverflowingContent.cue(_:)
        /// @brief      Resolve cue
        /// @details    Uses `ListBottomBoundaryGeometry.resolve`
        ///
        /// @param[in]  offset  Offset (CGFloat)
        ///
        /// @return     ((bottom: CGFloat, opacity: CGFloat)) cue
        ///
        func cue(_ offset: CGFloat) -> (bottom: CGFloat, opacity: CGFloat)
        {
            ListBottomBoundaryGeometry.resolve(contentHeight: 1000, viewportHeight: 400,
                offset: offset, topInset: 24, bottomInset: 80)
        }


        XCTAssertEqual(cue(-40).opacity, 0)
        XCTAssertEqual(cue(400).opacity, 0)
        XCTAssertEqual(cue(680).opacity, 0)
        XCTAssertEqual(cue(692).opacity, 0)
        XCTAssertGreaterThan(cue(708).opacity, 0)
        XCTAssertEqual(cue(720).opacity, 1)
        XCTAssertEqual(cue(720).bottom, 1080)
        XCTAssertEqual(cue(680).opacity, 0, "Returning to the natural bottom removes the pull cue")
        XCTAssertEqual(ListBottomBoundaryGeometry.resolve(contentHeight: 100, viewportHeight: 400,
            offset: 80, topInset: 0, bottomInset: 0).opacity, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListBottomBoundaryUsesNativeObservationAndDisablesCleanly
    /// @brief      Verify list bottom boundary uses native observation and disables cleanly
    /// @details    Checks that `boundary.superlayer` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testListBottomBoundaryUsesNativeObservationAndDisablesCleanly() async throws
    {
        ///
        /// Pulling scroll for testListBottomBoundaryUsesNativeObservationAndDisablesCleanly
        ///
        /// @section    Purpose
        ///     Simulate a pull at the bottom boundary of the native list
        ///
        final class PullingScroll: UIScrollView
        {
            ///
            /// @fcn        PlenactBoardDocumentTests.testListBottomBoundaryUsesNativeObservationAndDisablesCleanly.PullingScroll.isDragging
            /// @brief      Check whether PullingScroll is dragging
            /// @details    Evaluates `true`
            ///
            /// @return     (Bool) Whether the condition holds
            ///
            override var isDragging: Bool { true }
        }


        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        let scroll = PullingScroll(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        scroll.alwaysBounceVertical = true
        scroll.contentSize = CGSize(width: 390, height: 1400)
        controller.view = scroll
        window.rootViewController = controller
        window.frame = scroll.frame
        window.makeKeyAndVisible()
        let marker = BoardViewportScrollProbe.Marker(frame: .zero)
        scroll.addSubview(marker)
        let coordinator = BoardViewportScrollProbe.Coordinator()
        defer { coordinator.finish(); window.isHidden = true; previous?.makeKeyAndVisible() }
        coordinator.configure(memory: nil, key: "boundary", horizontal: false, showsBottomBoundary: true)
        coordinator.findScroll(from: marker)
        try await Task.sleep(for: .milliseconds(100))
        let end = max(-scroll.adjustedContentInset.top,
            scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        scroll.contentOffset.y = end + 48
        let boundary = try XCTUnwrap(scroll.layer.sublayers?.first { $0.name == "plenact.listBottomBoundary" })
        XCTAssertEqual(boundary.opacity, 1)
        XCTAssertEqual(scroll.contentOffset.y, end + 48, "The cue must not adjust native scrolling")
        scroll.contentOffset.y = end
        XCTAssertEqual(boundary.opacity, 0)
        coordinator.configure(memory: nil, key: "boundary", horizontal: false, showsBottomBoundary: false)
        XCTAssertNil(boundary.superlayer, "Zoomed/disabled layouts must remove the native cue")
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBuiltInGuidanceRetreatsAfterIdleWithoutRemovingCapture
    /// @brief      Verify built in guidance retreats after idle without removing capture
    /// @details    Checks `visibility.last` and `capture` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testBuiltInGuidanceRetreatsAfterIdleWithoutRemovingCapture() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        for (id, title) in ["On the Table", "In the Queue", "Scheduled"].enumerated()
        {
            var visibility: [Bool] = []
            var capture: [Bool] = []
            let host = UIHostingController(rootView:
                SessionListGuidance(list: KanbanList(id: id, title: title, cards: []), labels: .starter,
                    onPresentationChange: { capture.append($0) }, onVisibilityChange: { visibility.append($0) },
                    idleRetreatDelay: .milliseconds(500))
                    .environment(\.scenePhase, .active))
            window.rootViewController = host
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(650))
            XCTAssertEqual(visibility.last, true, "\(title) should first rise normally")
            try await Task.sleep(for: .milliseconds(2600))
            XCTAssertEqual(visibility.last, false, "\(title) should retreat after its idle pause")
            XCTAssertEqual(capture, [false, true], "Retreat must leave capture available")
            window.rootViewController = nil
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testGuidanceInteractionBeforeRevealPreventsIdleRetreat
    /// @brief      Verify guidance interaction before reveal prevents idle retreat
    /// @details    Checks `visibility.last` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testGuidanceInteractionBeforeRevealPreventsIdleRetreat() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let list = KanbanList(id: 12, title: "On the Table", cards: [])
        var visibility: [Bool] = []

        ///
        /// @fcn        PlenactBoardDocumentTests.testGuidanceInteractionBeforeRevealPreventsIdleRetreat.content(_:)
        /// @brief      Present content in testGuidanceInteractionBeforeRevealPreventsIdleRetreat
        /// @details    Composes `SessionListGuidance` for
        ///             testGuidanceInteractionBeforeRevealPreventsIdleRetreat
        ///
        /// @param[in]  interaction  Interaction (Int)
        ///
        /// @return     (some View) content view
        ///
        func content(_ interaction: Int) -> some View
        {
            SessionListGuidance(list: list, labels: .starter, onVisibilityChange: { visibility.append($0) },
                interactionRequest: interaction, idleRetreatDelay: .milliseconds(100))
                .environment(\.scenePhase, .active)
        }


        let host = UIHostingController(rootView: content(0))
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(100))
        host.rootView = content(1)
        try await Task.sleep(for: .milliseconds(2700))
        XCTAssertEqual(visibility.last, true, "Early interaction must also cancel the future idle timer")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testManuallyOpenedGuidanceDoesNotAutomaticallyRetreat
    /// @brief      Verify manually opened guidance does not automatically retreat
    /// @details    Checks `visibility.last` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testManuallyOpenedGuidanceDoesNotAutomaticallyRetreat() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var visibility: [Bool] = []
        let list = KanbanList(id: 13, title: "In the Queue", cards:
            [KanbanCard(id: 1, word: "Synthetic", listTitle: "In the Queue")])

        ///
        /// @fcn        PlenactBoardDocumentTests.testManuallyOpenedGuidanceDoesNotAutomaticallyRetreat.content(_:)
        /// @brief      Present content in testManuallyOpenedGuidanceDoesNotAutomaticallyRetreat
        /// @details    Composes `SessionListGuidance` for
        ///             testManuallyOpenedGuidanceDoesNotAutomaticallyRetreat
        ///
        /// @param[in]  toggle  Toggle (Int)
        ///
        /// @return     (some View) content view
        ///
        func content(_ toggle: Int) -> some View
        {
            SessionListGuidance(list: list, labels: .starter, toggleRequest: toggle,
                onVisibilityChange: { visibility.append($0) }, idleRetreatDelay: .milliseconds(100))
                .environment(\.scenePhase, .active)
        }


        let host = UIHostingController(rootView: content(0))
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(100))
        host.rootView = content(1)
        try await Task.sleep(for: .milliseconds(2400))
        XCTAssertEqual(visibility.last, true)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPerspectiveSunStaysReachableAndLimitsFlicks
    /// @brief      Verify perspective sun stays reachable and limits flicks
    /// @details    Checks `sky.targetDiameter`, `sky.constrained` and `sky.hills.contains` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testPerspectiveSunStaysReachableAndLimitsFlicks()
    {
        for height: CGFloat in [80, 120, 150]
        {
            let sky = PerspectiveSky(size: CGSize(width: height * 2.8, height: height))
            XCTAssertGreaterThanOrEqual(sky.targetDiameter, 44)
            XCTAssertEqual(sky.constrained(sky.home), sky.home)
            for x in stride(from: -50 as CGFloat, through: sky.size.width + 50, by: 5)
            {
                let point = sky.constrained(CGPoint(x: x, y: 1000))
                XCTAssertFalse(sky.hills.contains(point))
                XCTAssertGreaterThanOrEqual(point.x, sky.radius)
                XCTAssertLessThanOrEqual(point.x, sky.size.width - sky.radius)
                XCTAssertGreaterThanOrEqual(sky.constrained(CGPoint(x: x, y: -500)).y, sky.radius)
            }
            let flick = CGSize(width: 10000, height: 0)
            let landing = sky.landing(from: sky.home, velocity: flick, reduceMotion: false)
            XCTAssertGreaterThan(landing.x, sky.home.x)
            XCTAssertLessThanOrEqual(landing.x - sky.home.x, 1.61 * sky.radius)
            XCTAssertEqual(sky.landing(from: sky.home, velocity: flick, reduceMotion: true), sky.home)
            XCTAssertEqual(sky.landing(from: sky.home, velocity: .zero, reduceMotion: false), sky.home)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPerspectiveSunRendersAtDraggedPosition
    /// @brief      Verify perspective sun renders at dragged position
    /// @details    Checks `warmth` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testPerspectiveSunRendersAtDraggedPosition() throws
    {
        let sky = PerspectiveSky(size: CGSize(width: 350, height: 125))
        let held = sky.constrained(CGPoint(x: 80, y: 34))
        for center in [sky.home, held]
        {
            let artwork = PerspectiveSunArtwork(sky: sky, center: center, lift: center == held ? 1 : 0,
                changed: { _, _ in XCTFail() }, released: { _ in XCTFail() })
                .background(Color.white)
            let image = try XCTUnwrap(ImageRenderer(content: artwork).uiImage)
            let attachment = XCTAttachment(image: image)
            attachment.name = center == held ? "Perspective held" : "Perspective home"
            attachment.lifetime = .keepAlways
            add(attachment)
            let cg = try XCTUnwrap(image.cgImage)

            ///
            /// @fcn        PlenactBoardDocumentTests.testPerspectiveSunRendersAtDraggedPosition.warmth(_:)
            /// @brief      Resolve warmth
            /// @details    Uses `cg.cropping`, `rgba.withUnsafeMutableBytes` and `context.draw`
            ///
            /// @param[in]  point  Point (CGPoint)
            ///
            /// @return     (Int) warmth
            ///
            /// @throws     Propagates errors from the throwing calls in warmth
            ///
            func warmth(_ point: CGPoint) throws -> Int
            {
                let pixel = try XCTUnwrap(cg.cropping(to: CGRect(origin: point, size: CGSize(width: 1, height: 1))))
                var rgba = [UInt8](repeating: 0, count: 4)
                try rgba.withUnsafeMutableBytes { bytes in
                    let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 1, height: 1,
                        bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                }
                return Int(rgba[0]) - Int(rgba[2])
            }


            XCTAssertGreaterThan(try warmth(center), 60)
            XCTAssertLessThan(try warmth(center == held ? sky.home : held), 10)
        }
    }
}
