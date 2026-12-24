// -------------------------------------------------------------------------------------------------
// @file       ImportanceActivityTests.swift
// @brief      Importance Activity regression tests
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
/// ImportanceActivity regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testImportanceLevelsRequireSeparateGesturesAndRetainLegacyMarks
    /// @brief      Verify one-step importance, legacy migration, and owner isolation
    /// @details    Exercises every increase and decrease, clamping, unrelated edits, and legacy
    ///             presence-only decoding without losing higher-level selections
    ///
    /// @return     (Void) records bounded-step and persistence assertions
    ///
    /// @throws     Propagates fixture encoding failures
    ///
    func testImportanceLevelsRequireSeparateGesturesAndRetainLegacyMarks() throws
    {
        let owner = UUID(), other = UUID()                                                      /* Independent record owners */
        var data =                                                                              /* Encoded record bytes      */
            try JSONEncoder().encode([LibraryRecentItem(collectionID: other, cardID: 7)])

        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: other, data: data), 1)
        for expected in 1 ... 5
        {
            data = LibraryImportanceSelection.adjusting(cardID: 7, collectionID: owner, direction: 99, data: data)

            XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: owner, data: data), expected)
        }

        data = LibraryImportanceSelection.adjusting(cardID: 7, collectionID: owner, direction: 1, data: data)

        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: owner, data: data), 5)

        data = LibraryImportanceSelection.setting(cardID: 7, collectionID: owner, marked: true, data: data)
        data = LibraryImportanceSelection.setting(cardID: 8, collectionID: other, marked: true, data: data)

        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: owner, data: data), 5)
        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: other, data: data), 1)
        XCTAssertEqual(
            try JSONDecoder().decode([LibraryImportanceItem].self, from: data).first
            {
                $0.collectionID == owner
            }?
            .resolvedLevel, 5)
        for expected in (0 ... 4).reversed()
        {
            data = LibraryImportanceSelection.adjusting(cardID: 7, collectionID: owner, direction: -99, data: data)

            XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: owner, data: data), expected)
            XCTAssertEqual(
                LibraryImportanceSelection.contains(cardID: 7, collectionID: owner, data: data), expected > 0)
        }

        XCTAssertTrue(LibraryImportanceSelection.cardIDs(collectionID: owner, data: data).isEmpty)
        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 7, collectionID: owner, data: Data(
            "invalid"
        .utf8)), 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testImportanceStarStyleDefaultsTuckedAndPersistsWithoutChangingLevels
    /// @brief      Verify the display preference is independent of importance
    /// @details    Legacy preferences default to Tucked; both choices round-trip with all other
    ///             fields
    ///
    /// @return     (Void) records default and Codable assertions
    ///
    /// @throws     Propagates fixture serialization failures
    ///
    func testImportanceStarStyleDefaultsTuckedAndPersistsWithoutChangingLevels() throws
    {
        var object = try XCTUnwrap(     /* Decoded JSON object */
            JSONSerialization.jsonObject(with: JSONEncoder().encode(LocalProfilePreferences())) as? [String: Any])

        object.removeValue(forKey: "importanceStarStyle")
        XCTAssertEqual(
            try JSONDecoder().decode(LocalProfilePreferences.self, from: JSONSerialization.data(withJSONObject: object))
            .importanceStarStyle, .tucked)

        let suite    = "ImportanceStyle." + UUID().uuidString           /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        for style in ImportanceStarStyle.allCases
        {
            let preferences =                                           /* Planning and display choices */
                LocalProfilePreferences(importanceStarStyle: style)

            PlanPreferencesStore.save(preferences, to: defaults)
            XCTAssertEqual(PlanPreferencesStore.load(from: defaults).importanceStarStyle, style)
            XCTAssertEqual(
                try JSONDecoder().decode(LocalProfilePreferences.self, from: JSONEncoder().encode(preferences)),
                preferences)
        }

        let fanned   =                                                                          /* Fanned comparison fixture   */
            try JSONEncoder().encode(LocalProfilePreferences(importanceStarStyle: .fanned))
        let domain   =                                                                          /* Lookup or storage namespace */
            try FullMonthExample.make().defaultsDomain(preserving: [PlanPreferencesStore.key: fanned])
        let retained =                                                                          /* State retained for recovery */
            try XCTUnwrap(domain[PlanPreferencesStore.key] as? Data)

        XCTAssertEqual(
            try JSONDecoder().decode(LocalProfilePreferences.self, from: retained).importanceStarStyle, .fanned)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleUndoRetainsExactImportanceLevelsAndLegacySnapshots
    /// @brief      Verify example undo snapshots retain layered importance
    /// @details    Saves mixed levels and verifies old snapshots without levels remain readable
    ///
    /// @return     (Void) records undo persistence assertions
    ///
    /// @throws     Propagates temporary defaults or JSON failures
    ///
    func testExampleUndoRetainsExactImportanceLevelsAndLegacySnapshots() throws
    {
        let suite    = "ImportanceUndo." + UUID().uuidString    /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let levels = [1: 3, 2: 4, 3: 5]         /* Owner-qualified importance levels */

        XCTAssertTrue(
            ExampleLoadUndoStore.save(
                lists: [], todayListID: nil, importantCardIDs: Set(levels.keys), importanceLevels: levels, to: defaults)
        )
        XCTAssertEqual(ExampleLoadUndoStore.load(from: defaults)?.importanceLevels, levels)

        let legacy =                                                                    /* Earlier-format input */
            ExampleLoadUndoSnapshot(lists: [], todayListID: nil, importantCardIDs: [1])

        XCTAssertNil(
            try JSONDecoder().decode(ExampleLoadUndoSnapshot.self, from: JSONEncoder().encode(legacy)).importanceLevels)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testImportanceExamplesDemonstrateBusyDaysWithoutChangingExistingOwners
    /// @brief      Verify example levels and preservation of unrelated personal importance
    /// @details    Work, Gym, and Dinner demonstrate distinct layered states; arbitrary example
    ///             titles also receive levels only through explicit example seeding
    ///
    /// @return     (Void) records fresh-example and preservation assertions
    ///
    func testImportanceExamplesDemonstrateBusyDaysWithoutChangingExistingOwners()
    {
        let other    = UUID()                                   /* Independent comparison value */
        let original =                                          /* Baseline before changes      */
            LibraryImportanceSelection.settingLevel(cardID: 4, collectionID: other, level: 5, data: Data())
        var owner    =                                          /* Owning collection or Week    */
            PersonalCollection(title: "Example", kind: .list)

        owner.lists[0].cards = ["Work", "Gym", "Dinner", "Sketch an idea"].enumerated().map
        {
            KanbanCard(id: $0.offset, word: $0.element, listTitle: "Example")
        }

        let data =      /* Encoded or loaded bytes */
            LibraryImportanceSelection.demoData(in: [owner], preserving: original, includesAllExamples: true)

        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 0, collectionID: owner.id, data: data), 4)
        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 1, collectionID: owner.id, data: data), 3)
        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 2, collectionID: owner.id, data: data), 5)
        XCTAssertTrue((1 ... 5).contains(LibraryImportanceSelection.level(cardID: 3, collectionID: owner.id, data: data)))
        XCTAssertEqual(LibraryImportanceSelection.level(cardID: 4, collectionID: other, data: data), 5)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusImportanceUsesOwnerQualifiedStateAndSeedsOnlyNamedDemoRecords
    /// @brief      Verify focus importance uses owner qualified state and seeds only named demo
    ///             records
    /// @details    Exercises `LibraryImportanceSelection.setting`,
    ///             `LibraryImportanceSelection.demoData`, `LibraryImportanceSelection.cardIDs`.
    ///             Checks `XCTAssertEqual(LibraryImportanceSelection.cardIDs(collectionID:
    ///             first.id, data: data), [0, 1, 2, 3])`;
    ///             `XCTAssertEqual(LibraryImportanceSelection.cardIDs(collectionID: second.id,
    ///             data: data), [0])`.
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusImportanceUsesOwnerQualifiedStateAndSeedsOnlyNamedDemoRecords() throws
    {
        var first = PersonalCollection(title: "Demo", kind: .list)      /* First comparison value */

        first.lists[0].cards = ["Work", "Gym", "Dinner", "Call Accountant", "Wake",
            "Morning Starbucks Pow-wow"]
        .enumerated().map
        {
            KanbanCard(id: $0.offset, word: $0.element, listTitle: "Today", checklists: [])
        }

        var second =                                                    /* Second comparison value */
            PersonalCollection(title: "Other owner", kind: .list)

        second.lists[0].cards = [KanbanCard(id: 0, word: "Different item", listTitle: "Today", checklists: [])]

        let original = first    /* Baseline before changes */
        var data     =          /* Encoded or loaded bytes */
            LibraryImportanceSelection.setting(cardID: 0, collectionID: second.id, marked: true, data: Data())

        data = LibraryImportanceSelection.demoData(in: [first], preserving: data)

        XCTAssertEqual(LibraryImportanceSelection.cardIDs(collectionID: first.id, data: data), [0, 1, 2, 3])
        XCTAssertEqual(LibraryImportanceSelection.cardIDs(collectionID: second.id, data: data), [0])

        data = LibraryImportanceSelection.setting(cardID: 0, collectionID: first.id, marked: false, data: data)

        XCTAssertFalse(LibraryImportanceSelection.contains(cardID: 0, collectionID: first.id, data: data))
        XCTAssertTrue(LibraryImportanceSelection.contains(cardID: 0, collectionID: second.id, data: data))
        XCTAssertEqual(first, original)

        let examples    = FullMonthExample.make()                               /* Seeded demonstration content */
        let domain      =                                                       /* Lookup or storage namespace  */
            try examples.defaultsDomain(preserving: [:])
        let exampleData =                                                       /* Example data                 */
            try XCTUnwrap(domain[LibraryImportanceSelection.key] as? Data)
        let accountant  = examples.collections.flatMap                          /* Filtered accountant entries  */
        {
            owner in
            owner.lists.flatMap(\.cards).filter
            {
                $0.word == "Call the accountant"
            } .map
            {
                (owner.id, $0.id)
            }
        }

        XCTAssertFalse(accountant.isEmpty)
        for (owner, card) in accountant
        {
            XCTAssertTrue(LibraryImportanceSelection.contains(cardID: card, collectionID: owner, data: exampleData))
        }

        let legacy =                                                                            /* Earlier-format input */
            try JSONDecoder().decode(LocalProfilePreferences.self, from: Data("{}".utf8))

        XCTAssertFalse(legacy.todayFocusIncludesImportant)
        XCTAssertFalse(legacy.todayFocusIncludesBookmarked)
        XCTAssertFalse(legacy.todayFocusIncludesUpNext)

        let selected = LocalProfilePreferences(         /* Current selection */
            todayFocusIncludesImportant: true, todayFocusIncludesBookmarked: true, todayFocusIncludesUpNext: true)

        XCTAssertEqual(
            try JSONDecoder().decode(LocalProfilePreferences.self, from: JSONEncoder().encode(selected)), selected)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testJmrUpgradeKeepsSavedTemplatesAndDoesNotRewriteScheduledWeeks
    /// @brief      Verify jmr upgrade keeps saved templates and does not rewrite scheduled weeks
    /// @details    Exercises `legacy.templates.removeAll`, `PlanningDate.date`,
    ///             `DatedPlanningWeek.make`. Checks `XCTAssertEqual(upgraded.templates.count, 10)`;
    ///             `XCTAssertEqual(upgraded.templates[0], legacy.templates[0])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testJmrUpgradeKeepsSavedTemplatesAndDoesNotRewriteScheduledWeeks() throws
    {
        let name     = "Plenact.JmrUpgradeTests." + UUID().uuidString           /* Display or lookup name      */
        let defaults =                                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: name))

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        var legacy = PlanningRoutineLibrary.seeded      /* Earlier-format input */

        legacy.templates.removeAll
        {
            $0.id == PlanningRoutineLibrary.jmrID
        }

        legacy.defaultWeekID = legacy.templates[0].id
        legacy.templates[0].name = "My edited Work Week"
        legacy.bundledRoutineRevision = nil

        let oldBytes = try JSONEncoder().encode(legacy)         /* Old bytes */

        defaults.set(oldBytes, forKey: PlanningRoutineStore.key)

        let calendar = routineCalendar()                                                        /* Date calculation calendar   */
        let date     =                                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar))
        let existing =                                                                          /* Previously retained value   */
            DatedPlanningWeek.make(for: date, lists: SampleData.lists, calendar: calendar)
        let document =                                                                          /* Working calendar document   */
            PlanningCalendarDocument(currentWeekKey: existing.startKey, firstWeekday: 2, weeks: [existing])

        try PlanningCalendarStore.save(document, to: defaults)

        let weekBytes = defaults.data(forKey: PlanningCalendarStore.key)        /* Week bytes                  */
        let upgraded  =                                                         /* Value in the current format */
            try PlanningRoutineStore.load(from: defaults)

        XCTAssertEqual(upgraded.templates.count, 10)
        XCTAssertEqual(upgraded.templates[0], legacy.templates[0])
        XCTAssertEqual(upgraded.templates[1], legacy.templates[1])
        XCTAssertEqual(upgraded.defaultWeekID, PlanningRoutineLibrary.jmrID)
        XCTAssertEqual(upgraded.bundledRoutineRevision, 13)
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), oldBytes)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), weekBytes)

        var customChoice = upgraded;    /* Custom choice */

        customChoice.defaultWeekID = nil

        try PlanningRoutineStore.save(customChoice, baseline: upgraded, to: defaults)
        XCTAssertNil(try PlanningRoutineStore.load(from: defaults).defaultWeekID)

        var deleted = customChoice;     /* Content after deletion */

        deleted.templates.removeAll
        {
            $0.id == PlanningRoutineLibrary.jmrID
        }

        try PlanningRoutineStore.save(deleted, baseline: customChoice, to: defaults)
        XCTAssertFalse(
            try PlanningRoutineStore.load(from: defaults).templates.contains
            {
                $0.id == PlanningRoutineLibrary.jmrID
            })
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), weekBytes)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningDayReplacementKeepsOtherDaysArchivesAndBookmarks
    /// @brief      Verify planning day replacement keeps other days archives and bookmarks
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `target.collection.lists.firstIndex`. Checks
    ///             `XCTAssertEqual(result.collection.lists[monday].cards.map(\.word),
    ///             day.collection.lists[0].cards.map(\.word))`;
    ///             `XCTAssertTrue(result.collection.lists[monday].cards.allSatisfy { $0.id > 70 })`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningDayReplacementKeepsOtherDaysArchivesAndBookmarks() throws
    {
        let calendar = routineCalendar()                                        /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-11-02", calendar: calendar))
        var target   =                                                          /* Target under consideration  */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let monday   =                                                          /* Monday comparison fixture   */
            try XCTUnwrap(target.collection.lists.firstIndex
            {
                $0.id == target.dayListIDs["2026-11-02"]
            })
        let tuesday =                                                           /* Tuesday comparison fixture  */
            try XCTUnwrap(target.collection.lists.firstIndex
            {
                $0.id == target.dayListIDs["2026-11-03"]
            })

        target.collection.lists[monday].cards = [
            KanbanCard(id: 50, word: "Old Monday", listTitle: "Monday", checklists: [])
        ]
        target.collection.lists[monday].archivedCards = [
            KanbanCard(id: 60, word: "Kept archive", listTitle: "Monday", checklists: [])
        ]
        target.collection.lists[tuesday].cards = [
            KanbanCard(id: 70, word: "Keep Tuesday", listTitle: "Tuesday", checklists: [])
        ]
        target.collection.savedCardIDs = [50, 60, 70]

        var day = PlanningRoutineLibrary.seeded.templates[1]
        day.exampleFocus = nil                 /* Day under consideration */
        let result = try PlanningTemplateApplication.apply(                     /* Result being assembled  */
            day, to: target, date: date, calendar: calendar, mode: .replace)

        XCTAssertEqual(result.collection.lists[monday].cards.map(\.word), day.collection.lists[0].cards.map(\.word))
        XCTAssertTrue(result.collection.lists[monday].cards.allSatisfy
            {
                $0.id > 70
            })
        XCTAssertEqual(result.collection.lists[tuesday], target.collection.lists[tuesday])
        XCTAssertEqual(result.collection.lists[monday].archivedCards, target.collection.lists[monday].archivedCards)
        XCTAssertEqual(result.collection.savedCardIDs, [60, 70])
        XCTAssertEqual(target.collection.lists[monday].cards[0].word, "Old Monday")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeeklyReviewRendersAllStepsAndPreservesSavedRecord
    /// @brief      Verify weekly review renders all steps and preserves saved record
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(defaults.data(forKey: WeeklyReviewStore.key), bytes)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testWeeklyReviewRendersAllStepsAndPreservesSavedRecord() async throws
    {
        let name     = "PlenactTests.WeeklyRender." + UUID().uuidString         /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                           /* Preference store under test */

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

        var baseline: WeeklyReviewRecord?       /* Original state for comparison */

        for step in 0 ... 2
        {
            var record =                                                        /* Record being processed */
                baseline ?? WeeklyReviewRecord(date: .now, calendar: .current)

            record.step = step
            baseline = try WeeklyReviewStore.save(record, replacing: baseline, to: defaults)

            let bytes = defaults.data(forKey: WeeklyReviewStore.key)    /* Stored preference bytes */
            let host  =                                                 /* Synthetic SwiftUI host  */
                UIHostingController(rootView: WeeklyReviewView(calendar: .current, defaults: defaults))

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
                    "plenact-weekly-\(step).png"
                )

            try XCTUnwrap(image.pngData()).write(to: url)
            print("WEEKLY_RENDER=\(url.path)")
            XCTAssertEqual(defaults.data(forKey: WeeklyReviewStore.key), bytes)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayPlanRendersSavedContextAndLivePrioritiesWithoutSourceMutations
    /// @brief      Verify today plan renders saved context and live priorities without source
    ///             mutations
    /// @details    Exercises `DatedPlanningWeek.make`, `access.searchableItems.map`,
    ///             `DailyPlanStore.save`. Checks `XCTAssertEqual(defaults.data(forKey:
    ///             DailyPlanStore.key), saved)`; `XCTAssertEqual(access.library.first,
    ///             originalSource)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTodayPlanRendersSavedContextAndLivePrioritiesWithoutSourceMutations() async throws
    {
        let name     =                                          /* Display or lookup name      */
            "PlenactTests.DailyPlanRender." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let week     = DatedPlanningWeek.make(for: .now)                                /* Synthetic week fixture    */
        let document =                                                                  /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        var library  =                                                                  /* Retained library contents */
            PersonalCollection(title: "On the Table", kind: .list)

        library.lists[0].cards = [
            KanbanCard(
                id: 42, word: "Finish one meaningful step", listTitle: library.title, isTitleChecked: true,
                checklists: [], descriptionOverride: "Keep a little room for the unexpected")
        ]

        let access = PlanningCalendarAccess(                    /* Scoped workspace operations */
            document: document, library: [library], saveWeek:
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
        var plan = DailyPlan(date: .now)                        /* Daily planning record       */

        plan.priorities = access.searchableItems.map(DailyPlanPriority.init)
        plan.intention = "Small steps, with room to breathe"
        plan.constraints = "One focused hour before lunch"
        _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)

        let saved          =                                                    /* Saved state under review */
            defaults.data(forKey: DailyPlanStore.key)
        let originalSource = library                                            /* Original source          */
        let scene          =                                                    /* Owning window scene      */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window         */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window   */
        let host     = UIHostingController(                                     /* Synthetic SwiftUI host   */
            rootView: TodayPlanView(defaults: defaults).environment(\.planningCalendarAccess, access))

        window.rootViewController = host;
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        try await Task.sleep(for: .milliseconds(180))
        host.view.layoutIfNeeded()

        let image =                                                     /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        let url =       /* Temporary fixture file URL */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-today-plan-saved.png"
            )

        try XCTUnwrap(image.pngData()).write(to: url)
        print("DAILY_PLAN_RENDER=\(url.path)")
        XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), saved)
        XCTAssertEqual(access.library.first, originalSource)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testImportantIndicatorUsesCollectionAndCardIdentity
    /// @brief      Verify important indicator uses collection and card identity
    /// @details    Exercises `LibraryImportanceSelection.contains`. Checks
    ///             `XCTAssertTrue(LibraryImportanceSelection.contains(cardID: 7, collectionID:
    ///             owner, data: data))`;
    ///             `XCTAssertFalse(LibraryImportanceSelection.contains(cardID: 7, collectionID:
    ///             other, data: data))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testImportantIndicatorUsesCollectionAndCardIdentity() throws
    {
        let owner = UUID()                                                                      /* Owning collection or Week    */
        let other = UUID()                                                                      /* Independent comparison value */
        let data  =                                                                             /* Encoded record bytes         */
            try JSONEncoder().encode([LibraryRecentItem(collectionID: owner, cardID: 7)])

        XCTAssertTrue(LibraryImportanceSelection.contains(cardID: 7, collectionID: owner, data: data))
        XCTAssertFalse(LibraryImportanceSelection.contains(cardID: 7, collectionID: other, data: data))
        XCTAssertFalse(LibraryImportanceSelection.contains(cardID: 8, collectionID: owner, data: data))
        XCTAssertFalse(LibraryImportanceSelection.contains(cardID: 7, collectionID: owner, data: Data()))

        let cleared =                                           /* Value after clearing choices */
            try JSONEncoder().encode([LibraryRecentItem]())

        XCTAssertFalse(LibraryImportanceSelection.contains(cardID: 7, collectionID: owner, data: cleared))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWholeListMovePreservesContentBookmarksAndCrossBoardLinks
    /// @brief      Verify whole list move preserves content bookmarks and cross board links
    /// @details    Exercises `.linkedCard`, `CrossBoardListMovement.move`, `boards[0].lists.map`.
    ///             Checks `XCTAssertEqual(boards[0].lists.map(\.id), [9])`;
    ///             `XCTAssertEqual(boards[1].lists.count, 2)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testWholeListMovePreservesContentBookmarksAndCrossBoardLinks() throws
    {
        var first =     /* First comparison value */
            KanbanCard(id: 1, word: "Garden plan", listTitle: "Ideas", descriptionOverride:
                "Keep all writing"
            )

        first.displayFormat = .note
        first.checklists = [
            KanbanChecklist(
                title: "Links",
                items: [
                    KanbanChecklistItem(title: "Internal archived card", content: .linkedCard(cardID: 2)),
                    KanbanChecklistItem(title: "Stays on source board", content: .linkedCard(cardID: 99))
                ])
        ]

        let archived =                                                  /* Archived records or state */
            KanbanCard(id: 2, word: "Archived", listTitle: "Ideas")
        var moving   = KanbanList(                                      /* Moving List example       */
            id: 1, title: "Ideas", cards: [first], archivedCards: [archived], newItemPresentation: .note)

        moving.appearance = ItemAppearance(accent: .green)
        moving.subtitleOverride = "Keep list description"

        var source    =                                                 /* Source value for this operation */
            PersonalCollection(title: "Week", kind: .board)
        var remaining =                                                 /* Entries still to process        */
            KanbanCard(id: 99, word: "Remaining", listTitle: "Other")

        remaining.checklists = [
            KanbanChecklist(
                title: "Link", items: [KanbanChecklistItem(title: "Moved note", content: .linkedCard(cardID: 1))])
        ]
        source.lists = [moving, KanbanList(id: 9, title: "Other", cards: [remaining])]
        source.savedCardIDs = [1, 2, 99]

        var target =                                            /* Target under consideration */
            PersonalCollection(title: "Library", kind: .board)

        target.lists = [KanbanList(id: 1, title: "Existing", cards: [first], archivedCards: [archived])]
        target.savedCardIDs = [1]

        var boards = [source, target]           /* Boards lookup entries */
        let moved  =                            /* Item after transfer   */
            try CrossBoardListMovement.move(listID: 1, from: source.id, to: target.id, collections: &boards)

        XCTAssertEqual(boards[0].lists.map(\.id), [9])
        XCTAssertEqual(boards[1].lists.count, 2)
        XCTAssertEqual(moved.title, moving.title)
        XCTAssertNotEqual(moved.id, moving.id)
        XCTAssertEqual(moved.appearance, moving.appearance)
        XCTAssertEqual(moved.subtitleOverride, moving.subtitleOverride)
        XCTAssertEqual(moved.newItemPresentation, .note)

        let note     = try XCTUnwrap(moved.cards.first)                 /* Note content record         */
        let retained = try XCTUnwrap(moved.archivedCards.first)         /* State retained for recovery */

        XCTAssertEqual(note.descriptionOverride, first.descriptionOverride)
        XCTAssertEqual(note.displayFormat, .note)
        XCTAssertNotEqual(note.id, 1)
        XCTAssertNotEqual(retained.id, 2)
        XCTAssertEqual(note.checklists[0].items[0].content, .linkedCard(cardID: retained.id))
        XCTAssertEqual(note.checklists[0].items[0].linkedCollectionID, target.id)
        XCTAssertEqual(note.checklists[0].items[1].content, .linkedCard(cardID: 99))
        XCTAssertEqual(note.checklists[0].items[1].linkedCollectionID, source.id)
        XCTAssertEqual(boards[0].lists[0].cards[0].checklists[0].items[0].content, .linkedCard(cardID: note.id))
        XCTAssertEqual(boards[0].lists[0].cards[0].checklists[0].items[0].linkedCollectionID, target.id)
        XCTAssertEqual(boards[0].savedCardIDs, [99])
        XCTAssertEqual(boards[1].savedCardIDs, [1, note.id, retained.id])

        let roundTrip =                                                                                 /* Round trip */
            try JSONDecoder().decode([PersonalCollection].self, from: JSONEncoder().encode(boards))

        XCTAssertEqual(roundTrip, boards)

        let returned = try CrossBoardListMovement.move(                                 /* Returned comparison fixture */
            listID: moved.id, from: target.id, to: source.id, collections: &boards)

        XCTAssertEqual(returned.cards[0].descriptionOverride, first.descriptionOverride)
        XCTAssertEqual(returned.archivedCards.count, 1)
        XCTAssertEqual(boards[1].lists.count, 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityHistoryRetainsOwnersBoundsAndClearsOnlyShortcuts
    /// @brief      Verify activity history retains owners bounds and clears only shortcuts
    /// @details    Exercises `LibraryRecentStore.remember`, `ActivityRecentStore.remember`,
    ///             `ActivityRecentStore.load`. Checks
    ///             `XCTAssertEqual(ActivityRecentStore.load(from: defaults), [library, week])`;
    ///             `XCTAssertEqual(ActivityRecentStore.load(from: defaults).count, 20)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testActivityHistoryRetainsOwnersBoundsAndClearsOnlyShortcuts() throws
    {
        let suite    = "ActivityTests.\(UUID().uuidString)"     /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let library =                                           /* Retained library contents */
            LibraryRecentItem(collectionID: UUID(), cardID: 1)
        let week    =                                           /* Synthetic week fixture    */
            LibraryRecentItem(collectionID: UUID(), cardID: 1)

        _ = LibraryRecentStore.remember(library, defaults: defaults)

        ActivityRecentStore.remember(week, defaults: defaults)
        ActivityRecentStore.remember(library, defaults: defaults)
        XCTAssertEqual(ActivityRecentStore.load(from: defaults), [library, week])
        for id in 2 ... 30
        {
            ActivityRecentStore.remember(
                LibraryRecentItem(collectionID: week.collectionID, cardID: id), defaults: defaults)
        }

        XCTAssertEqual(ActivityRecentStore.load(from: defaults).count, 20)
        XCTAssertEqual(ActivityRecentStore.load(from: defaults).first?.cardID, 30)
        defaults.set("saved payload", forKey: "SavedFixture")
        ActivityRecentStore.clear(defaults: defaults)
        XCTAssertTrue(ActivityRecentStore.load(from: defaults).isEmpty)
        XCTAssertTrue(LibraryRecentStore.load(from: defaults).isEmpty)
        XCTAssertEqual(defaults.string(forKey: "SavedFixture"), "saved payload")

        _ = LibraryRecentStore.remember(library, defaults: defaults)

        XCTAssertEqual(ActivityRecentStore.load(from: defaults), [library])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryRecentsPersistDeduplicateAndKeepCollectionsSeparate
    /// @brief      Verify library recents persist deduplicate and keep collections separate
    /// @details    Exercises `LibraryRecentStore.remember`, `LibraryRecentStore.load`. Checks
    ///             `XCTAssertEqual(LibraryRecentStore.remember(first, defaults: defaults), [first,
    ///             second])`; `XCTAssertEqual(LibraryRecentStore.load(from: defaults), [first,
    ///             second])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibraryRecentsPersistDeduplicateAndKeepCollectionsSeparate() throws
    {
        let suite    = "LibraryRecentTests.\(UUID().uuidString)"        /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let first  = LibraryRecentItem(collectionID: UUID(), cardID: 1)         /* First comparison value  */
        let second =                                                            /* Second comparison value */
            LibraryRecentItem(collectionID: UUID(), cardID: 1)

        _ = LibraryRecentStore.remember(first, defaults: defaults)
        _ = LibraryRecentStore.remember(second, defaults: defaults)

        XCTAssertEqual(LibraryRecentStore.remember(first, defaults: defaults), [first, second])
        XCTAssertEqual(LibraryRecentStore.load(from: defaults), [first, second])
        for id in 2 ... 12
        {
            _ = LibraryRecentStore.remember(
                LibraryRecentItem(collectionID: first.collectionID, cardID: id), defaults: defaults)
        }

        XCTAssertEqual(LibraryRecentStore.load(from: defaults).count, 8)
        XCTAssertEqual(LibraryRecentStore.load(from: defaults).first?.cardID, 12)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTabletTodayPlanSummaryRendersSavedAndEmptyStatesWithoutWriting
    /// @brief      Verify tablet today plan summary renders saved and empty states without writing
    /// @details    Exercises `DatedPlanningWeek.make`,
    ///             `UIApplication.shared.connectedScenes.compactMap`, `scene.windows.first`. Checks
    ///             `XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), before)`;
    ///             `XCTAssertEqual(opens, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTabletTodayPlanSummaryRendersSavedAndEmptyStatesWithoutWriting() async throws
    {
        let name     = "PlenactTests.TodaySummary." + UUID().uuidString         /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let date  = Date.now                                            /* Date used by this operation */
        let week  = DatedPlanningWeek.make(for: date)                   /* Synthetic week fixture      */
        var table =                                                     /* Table content under review  */
            PersonalCollection(title: "On the Table", kind: .list)

        table.lists[0].cards = [
            KanbanCard(
                id: 0, word: "Finish a meaningful step", listTitle: table.title, isTitleChecked: true, checklists: []),
            KanbanCard(id: 1, word: "Make room for a walk", listTitle: table.title, checklists: []),
            KanbanCard(id: 2, word: "Ideas for later", listTitle: table.title, checklists: [], presentation: .note)
        ]

        let access = PlanningCalendarAccess(                                    /* Scoped workspace operations */
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]), library: [table],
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
        let sources = access.searchableItems                                    /* Source records or files     */
        let scene   =                                                           /* Owning window scene         */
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

        var opens = 0           /* Opens comparison fixture */

        for saved in [false, true]
        {
            if saved
            {
                var plan = DailyPlan(date: date)        /* Daily planning record */

                plan.intention = "A little focus, with room to breathe"
                plan.priorities = sources.map(DailyPlanPriority.init)
                plan.checkIn = DailyCheckIn(
                    focus: plan.priorities.first
                    {
                        $0.title == "Make room for a walk"
                    }, changed: "", savedAt: .now)
                _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)
            }

            let before = defaults.data(forKey: DailyPlanStore.key)      /* State before the operation */
            let host   = UIHostingController(                           /* Synthetic SwiftUI host     */
                rootView: TodayPlanSummaryPanel(
                    date: date, calendar: .current, sources: sources, defaults: defaults, onOpen:
                    {
                        opens += 1
                    }
                ).padding(24).background(Color(.systemGroupedBackground)))

            window.rootViewController = host;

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
                    "plenact-today-summary-\(saved).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("TODAY_SUMMARY_RENDER=\(url.path)")
            XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), before)
        }

        XCTAssertEqual(opens, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDateTimeEditorOpeningDoesNotSaveDraft
    /// @brief      Verify date time editor opening does not save draft
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertEqual(saves, 0)`;
    ///             `XCTAssertGreaterThan(host.view.bounds.height, 0)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDateTimeEditorOpeningDoesNotSaveDraft() async throws
    {
        let scene =                                                                             /* Owning window scene       */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                                /* Prior key window          */
        let window   = UIWindow(windowScene: scene)                                             /* Synthetic scene window    */
        var saves    = 0                                                                        /* Number of requested saves */
        let host     = UIHostingController(                                                     /* Synthetic SwiftUI host    */
            rootView: CardDateEditorSheet(title: "Due date", date: nil, kind: .dateAndTime)
            {
                _, _ in

                saves += 1;

                return true
            })

        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKey()
        }

        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(saves, 0, "Opening a date draft must not create a stored date")
        XCTAssertGreaterThan(host.view.bounds.height, 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekStartMigrationKeepsDatesArchivesBookmarksAndUniqueIDs
    /// @brief      Verify week start migration keeps dates archives bookmarks and unique I ds
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `.linkedCard`. Checks
    ///             `XCTAssertEqual(document.currentWeekKey, "2026-10-05")`;
    ///             `XCTAssertEqual(document.calendar.firstWeekday, 2)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testWeekStartMigrationKeepsDatesArchivesBookmarksAndUniqueIDs() throws
    {
        var sunday = Calendar(identifier: .gregorian)           /* Sunday comparison fixture */

        sunday.timeZone = TimeZone(secondsFromGMT: 0)!
        sunday.firstWeekday = 1

        let today   =                                                           /* Current local day          */
            try XCTUnwrap(PlanningDate.date("2026-10-11", calendar: sunday))
        let earlier =                                                           /* Earlier comparison fixture */
            try XCTUnwrap(PlanningDate.date("2026-10-04", calendar: sunday))
        var first   =                                                           /* First comparison value     */
            DatedPlanningWeek.make(for: earlier, calendar: sunday)
        var second  =                                                           /* Second comparison value    */
            DatedPlanningWeek.make(for: today, calendar: sunday)


        ///
        /// @fcn        PlenactBoardDocumentTests.testWeekStartMigrationKeepsDatesArchivesBookmarksAndUniqueIDs.fill(_:)
        /// @brief      Prepare fill for the enclosing regression test
        /// @details    Supplies the local fixture for week Start Migration Keeps Dates Archives
        ///             Bookmarks And Unique I Ds. Uses `list.makeItem`
        ///
        /// @param[in,out] week  Dated planning week being inspected or saved
        ///
        /// @return     (Void) no return value
        ///
        func fill(_ week: inout DatedPlanningWeek)
        {
            for index in week.collection.lists.indices
            {
                let list = week.collection.lists[index]         /* Synthetic list fixture */
                var card = list.makeItem(                       /* Synthetic card fixture */
                    id: index, title: "\(week.startKey) \(list.title)", description: "Retained body",
                    subtitle: "Retained subtitle")

                card.sectionLayout = CardSectionLayout(order: [.activity, .description], hidden: [.details])
                week.collection.lists[index].cards = [card]
            }
        }


        fill(&first);
        fill(&second)

        let link =                                                                      /* Linked destination reference */
            KanbanChecklistItem(title: "Sunday link", content: .linkedCard(cardID: 0))

        second.collection.lists[1].cards[0].checklists = [KanbanChecklist(title: "Linked", items: [link])]
        first.explicitlySaved = true
        first.collection.lists[2].archivedCards = [
            first.collection.lists[2].makeItem(id: 100, title: "Archived note", presentationOverride: .note)
        ]
        second.collection.savedCardIDs = [0]

        second.collection.lists.append(KanbanList(id: 20, title: "Undated extras", cards: []))

        let before = [first, second].flatMap    /* State before the operation */
        {
            $0.collection.lists.flatMap(\.allCards)
        }

        var document = PlanningCalendarDocument(                                        /* Working calendar document */
            currentWeekKey: second.startKey, firstWeekday: 1, weeks: [first, second])

        try document.changeFirstWeekday(to: 2, now: today)
        XCTAssertEqual(document.currentWeekKey, "2026-10-05")
        XCTAssertEqual(document.calendar.firstWeekday, 2)

        let current = try XCTUnwrap(document.week(for: today))          /* Current operation snapshot */

        XCTAssertEqual(current.list(on: today)?.cards.first?.word, "2026-10-11 Sunday")
        XCTAssertEqual(current.collection.savedCardIDs, Set(current.list(on: today)!.cards.map(\.id)))
        XCTAssertEqual(current.collection.lists.first?.title, "Monday")
        XCTAssertEqual(current.collection.lists[6].title, "Sunday")

        let after = document.weeks.flatMap      /* State after the operation */
        {
            $0.collection.lists.flatMap(\.allCards)
        }

        XCTAssertEqual(Set(after.map(\.word)), Set(before.map(\.word)))
        XCTAssertEqual(after.count, before.count)
        XCTAssertEqual(Set(after.map(\.id)).count, after.count)
        for original in before
        {
            let migrated = try XCTUnwrap(after.first    /* Migrated comparison fixture */
                {
                    $0.word == original.word
                })

            XCTAssertEqual(migrated.descriptionOverride, original.descriptionOverride)
            XCTAssertEqual(migrated.subtitleOverride, original.subtitleOverride)
            XCTAssertEqual(migrated.sectionLayout, original.sectionLayout)
            XCTAssertEqual(migrated.presentation, original.presentation)
        }

        for originalWeek in [first, second]
        {
            for (dateKey, listID) in originalWeek.dayListIDs
            {
                let date    =                                                                   /* Date used by this operation */
                    try XCTUnwrap(PlanningDate.date(dateKey, calendar: sunday))
                let oldList = try XCTUnwrap(originalWeek.collection.lists.first                 /* Old list                    */
                    {
                        $0.id == listID
                    })
                let newList = try XCTUnwrap(document.week(for: date)?.list(on: date))           /* New list                    */

                XCTAssertEqual(newList.cards.map(\.word), oldList.cards.map(\.word))
                XCTAssertEqual(newList.archivedCards.map(\.word), oldList.archivedCards.map(\.word))
            }
        }

        let owner = try XCTUnwrap(document.weeks.first          /* Owning collection or Week */
            {
                $0.id == second.id
            })

        XCTAssertEqual(document.checklistLinkWeeks? [link.id], current.id)
        XCTAssertEqual(owner.startKey, "2026-10-12")
        XCTAssertTrue(owner.collection.lists.contains
            {
                $0.title == "Undated extras"
            })

        let ownerIndex = try XCTUnwrap(document.weeks.firstIndex        /* Owner index  */
            {
                $0.id == owner.id
            })
        let extrasIndex = try XCTUnwrap(                                /* Extras index */
            document.weeks[ownerIndex].collection.lists.firstIndex
            {
                $0.title == "Undated extras"
            })

        document.weeks[ownerIndex].collection.lists[extrasIndex].cards = [
            KanbanCard(id: 0, word: "Imported ID collision", listTitle: "Undated extras")
        ]

        try document.changeFirstWeekday(to: 1, now: today)

        let reunited = try XCTUnwrap(document.week(for: today))         /* Reunited comparison fixture */
        let monday   = try XCTUnwrap(reunited.collection.lists.first    /* Monday comparison fixture   */
            {
                $0.title == "Monday"
            })

        XCTAssertEqual(
            monday.cards.first?.checklists.first?.items.first?.content,
            .linkedCard(cardID: reunited.list(on: today)!.cards[0].id))
        XCTAssertEqual(document.currentWeekKey, "2026-10-11")
        XCTAssertNil(document.checklistLinkWeeks? [link.id])
        XCTAssertEqual(document.week(for: today)?.list(on: today)?.cards.first?.word,
            "2026-10-11 Sunday"
        )

        let encoded = try JSONEncoder().encode(document)        /* Serialized representation */

        XCTAssertEqual(try JSONDecoder().decode(PlanningCalendarDocument.self, from: encoded), document)

        let unchanged = document        /* Unchanged comparison fixture */

        try document.changeFirstWeekday(to: 1, now: today)
        XCTAssertEqual(document, unchanged)
        XCTAssertThrowsError(try document.changeFirstWeekday(to: 4, now: today))
        XCTAssertEqual(document, unchanged)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedTitleTypographyInNativeEditors
    /// @brief      Verify completed Card and Note editors render regular italic grey titles
    /// @details    Checks `actual.getRed`, `expected.getRed` and `a` against the expected outcome
    ///
    /// @return     (Void) validates native fonts, preserved unfinished styling, and dark-mode
    ///             contrast
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletedTitleTypographyInNativeEditors() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: VStack
        {
            TextField("Card", text: .constant("Completed card"))
                .completedItemTitle(true, font: .title2.bold(), color: .red)
            TextField("Note", text: .constant("Completed note"))
                .completedItemTitle(true, font: .largeTitle.bold(), color: .red)
            TextField("Open", text: .constant("Open card"))
                .completedItemTitle(false, font: .title2.bold(), color: .red)
        })
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        host.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))

        ///
        /// @fcn        PlenactBoardDocumentTests.testCompletedTitleTypographyInNativeEditors.fields(_:)
        /// @brief      Collect native text fields from the hosted editors
        /// @details    Uses `view.subviews.flatMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UITextField]) mounted editor fields
        ///
        func fields(_ view: UIView) -> [UITextField]
        {
            (view as? UITextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testCompletedTitleTypographyInNativeEditors.assertColor(_:_:)
        /// @brief      Compare rendered colors in a common RGB space
        /// @details    Uses `actual.getRed` and `expected.getRed`
        ///
        /// @param[in]  actual    Actual (UIColor?)
        /// @param[in]  expected  Expected (UIColor)
        ///
        /// @return     (Void) No return value
        ///
        /// @throws     Propagates errors from the throwing calls in assertColor
        ///
        func assertColor(_ actual: UIColor?, _ expected: UIColor) throws
        {
            let actual = try XCTUnwrap(actual)
            var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
            var er: CGFloat = 0, eg: CGFloat = 0, eb: CGFloat = 0, ea: CGFloat = 0
            XCTAssertTrue(actual.getRed(&ar, green: &ag, blue: &ab, alpha: &aa))
            XCTAssertTrue(expected.getRed(&er, green: &eg, blue: &eb, alpha: &ea))
            for (a, e) in zip([ar, ag, ab, aa], [er, eg, eb, ea])
            {
                XCTAssertEqual(a, e, accuracy: 0.001)
            }
        }


        let editors = fields(host.view)
        let card = try XCTUnwrap(editors.first(where: { $0.text == "Completed card" }))
        let note = try XCTUnwrap(editors.first(where: { $0.text == "Completed note" }))
        let open = try XCTUnwrap(editors.first(where: { $0.text == "Open card" }))
        for editor in [card, note]
        {
            let font = try XCTUnwrap(editor.font)
            XCTAssertTrue(font.fontDescriptor.symbolicTraits.contains(.traitItalic))
            XCTAssertFalse(font.fontDescriptor.symbolicTraits.contains(.traitBold))
            try assertColor(editor.textColor?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)), .darkGray)
        }
        XCTAssertGreaterThan(try XCTUnwrap(note.font).pointSize, try XCTUnwrap(card.font).pointSize)
        XCTAssertTrue(try XCTUnwrap(open.font).fontDescriptor.symbolicTraits.contains(.traitBold))
        XCTAssertFalse(try XCTUnwrap(open.font).fontDescriptor.symbolicTraits.contains(.traitItalic))
        host.overrideUserInterfaceStyle = .dark
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        try assertColor(card.textColor?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)), .lightGray)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusCompletionUndoRestoresNewestFirstWithoutReplacingContent
    /// @brief      Restore queued Focus completions by exact owner and retain intervening edits
    /// @details    Checks that `history.entries.isEmpty` is true
    ///
    /// @return     (Void) validates Card/Note restoration, stacking, expiry, and stale/locked
    ///             rejection
    ///
    func testFocusCompletionUndoRestoresNewestFirstWithoutReplacingContent()
    {
        let card = KanbanCard(id: 1, word: "Card", listTitle: "Monday", isTitleChecked: true,
                              createdAt: Date(timeIntervalSince1970: 100))
        let note = KanbanCard(id: 2, word: "Note", listTitle: "Monday", isTitleChecked: true,
                              presentation: .note, createdAt: Date(timeIntervalSince1970: 101))
        let other = card.replacingLocation(id: 1, listTitle: "Tuesday")
        var lists = [KanbanList(id: 10, title: "Monday", cards: [card, note]),
                     KanbanList(id: 11, title: "Tuesday", cards: [other])]
        var history = FocusCompletionUndoHistory()
        history.record(card, listID: 10)
        history.record(other, listID: 11)
        history.record(note, listID: 10)
        XCTAssertEqual(history.entries.last?.presentation, .note)
        lists[0].cards[1].word = "Edited note"
        XCTAssertTrue(history.undo(in: &lists))
        XCTAssertFalse(lists[0].cards[1].isTitleChecked)
        XCTAssertEqual(lists[0].cards[1].word, "Edited note")
        XCTAssertTrue(lists[0].cards[0].isTitleChecked)
        XCTAssertTrue(lists[1].cards[0].isTitleChecked)
        XCTAssertEqual(history.entries.count, 2)
        XCTAssertTrue(history.undo(in: &lists))
        XCTAssertFalse(lists[1].cards[0].isTitleChecked)
        XCTAssertTrue(lists[0].cards[0].isTitleChecked)
        XCTAssertTrue(history.undo(in: &lists))
        XCTAssertFalse(lists[0].cards[0].isTitleChecked)
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertFalse(history.undo(in: &lists))

        lists[0].cards[0].isTitleChecked = true
        history.record(lists[0].cards[0], listID: 10)
        lists[0].cards[0].isEditingLocked = true
        XCTAssertFalse(history.undo(in: &lists))
        XCTAssertEqual(history.entries.count, 1)
        lists[0].cards[0].isEditingLocked = false
        lists[0].cards[0] = lists[0].cards[0].replacingLocation(id: 1, listTitle: "Monday",
                                                            creationDate: Date(timeIntervalSince1970: 999))
        XCTAssertFalse(history.undo(in: &lists), "Reused IDs must not restore a different item")
        history.expire()
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertTrue(lists[0].cards[0].isTitleChecked, "Expiry retains the saved completion")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityCompletionAndUndoPreserveLiveContent
    /// @brief      Complete and restore a Due soon card without reverting unrelated edits
    /// @details    Checks `ActivityFocusSelection.isDueSoon`, `completed.cards` and
    ///             `original.cards` against the expected outcome
    ///
    /// @return     (Void) validates eligibility, owner isolation, and locked/archive rejection
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testActivityCompletionAndUndoPreserveLiveContent() throws
    {
        let calendar = planningTestCalendar()
        let now = try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar))
        let card = KanbanCard(id: 1, word: "Due item", listTitle: "Plans", dueDate: now)
        let original = KanbanList(id: 2, title: "Plans", cards: [card])
        XCTAssertTrue(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))
        var completed = try XCTUnwrap(ActivityCardCompletion.updatedList(original, cardID: 1, checked: true))
        XCTAssertTrue(completed.cards[0].isTitleChecked)
        XCTAssertEqual(completed.cards[0].dueDate, card.dueDate)
        XCTAssertEqual(completed.cards[0].word, card.word)
        XCTAssertFalse(original.cards[0].isTitleChecked,
            "Preparing a save must not mutate the original owner"
        )
        XCTAssertFalse(ActivityFocusSelection.isDueSoon(completed.cards[0], now: now, calendar: calendar))

        completed.cards[0].word = "Edited during Undo window"
        let restored = try XCTUnwrap(ActivityCardCompletion.updatedList(completed, cardID: 1, checked: false))
        XCTAssertFalse(restored.cards[0].isTitleChecked)
        XCTAssertEqual(restored.cards[0].word, "Edited during Undo window")
        XCTAssertEqual(restored.cards[0].dueDate, card.dueDate)
        XCTAssertTrue(ActivityFocusSelection.isDueSoon(restored.cards[0], now: now, calendar: calendar))

        var locked = original
        locked.cards[0].isEditingLocked = true
        XCTAssertNil(ActivityCardCompletion.updatedList(locked, cardID: 1, checked: true))
        var archived = original
        archived.isArchived = true
        XCTAssertNil(ActivityCardCompletion.updatedList(archived, cardID: 1, checked: true))
        XCTAssertNil(ActivityCardCompletion.updatedList(original, cardID: -1, checked: true))
        let divider = KanbanList(id: 3, title: "Plans", cards: [KanbanCard(id: 1, word: "---", listTitle:
            "Plans", isDivider: true)])
        XCTAssertNil(ActivityCardCompletion.updatedList(divider, cardID: 1, checked: true))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityPreviewLimits
    /// @brief      Verify activity preview limits
    /// @details    Checks `ActivityPreview.allCases.map`, `ActivityPreview.five.visible` and
    ///             `ActivityPreview.all.visible` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testActivityPreviewLimits()
    {
        XCTAssertEqual(ActivityPreview.allCases.map { $0.visible(32) }, [3, 5, 7, 10, 32])
        XCTAssertEqual(32 - ActivityPreview.five.visible(32), 27)
        XCTAssertEqual(ActivityPreview.five.visible(2), 2)
        XCTAssertEqual(ActivityPreview.all.visible(0), 0)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityMorningSeparatesPassedTimesFromDateOnly
    /// @brief      Verify activity morning separates passed times from date only
    /// @details    Checks `group` and `ActivityFocusSelection.dueReason` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testActivityMorningSeparatesPassedTimesFromDateOnly() throws
    {
        let calendar = planningTestCalendar()
        let day = try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar))
        let now = day.addingTimeInterval(6 * 3600 + 36 * 60)
        var card = KanbanCard(id: 1, word: "Wake", listTitle: "Monday", dueDate: day.addingTimeInterval(4.5 * 3600))
        card.dueDateKind = .dateAndTime

        ///
        /// @fcn        PlenactBoardDocumentTests.testActivityMorningSeparatesPassedTimesFromDateOnly.group
        /// @brief      Resolve group
        /// @details    Returns `ActivityFocusSelection.dueGroup(card, now: now, calendar:
        ///             calendar)`
        ///
        /// @return     (ActivityFocus?) group when available
        ///
        func group() -> ActivityFocus? {
            ActivityFocusSelection.dueGroup(card, now: now, calendar: calendar)
        }


        XCTAssertEqual(group(), .stillOpen)
        card.isTitleChecked = true
        XCTAssertNil(group())
        card.isTitleChecked = false
        card.dueDateKind = .date
        XCTAssertEqual(group(), .dueSoon)
        XCTAssertTrue(ActivityFocusSelection.dueReason(card, now: now, calendar: calendar).hasPrefix("Due today"))
        card.dueDateKind = .time
        XCTAssertNil(group())
        card.dueDateKind = .dateAndTime
        card.dueDate = now
        XCTAssertEqual(group(), .dueSoon)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityDueSoonExcludesOverdueCompletedUndatedAndLaterItems
    /// @brief      Verify activity due soon excludes overdue completed undated and later items
    /// @details    Checks `ActivityFocusSelection.isDueSoon`, `ActivityFocusSelection.dueGroup` and
    ///             `ActivityFocusSelection.dueReason` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testActivityDueSoonExcludesOverdueCompletedUndatedAndLaterItems() throws
    {
        let calendar  = planningTestCalendar()                                          /* Date calculation calendar    */
        let now       =                                                                 /* Current reference instant    */
            try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar)).addingTimeInterval(12 * 3600)
        let yesterday =                                                                 /* Yesterday comparison fixture */
            try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: now))
        var card      =                                                                 /* Synthetic card fixture       */
            KanbanCard(id: 1, word: "Garden", listTitle: "Plans", dueDate: yesterday)

        XCTAssertFalse(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))
        XCTAssertEqual(ActivityFocusSelection.dueGroup(card, now: now, calendar: calendar), .stillOpen)
        XCTAssertTrue(ActivityFocusSelection.dueReason(card, now: now, calendar: calendar).hasPrefix(
            "Still open"
        ))

        card.dueDate = now

        XCTAssertTrue(ActivityFocusSelection.dueReason(card, now: now, calendar: calendar).hasPrefix(
            "Due today"
        ))

        card.dueDate = calendar.date(byAdding: .day, value: 6, to: now)

        XCTAssertTrue(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))

        card.dueDate = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now))

        XCTAssertFalse(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))

        card.dueDate = yesterday
        card.isTitleChecked = true

        XCTAssertFalse(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))

        card.isTitleChecked = false
        card.dueDateKind = .time

        XCTAssertFalse(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))

        card.dueDateKind = .date
        card.displayFormat = .divider

        XCTAssertFalse(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))

        card.displayFormat = .card
        card.dueDate = nil

        XCTAssertFalse(ActivityFocusSelection.isDueSoon(card, now: now, calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCrossBoardCardMoveRoundTripPreservesContentAndBookmark
    /// @brief      Verify cross board card move round trip preserves content and bookmark
    /// @details    Exercises `CrossBoardCardMovement.move`, `original.replacingLocation`,
    ///             `collections[0].savedCardIDs.contains`. Checks `XCTAssertEqual(moved,
    ///             original.replacingLocation(id: original.id, listTitle: "Ideas"))`;
    ///             `XCTAssertTrue(week[0].cards.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCrossBoardCardMoveRoundTripPreservesContentAndBookmark() throws
    {
        let original = SampleData.lists[0].cards[0]                     /* Baseline before changes   */
        var week     =                                                  /* Synthetic week fixture    */
            [KanbanList(id: 10, title: "Monday", cards: [original])]
        var library  =                                                  /* Retained library contents */
            PersonalCollection(title: "Ideas", kind: .list)

        library.lists = [KanbanList(id: 20, title: "Ideas", cards: [])]

        var collections     = [library]         /* Retained personal collections */
        var saved: Set<Int> = [original.id]     /* Saved state under review      */

        try CrossBoardCardMovement.move(
            original, from: nil,
            to: CardMoveDestination(collectionID: library.id, listID: 20, title: "Ideas", group:
                "Library"
            ),
            week: &week, collections: &collections, saved: &saved)

        let moved = try XCTUnwrap(collections[0].lists[0].cards.first)          /* Item after transfer */

        XCTAssertEqual(moved, original.replacingLocation(id: original.id, listTitle: "Ideas"))
        XCTAssertTrue(week[0].cards.isEmpty)
        XCTAssertTrue(saved.isEmpty)
        XCTAssertTrue(collections[0].savedCardIDs.contains(moved.id))
        try CrossBoardCardMovement.move(
            moved, from: library.id,
            to: CardMoveDestination(collectionID: nil, listID: 10, title: "Monday", group: "Week"),
            week: &week, collections: &collections, saved: &saved)
        XCTAssertEqual(week[0].cards.first, original.replacingLocation(id: original.id, listTitle:
            "Monday"
        ))
        XCTAssertTrue(collections[0].lists[0].cards.isEmpty)
        XCTAssertTrue(collections[0].savedCardIDs.isEmpty)
        XCTAssertTrue(saved.contains(original.id))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryDirectoryNoteDestinationPrefersMostRecentlyOpenedList
    /// @brief      Resolve the Library New Note target without moving or changing collections
    /// @details    Prefer a retained recent List, fall back to the first visible active List, and
    ///             return no destination when Library has no active Lists
    ///
    /// @return     (Void) records destination selection assertion failures
    ///
    func testLibraryDirectoryNoteDestinationPrefersMostRecentlyOpenedList()
    {
        let first  = PersonalCollection(title: "First ideas", kind: .list)      /* First value in the comparison  */
        let recent = PersonalCollection(title: "Recent ideas", kind: .list)     /* Most recent activity entry     */
        let board  = PersonalCollection(title: "Projects", kind: .board)        /* Board state under verification */

        XCTAssertEqual(

            BoardListsView.resolveNoteDestination(
                mostRecentlyOpenedListID: recent.id,
                collections: [first, recent, board],
                visibleCollections: [first, board]
            ),
            recent
        )

        XCTAssertEqual(

            BoardListsView.resolveNoteDestination(
                mostRecentlyOpenedListID: UUID(),
                collections: [first, recent, board],
                visibleCollections: [board, first]
            ),
            first
        )

        XCTAssertNil(
            BoardListsView.resolveNoteDestination(
                mostRecentlyOpenedListID: nil,
                collections: [board],
                visibleCollections: [board]
            )
        )
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPermanentCardDeletionIncludesArchivesAndRemovesOnlyOwningBookmarks
    /// @brief      Remove retained card records without affecting other Board-local identities
    /// @details    Exercises an archived list and keeps an independent collection with an equal
    ///             card ID
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    func testPermanentCardDeletionIncludesArchivesAndRemovesOnlyOwningBookmarks()
    {
        let card = KanbanCard(                                                  /* Synthetic card fixture */
            id: 12, word: "Synthetic", listTitle: "Retained", checklists: [])           /* Card value under verification    */
        var archivedList = KanbanList(                                          /* Archived list          */
            id: 3, title: "Retained", cards: [], archivedCards: [card])         /* List containing archived records */

        archivedList.isArchived = true

        var snapshot = [        /* Working state snapshot */
            archivedList,
            KanbanList(
                id: 4, title: "Other",
                cards: [                                                                        /* Persisted snapshot under verification */
                    KanbanCard(id: 13, word: "Keep", listTitle: "Other", checklists: [])
                ])
        ]
        let independent         = [archivedList]        /* Independent archived List set        */
        let independentCards = independent[0].archivedCards // List initialization normalizes display defaults.
        var bookmarks: Set<Int> = [12, 13]              /* Saved-card bookmarks before deletion */

        BoardContentDeletion.card(12, in: &snapshot, savedCardIDs: &bookmarks)

        XCTAssertTrue(snapshot[0].allCards.isEmpty)
        XCTAssertEqual(snapshot[1].cards.map(\.id), [13])
        XCTAssertEqual(bookmarks, [13])
        XCTAssertEqual(independent[0].archivedCards, independentCards)

        BoardContentDeletion.card(12, in: &snapshot, savedCardIDs: &bookmarks)

        XCTAssertEqual(bookmarks, [13])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalBoardArchiveFailureKeepsMemoryAndSavedSnapshotActive
    /// @brief      Reject an unencodable archive without publishing a new collection state
    /// @details    An infinite card date forces encoding failure; memory and the saved Board stay
    ///             active
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Fixture setup or initial checked-save failures
    ///
    func testPersonalBoardArchiveFailureKeepsMemoryAndSavedSnapshotActive() throws
    {
        let suite    = "Plenact.ArchiveCommitTests.\(UUID().uuidString)"        /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        let board = PersonalCollection(title: "Project", kind: .board)          /* Board state under verification */

        try PersonalCollectionStore.saveChecked([board], to: defaults)

        var draft       = board                                         /* Uncommitted draft under test */
        var invalidCard = KanbanCard(                                   /* Invalid card                 */
            id: 1, word: "Unsaved", listTitle: draft.lists[0].title)    /* Unsupported Card fixture     */

        invalidCard.dueDate = Date(timeIntervalSinceReferenceDate: .infinity)
        draft.lists[0].cards = [invalidCard]

        var collections = [draft]       /* Saved personal-collection state */

        XCTAssertThrowsError(
            collections = try PersonalCollectionStore.archiveBoard(id: draft.id, in: collections, to: defaults)
        )
        XCTAssertEqual(collections, [draft])
        XCTAssertTrue(collections[0].isActive)
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), [board])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalBoardArchiveRejectsMissingBoardWithoutChangingSavedData
    /// @brief      Preserve saved collections when the requested Board ID is absent
    /// @details    Attempts archive with an unrelated UUID and compares the original stored
    ///             collection
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Fixture setup or initial checked-save failures
    ///
    func testPersonalBoardArchiveRejectsMissingBoardWithoutChangingSavedData() throws
    {
        let suite    = "Plenact.ArchiveCommitTests.\(UUID().uuidString)"        /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        let board = PersonalCollection(title: "Project", kind: .board)          /* Board state under verification */

        try PersonalCollectionStore.saveChecked([board], to: defaults)

        XCTAssertThrowsError(try PersonalCollectionStore.archiveBoard(id: UUID(), in: [board], to: defaults))
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), [board])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testAPIActivityEndsAfterSuccessFailureAndCancellation
    /// @brief      Balance activity tracking across synthetic API outcomes
    /// @details    An ephemeral intercepted session returns success, timeout, or cancellation
    ///             without networking
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Fixture unwrap/client setup failures or unexpected error types
    ///
    @MainActor
    func testAPIActivityEndsAfterSuccessFailureAndCancellation() async throws
    {
        let configuration = URLSessionConfiguration.ephemeral           /* API client configuration */

        configuration.protocolClasses = [ActivityTestURLProtocol.self]

        let session = URLSession(configuration: configuration)          /* Local API session state */

        defer
        {
            session.invalidateAndCancel()
        }


        for outcome in ["success", "timeout", "cancelled"]
        {
            let initialCount = DatabaseActivity.shared.operations.count                                 /* Initial request count       */
            let url          = try XCTUnwrap(URL(string: "https://\(outcome).example.test/"))           /* URL fixture for the request */
            let client       = try PlenactAPIClient(baseURL: url, session: session)                     /* In-process API client       */

            do
            {
                let users = try await client.directory(token: "synthetic-test-token")           /* Synthetic directory users */

                XCTAssertEqual(outcome, "success")
                XCTAssertTrue(users.isEmpty)
            }
            catch
            {
                let error = try XCTUnwrap(error as? URLError)           /* Captured operation error */

                XCTAssertEqual(error.code, outcome == "timeout" ? .timedOut : .cancelled)
            }


            XCTAssertEqual(DatabaseActivity.shared.operations.count, initialCount)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDatabaseActivityKeepsSpinnerUntilAllOperationsFinish
    /// @brief      Keep activity visible until the last tracked operation ends
    /// @details    Checks message handoff and harmless repeated completion of the first operation
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    @MainActor
    func testDatabaseActivityKeepsSpinnerUntilAllOperationsFinish()
    {
        let activity = DatabaseActivity()                                       /* Captured activity event      */
        let save     = activity.begin("Saving Board...")                        /* Save operation under test    */
        let refresh  = activity.begin("Synchronizing shared database...")       /* Refresh operation under test */

        XCTAssertTrue(activity.isWorking)
        XCTAssertEqual(activity.message, "Saving Board...")

        activity.end(save)

        XCTAssertTrue(activity.isWorking)
        XCTAssertEqual(activity.message, "Synchronizing shared database...")

        activity.end(save)

        XCTAssertTrue(activity.isWorking)

        activity.end(refresh)

        XCTAssertFalse(activity.isWorking)
        XCTAssertNil(activity.message)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDatabaseActivityErrorsRemainUntilDismissed
    /// @brief      Retain a reported error after activity finishes
    /// @details    Checks that only explicit dismissal clears the error message
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    @MainActor
    func testDatabaseActivityErrorsRemainUntilDismissed()
    {
        let activity  = DatabaseActivity()                      /* Captured activity event */
        let operation = activity.begin("Saving Board...")       /* Pending save operation  */

        activity.report("Could not save the Board.")
        activity.end(operation)

        XCTAssertFalse(activity.isWorking)
        XCTAssertEqual(activity.errorMessage, "Could not save the Board.")

        activity.dismissError()

        XCTAssertNil(activity.errorMessage)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRecentSearchesAreOrderedDeduplicatedAndClearable
    /// @brief      Verify recent-search normalization, ordering, capacity, and explicit clearing
    /// @details    Uses isolated preferences and checks case-insensitive deduplication and the
    ///             ten-entry limit
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Preference-suite unwrap failures
    ///
    func testRecentSearchesAreOrderedDeduplicatedAndClearable() throws
    {
        let suite    = "Plenact.SearchTests.\(UUID().uuidString)"       /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))    /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        RecentSearchStore.remember("  Monday  ", in: defaults)
        RecentSearchStore.remember("Work", in: defaults)

        XCTAssertEqual(RecentSearchStore.remember("monday", in: defaults), ["monday", "Work"])
        XCTAssertEqual(RecentSearchStore.remember("  ", in: defaults), ["monday", "Work"])

        for index in 0 ..< 12
        {
            RecentSearchStore.remember("Search \(index)", in: defaults)
        }


        XCTAssertEqual(RecentSearchStore.load(from: defaults).count, 10)
        XCTAssertEqual(RecentSearchStore.load(from: defaults).first, "Search 11")

        RecentSearchStore.clear(in: defaults)

        XCTAssertTrue(RecentSearchStore.load(from: defaults).isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLastViewedListResolvesSavedSelectionAndFallbacks
    /// @brief      Resolve saved list identity against current active lists
    /// @details    Checks saved preference priority, a missing saved target, and an empty workspace
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Preference-suite unwrap failures
    ///
    func testLastViewedListResolvesSavedSelectionAndFallbacks() throws
    {
        let suite    = "Plenact.LastViewedListTests.\(UUID().uuidString)"       /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        let lists = [           /* Ordered List records */
            KanbanList(id: 4, title: "Week", cards: []), KanbanList(id: 9, title: "Shopping", cards: [])
        ]       /* Board lists under verification */

        LastViewedListStore.save(9, to: defaults)

        XCTAssertEqual(LastViewedListStore.resolve(in: lists, fallback: 4, from: defaults), 9)
        XCTAssertEqual(LastViewedListStore.resolve(in: [lists[0]], fallback: nil, from: defaults), 4)
        XCTAssertEqual(LastViewedListStore.resolve(in: [], fallback: nil, from: defaults), nil)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalCollectionBookmarksResolveActiveRecordsWithScopedIdentity
    /// @brief      Resolve personal bookmarks without crossing collection-local identity boundaries
    /// @details    Excludes stale IDs, dividers, archived lists, and archived collections
    ///
    /// @return     (Void) records assertion failures for personal Saved-row resolution
    ///
    func testPersonalCollectionBookmarksResolveActiveRecordsWithScopedIdentity()
    {
        var first     = PersonalCollection(title: "First", kind: .list)                 /* First independent collection */
        let firstCard = KanbanCard(                                                     /* First card                   */
            id: 1, word: "First item", listTitle: "First", checklists: [])      /* Active bookmark              */
        let divider = KanbanCard(                                                       /* Structural section divider   */
            id: 2, word: "—", listTitle: "First", isDivider: true, checklists: [])      /* Non-bookmarkable separator   */

        first.lists[0].cards = [firstCard, divider]

        var archivedList = KanbanList(          /* Archived list */
            id: 1, title: "Archived",
            cards: [
                KanbanCard(id: 3, word: "Archived item", listTitle: "Archived", checklists: [])
            ])

        archivedList.isArchived = true

        first.lists.append(archivedList)

        first.savedCardIDs = [1, 2, 3, 99]

        var second = PersonalCollection(title: "Second", kind: .list)           /* Another collection may reuse card ID */

        second.lists[0].cards = [KanbanCard(id: 1, word: "Second item", listTitle: "Second", checklists: [])]
        second.savedCardIDs = [1]

        let firstResult  = first.bookmarkedCards        /* First result  */
        let secondResult = second.bookmarkedCards       /* Second result */

        XCTAssertEqual(firstResult.map(\.card.word), ["First item"])
        XCTAssertEqual(firstResult.first?.collectionID, first.id)
        XCTAssertEqual(firstResult.first?.listID, first.lists[0].id)
        XCTAssertEqual(secondResult.map(\.card.word), ["Second item"])
        XCTAssertNotEqual(firstResult.first?.id, secondResult.first?.id)

        first.isArchived = true

        XCTAssertTrue(first.bookmarkedCards.isEmpty)
    }
}


/// @section Purpose
///     Keep creation recency owner-qualified, bounded, and independent of source content
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCreatedActivityRecentsKeepOwnersOrderAndBound
    /// @brief      Batch-created Cards and Notes lead history without duplicating opened identities
    /// @details    Checks `ActivityRecentStore.load`, `items.count` and `items.map` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference creation fails
    ///
    func testCreatedActivityRecentsKeepOwnersOrderAndBound() throws
    {
        let suite = "CreationRecents.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let firstOwner = UUID(), secondOwner = UUID()
        let older = LibraryRecentItem(collectionID: secondOwner, cardID: 1)
        ActivityRecentStore.remember(older, defaults: defaults)
        let cards = (1...25).map { KanbanCard(id: $0, word: "Card \($0)", listTitle: "Day") }
        ActivityRecentStore.rememberCreated(Array(cards.prefix(2)), ownerID: firstOwner, defaults: defaults)
        XCTAssertEqual(ActivityRecentStore.load(from: defaults), [
            LibraryRecentItem(collectionID: firstOwner, cardID: 2),
            LibraryRecentItem(collectionID: firstOwner, cardID: 1), older])
        ActivityRecentStore.rememberCreated([cards[1]], ownerID: firstOwner, defaults: defaults)
        XCTAssertEqual(ActivityRecentStore.load(from: defaults).count, 3)
        ActivityRecentStore.rememberCreated(cards, ownerID: firstOwner, defaults: defaults)
        let items = ActivityRecentStore.load(from: defaults)
        XCTAssertEqual(items.count, 20)
        XCTAssertEqual(items.map(\.cardID), Array((6...25).reversed()))
        let before = defaults.data(forKey: ActivityRecentStore.key)
        ActivityRecentStore.rememberCreated([], ownerID: firstOwner, defaults: defaults)
        ActivityRecentStore.rememberCreated(cards, ownerID: nil, defaults: defaults)
        XCTAssertEqual(defaults.data(forKey: ActivityRecentStore.key), before)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCreatedActivityRecentsIgnoreRetainedArchivedAndDividerRecords
    /// @brief      Bulk applications record only new active content; discarded Notes leave no
    ///             shortcut
    /// @details    Checks `ActivityRecentStore.load` and `previous.lists` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic owner or preference fixture creation fails
    ///
    func testCreatedActivityRecentsIgnoreRetainedArchivedAndDividerRecords() throws
    {
        let suite = "CreationRecents.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var previous = PersonalCollection(title: "Plans", kind: .list)
        let original = KanbanCard(id: 1, word: "Existing", listTitle: "Plans",
            createdAt: Date(timeIntervalSince1970: 100))
        var archived = KanbanCard(id: 2, word: "Archived", listTitle: "Plans")
        archived.presentation = .note
        previous.lists[0].cards = [original]
        previous.lists[0].archivedCards = [archived]
        let baselineCards = previous.lists[0].cards
        var updated = previous
        var note = KanbanCard(id: 3, word: "New Note", listTitle: "Plans")
        note.presentation = .note
        updated.lists[0].cards.append(contentsOf: [archived, note,
            KanbanCard(id: 4, word: "---", listTitle: "Plans")])
        let weekID = UUID()
        ActivityRecentStore.rememberCreated(in: updated, replacing: previous,
            ownerID: weekID, defaults: defaults)
        let expected = LibraryRecentItem(collectionID: weekID, cardID: note.id)
        XCTAssertEqual(ActivityRecentStore.load(from: defaults), [expected])
        let replacement = KanbanCard(id: original.id, word: "Replacement", listTitle: "Plans",
            createdAt: Date(timeIntervalSince1970: 200))
        updated.lists[0].cards[0] = replacement
        ActivityRecentStore.rememberCreated(in: updated, replacing: previous,
            ownerID: weekID, defaults: defaults)
        XCTAssertEqual(Set(ActivityRecentStore.load(from: defaults).map(\.cardID)), [1, 3])
        ActivityRecentStore.forget(expected, defaults: defaults)
        XCTAssertEqual(ActivityRecentStore.load(from: defaults).map(\.cardID), [1])
        XCTAssertEqual(previous.lists[0].cards, baselineCards)
    }
}


#if DEBUG
///
/// Hosted calendar
///
/// @section    Purpose
///     Present the calendar under test and track its presentation state
///
@MainActor
private final class HostedCalendar {
    var editor: CardDateEditorSheet?
}


///
/// Card date dismiss probe
///
/// @section    Purpose
///     Observe when the Card date editor dismisses
///
private struct CardDateDismissProbe: View
{
    let controls: HostedCalendar
    let date: Date
    let kind: CardDateKind
    let opposite: Date?
    let onSave: (Date?, CardDateKind) -> Bool
    @State private var presented = true

    ///
    /// @fcn        CardDateDismissProbe.body
    /// @brief      Build the card date dismiss probe interface
    /// @details    Includes “Parent” in the rendered content
    ///
    /// @return     (some View) card date dismiss probe content
    ///
    var body: some View
    {
        Text("Parent")
            .sheet(isPresented: $presented)
            {
                configuredEditor
            }
    }

    ///
    /// @fcn        CardDateDismissProbe.configuredEditor
    /// @brief      Resolve configured editor for CardDateDismissProbe
    /// @details    Sets `sheet` and `sheet.onCalendarReady` before returning
    ///
    /// @return     (CardDateEditorSheet) configured editor
    ///
    private var configuredEditor: CardDateEditorSheet {
        var sheet = CardDateEditorSheet(title: "Start date", date: date, kind: kind,
            oppositeDate: opposite, oppositeKind: .date, onSave: onSave)
        sheet.onCalendarReady = { [weak controls] editor in controls?.editor = editor }
        return sheet
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCardDateSelectionSavesAndDismissesOnlyAfterAcceptance
    /// @brief      Verify card date selection saves and dismisses only after acceptance
    /// @details    Checks that `saves.isEmpty` is true and `host.presentedViewController` is
    ///             present
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCardDateSelectionSavesAndDismissesOnlyAfterAcceptance() async throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let initial = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9)))
        let selected = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: initial))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer
        {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        for (kind, accepts, invalid) in [(CardDateKind.date, true, false), (.dateAndTime, true, false),
                                        (.date, false, false), (.date, true, true)]
        {
            var saves: [(Date?, CardDateKind)] = []
            let controls = HostedCalendar()
            let host = UIHostingController(rootView: CardDateDismissProbe(controls: controls, date: initial, kind: kind,
                opposite: invalid ? initial : nil, onSave: { date, kind in
                    saves.append((date, kind))
                    return accepts
                }).environment(\.calendar, calendar))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(400))
            let editor = try XCTUnwrap(controls.editor)
            editor.selectCalendarDay(initial)
            editor.selectCalendarDay(selected)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertTrue(saves.isEmpty, "Calendar selection only edits the draft")
            XCTAssertNotNil(host.presentedViewController)
            editor.confirmSelection()
            try await Task.sleep(for: .milliseconds(400))
            XCTAssertEqual(saves.count, invalid ? 0 : 1)
            if !invalid
            {
                XCTAssertEqual(saves.first?.0, kind.normalized(selected, calendar: calendar))
                XCTAssertEqual(saves.first?.1, kind)
            }
            if accepts && !invalid
            {
                for _ in 0..<15
                {
                    if host.presentedViewController == nil { break }
                    try await Task.sleep(for: .milliseconds(100))
                }
            }
            XCTAssertEqual(host.presentedViewController == nil, accepts && !invalid)
            if invalid {
                editor.cancelSelection()
                for _ in 0..<20 {
                    if host.presentedViewController == nil { break }
                    try await Task.sleep(for: .milliseconds(100))
                }
                XCTAssertNil(host.presentedViewController)
                XCTAssertTrue(saves.isEmpty)
            }
            controls.editor = nil
            host.dismiss(animated: false)
            window.rootViewController = nil
        }
    }
}
#endif

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSavedActivitySortCombinesCreationEditsAndBookmarkTimeWithStableUnknowns
    /// @brief      Verify saved activity sort combines creation edits and bookmark time with stable
    ///             unknowns
    /// @details    Checks `result.map` and `older.editHistory?.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testSavedActivitySortCombinesCreationEditsAndBookmarkTimeWithStableUnknowns()
    {
        let owner = UUID()
        var older = KanbanCard(id: 1, word: "Edited", listTitle: "Ideas", createdAt: Date(timeIntervalSince1970: 10))
        older.editHistory = [CardEditRecord(id: UUID(), timestamp: Date(timeIntervalSince1970: 50), changes: [])]
        let newer = KanbanCard(id: 2, word: "Created", listTitle: "Ideas", createdAt: Date(timeIntervalSince1970: 30))
        let bookmarked = KanbanCard(id: 3, word: "Saved", listTitle: "Ideas", createdAt: Date(timeIntervalSince1970: 5))
        let unknown = KanbanCard(id: 4, word: "Legacy", listTitle: "Ideas", createdAt: nil)
        let unknown2 = KanbanCard(id: 5, word: "Legacy two", listTitle: "Ideas", createdAt: nil)
        let hints = [ActivitySavedOrderStore.identity(ownerID: owner, cardID: 3): Date(timeIntervalSince1970: 40)]
        let result = ActivitySavedOrderStore.newestFirst([unknown, newer, bookmarked, older, unknown2],
            card: { $0 }, ownerID: { _ in owner }, hints: hints)
        XCTAssertEqual(result.map(\.id), [1, 3, 2, 4, 5])
        XCTAssertEqual(older.editHistory?.count, 1, "Sorting must not mutate records")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSavedActivityReceiptsTrackBookmarkAndEditButNotUnchangedSaves
    /// @brief      Verify saved activity receipts track bookmark and edit but not unchanged saves
    /// @details    Checks `ActivitySavedOrderStore.decode` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testSavedActivityReceiptsTrackBookmarkAndEditButNotUnchangedSaves() throws
    {
        let suite = "SavedActivity." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let card = KanbanCard(id: 1, word: "Synthetic", listTitle: "Ideas")
        var owner = PersonalCollection(title: "Synthetic", kind: .board)
        owner.lists = [KanbanList(id: 1, title: "Ideas", cards: [card])]
        let unsaved = owner
        owner.savedCardIDs = [1]
        ActivitySavedOrderStore.record(previous: [unsaved], current: [owner], at: Date(timeIntervalSince1970: 10), defaults: defaults)
        let key = ActivitySavedOrderStore.identity(ownerID: owner.id, cardID: 1)
        XCTAssertEqual(ActivitySavedOrderStore.decode(defaults.data(forKey: ActivitySavedOrderStore.key))[key], Date(timeIntervalSince1970: 10))
        ActivitySavedOrderStore.record(previous: [owner], current: [owner], at: Date(timeIntervalSince1970: 20), defaults: defaults)
        XCTAssertEqual(ActivitySavedOrderStore.decode(defaults.data(forKey: ActivitySavedOrderStore.key))[key], Date(timeIntervalSince1970: 10))
        let original = owner
        owner.lists[0].cards[0].word = "Latest writing"
        ActivitySavedOrderStore.record(previous: [original], current: [owner], at: Date(timeIntervalSince1970: 30), defaults: defaults)
        XCTAssertEqual(ActivitySavedOrderStore.decode(defaults.data(forKey: ActivitySavedOrderStore.key))[key], Date(timeIntervalSince1970: 30))
        var other = PersonalCollection(title: "Other", kind: .board)
        other.lists = owner.lists
        other.savedCardIDs = owner.savedCardIDs
        ActivitySavedOrderStore.record(previous: [], current: [other], at: Date(timeIntervalSince1970: 40), defaults: defaults)
        XCTAssertEqual(ActivitySavedOrderStore.decode(defaults.data(forKey: ActivitySavedOrderStore.key)).count, 2)
        let saved = owner; owner.savedCardIDs = []
        ActivitySavedOrderStore.record(previous: [saved], current: [owner], defaults: defaults)
        XCTAssertNil(ActivitySavedOrderStore.decode(defaults.data(forKey: ActivitySavedOrderStore.key))[key])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSavedActivityHintsRollbackAndOlderRecoveryJournalsRemainReadable
    /// @brief      Verify saved activity hints rollback and older recovery journals remain readable
    /// @details    Checks `DailyReviewTransaction.perform`, `defaults.data` and
    ///             `DailyReviewTransaction.recover` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Reports `CocoaError`
    ///
    @MainActor
    func testSavedActivityHintsRollbackAndOlderRecoveryJournalsRemainReadable() throws
    {
        let suite = "SavedActivityRollback." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let data = try JSONEncoder().encode(["owner.1": Date(timeIntervalSince1970: 10)])
        defaults.set(data, forKey: ActivitySavedOrderStore.key)
        XCTAssertThrowsError(try DailyReviewTransaction.perform(in: defaults)
        {
            defaults.set(try JSONEncoder().encode(["owner.1": Date(timeIntervalSince1970: 20)]), forKey: ActivitySavedOrderStore.key)
            throw CocoaError(.fileWriteUnknown)
        })
        XCTAssertEqual(defaults.data(forKey: ActivitySavedOrderStore.key), data)
        let journalData = try DailyReviewTransaction.begin(in: defaults)
        var journal = try XCTUnwrap(PropertyListSerialization.propertyList(from: journalData, format: nil) as? [String: Any])
        journal["keys"] = DailyReviewTransaction.keys.filter { $0 != ActivitySavedOrderStore.key && $0 != DayListHistoryStore.key }
        var previous = try XCTUnwrap(journal["previous"] as? [String: Any])
        previous.removeValue(forKey: ActivitySavedOrderStore.key)
        previous.removeValue(forKey: DayListHistoryStore.key)
        journal["previous"] = previous
        defaults.set(try PropertyListSerialization.data(fromPropertyList: journal, format: .binary, options: 0), forKey: DailyReviewTransaction.key)
        XCTAssertNoThrow(try DailyReviewTransaction.recover(in: defaults))
        XCTAssertNil(LegacyStoreValidation.check(key: ActivitySavedOrderStore.key, value: data))
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testActivitySwipeDeletion
    /// @brief      Verify activity swipe deletion
    /// @details    Checks `updated.lists`, `updated.savedCardIDs` and `owner.lists` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testActivitySwipeDeletion() throws {
        for presentation in [ItemPresentation.card, .note] {
            var owner = PersonalCollection(title: "Plans", kind: .list)
            var card = KanbanCard(id: 1, word: "Review", listTitle: "Plans", checklists: [])
            card.presentation = presentation
            owner.lists[0].cards = [card, KanbanCard(id: 2, word: "Keep", listTitle: "Plans")]
            owner.savedCardIDs = [1, 2]
            let target = ActivityItemDeletion(ownerID: owner.id, isWeek: false,
                listID: owner.lists[0].id, card: card, location: "Plans")
            let updated = try XCTUnwrap(target.updatedOwner(owner))
            XCTAssertEqual(updated.lists[0].cards.map(\.id), [2])
            XCTAssertEqual(updated.savedCardIDs, [2])
            XCTAssertEqual(owner.lists[0].cards.count, 2)
            XCTAssertNil(target.updatedOwner(updated))
            var other = PersonalCollection(title: "Other", kind: .list)
            other.lists = owner.lists
            XCTAssertNil(target.updatedOwner(other))
            var changed = owner
            changed.lists[0].cards[0].word = "Edited"
            XCTAssertNil(target.updatedOwner(changed))
            changed = owner
            changed.lists[0].isArchived = true
            XCTAssertNil(target.updatedOwner(changed))
            changed = owner
            changed.lists[0].cards.removeFirst()
            changed.lists.append(KanbanList(id: owner.lists[0].id + 1, title: "Moved", cards: [card]))
            XCTAssertNil(target.updatedOwner(changed))
            card.isEditingLocked = true
            owner.lists[0].cards[0] = card
            let locked = ActivityItemDeletion(ownerID: owner.id, isWeek: false,
                listID: owner.lists[0].id, card: card, location: "Plans")
            XCTAssertNil(locked.updatedOwner(owner))
        }
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityRestoresSelectedDeletionWithoutReplacingLaterEdits
    /// @brief      Verify activity restores selected deletion without replacing later edits
    /// @details    Checks `first.restoredActivityOwner`, `owner.savedCardIDs` and `owner.lists`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testActivityRestoresSelectedDeletionWithoutReplacingLaterEdits() throws {
        var owner = PersonalCollection(title: "Plans", kind: .list)
        owner.lists[0].cards = [
            KanbanCard(id: 1, word: "Card", listTitle: "Plans"),
            KanbanCard(id: 2, word: "Note", listTitle: "Plans", presentation: .note),
            KanbanCard(id: 3, word: "Keep", listTitle: "Plans")
        ]
        owner.savedCardIDs = [1, 3]
        var history = ListSwipeUndo()
        defer { history.expire() }
        for _ in 0..<2 {
            let list = owner.lists[0]
            history.delete(list.cards[0], from: list, bookmarks: owner.savedCardIDs,
                reduceMotion: true, cleanMedia: nil, ownerID: owner.id) { id in
                    owner.permanentlyDeleteCard(id)
                    return true
                }
        }
        owner.lists[0].cards[0].word = "Later edit"
        let first = try XCTUnwrap(history.deletions.first)
        XCTAssertNil(first.restoredActivityOwner(PersonalCollection(title: "Other", kind: .list)))
        history.undo(first) { deletion in
            guard let restored = deletion.restoredActivityOwner(owner) else { return false }
            owner = restored
            return true
        }
        XCTAssertEqual(owner.savedCardIDs, [1, 3])
        XCTAssertEqual(owner.lists[0].cards.map(\.word), ["Card", "Later edit"])
        XCTAssertEqual(history.deletions.count, 1)
        XCTAssertNil(first.restoredActivityOwner(owner))
        let last = try XCTUnwrap(history.deletions.last)
        let restored = try XCTUnwrap(last.restoredActivityOwner(owner))
        XCTAssertEqual(restored.lists[0].cards.map(\.word), ["Card", "Note", "Later edit"])
        XCTAssertEqual(restored.savedCardIDs, [1, 3])
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testDetailUndoMixesArchiveAndDeleteWithoutLosingEdits
    /// @brief      Verify detail undo mixes archive and delete without losing edits
    /// @details    Checks that `accepted` is true and `history.deletions.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDetailUndoMixesArchiveAndDeleteWithoutLosingEdits() throws {
        var owner = PersonalCollection(title: "Ideas", kind: .list)
        owner.lists[0].cards = [
            KanbanCard(id: 1, word: "Archive", listTitle: "Ideas"),
            KanbanCard(id: 2, word: "Delete", listTitle: "Ideas", presentation: .note),
            KanbanCard(id: 3, word: "Keep", listTitle: "Ideas")
        ]
        owner.savedCardIDs = [1, 2]
        var history = ListSwipeUndo()
        defer { history.expire() }
        for archive in [true, false] {
            let list = owner.lists[0]
            let accepted = history.remove(list.cards[0], from: list, bookmarks: owner.savedCardIDs,
                archiving: archive, reduceMotion: true, cleanMedia: nil, ownerID: owner.id) { id in
                    if archive { owner.lists[0].archiveCard(id: id) }
                    else { owner.permanentlyDeleteCard(id) }
                    return true
                }
            XCTAssertTrue(accepted)
        }
        XCTAssertEqual(history.deletions.map(\.actionTitle), ["Archived", "Deleted"])
        owner.lists[0].archivedCards[0].word = "Updated archive"
        owner.lists[0].cards[0].word = "Later edit"
        for removal in history.deletions {
            history.undo(removal) { item in
                guard let restored = item.restoredActivityOwner(owner) else { return false }
                owner = restored
                return true
            }
        }
        XCTAssertTrue(history.deletions.isEmpty)
        XCTAssertTrue(owner.lists[0].archivedCards.isEmpty)
        XCTAssertEqual(owner.lists[0].cards.map(\.word), ["Updated archive", "Delete", "Later edit"])
        XCTAssertEqual(owner.savedCardIDs, [1, 2])
        XCTAssertFalse(owner.lists[0].retiredCardIDs.contains(2))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDetailUndoRejectsFailedSaveAndReplacedArchive
    /// @brief      Verify detail undo rejects failed save and replaced archive
    /// @details    Checks that `history.deletions.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDetailUndoRejectsFailedSaveAndReplacedArchive() throws {
        let note = KanbanCard(id: 1, word: "Note", listTitle: "Ideas", presentation: .note, createdAt: .now)
        var list = KanbanList(id: 1, title: "Ideas", cards: [note])
        var history = ListSwipeUndo()
        defer { history.expire() }
        for archive in [true, false] {
            XCTAssertFalse(history.remove(note, from: list, bookmarks: [], archiving: archive,
                reduceMotion: true, cleanMedia: nil) { _ in false })
        }
        XCTAssertTrue(history.deletions.isEmpty)
        XCTAssertTrue(history.remove(note, from: list, bookmarks: [], archiving: true,
            reduceMotion: true, cleanMedia: nil) { id in list.archiveCard(id: id); return true })
        let removal = try XCTUnwrap(history.deletions.first)
        XCTAssertEqual(removal.restoring(in: [list], bookmarks: [])?.0.first?.cards.first?.word, "Note")
        list.archivedCards = []
        XCTAssertNil(removal.restoring(in: [list], bookmarks: []))
        list.archivedCards = [KanbanCard(id: 1, word: "Replacement", listTitle: "Ideas")]
        XCTAssertNil(removal.restoring(in: [list], bookmarks: []))
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testActivityPreviewRespectsDevicePreferenceInOneScrollingList
    /// @brief      Verify activity preview respects device preference in one scrolling list
    /// @details    Checks `browsers.count`, `initial` and `all` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testActivityPreviewRespectsDevicePreferenceInOneScrollingList() async throws {
        let suite = "ActivityPreview." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("[]".utf8), forKey: ActivityRecentStore.key)
        var owner = PersonalCollection(title: "Plans", kind: .list)
        let due = Date.now.addingTimeInterval(3600)
        owner.lists[0].cards = (1...32).map {
            KanbanCard(id: $0, word: "Item \($0)", listTitle: "Plans", dueDate: due)
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let host = UIHostingController(rootView: SavedCardsView(
            planningDocument: nil, lists: [], savedCardIDs: [], collections: .constant([owner]),
            onOpenBoardCard: { _, _ in }, onOpenPersonalCard: { _ in },
            onRestoreBoard: { _ in }, onDeleteBoard: { _ in false }, onArchiveCard: { _ in false },
            onDeleteCard: { _ in false }, onRestoreCard: { _ in false }
        ).defaultAppStorage(defaults))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }

        ///
        /// @fcn        PlenactBoardDocumentTests.testActivityPreviewRespectsDevicePreferenceInOneScrollingList.lists(_:)
        /// @brief      Resolve lists
        /// @details    Uses `view.subviews.flatMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UICollectionView]) lists
        ///
        func lists(_ view: UIView) -> [UICollectionView] {
            if let list = view as? UICollectionView { return [list] }
            return view.subviews.flatMap { lists($0) }
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testActivityPreviewRespectsDevicePreferenceInOneScrollingList.rows
        /// @brief      Resolve rows
        /// @details    Uses `Task.sleep`, `host.view.layoutIfNeeded` and `list.numberOfItems`
        ///
        /// @return     (Int) rows
        ///
        /// @throws     Propagates errors from the throwing calls in rows
        ///
        func rows() async throws -> Int {
            try await Task.sleep(for: .milliseconds(300))
            host.view.layoutIfNeeded()
            let browsers = lists(host.view)
            XCTAssertEqual(browsers.count, 1)
            let list = try XCTUnwrap(browsers.first)
            return (0..<list.numberOfSections).reduce(0) { $0 + list.numberOfItems(inSection: $1) }
        }


        let initial = try await rows()
        defaults.set(ActivityPreview.three.rawValue, forKey: ActivityPreview.key)
        let compact = try await rows()
        XCTAssertEqual(initial - compact, 2)
        defaults.set(ActivityPreview.all.rawValue, forKey: ActivityPreview.key)
        let all = try await rows()
        // Showing all adds 27 more Cards and removes the View more row.
        XCTAssertEqual(all - initial, 26)
    }
}
