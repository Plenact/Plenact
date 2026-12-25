// -------------------------------------------------------------------------------------------------
// @file       BoardContentTests.swift
// @brief      Board Content regression tests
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
/// BoardContent regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testRandomCardColorPreferencesDefaultOffAndRoundTripWithoutProfile
    /// @brief      Verify random card color preferences default off and round trip without profile
    /// @details    Exercises `PlanPreferencesStore.save`, `PlanPreferencesStore.load`,
    ///             `LocalProfileStore.load`. Checks `XCTAssertFalse(old.randomizesNewCardHeaders)`;
    ///             `XCTAssertFalse(old.randomizesNewCardBackgrounds)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testRandomCardColorPreferencesDefaultOffAndRoundTripWithoutProfile() throws
    {
        let old =                                                                               /* Previous operation state */
            try JSONDecoder().decode(LocalProfilePreferences.self, from: Data("{}".utf8))

        XCTAssertFalse(old.randomizesNewCardHeaders)
        XCTAssertFalse(old.randomizesNewCardBackgrounds)

        let appearance =                                                                /* Resolved appearance choices */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(appearance.cardBackground)
        XCTAssertTrue(appearance.isEmpty)

        let name     = "RandomCardColorTests." + UUID().uuidString      /* Display or lookup name      */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: name))

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        for headers in [false, true]
        {
            for backgrounds in [false, true]
            {
                let preferences = LocalProfilePreferences(                                              /* Planning and display choices */
                    randomizesNewCardHeaders: headers, randomizesNewCardBackgrounds: backgrounds)

                PlanPreferencesStore.save(preferences, to: defaults)
                XCTAssertEqual(PlanPreferencesStore.load(from: defaults), preferences)
                XCTAssertNil(LocalProfileStore.load(from: defaults))
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayDistributionSplitsTagsAndCountsCompletionWithoutInventingTime
    /// @brief      Verify day distribution splits tags and counts completion without inventing time
    /// @details    Exercises `PlanningDate.date`, `result.segments.first`. Checks
    ///             `XCTAssertEqual(result.total, 10800)`; `XCTAssertEqual(result.completedTime,
    ///             7200)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDayDistributionSplitsTagsAndCountsCompletionWithoutInventingTime() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let day =       /* Day under consideration */
            calendar.startOfDay(for: try XCTUnwrap(PlanningDate.date("2026-10-20", calendar: calendar)))


        ///
        /// @fcn        PlenactBoardDocumentTests.testDayDistributionSplitsTagsAndCountsCompletionWithoutInventingTime.date(_:)
        /// @brief      Prepare date for the enclosing regression test
        /// @details    Supplies the local fixture for day Distribution Splits Tags And Counts
        ///             Completion Without Inventing Time. Uses `calendar.date`
        ///
        /// @param[in]  hour  Hour-of-day component used by the fixture
        ///
        /// @return     (Date) result described by this operation's contract
        ///
        func date(_ hour: Int) -> Date
        {
            calendar.date(byAdding: .hour, value: hour, to: day)!
        }


        let cards = [           /* Card records under consideration */
            KanbanCard(
                id: 1, word: "Work", listTitle: "Tuesday", isTitleChecked: true,
                startDate: date(9), dueDate: date(11), labelIDs: ["day-work", "day-health",
                    "day-work"],
                startDateKind: .dateAndTime, dueDateKind: .dateAndTime),
            KanbanCard(
                id: 2, word: "Uncategorized", listTitle: "Tuesday", startDate: date(10), dueDate: date(11),
                startDateKind: .dateAndTime, dueDateKind: .dateAndTime),
            KanbanCard(id: 3, word: "Untimed", listTitle: "Tuesday", startDate: date(0), dueDate: date(0)),
            KanbanCard(id: 4, word: "Note", listTitle: "Tuesday", presentation: .note)
        ]
        let result = DayTimeDistribution(       /* Result being assembled */
            cards: cards, labels: LabelLibrary.starter.includingDayAreas, day: day, calendar: calendar)

        XCTAssertEqual(result.total, 10800, accuracy: 0.01)
        XCTAssertEqual(result.completedTime, 7200, accuracy: 0.01)
        XCTAssertEqual(result.taskCount, 3)
        XCTAssertEqual(result.completedCount, 1)
        XCTAssertEqual(result.untimedCount, 1)
        XCTAssertTrue(result.hasOverlaps)
        XCTAssertEqual(result.segments.first
            {
                $0.id == "day-work"
            }?.planned, 3600)
        XCTAssertEqual(result.segments.first
            {
                $0.id == "day-health"
            }?.planned, 3600)

        let overnight = KanbanCard(                                                             /* Overnight Card example */
            id: 5, word: "Night", listTitle: "Tuesday", startDate: date(23), dueDate: date(1),
            startDateKind: .time, dueDateKind: .time)

        XCTAssertEqual(
            DayTimeDistribution(cards: [overnight], labels: .starter, day: day, calendar: calendar).total, 3600)

        let reverse = KanbanCard(                                                                       /* Inverse identity lookup */
            id: 6, word: "Invalid", listTitle: "Tuesday", startDate: date(11), dueDate: date(9),
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime)

        XCTAssertEqual(DayTimeDistribution(cards: [reverse], labels: .starter, day: day, calendar: calendar).total, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDefaultWeekUsesValidDayAreaTagsWithoutRewritingCustomTags
    /// @brief      Verify default week uses valid day area tags without rewriting custom tags
    /// @details    Exercises `template.collection.lists.flatMap(\.cards).filter {
    ///             !$0.isSectionDivider }.allSatisfy`, `template.collection.lists.flatMap`,
    ///             `card.labelIDs.allSatisfy`. Checks
    ///             `XCTAssertEqual(upgraded.templates[index].collection.lists[0].cards[0].labelIDs,
    ///             ["custom-tag"])`;
    ///             `XCTAssertFalse(upgraded.templates[index].collection.lists[0].cards[1].labelIDs.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDefaultWeekUsesValidDayAreaTagsWithoutRewritingCustomTags() throws
    {
        let labels   = LabelLibrary.starter.includingDayAreas           /* Available label definitions */
        let template = PlanningRoutineLibrary.jmr                       /* Synthetic template fixture  */

        XCTAssertTrue(
            template.collection.lists.flatMap(\.cards).filter { !$0.isSectionDivider }.allSatisfy
            {
                card in
                !card.labelIDs.isEmpty && card.labelIDs.allSatisfy
                {
                    id in
                    labels.labels.contains
                    {
                        $0.id == id
                    }
                }
            })

        let suite    = "DayDistribution." + UUID().uuidString           /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var old = PlanningRoutineLibrary.seeded         /* Previous operation state */

        old.bundledRoutineRevision = 1

        let index = try XCTUnwrap(old.templates.firstIndex      /* Element position */
            {
                $0.id == PlanningRoutineLibrary.jmrID
            })

        old.templates[index].collection.lists[0].cards[0].labelIDs = ["custom-tag"]
        old.templates[index].collection.lists[0].cards[1].labelIDs = []

        defaults.set(try JSONEncoder().encode(old), forKey: PlanningRoutineStore.key)

        let upgraded =                                          /* Value in the current format */
            try PlanningRoutineStore.load(from: defaults)

        XCTAssertEqual(upgraded.templates[index].collection.lists[0].cards[0].labelIDs, [
            "custom-tag"])
        XCTAssertFalse(upgraded.templates[index].collection.lists[0].cards[1].labelIDs.isEmpty)
        XCTAssertEqual(upgraded.bundledRoutineRevision, 13)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryHelpSchedulingExamplesAreSearchable
    /// @brief      Verify library help scheduling examples are searchable
    /// @details    Checks that `guide.opensPlan` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testLibraryHelpSchedulingExamplesAreSearchable()
    {
        let guides = PlenactHelpCatalog.articles.filter { $0.group == PlenactHelpCatalog.scheduling }
        XCTAssertEqual(guides.map(\.id), PlenactHelpCatalog.schedulingGuides.map(\.id))
        XCTAssertTrue(PlenactHelpCatalog.groups.contains(PlenactHelpCatalog.scheduling))
        for guide in guides {
            XCTAssertEqual(Set(guide.sections.map(\.id)).count, guide.sections.count)
            XCTAssertFalse(guide.opensPlan)
        }
        for (query, id) in [
            ("walk the dog after work", "schedule-start"),
            ("time only morning", "schedule-exact"),
            ("weekend tentative", "schedule-flexible"),
            ("expected window delivery", "schedule-window"),
            ("reminder permissions", "schedule-reminders"),
            ("move keep deadline", "schedule-move")
        ] {
            XCTAssertTrue(PlenactHelpCatalog.results(for: query).contains { $0.id == id }, query)
        }
        for choice in PlenactSchedule.Expression.allCases {
            XCTAssertTrue(guides.contains { $0.matches(choice.title) }, choice.title)
        }
        for kind in CardDateKind.allCases {
            XCTAssertTrue(guides.contains { $0.matches(kind.title) }, kind.title)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryHelpSearchIncludesInstructionsAndExcludesUserCollections
    /// @brief      Verify library help search includes instructions and excludes user collections
    /// @details    Exercises `LibraryBrowseFilter.allCases.map`,
    ///             `LibraryBrowseFilter.help.includes`, `articles.map`. Checks
    ///             `XCTAssertEqual(LibraryBrowseFilter.allCases.map(\.rawValue), ["All", "Lists",
    ///             "Boards", "Labels", "Examples", "Templates", "Help"])`;
    ///             `XCTAssertFalse(LibraryBrowseFilter.help.includes(collection))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibraryHelpSearchIncludesInstructionsAndExcludesUserCollections() throws
    {
        XCTAssertEqual(
            LibraryBrowseFilter.allCases.map(\.rawValue),
            ["All", "Lists", "Boards", "Labels", "Examples", "Templates", "Help"])

        let collection =                                        /* Synthetic collection fixture */
            PersonalCollection(title: "Help", kind: .list)

        XCTAssertFalse(LibraryBrowseFilter.help.includes(collection))
        XCTAssertEqual(LibraryBrowseFilter.help.searchPrompt, "Find in Help")
        for query in ["help", "Help", "HELP", "  hElP\n"]
        {
            XCTAssertTrue(PlenactHelpCatalog.offersShortcut(for: query))
        }
        for query in ["", "hel", "helpful", "help me", "need help"]
        {
            XCTAssertFalse(PlenactHelpCatalog.offersShortcut(for: query))
        }

        let articles = PlenactHelpCatalog.articles      /* Articles comparison fixture */

        XCTAssertEqual(Set(articles.map(\.id)).count, articles.count)
        XCTAssertTrue(
            ["vision", "check-in", "evening", "weekly", "periodic"].allSatisfy
            {
                id in
                articles.contains
                {
                    $0.id == id && $0.opensPlan
                }
            })
        XCTAssertTrue(PlenactHelpCatalog.results(for: "carry objectives").contains
            {
                $0.id == "periodic"
            })
        XCTAssertTrue(PlenactHelpCatalog.results(for: "RESTORE DATA").contains
            {
                $0.id == "data"
            })
        XCTAssertTrue(PlenactHelpCatalog.results(for: "no-such-help-topic-9876").isEmpty)
        XCTAssertEqual(PlenactHelpCatalog.results(for: "  ").count, articles.count)
        XCTAssertTrue(PlenactHelpCatalog.groups.allSatisfy
            {
                group in
                articles.contains
                {
                    $0.group == group
                }
            })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCustomMoodRequiresOneEmojiAndMeaningfulShortText
    /// @brief      Verify custom mood requires one emoji and meaningful short text
    /// @details    Exercises `CheckInMood.custom`. Checks
    ///             `XCTAssertNotNil(CheckInMood.custom(emoji: emoji, label: "Feeling focused"),
    ///             emoji)`; `XCTAssertNil(CheckInMood.custom(emoji: emoji, label: "Focused"),
    ///             emoji)`
    ///
    /// @return     (Void) no return value
    ///
    func testCustomMoodRequiresOneEmojiAndMeaningfulShortText()
    {
        for emoji in ["🌤️", "👩🏽‍💻", "🇺🇸", "❤️", "🫶🏽", "😊"]
        {
            XCTAssertNotNil(CheckInMood.custom(emoji: emoji, label: "Feeling focused"), emoji)
        }

        for emoji in ["", "  ", "a", "1", "😊😊", "hello"]
        {
            XCTAssertNil(CheckInMood.custom(emoji: emoji, label: "Focused"), emoji)
        }

        XCTAssertNil(CheckInMood.custom(emoji: "😊", label: "  "))
        XCTAssertNil(CheckInMood.custom(emoji: "😊", label: String(repeating: "a", count: 41)))
        XCTAssertNotNil(CheckInMood.custom(emoji: "😊", label: String(repeating: "a", count: 40)))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLowerCornerBackReservesSpaceOnlyWhenEnabledAndBackExists
    /// @brief      Verify lower corner back reserves space only when enabled and back exists
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks `XCTAssertEqual(try
    ///             XCTUnwrap(heights["off"]) - XCTUnwrap(heights["on"]), 44)`;
    ///             `XCTAssertEqual(heights["root"], heights["off"])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLowerCornerBackReservesSpaceOnlyWhenEnabledAndBackExists() async throws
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

        let suite    = "CornerBackLayout." + UUID().uuidString          /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var heights: [String: CGFloat] = [:]    /* Heights lookup entries         */
        var activations                = 0      /* Activations comparison fixture */

        for (name, enabled, hasBack, toolbar, hasTrailing) in [
            ("off", false, true, CGFloat(0), false), ("on", true, true, 0, false),
            ("root", true, false, 0, false), ("toolbar", true, true, 56, false),
            ("both", true, true, 0, true), ("trailingOnly", false, false, 0, true)
        ]
        {
            var preferences = LocalProfilePreferences()         /* Planning and display choices */

            preferences.enablesLowerCornerBack = enabled

            PlanPreferencesStore.save(preferences, to: defaults)

            var measured: CGFloat?              /* Measured layout result */
            let host = UIHostingController(     /* Synthetic SwiftUI host */
                rootView: Color.blue
                .onGeometryChange(for: CGFloat.self)
                {
                    $0.size.height
                }
                action:
                {
                    measured = $0
                }
                .modifier(LowerCornerBackShortcut(action: hasBack ?
                        {
                            activations += 1
                        } : nil, trailingAction: hasTrailing ? { activations += 1 } : nil))
                .environment(\.workspaceBottomBarHeight, toolbar)
                .defaultAppStorage(defaults))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(150))

            heights[name] = measured
            window.rootViewController = nil
        }

        XCTAssertEqual(try XCTUnwrap(heights["off"]) - XCTUnwrap(heights["on"]), 44, accuracy: 1)
        XCTAssertEqual(heights["root"], heights["off"])
        XCTAssertEqual(try XCTUnwrap(heights["on"]) - XCTUnwrap(heights["toolbar"]), 56, accuracy: 1)
        XCTAssertEqual(heights["both"], heights["on"], "Both corners share one reserved strip")
        XCTAssertEqual(heights["trailingOnly"], heights["on"],
                       "The right shortcut remains usable when the Back preference is disabled")
        XCTAssertEqual(activations, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCornerBackResolvesLegacyProfileAndHonorsExplicitPreference
    /// @brief      Keep legacy profile settings and standalone shortcut settings consistent
    /// @details    Exercises an installation with profile-only preferences, an unreadable
    ///             standalone record, and an explicit standalone opt-out. Resolving preferences
    ///             must not migrate or modify either record
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     XCTest fixture creation or JSON encoding errors
    ///
    func testCornerBackResolvesLegacyProfileAndHonorsExplicitPreference() throws
    {
        let suite    = "CornerBackLegacy." + UUID().uuidString          /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var preferences = LocalProfilePreferences()     /* Planning and display choices */

        preferences.enablesLowerCornerBack = true

        let profile     =                                                       /* Synthetic profile fixture */
            LocalProfile(displayName: "Synthetic", preferences: preferences)
        let profileData = try JSONEncoder().encode(profile)                     /* Profile data              */

        defaults.set(profileData, forKey: LocalProfileStore.storageKey)
        XCTAssertTrue(PlanPreferencesStore.load(from: defaults).enablesLowerCornerBack)
        XCTAssertTrue(
            PlanPreferencesStore.resolved(preferencesData: nil, profileData: profileData).enablesLowerCornerBack)
        XCTAssertTrue(
            PlanPreferencesStore.resolved(preferencesData: Data("invalid".utf8), profileData: profileData)
            .enablesLowerCornerBack)
        XCTAssertNil(defaults.object(forKey: PlanPreferencesStore.key))

        preferences.enablesLowerCornerBack = false

        PlanPreferencesStore.save(preferences, to: defaults)
        XCTAssertFalse(PlanPreferencesStore.load(from: defaults).enablesLowerCornerBack)
        XCTAssertFalse(
            PlanPreferencesStore.resolved(
                preferencesData: defaults.data(forKey: PlanPreferencesStore.key),
                profileData: profileData
            ).enablesLowerCornerBack)
        XCTAssertEqual(defaults.data(forKey: LocalProfileStore.storageKey), profileData)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCreatedContentRevealFindsDestinationColumnAndGalleryTile
    /// @brief      Verify created content reveal finds destination column and gallery tile
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `CreatedContentReveal.shared.complete`. Checks
    ///             `XCTAssertTrue(native.contains { $0.contentOffset.y > 100 }, "Creation must
    ///             reveal the row/tile, gallery: \(gallery)")`; `XCTAssertTrue(native.contains {
    ///             $0.contentOffset.x > 100 }, "Destination column must also be revealed")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCreatedContentRevealFindsDestinationColumnAndGalleryTile() async throws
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
        /// @fcn        PlenactBoardDocumentTests.testCreatedContentRevealFindsDestinationColumnAndGalleryTile.scrolls(in:)
        /// @brief      Find scrolls in the hosted view hierarchy
        /// @details    Recursively inspects native subviews for UIScrollView. Returns all collected
        ///             matches in hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIScrollView]) resulting values in the ordering described above
        ///
        func scrolls(in view: UIView) -> [UIScrollView]
        {
            ((view as? UIScrollView).map
                {
                    [$0]
                }
                ?? []) + view.subviews.flatMap
            {
                scrolls(in: $0)
            }
        }


        for gallery in [false, true]
        {
            let owner = UUID()                                  /* Owning collection or Week */
            let key   =                                         /* Lookup or persistence key */
                BoardViewportMemory.prefix + owner.uuidString

            defer
            {
                UserDefaults.standard.removeObject(forKey: key)
            }

            var memory = BoardViewportState();          /* Owner-scoped viewport state */

            memory.gallery = gallery

            UserDefaults.standard.set(try JSONEncoder().encode(memory), forKey: key)

            var destination =                                           /* Destination for the operation */
                KanbanList(id: 2, title: "Destination", cards: [])

            destination.cards = (0 ..< 40).map
            {
                destination.makeItem(id: $0, title: "Item \($0)")
            }

            let lists = [       /* Ordered List records */
                KanbanList(id: 0, title: "First", cards: []), KanbanList(id: 1, title: "Second", cards: []), destination
            ]
            let host = UIHostingController(                                             /* Synthetic SwiftUI host */
                rootView: ContentView(lists: .constant(lists), retainedAttachmentLists:
                    {
                        []
                    }, viewportOwnerID: owner))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))
            CreatedContentReveal.shared.request(listID: destination.id, card: try XCTUnwrap(destination.cards.last))
            try await Task.sleep(for: .milliseconds(1500))
            host.view.layoutIfNeeded()

            let native = scrolls(in: host.view)         /* Native workspace representation */

            XCTAssertTrue(
                native.contains
                {
                    $0.contentOffset.y > 100
                }, "Creation must reveal the row/tile, gallery: \(gallery)")
            if !gallery
            {
                XCTAssertTrue(native.contains
                    {
                        $0.contentOffset.x > 100
                    }, "Destination column must also be revealed")
            }

            XCTAssertNil(CreatedContentReveal.shared.target)

            window.rootViewController = nil
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCreatedContentRevealTargetsExactRecordAndRetainsNewerRequests
    /// @brief      Verify created content reveal targets exact record and retains newer requests
    /// @details    Exercises `KanbanList(id: 4, title: "Monday", cards: []).makeItem`,
    ///             `KanbanList(id: 4, title: "Other Board", cards: []).makeItem`, `reveal.request`.
    ///             Checks `XCTAssertTrue(original.matches(KanbanList(id: 4, title: "Monday", cards:
    ///             [first])))`; `XCTAssertFalse(original.matches(KanbanList(id: 4, title: "Other
    ///             Board", cards: [collision])))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCreatedContentRevealTargetsExactRecordAndRetainsNewerRequests() throws
    {
        let reveal = CreatedContentReveal()                                             /* Reveal comparison fixture */
        let first  =                                                                    /* First comparison value    */
            KanbanList(id: 4, title: "Monday", cards: []).makeItem(
                id: 10, title: "New Card", createdAt: Date(timeIntervalSince1970: 100))
        let collision =                                                                 /* Collision List example    */
            KanbanList(id: 4, title: "Other Board", cards: []).makeItem(
                id: 10, title: "Different Card", createdAt: Date(timeIntervalSince1970: 200))

        reveal.request(listID: 4, card: first)

        let original = try XCTUnwrap(reveal.target)     /* Baseline before changes */

        XCTAssertTrue(original.matches(KanbanList(id: 4, title: "Monday", cards: [first])))
        XCTAssertFalse(original.matches(KanbanList(id: 4, title: "Other Board", cards: [collision])))
        XCTAssertFalse(original.matches(KanbanList(id: 5, title: "Another List", cards: [first])))
        XCTAssertFalse(original.matches(KanbanList(id: 4, title: "Monday", cards: [])))

        var note = collision    /* Note content record */

        note.presentation = .note

        reveal.request(listID: 4, card: note)

        let next = try XCTUnwrap(reveal.target)         /* Candidate next state */

        reveal.complete(original)
        XCTAssertEqual(reveal.target, next)
        XCTAssertTrue(next.matches(KanbanList(id: 4, title: "Other Board", cards: [note])))
        reveal.complete(next)
        XCTAssertNil(reveal.target)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailySlogansStayStableAndRotateThroughSixtyLocalDays
    /// @brief      Verify daily slogans stay stable and rotate through sixty local days
    /// @details    Exercises `TodaySloganCatalog.slogan`, `seen.insert`. Checks
    ///             `XCTAssertEqual(TodaySloganCatalog.slogans.count, 60)`;
    ///             `XCTAssertEqual(Set(TodaySloganCatalog.slogans).count, 60)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDailySlogansStayStableAndRotateThroughSixtyLocalDays() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        let anchor =                                                                            /* Layout anchor position */
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 15)))

        XCTAssertEqual(TodaySloganCatalog.slogans.count, 60)
        XCTAssertEqual(Set(TodaySloganCatalog.slogans).count, 60)

        var seen = Set<String>()        /* Identities already encountered */

        for day in 0 ..< 60
        {
            let morning =                                                                               /* Morning comparison fixture */
                try XCTUnwrap(calendar.date(byAdding: .day, value: day, to: anchor))
            let evening =                                                                               /* Evening comparison fixture */
                try XCTUnwrap(calendar.date(bySettingHour: 23, minute: 59, second: 59, of: morning))
            let slogan  =                                                                               /* Slogan comparison fixture  */
                TodaySloganCatalog.slogan(on: morning, calendar: calendar)

            XCTAssertEqual(slogan, TodaySloganCatalog.slogan(on: evening, calendar: calendar))
            seen.insert(slogan)
        }

        XCTAssertEqual(seen.count, 60)

        let repeatDay =                                                         /* Repeat day */
            try XCTUnwrap(calendar.date(byAdding: .day, value: 60, to: anchor))

        XCTAssertEqual(TodaySloganCatalog.slogan(on: repeatDay, calendar: calendar), TodaySloganCatalog.slogans[0])

        let previous =                                                          /* Previous value for comparison */
            try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: anchor))

        XCTAssertEqual(TodaySloganCatalog.slogan(on: previous, calendar: calendar), TodaySloganCatalog.slogans[59])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailySloganUsesLocalMidnightAcrossTimeZones
    /// @brief      Verify daily slogan uses local midnight across time zones
    /// @details    Exercises `ISO8601DateFormatter().date`, `TodaySloganCatalog.slogan`. Checks
    ///             `XCTAssertEqual(TodaySloganCatalog.slogan(on: instant, calendar: chicago),
    ///             TodaySloganCatalog.slogans[0])`; `XCTAssertEqual(TodaySloganCatalog.slogan(on:
    ///             instant, calendar: london), TodaySloganCatalog.slogans[1])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDailySloganUsesLocalMidnightAcrossTimeZones() throws
    {
        let instant =                                                                   /* Reference time value       */
            try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-10-16T04:30:00Z"))
        var chicago = Calendar(identifier: .gregorian)                                  /* Chicago comparison fixture */

        chicago.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        var london = chicago    /* London comparison fixture */

        london.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))

        XCTAssertEqual(TodaySloganCatalog.slogan(on: instant, calendar: chicago), TodaySloganCatalog.slogans[0])
        XCTAssertEqual(TodaySloganCatalog.slogan(on: instant, calendar: london), TodaySloganCatalog.slogans[1])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReferenceLabelSupportsLegacyAndExistingCustomCatalogs
    /// @brief      Verify reference label supports legacy and existing custom catalogs
    /// @details    Checks `XCTAssertEqual(legacy.includingReference.labels,
    ///             [LabelLibrary.referenceLabel])`;
    ///             `XCTAssertEqual(library.includingReference.labels, [custom])`
    ///
    /// @return     (Void) no return value
    ///
    func testReferenceLabelSupportsLegacyAndExistingCustomCatalogs()
    {
        let legacy = LabelLibrary(categories: [], labels: [])           /* Earlier-format input */

        XCTAssertEqual(legacy.includingReference.labels, [LabelLibrary.referenceLabel])

        let custom  =                                                                                   /* User-defined configuration */
            KanbanLabel(id: "my-reference", name: "Reference", categoryID: "custom", color: .blue)
        let library = LabelLibrary(categories: [], labels: [custom])                                    /* Retained library contents  */

        XCTAssertEqual(library.includingReference.labels, [custom])
        XCTAssertEqual(library.includingReference.referenceLabelID, custom.id)
        XCTAssertEqual(LabelLibrary.starter.includingReference, LabelLibrary.starter)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSessionGuidanceMigrationPreservesCustomizedWelcomeCards
    /// @brief      Verify legacy welcome conversion never removes user-edited content
    /// @details    Loads pristine, edited, completed, and bookmarked fixtures through the real
    ///             store. New starters and transient guides remain outside stored item counts
    ///
    /// @return     (Void) records migration and content-preservation assertions
    ///
    /// @throws     Propagates temporary defaults and persistence failures
    ///
    func testSessionGuidanceMigrationPreservesCustomizedWelcomeCards() throws
    {
        let suite    = "SessionGuidance." + UUID().uuidString           /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        for title in ["On the Table", "In the Queue", "Scheduled"]
        {
            let original =                                                                      /* Baseline before changes        */
                DefaultListTutorial.makeStarter(title: title, includesWelcomeCard: true)
            var edited   = original                                                             /* Snapshot after requested edits */

            edited.lists[0].cards[0].word += " personalized"

            var completed = original    /* Completion state */

            completed.lists[0].cards[0].isTitleChecked = true

            var bookmarked = original           /* Saved Card selection state */

            bookmarked.savedCardIDs.insert(0)
            for retained in [edited, completed, bookmarked]
            {
                XCTAssertEqual(DefaultListTutorial.removingUntouchedWelcomeCards(from: retained), retained)
            }

            try PersonalCollectionStore.saveChecked([original], to: defaults)

            let loaded =                                                                /* State read from persistence */
                try XCTUnwrap(PersonalCollectionStore.load(from: defaults).first)

            XCTAssertTrue(loaded.lists[0].cards.isEmpty)
            XCTAssertEqual(loaded.id, original.id)
            XCTAssertEqual(loaded.boardAppearance, original.boardAppearance)
            XCTAssertTrue(DefaultListTutorial.makeStarter(title: title).lists[0].cards.isEmpty)
        }

        XCTAssertNil(DefaultListTutorial.guidance(for: "A custom List"))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDefaultListsDoNotReplaceExistingOrLegacyInstallations
    /// @brief      Verify default lists do not replace existing or legacy installations
    /// @details    Exercises `TodayListPins.loadInitialCollections`. Checks
    ///             `XCTAssertTrue(TodayListPins.loadInitialCollections(from: defaults).isEmpty)`;
    ///             `XCTAssertEqual(defaults.data(forKey: savedKey), saved)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDefaultListsDoNotReplaceExistingOrLegacyInstallations() throws
    {
        for savedKey in [
                        "Plenact.PersonalCollections.v1", "Plenact.Board.v1", PlanningCalendarStore.key, TodayListPins.key
        ]
        {
            let suite    =                                              /* Isolated preference domain  */
                "Plenact.ExistingInstallTests." + UUID().uuidString
            let defaults =                                              /* Preference store under test */
                try XCTUnwrap(UserDefaults(suiteName: suite))

            defer
            {
                defaults.removePersistentDomain(forName: suite)
            }

            let saved = Data("preserve saved bytes".utf8)       /* Saved state under review */

            defaults.set(saved, forKey: savedKey)
            XCTAssertTrue(TodayListPins.loadInitialCollections(from: defaults).isEmpty)
            XCTAssertEqual(defaults.data(forKey: savedKey), saved)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWorkspaceLabelsCountOnlyActiveItemsAndKeepOwnerIdentity
    /// @brief      Verify workspace labels count only active items and keep owner identity
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `card.replacingLocation`. Checks `XCTAssertEqual(usage.matches.count, 2)`;
    ///             `XCTAssertEqual(Set(usage.matches.map(\.collectionID)), [week.id, library.id])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testWorkspaceLabelsCountOnlyActiveItemsAndKeepOwnerIdentity() throws
    {
        let catalog = LabelLibrary.starter                                                      /* Available library entries   */
        let label   = try XCTUnwrap(catalog.labels.first)                                       /* Resolved display label      */
        let date    =                                                                           /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-15"))
        var week    = DatedPlanningWeek.make(for: date)                                         /* Synthetic week fixture      */
        var card    =                                                                           /* Synthetic card fixture      */
            KanbanCard(id: 5, word: "Week card", listTitle: week.collection.lists[0].title)

        card.labelIDs = [label.id, label.id]
        week.collection.lists[0].cards = [card]
        week.collection.lists[0].archivedCards = [card.replacingLocation(id: 88, listTitle:
            "Archive"
        )]

        var library =                                                   /* Retained library contents */
            PersonalCollection(title: "Notes", kind: .list)
        var note    =                                                   /* Note content record       */
            card.replacingLocation(id: 5, listTitle: library.title)

        note.presentation = .note
        library.lists[0].cards = [note]

        var archived =                                          /* Archived records or state */
            PersonalCollection(title: "Old", kind: .board)

        archived.isArchived = true
        archived.lists[0].cards = [card]

        var hidden =                                                    /* Content visibility state */
            KanbanList(id: 100, title: "Archived list", cards: [card])

        hidden.isArchived = true

        library.lists.append(hidden)

        let document =                                                                          /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        let owners   =                                                                          /* Qualified record owners   */
            WorkspaceBrowseIndex.owners(document: document, library: [library, archived])
        let usage    =                                                                          /* Usage comparison fixture  */
            try XCTUnwrap(WorkspaceBrowseIndex.labels(in: owners, catalog: catalog).first
            {
                $0.id == label.id
            })

        XCTAssertEqual(usage.matches.count, 2)
        XCTAssertEqual(Set(usage.matches.map(\.collectionID)), [week.id, library.id])
        XCTAssertEqual(Set(usage.matches.map(\.id)).count, 2,
            "Identical numeric IDs in different owners stay distinct"
        )
        XCTAssertEqual(usage.matches.filter
            {
                $0.card.presentation == .note
            } .count, 1)
        XCTAssertFalse(WorkspaceBrowseIndex.lists(in: owners).contains
            {
                $0.list.isArchived
            })
        XCTAssertFalse(LibraryBrowseFilter.labels.includes(library))
        XCTAssertEqual(LibraryBrowseFilter.labels.searchPrompt, "Find in your Labels")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayShortcutPinsKeepOrderOwnerAndSixItemLimit
    /// @brief      Verify today shortcut pins keep order owner and six item limit
    /// @details    Exercises `(1...8).map`, `TodayListPins.decode`, `TodayListPins.encode`. Checks
    ///             `XCTAssertEqual(decoded.count, 6)`; `XCTAssertEqual(Array(decoded.prefix(2)),
    ///             [first, second])`
    ///
    /// @return     (Void) no return value
    ///
    func testTodayShortcutPinsKeepOrderOwnerAndSixItemLimit()
    {
        let first  = WorkspaceListReference(ownerID: UUID(), listID: 0)         /* First comparison value  */
        let second =                                                            /* Second comparison value */
            WorkspaceListReference(ownerID: UUID(), listID: 0)
        let extras = (1 ... 8).map                                              /* Mapped extras values    */
        {
            WorkspaceListReference(ownerID: first.ownerID, listID: $0)
        }

        let pins    = [first, second, first] + extras                           /* Ordered pinned shortcuts */
        let decoded = TodayListPins.decode(TodayListPins.encode(pins))          /* Decoded input value      */

        XCTAssertEqual(decoded.count, 6)
        XCTAssertEqual(Array(decoded.prefix(2)), [first, second])
        XCTAssertEqual(Set(decoded).count, 6)
        XCTAssertTrue(TodayListPins.decode(Data("invalid".utf8)).isEmpty)
        XCTAssertEqual(TodayListPins.decode(TodayListPins.encode(Array(decoded.reversed()))), Array(decoded.reversed()))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWelcomeCueLaunchAndFourHourReturnPolicy
    /// @brief      Verify welcome cue launch and four hour return policy
    /// @details    Exercises `cue.becameActive`, `cue.cancel`, `start.addingTimeInterval`. Checks
    ///             `XCTAssertTrue(cue.pending)`; `XCTAssertEqual(cue.requestID, 1)`
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    func testWelcomeCueLaunchAndFourHourReturnPolicy()
    {
        let name     =                                          /* Display or lookup name      */
            "PlenactTests.WelcomePolicy." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let start = Date(timeIntervalSince1970: 1_700_000_000)          /* Range start            */
        let cue   = TodayWelcomeCue(defaults: defaults)                 /* Cue comparison fixture */

        cue.becameActive(at: start)
        XCTAssertTrue(cue.pending);
        XCTAssertEqual(cue.requestID, 1)
        cue.cancel()
        cue.becameActive(at: start.addingTimeInterval(1))
        XCTAssertFalse(cue.pending);
        XCTAssertEqual(cue.requestID, 1)
        cue.leftForeground(at: start)
        cue.leftForeground(at: start.addingTimeInterval(10))    // inactive → background records one departure
        XCTAssertEqual(defaults.double(forKey: TodayWelcomeCue.lastDepartureKey), start.timeIntervalSince1970)
        cue.becameActive(at: start.addingTimeInterval(TodayWelcomeCue.returnInterval - 1))
        XCTAssertFalse(cue.pending)
        cue.leftForeground(at: start)
        cue.becameActive(at: start.addingTimeInterval(TodayWelcomeCue.returnInterval))
        XCTAssertTrue(cue.pending);
        XCTAssertEqual(cue.requestID, 2)

        let freshProcess = TodayWelcomeCue(defaults: defaults)          /* Fresh process */

        freshProcess.becameActive(at: start.addingTimeInterval(2))
        XCTAssertTrue(freshProcess.pending)                             // Every launch is intentionally testable
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWelcomeCuePulsesInOrderAndSettlesWithoutRepeating
    /// @brief      Verify welcome cue pulses in order and settles without repeating
    /// @details    Exercises `cue.becameActive`, `cue.play`, `highlights.append`. Checks
    ///             `XCTAssertEqual(highlights, [.profile, .profile, .plan, .plan])`;
    ///             `XCTAssertNil(cue.target)`
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    func testWelcomeCuePulsesInOrderAndSettlesWithoutRepeating() async
    {
        let cue =                                                                               /* Cue comparison fixture */
            TodayWelcomeCue(defaults: UserDefaults(suiteName: "PlenactTests.WelcomeSequence")!)

        cue.becameActive()

        var highlights: [TodayWelcomeCue.Target] = []           /* Saved weekly highlights */

        await cue.play(reduceMotion: false)
        {
            _ in
            if cue.illuminated, let target = cue.target
            {
                highlights.append(target)
            }
        }

        XCTAssertEqual(highlights, [.profile, .profile, .plan, .plan])
        XCTAssertNil(cue.target);
        XCTAssertFalse(cue.illuminated);
        XCTAssertFalse(cue.pending)
        await cue.play(reduceMotion: false)
        {
            _ in
            XCTFail("A completed greeting must not repeat")
        }

        cue.becameActive()
        XCTAssertFalse(cue.pending)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWelcomeCueReduceMotionAndInteractionCancellation
    /// @brief      Verify welcome cue reduce motion and interaction cancellation
    /// @details    Exercises `cue.becameActive`, `cue.play`, `highlights.append`. Checks
    ///             `XCTAssertEqual(highlights, [.profile, .plan])`; `XCTAssertEqual(highlights,
    ///             [.profile])`
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    func testWelcomeCueReduceMotionAndInteractionCancellation() async
    {
        let cue =                                                                                       /* Cue comparison fixture */
            TodayWelcomeCue(defaults: UserDefaults(suiteName: "PlenactTests.WelcomeCancellation")!)

        cue.becameActive()

        var highlights: [TodayWelcomeCue.Target] = []           /* Saved weekly highlights */

        await cue.play(reduceMotion: true)
        {
            _ in
            if cue.illuminated, let target = cue.target
            {
                highlights.append(target)
            }
        }

        XCTAssertEqual(highlights, [.profile, .plan])           // One static highlight each, no repeated pulses
        cue.leftForeground(at: .distantPast);
        cue.becameActive()

        highlights = []

        await cue.play(reduceMotion: false)
        {
            _ in
            if cue.illuminated, let target = cue.target
            {
                highlights.append(target);
                cue.cancel()
            }
        }

        XCTAssertEqual(highlights, [.profile])
        XCTAssertNil(cue.target);
        XCTAssertFalse(cue.illuminated)
        cue.leftForeground(at: .distantPast);
        cue.becameActive()
        await cue.play(reduceMotion: false)
        {
            _ in
            throw CancellationError()
        }

        XCTAssertNil(cue.target);
        XCTAssertFalse(cue.illuminated)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLaunchPacingRevealsEvenlyAndWaitsForReadiness
    /// @brief      Verify launch pacing reveals evenly and waits for readiness
    /// @details    Exercises `ready.paced`, `loading.paced(elapsed: 2).status`, `loading.paced`.
    ///             Checks `XCTAssertEqual(visual.stage, stage)`; `XCTAssertFalse(visual.finished)`
    ///
    /// @return     (Void) no return value
    ///
    func testLaunchPacingRevealsEvenlyAndWaitsForReadiness()
    {
        let ready =                                                     /* Ready comparison fixture */
            PlenactLaunchProgress(stage: .welcome, finished: true)

        for (time, stage) in [(0.0, PlenactLaunchStage.restore), (0.23, .plans), (0.45, .ready), (0.67, .welcome)]
        {
            let visual = ready.paced(elapsed: time)     /* Visual comparison fixture */

            XCTAssertEqual(visual.stage, stage)
            XCTAssertFalse(visual.finished)
        }

        XCTAssertTrue(ready.paced(elapsed: 0.9).finished)

        let loading = PlenactLaunchProgress(stage: .plans)      /* Loading comparison fixture */

        XCTAssertEqual(loading.paced(elapsed: 2).status(for: .welcome), .running)
        XCTAssertFalse(loading.paced(elapsed: 2).finished)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDaySelectorResolvesDatesAcrossWeeksWithoutChangingContent
    /// @brief      Verify day selector resolves dates across weeks without changing content
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `PlanningDate.key`.
    ///             Checks `XCTAssertEqual(selection.listID, dayID)`;
    ///             `XCTAssertEqual(selection.week, week)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDaySelectorResolvesDatesAcrossWeeksWithoutChangingContent() throws
    {
        for firstWeekday in [1, 2]
        {
            var calendar = Calendar(identifier: .gregorian)     /* Date calculation calendar */

            calendar.firstWeekday = firstWeekday

            let date  =                                                                         /* Date used by this operation */
                try XCTUnwrap(PlanningDate.date("2026-10-13"))
            var week  =                                                                         /* Synthetic week fixture      */
                DatedPlanningWeek.make(for: date, calendar: calendar)
            let dayID =                                                                         /* Day ID                      */
                try XCTUnwrap(week.dayListIDs[PlanningDate.key(date, calendar: calendar)])
            let index = try XCTUnwrap(week.collection.lists.firstIndex                          /* Element position            */
                {
                    $0.id == dayID
                })

            week.collection.lists[index].cards = [
                KanbanCard(id: 333, word: "Selected day's content", listTitle: week.collection.lists[index].title)
            ]

            let document = PlanningCalendarDocument(                                            /* Working calendar document */
                currentWeekKey: week.startKey, firstWeekday: firstWeekday, weeks: [week])
            let original  = document                                                            /* Baseline before changes   */
            let selection =                                                                     /* Current selection state   */
                try XCTUnwrap(PlanningDaySelection.resolve(date, document: document))

            XCTAssertEqual(selection.listID, dayID)
            XCTAssertEqual(selection.week, week)
            for offset in -9 ... 9
            {
                let target   =                                                                  /* Target under consideration */
                    try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: date))
                let selected =                                                                  /* Current selection          */
                    try XCTUnwrap(PlanningDaySelection.resolve(target, document: document))

                XCTAssertEqual(selected.week.startKey, PlanningDate.weekKey(target, calendar: calendar))
                XCTAssertEqual(selected.week.dayListIDs[PlanningDate.key(target, calendar: calendar)], selected.listID)
                XCTAssertTrue(selected.week.collection.lists.contains
                    {
                        $0.id == selected.listID && !$0.isArchived
                    })
            }

            XCTAssertEqual(document, original)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardDisplayProfilesResolveCardThenListThenBoard
    /// @brief      Verify card display profiles resolve card then list then board
    /// @details    Exercises `board.resolvedCardDetail`. Checks
    ///             `XCTAssertEqual(board.resolvedCardDetail(card: nil, list: nil), .detailed)`;
    ///             `XCTAssertEqual(board.resolvedCardDetail(card: nil, list: nil, fallback:
    ///             .compact), .compact)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCardDisplayProfilesResolveCardThenListThenBoard() throws
    {
        var board = BoardAppearance()           /* Board state under review */

        XCTAssertEqual(board.resolvedCardDetail(card: nil, list: nil), .detailed)
        XCTAssertEqual(board.resolvedCardDetail(card: nil, list: nil, fallback: .compact), .compact)

        board.cardDetail = .compact

        var list = ItemAppearance()     /* Synthetic list fixture */
        var card = ItemAppearance()     /* Synthetic card fixture */

        XCTAssertEqual(board.resolvedCardDetail(card: card, list: list), .compact)

        list.cardDetail = .detailed

        XCTAssertEqual(board.resolvedCardDetail(card: card, list: list), .detailed)

        card.cardDetail = .compact

        XCTAssertEqual(board.resolvedCardDetail(card: card, list: list), .compact)

        card.cardDetail = nil

        XCTAssertEqual(board.resolvedCardDetail(card: card, list: list), .detailed)

        list.cardDetail = nil

        XCTAssertEqual(board.resolvedCardDetail(card: card, list: list), .compact)

        board.cardDetail = nil

        XCTAssertEqual(board.resolvedCardDetail(card: card, list: list), .detailed)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardDisplayProfilesRoundTripWithoutChangingContent
    /// @brief      Verify card display profiles round trip without changing content
    /// @details    Exercises `BoardAppearance.inheritingLists`. Checks `XCTAssertEqual(decoded,
    ///             collection)`; `XCTAssertEqual(decoded.lists[0].cards[0].descriptionOverride,
    ///             "Keep my writing")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCardDisplayProfilesRoundTripWithoutChangingContent() throws
    {
        var collection =                                                                        /* Synthetic collection fixture */
            PersonalCollection(title: "Profiles", kind: .board)
        var card       =                                                                        /* Synthetic card fixture       */
            KanbanCard(id: 65, word: "Keep my title", listTitle: collection.lists[0].title)

        card.descriptionOverride = "Keep my writing"
        card.appearance = ItemAppearance()
        card.appearance?.cardDetail = .detailed
        collection.lists[0].appearance = ItemAppearance()
        collection.lists[0].appearance?.cardDetail = .compact
        collection.lists[0].cards = [card]
        collection.boardAppearance = BoardAppearance()
        collection.boardAppearance?.cardDetail = .detailed

        let decoded =           /* Decoded input value */
            try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(collection))

        XCTAssertEqual(decoded, collection)
        XCTAssertEqual(decoded.lists[0].cards[0].descriptionOverride, "Keep my writing")
        XCTAssertFalse(try XCTUnwrap(decoded.lists[0].cards[0].appearance).isEmpty)

        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.cardDetail)
        XCTAssertTrue(legacy.isEmpty)

        var profileOnly = ItemAppearance()      /* Profile only */

        profileOnly.cardDetail = .compact

        XCTAssertFalse(profileOnly.isEmpty)

        let retained =                                          /* State retained for recovery */
            BoardAppearance.inheritingLists(decoded.lists)

        XCTAssertEqual(
            retained[0].appearance?.cardDetail, .compact,
                "Applying Board colors must keep List display profiles"
            )
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekTodayHighlightUsesExactDateAcrossWeeksAndTimeZones
    /// @brief      Verify week today highlight uses exact date across weeks and time zones
    /// @details    Exercises `PlanningDate.date`, `WeekDayHighlight.isToday`. Checks
    ///             `XCTAssertTrue(WeekDayHighlight.isToday(today, now: today, calendar:
    ///             calendar))`; `XCTAssertFalse(WeekDayHighlight.isToday(nil, now: today, calendar:
    ///             calendar))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testWeekTodayHighlightUsesExactDateAcrossWeeksAndTimeZones() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!

        let today =                                                             /* Current local day */
            try XCTUnwrap(PlanningDate.date("2026-10-17", calendar: calendar))

        XCTAssertTrue(WeekDayHighlight.isToday(today, now: today, calendar: calendar))
        XCTAssertFalse(WeekDayHighlight.isToday(nil, now: today, calendar: calendar))
        for key in ["2026-10-10", "2026-10-16", "2026-10-18", "2026-10-24"]
        {
            XCTAssertFalse(
                WeekDayHighlight.isToday(PlanningDate.date(key, calendar: calendar), now: today, calendar: calendar))
        }

        let beforeMidnight = try XCTUnwrap(                                                     /* Before midnight */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 17, hour: 23, minute: 59)))
        let afterMidnight =                                                                     /* After midnight  */
            try XCTUnwrap(calendar.date(byAdding: .minute, value: 2, to: beforeMidnight))

        XCTAssertTrue(WeekDayHighlight.isToday(today, now: beforeMidnight, calendar: calendar))
        XCTAssertFalse(WeekDayHighlight.isToday(today, now: afterMidnight, calendar: calendar))
        XCTAssertTrue(
            WeekDayHighlight.isToday(
                PlanningDate.date("2026-10-18", calendar: calendar), now: afterMidnight, calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLegacyMondayFirstBoardUsesFollowingSundayWithoutRelabellingOldWork
    /// @brief      Verify legacy monday first board uses following sunday without relabelling old
    ///             work
    /// @details    Exercises `PlanningDate.date`, `titles.enumerated().map`, `titles.enumerated`.
    ///             Checks `XCTAssertTrue(try document.repairLegacyMondayFirstLayout(now:
    ///             saturday))`; `XCTAssertEqual(document.firstWeekday, 2)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLegacyMondayFirstBoardUsesFollowingSundayWithoutRelabellingOldWork() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!;
        calendar.firstWeekday = 1

        let saturday   =                                                                        /* Saturday comparison fixture */
            try XCTUnwrap(PlanningDate.date("2026-10-17", calendar: calendar))
        let oldSunday  =                                                                        /* Old sunday                  */
            try XCTUnwrap(PlanningDate.date("2026-10-11", calendar: calendar))
        let nextSunday =                                                                        /* Next sunday                 */
            try XCTUnwrap(PlanningDate.date("2026-10-18", calendar: calendar))
        let titles     =                                                                        /* Ordered display titles      */
            ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let lists      = titles.enumerated().map                                                /* Ordered List records        */
        {
            KanbanList(id: $0.offset, title: $0.element, cards: [])
        }

        var legacy =                                                                    /* Earlier-format input */
            DatedPlanningWeek.make(for: saturday, lists: lists, calendar: calendar)

        legacy.collection.lists[6].cards = [
            KanbanCard(id: 42, word: "October 11 work", listTitle: "Sunday", checklists: [])
        ]

        var document =          /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: legacy.startKey, firstWeekday: 1, weeks: [legacy])

        XCTAssertTrue(try document.repairLegacyMondayFirstLayout(now: saturday))
        XCTAssertEqual(document.firstWeekday, 2)
        XCTAssertEqual(document.currentWeekKey, "2026-10-12")

        let current = try XCTUnwrap(document.week(for: saturday))       /* Current operation snapshot */

        XCTAssertEqual(current.collection.lists.map(\.title), titles)
        XCTAssertEqual(current.dayListIDs.first
            {
                $0.value == current.collection.lists[5].id
            }?.key, "2026-10-17")
        XCTAssertEqual(current.dayListIDs.first
            {
                $0.value == current.collection.lists[6].id
            }?.key, "2026-10-18")
        XCTAssertTrue(try XCTUnwrap(current.list(on: nextSunday)).cards.isEmpty)
        XCTAssertEqual(document.week(for: oldSunday)?.list(on: oldSunday)?.cards.first?.word,
            "October 11 work"
        )
        XCTAssertFalse(try document.repairLegacyMondayFirstLayout(now: saturday))

        var sundayFirst = PlanningCalendarDocument(                             /* Sunday first               */
            currentWeekKey: legacy.startKey, firstWeekday: 1,
            weeks: [DatedPlanningWeek.make(for: saturday, calendar: calendar)])
        let before = sundayFirst                                                /* State before the operation */

        XCTAssertFalse(try sundayFirst.repairLegacyMondayFirstLayout(now: saturday))
        XCTAssertEqual(sundayFirst, before)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMondayStartOnSundayKeepsConsecutiveDatesAndFollowingSundaySeparate
    /// @brief      Verify monday start on sunday keeps consecutive dates and following sunday
    ///             separate
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `original.list`. Checks
    ///             `XCTAssertEqual(document.currentWeekKey, "2026-10-05")`;
    ///             `XCTAssertEqual(current.startKey, "2026-10-05")`.
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testMondayStartOnSundayKeepsConsecutiveDatesAndFollowingSundaySeparate() throws
    {
        let today    = try XCTUnwrap(PlanningDate.date("2026-10-11"))           /* Current local day         */
        var calendar = Calendar.current                                         /* Date calculation calendar */

        calendar.firstWeekday = 1

        var original =                                                          /* Baseline before changes */
            DatedPlanningWeek.make(for: today, calendar: calendar)
        let sundayID = try XCTUnwrap(original.list(on: today)?.id)              /* Sunday ID               */
        let index    = try XCTUnwrap(original.collection.lists.firstIndex       /* Element position        */
            {
                $0.id == sundayID
            })

        original.collection.lists[index].cards = [KanbanCard(id: 42, word: "October 11 plans", listTitle:
            "Sunday"
        )]

        var document =          /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: original.startKey, firstWeekday: 1, weeks: [original])

        try document.changeFirstWeekday(to: 2, now: today)

        let current = try XCTUnwrap(document.week(for: today))          /* Current operation snapshot */

        XCTAssertEqual(document.currentWeekKey, "2026-10-05")
        XCTAssertEqual(current.startKey, "2026-10-05")

        let dates = try current.collection.lists.map    /* Dates used by this operation */
        {
            list in
            try XCTUnwrap(current.dayListIDs.first
                {
                    $0.value == list.id
                }?.key)
        }

        XCTAssertEqual(
            dates, ["2026-10-05", "2026-10-06", "2026-10-07", "2026-10-08", "2026-10-09",
                "2026-10-10",
                "2026-10-11"])
        XCTAssertEqual(current.collection.lists.last?.cards.first?.word, "October 11 plans")

        let followingSunday = try XCTUnwrap(PlanningDate.date("2026-10-18"))    /* Following sunday             */
        let following       =                                                   /* Following comparison fixture */
            try XCTUnwrap(document.week(for: followingSunday))

        XCTAssertEqual(following.startKey, "2026-10-12")
        XCTAssertTrue(try XCTUnwrap(following.list(on: followingSunday)).cards.isEmpty)
        XCTAssertEqual(following.dayListIDs.count, 7)
        XCTAssertFalse(following.dayListIDs.keys.contains("2026-10-11"))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDueBadgeOmitsOnlyTheOwningListsAssignedDay
    /// @brief      Verify due badge omits only the owning lists assigned day
    /// @details    Exercises `card.dueDateBadge`. Checks `XCTAssertNil(card.dueDateBadge(on:
    ///             sameDay))`; `XCTAssertEqual(card.dueDateBadge(on: nextWeek)?.label,
    ///             card.dueDateLabel)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDueBadgeOmitsOnlyTheOwningListsAssignedDay() throws
    {
        let calendar = Calendar.current                                         /* Date calculation calendar */
        let due      = try XCTUnwrap(                                           /* Due date or time          */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 11, hour: 17, minute: 46)))
        let sameDay  = calendar.startOfDay(for: due)                            /* Same day                  */
        let nextWeek =                                                          /* Next week                 */
            try XCTUnwrap(calendar.date(byAdding: .day, value: 7, to: sameDay))
        var card     = KanbanCard(                                              /* Synthetic card fixture    */
            id: 0, word: "Task", listTitle: "Renamed list", dueDate: due,
            showsDueDateInList: true, dueDateKind: .date)

        XCTAssertNil(card.dueDateBadge(on: sameDay))
        XCTAssertEqual(card.dueDateBadge(on: nextWeek)?.label, card.dueDateLabel)
        XCTAssertEqual(
            card.dueDateBadge(on: nil)?.systemImage, "calendar",
                "Undated Library lists retain the full date"
            )

        card.dueDateKind = .dateAndTime

        XCTAssertEqual(card.dueDateBadge(on: sameDay)?.label, "5:46 PM")
        XCTAssertEqual(card.dueDateBadge(on: sameDay)?.systemImage, "clock")
        XCTAssertEqual(card.dueDateBadge(on: nextWeek)?.label, card.dueDateLabel)
        XCTAssertEqual(card.dueDateBadge(on: nextWeek)?.systemImage, "calendar")
        XCTAssertEqual(card.dueDateKind, .dateAndTime,
            "Compact rendering must retain the saved type"
        )
        XCTAssertEqual(card.dueDate, due)

        card.dueDateKind = .time

        XCTAssertEqual(card.dueDateBadge(on: nil)?.label, "5:46 PM")
        XCTAssertEqual(card.dueDateBadge(on: nextWeek)?.systemImage, "clock")

        card.showsDueDateInList = false

        XCTAssertNil(card.dueDateBadge(on: sameDay))

        card.showsDueDateInList = true
        card.dueDate = nil

        XCTAssertNil(card.dueDateBadge(on: nil))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testOverflowReadingPreferenceSwitchesMountedReaderWithoutChangingText
    /// @brief      Verify overflow reading preference switches mounted reader without changing text
    /// @details    Exercises `PlanPreferencesStore.save`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertTrue(scrolls(host.view).isEmpty)`; `XCTAssertEqual(overflow.last,
    ///             false)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testOverflowReadingPreferenceSwitchesMountedReaderWithoutChangingText() async throws
    {
        let suite    = "OverflowReaderRender." + UUID().uuidString      /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var preferences =                                               /* Planning and display choices */
            LocalProfilePreferences(scrollsOverflowingTitles: false)

        PlanPreferencesStore.save(preferences, to: defaults)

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
        /// @fcn        PlenactBoardDocumentTests.testOverflowReadingPreferenceSwitchesMountedReaderWithoutChangingText.scrolls(_:)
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


        let title            =                                                                          /* User-facing title       */
            "A long title that can be read with a horizontal slide when this preference is enabled"
        var overflow: [Bool] = []                                                                       /* Overflow lookup entries */
        let host             = UIHostingController(                                                     /* Synthetic SwiftUI host  */
            rootView: SlideableHeaderText(
                text: title,
                onOverflowChange:
                {
                    overflow.append($0)
                }
            ).font(.headline).frame(width: 180).defaultAppStorage(defaults))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(scrolls(host.view).isEmpty)
        XCTAssertEqual(overflow.last, false)

        preferences.scrollsOverflowingTitles = true

        PlanPreferencesStore.save(preferences, to: defaults)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertTrue(scrolls(host.view).contains
            {
                $0.isScrollEnabled && $0.contentSize.width > $0.bounds.width
            })
        XCTAssertEqual(overflow.last, true)

        preferences.scrollsOverflowingTitles = false

        PlanPreferencesStore.save(preferences, to: defaults)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(scrolls(host.view).isEmpty)
        XCTAssertEqual(overflow.last, false)
        XCTAssertEqual(PlanPreferencesStore.load(from: defaults), preferences)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryLongNamesStayCompactAndExpandForAccessibility
    /// @brief      Verify library long names stay compact and expand for accessibility
    /// @details    Exercises `row.environment`, `standard.sizeThatFits`, `accessible.sizeThatFits`.
    ///             Checks `XCTAssertLessThan(standardSize.height, 100)`;
    ///             `XCTAssertGreaterThan(accessibleSize.height, standardSize.height)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLibraryLongNamesStayCompactAndExpandForAccessibility() async throws
    {
        let title          =                                                                    /* User-facing title             */
            Array(repeating: "On the Table", count: 8).joined(separator: ", ")
        let row            =                                                                    /* Rendered or stored item row   */
            LibraryCollectionRow(title: title, subtitle: "List", icon: "list.bullet", color: .red, count: 7)
        let standard       =                                                                    /* Standard comparison fixture   */
            UIHostingController(rootView: row.environment(\.dynamicTypeSize, .large))
        let accessible     =                                                                    /* Accessible comparison fixture */
            UIHostingController(rootView: row.environment(\.dynamicTypeSize, .accessibility3))
        let standardSize   =                                                                    /* Standard size                 */
            standard.sizeThatFits(in: CGSize(width: 300, height: 1000))
        let accessibleSize =                                                                    /* Accessible size               */
            accessible.sizeThatFits(in: CGSize(width: 300, height: 3000))

        XCTAssertLessThan(standardSize.height, 100, "Two-line names must not dominate the directory")
        XCTAssertGreaterThan(accessibleSize.height, standardSize.height,
            "Accessibility names retain expanded reading"
        )
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEditorBannerDoesNotInsertNativeNavigationBar
    /// @brief      Verify editor banner does not insert native navigation bar
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks
    ///             `XCTAssertTrue(navigation.isNavigationBarHidden, "The custom editor controls
    ///             must not gain an empty native bar")`; `XCTAssertTrue(emitted.isEmpty, "Banner
    ///             layout must not change the record")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testEditorBannerDoesNotInsertNativeNavigationBar() async throws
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


        ///
        /// @fcn        PlenactBoardDocumentTests.testEditorBannerDoesNotInsertNativeNavigationBar.navigationController(in:)
        /// @brief      Prepare navigation controller for the enclosing regression test
        /// @details    Supplies the local fixture for editor Banner Does Not Insert Native
        ///             Navigation Bar. Uses `controller.children.compactMap`
        ///
        /// @param[in]  controller  Native controller supplied to the lifecycle callback
        ///
        /// @return     (UINavigationController?) matching or resolved value, or nil when
        ///             unavailable
        ///
        func navigationController(in controller: UIViewController) -> UINavigationController?
        {
            if let navigation = controller as? UINavigationController
            {
                return navigation
            }

            return controller.children.compactMap
            {
                navigationController(in: $0)
            } .first
        }


        for isNote in [false, true]
        {
            for background in [nil, ItemAccent.orange]
            {
                let card = KanbanCard(                                          /* Synthetic card fixture */
                    id: 94, word: "Synthetic banner", listTitle: "Friday",
                    presentation: isNote ? .note : .card,
                    appearance: background.map
                    {
                        ItemAppearance(background: $0)
                    }
                )
                var emitted: [KanbanCard] = []                          /* Emitted lookup entries */
                let controller            = UIHostingController(        /* Native view controller */
                    rootView: NavigationStack
                    {
                        CardDetailView(card: card, onTitleToggle:
                            {
                                emitted.append($0)
                            })
                    })

                window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
                window.rootViewController = controller

                window.makeKeyAndVisible()
                controller.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(200))

                let navigation =                                        /* Navigation comparison fixture */
                    try XCTUnwrap(navigationController(in: controller))

                XCTAssertTrue(
                    navigation.isNavigationBarHidden,
                        "The custom editor controls must not gain an empty native bar"
                    )
                XCTAssertTrue(emitted.isEmpty, "Banner layout must not change the record")

                let image =                                                     /* Image used by this operation */
                    UIGraphicsImageRenderer(size: window.bounds.size).image
                {
                    _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }

                let snapshot = XCTAttachment(image: image)      /* Working state snapshot */

                snapshot.name =
                    """
                    Editor-banner-\(isNote ? "Note" : "Card")-\(
                        background?.rawValue ?? "none"
                    )
                    """
                snapshot.lifetime = .keepAlways

                add(snapshot)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBannerBackgroundFillsProposedWidthWithoutLegacyAccentDecoration
    /// @brief      Verify banner background fills proposed width without legacy accent decoration
    /// @details    Exercises `controller.sizeThatFits`, `mark.sizeThatFits`. Checks
    ///             `XCTAssertEqual(size.width, 320)`; `XCTAssertLessThan(size.height, 100)`
    ///
    /// @return     (Void) no return value
    ///
    @MainActor
    func testBannerBackgroundFillsProposedWidthWithoutLegacyAccentDecoration()
    {
        let background = ItemAppearance(background: .green)     /* Resolved background appearance */

        for scheme in [ColorScheme.light, .dark]
        {
            let controller = UIHostingController(       /* Native view controller */
                rootView:
                HStack
                {
                    Text("Plan")
                }
                .itemBannerBackground(background)
                .environment(\.colorScheme, scheme)
            )
            let size =                                                          /* Content or layout size */
                controller.sizeThatFits(in: CGSize(width: 320, height: 200))

            XCTAssertEqual(size.width, 320, accuracy: 1)
            XCTAssertLessThan(size.height, 100)
        }

        let mark =                                                      /* Mark comparison fixture */
            UIHostingController(rootView: ItemAppearanceMark(appearance: ItemAppearance(accent: .green)))
        let size =                                                      /* Content or layout size  */
            mark.sizeThatFits(in: CGSize(width: 320, height: 200))

        XCTAssertEqual(size.width, 0, accuracy: 1)
        XCTAssertEqual(size.height, 0, accuracy: 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testItemBannerStylesPreserveLegacyColorsAndRemainOptional
    /// @brief      Verify item banner styles preserve legacy colors and remain optional
    /// @details    Checks that `appearance.activeBannerStyle` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testItemBannerStylesPreserveLegacyColorsAndRemainOptional() throws
    {
        let legacy = try JSONDecoder().decode(ItemAppearance.self, from: Data(#"{"background":"green"}"#.utf8))
        XCTAssertEqual(legacy.activeBannerStyle, .accentRail)
        XCTAssertNil(ItemAppearance().activeBannerStyle)
        for style in ItemBannerStyle.allCases
        {
            var appearance = legacy
            appearance.bannerStyle = style
            appearance.cardBackground = .orange
            let card = KanbanCard(id: 34, word: "Morning walk", listTitle: "Today", appearance: appearance)
            let reopened = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
            XCTAssertEqual(reopened.appearance?.activeBannerStyle, style)
            XCTAssertEqual(reopened.appearance?.background, .green)
            XCTAssertEqual(reopened.appearance?.cardBackground, .orange)
            appearance.background = nil
            XCTAssertNil(appearance.activeBannerStyle)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBannerBackgroundIsIndependentAndBackwardCompatible
    /// @brief      Verify banner background is independent and backward compatible
    /// @details    Exercises `JSONSerialization.jsonObject`, `card.replacingLocation`. Checks
    ///             `XCTAssertEqual(legacy, ItemAppearance(accent: .teal, icon: .heart))`;
    ///             `XCTAssertNil(legacy.background)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testBannerBackgroundIsIndependentAndBackwardCompatible() throws
    {
        let legacy = try JSONDecoder().decode(                                          /* Earlier-format input */
            ItemAppearance.self, from: Data(#"{"accent":"teal","icon":"heart"}"#.utf8))

        XCTAssertEqual(legacy, ItemAppearance(accent: .teal, icon: .heart))
        XCTAssertNil(legacy.background)

        let json =      /* JSON representation */
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])

        XCTAssertNil(json["background"])
        for color in ItemAccent.allCases
        {
            let backgroundOnly = ItemAppearance(background: color)      /* Background only */

            XCTAssertFalse(backgroundOnly.isEmpty)

            let card =                                                                                  /* Synthetic card fixture */
                KanbanCard(id: 41, word: "A plan", listTitle: "Ideas", appearance: backgroundOnly)

            XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)), card)
            XCTAssertEqual(card.replacingLocation(id: 42, listTitle: "Next").appearance, backgroundOnly)
        }

        XCTAssertThrowsError(
            try JSONDecoder().decode(ItemAppearance.self, from: Data(#"{"background":"invalid"}"#.utf8)))

        var combined =                                                          /* Combined comparison fixture */
            ItemAppearance(accent: .blue, icon: .notes, background: .rose)

        combined.background = nil

        XCTAssertEqual(combined, ItemAppearance(accent: .blue, icon: .notes))

        combined = ItemAppearance()

        XCTAssertTrue(combined.isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardCardBackgroundIsOptionalAndIndependentOfItemAppearance
    /// @brief      Verify board card background is optional and independent of item appearance
    /// @details    Exercises `BoardAppearance.decodeWeek`, `theme.resolved`. Checks
    ///             `XCTAssertNil(legacy.cardBackground)`; `XCTAssertEqual(try
    ///             BoardAppearance.decodeWeek(JSONEncoder().encode(theme)), theme)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testBoardCardBackgroundIsOptionalAndIndependentOfItemAppearance() throws
    {
        let legacy = try JSONDecoder().decode(          /* Earlier-format input */
            BoardAppearance.self, from: Data(
                #"{"bannerBackground":"blue","listBackground":"green"}"#
            .utf8))

        XCTAssertNil(legacy.cardBackground)
        for tint in KanbanListTint.allCases
        {
            let theme = BoardAppearance(cardBackground: tint)           /* Theme comparison fixture */

            XCTAssertEqual(try BoardAppearance.decodeWeek(JSONEncoder().encode(theme)), theme)

            let itemAppearance =                                /* Item appearance */
                ItemAppearance(icon: .home, background: .rose)

            XCTAssertEqual(theme.resolved(itemAppearance), itemAppearance)
        }

        XCTAssertThrowsError(try BoardAppearance.decodeWeek(Data(#"{"cardBackground":"invalid"}"#.utf8)))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBoardAppearanceInheritanceAndApplyingAllPreserveContent
    /// @brief      Verify board appearance inheritance and applying all preserve content
    /// @details    Exercises `theme.resolved`, `card.replacingLocation`,
    ///             `BoardAppearance.inheritingLists`. Checks
    ///             `XCTAssertEqual(theme.resolved(nil).background, .blue)`;
    ///             `XCTAssertEqual(theme.resolved(nil).listBackground, .green)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testBoardAppearanceInheritanceAndApplyingAllPreserveContent() throws
    {
        let theme =                                                             /* Theme comparison fixture */
            BoardAppearance(bannerBackground: .blue, listBackground: .green)

        XCTAssertEqual(theme.resolved(nil).background, .blue)
        XCTAssertEqual(theme.resolved(nil).listBackground, .green)

        let override =                                                                  /* Override comparison fixture */
            ItemAppearance(icon: .home, background: .rose, listBackground: .neutral)

        XCTAssertEqual(theme.resolved(override), override)

        let partial =                                           /* Partial comparison fixture */
            ItemAppearance(icon: .home, background: .purple)

        XCTAssertEqual(theme.resolved(partial).listBackground, .green)
        XCTAssertEqual(theme.resolved(partial).background, .purple)

        let card = KanbanCard(                                  /* Synthetic card fixture */
            id: 7, word: "Retained plan", listTitle: "Plans",
            descriptionOverride: "Keep my writing")
        var list = KanbanList(                                  /* Synthetic list fixture */
            id: 3, title: "Plans", cards: [card], archivedCards: [card.replacingLocation(id: 8, listTitle:
                "Plans"
            )])

        list.appearance = override
        list.newItemPresentation = .note

        var archived = list     /* Archived records or state */

        archived.isArchived = true

        let inherited =                                         /* Appearance inherited from owner */
            BoardAppearance.inheritingLists([list, archived])

        XCTAssertEqual(inherited[0].appearance, ItemAppearance(icon: .home))
        XCTAssertEqual(inherited[1].appearance, ItemAppearance(icon: .home))
        XCTAssertTrue(inherited[1].isArchived)
        XCTAssertEqual(inherited[0].cards, list.cards)
        XCTAssertEqual(inherited[0].archivedCards, list.archivedCards)
        XCTAssertEqual(inherited[0].newItemPresentation, .note)
        XCTAssertEqual(theme.resolved(inherited[0].appearance).background, .blue)

        let fresh = KanbanList(id: 99, title: "New list", cards: [])    /* New isolated instance */

        XCTAssertEqual(theme.resolved(fresh.appearance).listBackground, .green)
        XCTAssertEqual(BoardAppearance.inheritingLists(inherited), inherited)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListBackgroundTintRoundTripsAndKeepsLegacyDefaults
    /// @brief      Verify list background tint round trips and keeps legacy defaults
    /// @details    Checks `XCTAssertNil(legacy.listBackground)`;
    ///             `XCTAssertFalse(appearance.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testListBackgroundTintRoundTripsAndKeepsLegacyDefaults() throws
    {
        let legacy =    /* Earlier-format input */
            try JSONDecoder().decode(ItemAppearance.self, from: Data(#"{"background":"blue"}"#.utf8))

        XCTAssertNil(legacy.listBackground)
        for tint in KanbanListTint.allCases where tint != .neutral
        {
            let appearance =                                                    /* Resolved appearance choices */
                ItemAppearance(background: .purple, listBackground: tint)

            XCTAssertFalse(appearance.isEmpty)

            var list = KanbanList(id: 4, title: "Plans", cards: [])     /* Synthetic list fixture */

            list.appearance = appearance
            list.isArchived = true

            var reopened =                                                                      /* Instance reloaded from storage */
                try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

            XCTAssertEqual(reopened.appearance, appearance)

            reopened.isArchived = false

            XCTAssertEqual(reopened.appearance?.listBackground, tint)

            var resetTint = appearance          /* Reset tint */

            resetTint.listBackground = nil

            XCTAssertEqual(resetTint.background, .purple)
        }

        XCTAssertFalse(ItemAppearance(listBackground: .blue).isEmpty)
        XCTAssertThrowsError(
            try JSONDecoder().decode(ItemAppearance.self, from: Data(
                #"{"listBackground":"invalid"}"#
            .utf8)))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEmptySubtitleAppearanceIsOptionalAndNeverHidesWriting
    /// @brief      Verify empty subtitle appearance is optional and never hides writing
    /// @details    Exercises `legacy.hidesSubtitle`, `appearance.hidesSubtitle`,
    ///             `restored.appearance?.hidesSubtitle`. Checks
    ///             `XCTAssertNil(legacy.hideEmptySubtitle)`;
    ///             `XCTAssertFalse(legacy.hidesSubtitle(""))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testEmptySubtitleAppearanceIsOptionalAndNeverHidesWriting() throws
    {
        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.hideEmptySubtitle)
        XCTAssertFalse(legacy.hidesSubtitle(""))

        var appearance = ItemAppearance()       /* Resolved appearance choices */

        appearance.hideEmptySubtitle = true

        XCTAssertFalse(appearance.isEmpty)
        XCTAssertTrue(appearance.hidesSubtitle(" \n "))
        XCTAssertFalse(appearance.hidesSubtitle("A useful subtitle"))

        var card     =                                                                  /* Synthetic card fixture       */
            KanbanCard(id: 42, word: "Plan", listTitle: "Today", subtitleOverride: "", appearance: appearance)
        let restored =                                                                  /* Recovered state under review */
            try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

        XCTAssertEqual(restored.appearance, appearance)
        XCTAssertTrue(restored.appearance?.hidesSubtitle(restored.subtitle) == true)

        card.subtitleOverride = "A useful subtitle"

        XCTAssertFalse(card.appearance?.hidesSubtitle(card.subtitle) == true)

        appearance.hideEmptySubtitle = nil

        XCTAssertTrue(appearance.isEmpty)
        XCTAssertFalse(appearance.hidesSubtitle(""))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testOptionalAppearancePreservesLegacyJSONAndRejectsInvalidValues
    /// @brief      Verify optional appearance preserves legacy JSON and rejects invalid values
    /// @details    Exercises `JSONSerialization.jsonObject`. Checks
    ///             `XCTAssertNil(card.appearance)`; `XCTAssertNil(list.appearance)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testOptionalAppearancePreservesLegacyJSONAndRejectsInvalidValues() throws
    {
        let card = try JSONDecoder().decode(    /* Synthetic card fixture */
            KanbanCard.self, from: Data(
                #"{"id":1,"word":"Plan","listTitle":"Monday","checklists":[]}"#
            .utf8))
        let list =                              /* Synthetic list fixture */
            try JSONDecoder().decode(KanbanList.self, from: Data(
                #"{"id":0,"title":"Monday","cards":[]}"#
            .utf8))

        XCTAssertNil(card.appearance)
        XCTAssertNil(list.appearance)
        for data in [try JSONEncoder().encode(card), try JSONEncoder().encode(list)]
        {
            let json =                                                                          /* JSON representation */
                try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

            XCTAssertNil(json["appearance"])
        }

        let empty =                                                                             /* Empty Card example */
            KanbanCard(id: 2, word: "Plan", listTitle: "Monday", appearance: ItemAppearance())

        XCTAssertNil(empty.appearance)
        XCTAssertThrowsError(
            try JSONDecoder().decode(
                KanbanCard.self,
                from: Data(
                    """
                    {\"id\":1,\"word\":\"Plan\",\"listTitle\":\"Monday\",\"appearance\":{\"accent\"\
                    :\"invalid\"}}
                    """
                .utf8)))
        XCTAssertThrowsError(
            try JSONDecoder().decode(
                KanbanList.self,
                from: Data(#"{"id":0,"title":"Monday","cards":[],"appearance":{"icon":"invalid"}}"#.utf8)))
        for accent in ItemAccent.allCases
        {
            let value = ItemAppearance(accent: accent, icon: nil)       /* Value being processed */

            XCTAssertEqual(try JSONDecoder().decode(ItemAppearance.self, from: JSONEncoder().encode(value)), value)
        }

        for icon in PersonalCollectionIcon.allCases
        {
            let value = ItemAppearance(accent: nil, icon: icon)         /* Value being processed */

            XCTAssertEqual(try JSONDecoder().decode(ItemAppearance.self, from: JSONEncoder().encode(value)), value)
        }
    }
}


/// @section Purpose
///     Keep shortcut creation tied to its owner even when multiple Lists share a numeric identity
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayShortcutCreationKeepsOwnerAndChecksSave
    /// @brief      Create Cards in each personal shortcut without changing another owner or losing
    ///             content
    /// @details    Checks `request.save`, `UserDefaults.standard.data` and `library` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     A fixture destination cannot be resolved
    ///
    func testTodayShortcutCreationKeepsOwnerAndChecksSave() throws
    {
        let priorRecentData = UserDefaults.standard.data(forKey: ActivityRecentStore.key)
        defer { UserDefaults.standard.set(priorRecentData, forKey: ActivityRecentStore.key) }
        let owners = ["On the Table", "In the Queue", "Scheduled"].map {
            PersonalCollection(title: $0, kind: .list)
        }
        var library = owners
        var acceptsSave = false
        var attempts = 0
        let document = PlanningCalendarDocument(currentWeekKey: "2026-12-07",
            firstWeekday: 2, weeks: [])
        for owner in owners
        {
            let list = try XCTUnwrap(owner.lists.first)
            let request = TodayShortcutCreation(reference:
                WorkspaceListReference(ownerID: owner.id, listID: list.id), presentation: .card)
            let capture = QuickCaptureSubmission(listID: list.id, title: "My next step",
                body: "Keep this context", subtitle: "A small beginning", presentation: .card,
                actions: nil, attachments: [], schedule: nil)
            var access = PlanningCalendarAccess(document: document, library: library,
                saveWeek: { _ in XCTFail("Personal creation must not save a Week"); return false },
                openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
                saveLibrary: { updated in
                    attempts += 1
                    guard acceptsSave,
                          let index = library.firstIndex(where: { $0.id == updated.id })
                    else { return false }
                    library[index] = updated
                    return true
                })
            acceptsSave = false
            let before = library
            let historyBeforeFailure = UserDefaults.standard.data(forKey: ActivityRecentStore.key)
            XCTAssertFalse(request.save(capture, access: access))
            XCTAssertEqual(UserDefaults.standard.data(forKey: ActivityRecentStore.key), historyBeforeFailure)
            XCTAssertEqual(library, before)
            acceptsSave = true
            XCTAssertTrue(request.save(capture, access: access))
            let saved = try XCTUnwrap(library.first { $0.id == owner.id }?.lists.first?.cards.last)
            XCTAssertEqual(ActivityRecentStore.load().first,
                LibraryRecentItem(collectionID: owner.id, cardID: saved.id))
            XCTAssertEqual(saved.word, capture.title)
            XCTAssertEqual(saved.presentation, .card)
            XCTAssertEqual(saved.subtitleOverride, capture.subtitle)
            XCTAssertEqual(saved.descriptionOverride, capture.body)
            XCTAssertEqual(library.filter { $0.id != owner.id }, before.filter { $0.id != owner.id })
            access.library = library
            let stale = TodayShortcutCreation(reference:
                WorkspaceListReference(ownerID: UUID(), listID: list.id), presentation: .card)
            XCTAssertFalse(stale.save(capture, access: access))
        }
        XCTAssertEqual(attempts, 6)
    }
}


/// @section Purpose
///     Keep quick navigation owner-qualified, date-correct, and separate from row gestures
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testQuickNavigationLoopUsesTodayAndExactOwners
    /// @brief      Verify both directions of the loop, missing destinations, and a renamed mapped
    ///             Day
    /// @details    Checks that `brew.appearsInLibrary` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic calendar or destination fixtures cannot be resolved
    ///
    func testQuickNavigationLoopUsesTodayAndExactOwners() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let today = try XCTUnwrap(calendar.date(from:
            DateComponents(year: 2026, month: 12, day: 8, hour: 12)))
        var week = DatedPlanningWeek.make(for: today, calendar: calendar)
        let dayID = try XCTUnwrap(week.dayListIDs[PlanningDate.key(today, calendar: calendar)])
        let dayIndex = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == dayID })
        try week.collection.lists[dayIndex].edit(title: "My Tuesday", subtitle: nil)
        let library = QuickListNavigation.names.map { PersonalCollection(title: $0, kind: .list) }
        var access = PlanningCalendarAccess(document: PlanningCalendarDocument(
            currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week]), library: library,
            saveWeek: { _ in XCTFail("Navigation must not save"); return false },
            openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in },
            saveLibrary: { _ in XCTFail("Navigation must not save"); return false })
        let day = WorkspaceListReference(ownerID: week.id, listID: dayID)
        let stops = [day] + library.map {
            WorkspaceListReference(ownerID: $0.id, listID: $0.lists[0].id)
        }
        for i in stops.indices
        {
            XCTAssertEqual(QuickListNavigation.neighbor(from: stops[i], isDay: i == 0,
                forward: true, access: access, now: today), stops[(i + 1) % stops.count])
            XCTAssertEqual(QuickListNavigation.neighbor(from: stops[i], isDay: i == 0,
                forward: false, access: access, now: today), i == 0 ? nil : stops[i - 1])
        }
        XCTAssertNil(QuickListNavigation.brewShortcut(from: stops[2], in: library))
        let brew = DefaultListTutorial.makeStarter(title: BrewSpace.title)
        access.library.append(brew)
        let ref = WorkspaceListReference(ownerID: brew.id, listID: brew.lists[0].id)
        XCTAssertFalse(brew.appearsInLibrary)
        XCTAssertEqual(QuickListNavigation.brewShortcut(from: stops[2], in: access.library), ref)
        for other in [day, stops[1], stops[3], ref]
        {
            XCTAssertNil(QuickListNavigation.brewShortcut(from: other, in: access.library))
        }
        XCTAssertNil(QuickListNavigation.brewShortcut(from: stops[2], in: access.library + [brew]))
        XCTAssertEqual(QuickListNavigation.neighbor(from: ref, isDay: false, forward: false,
            access: access, now: today), stops[2])
        XCTAssertEqual(QuickListNavigation.neighbor(from: ref, isDay: false, forward: true,
            access: access, now: today), day)
        XCTAssertEqual(QuickListNavigation.neighbor(from: stops[2], isDay: false, forward: true,
            access: access, now: today), stops[3])
        access.library[1].isArchived = true
        XCTAssertNil(QuickListNavigation.neighbor(from: stops[1], isDay: false,
            forward: true, access: access, now: today))
        access.library = library + [PersonalCollection(title: "On the Table", kind: .list)]
        XCTAssertNil(QuickListNavigation.neighbor(from: day, isDay: true,
            forward: true, access: access, now: today))
        access.document.weeks = []
        XCTAssertNil(QuickListNavigation.neighbor(from: stops[3], isDay: false,
            forward: true, access: access, now: today))
        XCTAssertNil(QuickListNavigation.index(of:
            WorkspaceListReference(ownerID: UUID(), listID: stops[1].listID), in: library))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testQuickNavigationSwipesStayInLowerEdgeTargets
    /// @brief      Accept inward lower-edge gestures and reject row starts, outward or vertical
    ///             swipes
    /// @details    Checks `QuickListNavigation.acceptsSwipe`,
    ///             `PlenactHelpCatalog.quickNavigation.matches` and
    ///             `PlenactHelpCatalog.articles.contains` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testQuickNavigationSwipesStayInLowerEdgeTargets()
    {
        XCTAssertTrue(QuickListNavigation.acceptsSwipe(startX: 8,
            translation: CGSize(width: 90, height: 10), fromLeft: true))
        XCTAssertTrue(QuickListNavigation.acceptsSwipe(startX: 80,
            translation: CGSize(width: -90, height: -10), fromLeft: false))
        for (start, movement, left) in [
            (40.0, CGSize(width: 100, height: 0), true),
            (8.0, CGSize(width: -100, height: 0), true),
            (80.0, CGSize(width: 100, height: 0), false),
            (80.0, CGSize(width: -20, height: 0), false),
            (8.0, CGSize(width: 80, height: 120), true)
        ]
        {
            XCTAssertFalse(QuickListNavigation.acceptsSwipe(startX: start,
                translation: movement, fromLeft: left))
        }
        XCTAssertTrue(PlenactHelpCatalog.quickNavigation.matches("inward edge"))
        XCTAssertTrue(PlenactHelpCatalog.articles.contains { $0.id == "quick-navigation" })
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testQuickNavigationExitUsesOriginalParentForEveryDestination
    /// @brief      Every loop destination uses the original parent's exit rather than a local
    ///             dismissal
    /// @details    Checks `parentExits` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testQuickNavigationExitUsesOriginalParentForEveryDestination()
    {
        let owner = UUID()
        for id in 0..<4
        {
            var parentExits = 0
            let session = WorkspacePinnedListView(
                reference: WorkspaceListReference(ownerID: owner, listID: id),
                onExit: { parentExits += 1 }, returnDestinationTitle: "Week")
            session.exitSession()
            XCTAssertEqual(parentExits, 1)
        }
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testFutureDayClearsRaisedNewButton
    /// @brief      Verify future days clear both compact and raised toolbars
    /// @details    Preserve all available space when the viewport already clears the toolbar
    ///
    /// @return     (Void) Reports layout assertions to XCTest
    ///
    func testFutureDayClearsRaisedNewButton() {
        let frame = CGRect(x: 0, y: 700, width: 430, height: 74)
        let raised = ToolbarNoticeEdge(frame: frame, layout: .phoneRegular)
        let compact = ToolbarNoticeEdge(frame: frame, layout: .phoneCompact)
        XCTAssertEqual(WeekReturnLayout.futureDayPadding(viewportBottom: 750, edge: raised), 48)
        XCTAssertEqual(WeekReturnLayout.futureDayPadding(viewportBottom: 750, edge: compact), 62)
        XCTAssertEqual(WeekReturnLayout.futureDayPadding(viewportBottom: 690, edge: raised), 0)
        XCTAssertEqual(WeekReturnLayout.futureDayPadding(viewportBottom: 750, edge: nil), 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekReturnClearsToolbarWithoutDoubleCountingInsets
    /// @brief      Verify week return clears toolbar without double counting insets
    /// @details    Checks `WeekReturnLayout.bottomPadding` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testWeekReturnClearsToolbarWithoutDoubleCountingInsets() {
        XCTAssertEqual(WeekReturnLayout.bottomPadding(viewportBottom: 820, toolbarTop: 800), 32)
        XCTAssertEqual(WeekReturnLayout.bottomPadding(viewportBottom: 800, toolbarTop: 800), 12)
        XCTAssertEqual(WeekReturnLayout.bottomPadding(viewportBottom: 740, toolbarTop: 800), 0)
        XCTAssertEqual(WeekReturnLayout.bottomPadding(viewportBottom: 820, toolbarTop: nil), 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekReturnChevronsFollowLocalDaysAcrossWeeksAndClockChanges
    /// @brief      Verify week return chevrons follow local days across weeks and clock changes
    /// @details    Checks that `target` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testWeekReturnChevronsFollowLocalDaysAcrossWeeksAndClockChanges() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let today = try XCTUnwrap(PlanningDate.date("2026-03-09", calendar: calendar))
        XCTAssertNil(WeekReturnTarget(day: nil, today: today, calendar: calendar))
        for offset in [-30, -7, -3, -2, -1, 0, 1, 2, 3, 7, 30] {
            let day = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: today))
            let evening = try XCTUnwrap(calendar.date(bySettingHour: 22, minute: 30, second: 0, of: day))
            let target = WeekReturnTarget(day: evening, today: today, calendar: calendar)
            if offset == 0 {
                XCTAssertNil(target)
            } else {
                let result = try XCTUnwrap(target)
                XCTAssertEqual(result.forward, offset < 0)
                XCTAssertEqual(result.count, min(3, abs(offset)))
            }
        }
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekReturnFromExtraListsUsesVisibleOrderAndOwningWeek
    /// @brief      Verify week return from extra lists uses visible order and owning week
    /// @details    Checks that `before.forward` is true and `after.forward` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testWeekReturnFromExtraListsUsesVisibleOrderAndOwningWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let today = try XCTUnwrap(PlanningDate.date("2026-12-23", calendar: calendar))

        ///
        /// @fcn        PlenactBoardDocumentTests.testWeekReturnFromExtraListsUsesVisibleOrderAndOwningWeek.cue(_:home:week:order:)
        /// @brief      Resolve cue
        /// @details    Uses `PlanningDate.date`
        ///
        /// @param[in]  id     Identifier of the target
        /// @param[in]  home   Home (Int?)
        /// @param[in]  week   Week (String)
        /// @param[in]  order  Order ([Int])
        ///
        /// @return     (WeekReturnTarget?) cue when available
        ///
        func cue(_ id: Int, home: Int? = 8, week: String = "2026-12-21",
                 order: [Int] = [23, 8, 4, 2, 1]) -> WeekReturnTarget? {
            WeekReturnTarget(extraListID: id, visibleIDs: order, todayID: home,
                weekStart: PlanningDate.date(week, calendar: calendar), today: today, calendar: calendar)
        }


        // Drag the same undated list across Wednesday, keeping it between dated columns.
        let tuesday = 23, wednesday = 8, thursday = 4, friday = 2, extra = 1
        let before = try XCTUnwrap(cue(extra, order: [tuesday, extra, wednesday, thursday, friday]))
        XCTAssertTrue(before.forward)
        XCTAssertEqual(before.count, 1)
        let after = try XCTUnwrap(cue(extra, order: [tuesday, wednesday, extra, thursday, friday]))
        XCTAssertFalse(after.forward)
        XCTAssertEqual(after.count, 1)
        let farther = try XCTUnwrap(cue(extra, order: [tuesday, wednesday, thursday, extra, friday]))
        XCTAssertFalse(farther.forward)
        XCTAssertEqual(farther.count, 2)
        XCTAssertEqual(cue(1)?.count, 3)
        XCTAssertEqual(cue(1)?.forward, false)
        XCTAssertEqual(cue(2)?.count, 2)
        XCTAssertEqual(cue(23)?.count, 1)
        XCTAssertEqual(cue(23)?.forward, true)
        XCTAssertNil(cue(8))
        XCTAssertNil(cue(99))
        XCTAssertNil(cue(1, home: nil))
        XCTAssertEqual(cue(1, home: nil, week: "2026-12-14")?.forward, true)
        XCTAssertEqual(cue(1, home: nil, week: "2026-12-28")?.forward, false)
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekReturnPulseTravelsTowardTodayAndRests
    /// @brief      Verify week return pulse travels toward today and rests
    /// @details    Checks `opacity` and `target.opacity` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testWeekReturnPulseTravelsTowardTodayAndRests() throws {
        let calendar = Calendar(identifier: .gregorian)
        let today = Date.now
        for offset in [-3, -2, -1, 1, 2, 3] {
            let day = calendar.date(byAdding: .day, value: offset, to: today)
            let target = try XCTUnwrap(WeekReturnTarget(day: day, today: today, calendar: calendar))
            let step = 1.5 / Double(target.count + 1)
            for index in 0..<target.count {
                let peak = step * Double(offset < 0 ? index + 1 : target.count - index)

                ///
                /// @fcn        PlenactBoardDocumentTests.testWeekReturnPulseTravelsTowardTodayAndRests.opacity(_:)
                /// @brief      Resolve opacity
                /// @details    Returns `target.opacity(at: index, elapsed: time, reduceMotion:
                ///             false)`
                ///
                /// @param[in]  time  Time (Double)
                ///
                /// @return     (Double) opacity
                ///
                func opacity(_ time: Double) -> Double {
                    target.opacity(at: index, elapsed: time, reduceMotion: false)
                }


                XCTAssertEqual(opacity(peak), 1, accuracy: 0.001)
                XCTAssertEqual(opacity(peak + 4.0), 1, accuracy: 0.001)
                XCTAssertEqual(opacity(peak + step / 2), 0.725, accuracy: 0.001)
                for time in [0.0, 1.5, 2.5, 3.99] {
                    XCTAssertEqual(opacity(time), 0.45, accuracy: 0.001)
                }
                XCTAssertEqual(target.opacity(at: index, elapsed: peak, reduceMotion: true),
                               target.opacity(at: index, elapsed: 1.5, reduceMotion: true))
            }
        }
    }
}
