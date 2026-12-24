// -------------------------------------------------------------------------------------------------
// @file       TemplateExampleTests.swift
// @brief      Template Example regression tests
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
/// TemplateExample regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleLocationsFillOnlyEligibleEmptyCards
    /// @brief      Add the requested destinations without replacing protected or unrelated content
    /// @details    Covers exact-title matching, custom locations, locks, Notes, dividers, archived
    ///             Lists and Cards, ordinary history, and repeat-update stability
    ///
    /// @return     (Void) records location-fill scope and preservation regressions
    ///
    func testExampleLocationsFillOnlyEligibleEmptyCards()
    {
        let gym       =                                                                 /* Workout Card fixture       */
            KanbanCard(id: 1, word: "Gym", listTitle: "Today")
        let work      =                                                                 /* Work Card example          */
            KanbanCard(id: 2, word: " work ", listTitle: "Today")
        let custom    =                                                                 /* User-defined configuration */
            KanbanCard(id: 3, word: "Gym", listTitle: "Today", location: "My own gym")
        let locked    =                                                                 /* Read-only operation state  */
            KanbanCard(id: 4, word: "Work", listTitle: "Today", isEditingLocked: true)
        let note      =                                                                 /* Note content record        */
            KanbanCard(id: 5, word: "Gym", listTitle: "Today", presentation: .note)
        let divider   =                                                                 /* Structural section divider */
            KanbanCard(id: 6, word: "Gym", listTitle: "Today", isDivider: true)
        let unrelated =                                                                 /* Unrelated Card example     */
            KanbanCard(id: 7, word: "Work on a home project", listTitle: "Today")
        var list      =                                                                 /* Synthetic list fixture     */
            KanbanList(id: 1, title: "Today", cards: [gym, work, custom, locked, note, divider, unrelated])

        list.archivedCards = [gym.replacingLocation(id: 8, listTitle: "Today")]

        var archived =                                          /* Archived records or state */
            KanbanList(id: 2, title: "Archived", cards: [gym])

        archived.isArchived = true

        let updated = ExampleCardLocations.updating([list, archived])           /* Edited value to publish */

        XCTAssertEqual(updated[0].cards[0].location, ExampleCardLocations.gym)
        XCTAssertEqual(updated[0].cards[1].location, ExampleCardLocations.work)
        XCTAssertEqual(Array(updated[0].cards.dropFirst(2)), Array(list.cards.dropFirst(2)))
        XCTAssertEqual(updated[0].archivedCards, list.archivedCards)
        XCTAssertEqual(updated[1], archived)
        XCTAssertTrue(updated[0].cards[0].editHistory?.last?.changes.contains
            {
                $0.field == "location"
            }
            == true)
        XCTAssertEqual(ExampleCardLocations.updating(updated), updated)
        XCTAssertNil(ExampleCardLocations.location(for: "Gym research"))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBundledGymAndWorkLocationsCarryIntoAppliedRoutines
    /// @brief      Include the verified destinations in new Jmr examples and routine copies
    /// @details    Checks both source templates and applied Cards so future week generation retains
    ///             locations through identity remapping without changing other titles
    ///
    /// @return     (Void) records bundled and copied example-location regressions
    ///
    /// @throws     Propagates routine application errors
    ///
    func testBundledGymAndWorkLocationsCarryIntoAppliedRoutines() throws
    {
        let template = PlanningRoutineLibrary.jmr                               /* Synthetic template fixture    */
        let target   = DatedPlanningWeek.make(for: .now)                        /* Target under consideration    */
        let applied  = try PlanningTemplateApplication.apply(                   /* Result after applying changes */
            template, to: target, date: .now, calendar: .current, mode: .add)

        for cards in [template.collection.lists.flatMap(\.cards), applied.collection.lists.flatMap(\.cards)]
        {
            XCTAssertEqual(cards.filter
                {
                    $0.word == "Gym"
                } .count, 7)
            XCTAssertEqual(cards.filter
                {
                    $0.word == "Work"
                } .count, 5)
            for card in cards
            {
                XCTAssertEqual(card.location, ExampleCardLocations.location(for: card.word))
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleLocationMigrationBacksUpAndRunsOnlyOnce
    /// @brief      Persist existing locations across the current week, personal Cards, and routines
    /// @details    Uses an isolated workspace domain, checks the exact pre-update backup, and
    ///             verifies a later manual removal and unrelated maps preferences remain intact
    ///
    /// @return     (Void) records backed-up persistence and one-time behavior regressions
    ///
    /// @throws     Propagates fixture encoding, migration, and decoding errors
    ///
    func testExampleLocationMigrationBacksUpAndRunsOnlyOnce() throws
    {
        let suite    = "ExampleLocations." + UUID().uuidString          /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var week = DatedPlanningWeek.make(for: .now)    /* Synthetic week fixture */

        for index in week.collection.lists.indices
        {
            week.collection.lists[index].cards = []
        }

        week.collection.lists[0].cards = [KanbanCard(id: 950001, word: "Gym", listTitle: week.collection.lists[0].title)]

        let calendar =                                                                                  /* Date calculation calendar   */
            PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
        var personal =                                                                                  /* Personal collection fixture */
            PersonalCollection(title: "Personal", kind: .board)

        personal.lists = [KanbanList(id: 99, title: "Work day", cards: [
                    KanbanCard(id: 950101, word: "Work", listTitle: "Work day")
                ])]

        let encoder  = JSONEncoder()                                                    /* JSON encoding configuration   */
        let previous = [                                                                /* Previous value for comparison */
                    "Plenact.Board.v1": try encoder.encode(week.collection.lists),
                    PlanningCalendarStore.key: try encoder.encode(calendar),
                    "Plenact.PersonalCollections.v1": try encoder.encode([personal]),
                    PlanningRoutineStore.key: try encoder.encode(PlanningRoutineLibrary.seeded)
        ]

        for (key, value) in previous
        {
            defaults.set(value, forKey: key)
        }

        PlanPreferencesStore.save(LocalProfilePreferences(preferredMapsApp: .google), to: defaults)

        let result = try XCTUnwrap(ExampleCardLocations.applyOnce(      /* Result being assembled */
            lists: week.collection.lists, calendar: calendar, collections: [personal], to: defaults))

        XCTAssertEqual(result.lists[0].cards[0].location, ExampleCardLocations.gym)
        XCTAssertEqual(result.calendar.weeks[0].collection.lists[0].cards[0].location, ExampleCardLocations.gym)
        XCTAssertEqual(result.collections[0].lists[0].cards[0].location, ExampleCardLocations.work)
        XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), result.calendar)
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), result.collections)
        XCTAssertTrue(defaults.bool(forKey: ExampleCardLocations.migrationKey))
        XCTAssertEqual(PlanPreferencesStore.load(from: defaults).preferredMapsApp, .google)

        let backup = try JSONDecoder().decode([String: Data].self,                      /* Recoverable native snapshot */
            from: XCTUnwrap(WorkspacePayload.read(ExampleCardLocations.backupKey, in: defaults)))

        XCTAssertEqual(backup, previous)

        var removed = result.lists      /* Entries selected for removal */

        removed[0].cards[0].location = nil

        XCTAssertNil(try ExampleCardLocations.applyOnce(
            lists: removed, calendar: result.calendar, collections: result.collections, to: defaults))
        XCTAssertNil(removed[0].cards[0].location)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleLocationMigrationRestoresDocumentsAfterRejectedWrite
    /// @brief      Roll back all saved documents when one location-update write fails
    /// @details    A test-only store rejects calendar replacement while accepting other writes,
    ///             proving the migration does not leave partial data or a success marker behind
    ///
    /// @return     (Void) records transaction rollback regressions
    ///
    /// @throws     Propagates isolated-domain and fixture encoding errors
    ///
    func testExampleLocationMigrationRestoresDocumentsAfterRejectedWrite() throws
    {
        ///
        /// Rejects only the calendar replacement to simulate a partial storage failure
        ///
        /// @section    Purpose
        ///     Exercises rollback without changing the real app preference domain
        ///
        final class RejectingDefaults: UserDefaults
        {
            var rejectsCalendar = false         /* Rejects calendar */

            ///
            /// @fcn        PlenactBoardDocumentTests.testExampleLocationMigrationRestoresDocumentsAfterRejectedWrite.RejectingDefaults.set(_:forKey:)
            /// @brief      Drop calendar writes only after the original fixture has been stored
            /// @details    Other keys use normal isolated UserDefaults storage
            ///
            /// @param[in]  value        Proposed persisted value
            /// @param[in]  defaultName  Destination key
            ///
            /// @return     (Void) writes an accepted fixture value
            ///
            override func set(_ value: Any?, forKey defaultName: String)
            {
                if rejectsCalendar && defaultName == PlanningCalendarStore.key
                {
                    return
                }

                super.set(value, forKey: defaultName)
            }
        }


        let suite    =                                          /* Isolated preference domain  */
            "ExampleLocationsRollback." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(RejectingDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var week = DatedPlanningWeek.make(for: .now)    /* Synthetic week fixture */

        week.collection.lists[0].cards = [KanbanCard(id: 960001, word: "Gym", listTitle: week.collection.lists[0].title)]

        let calendar =                                                                                  /* Date calculation calendar     */
            PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
        let previous = [                                                                                /* Previous value for comparison */
                    "Plenact.Board.v1": try JSONEncoder().encode(week.collection.lists),
                    PlanningCalendarStore.key: try JSONEncoder().encode(calendar),
                    "Plenact.PersonalCollections.v1": try JSONEncoder().encode([PersonalCollection]()),
                    PlanningRoutineStore.key: try JSONEncoder().encode(PlanningRoutineLibrary.seeded)
        ]

        for (key, value) in previous
        {
            defaults.set(value, forKey: key)
        }

        defaults.rejectsCalendar = true

        XCTAssertThrowsError(try ExampleCardLocations.applyOnce(
            lists: week.collection.lists, calendar: calendar, collections: [], to: defaults))
        for (key, value) in previous
        {
            XCTAssertEqual(try WorkspacePayload.read(key, in: defaults), value)
        }

        XCTAssertFalse(defaults.bool(forKey: ExampleCardLocations.migrationKey))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testUntimedBundledExamplesPopulateEveryFocusFilterCombinationLateInTheDay
    /// @brief      Verify untimed bundled examples populate every focus filter combination late in
    ///             the day
    /// @details    Exercises `PlanningDate.date`, `PlanningRoutineLibrary.seeded.templates.filter`,
    ///             `DatedPlanningWeek.make`. Checks `XCTAssertTrue(important.allSatisfy { $0 > 500
    ///             })`; `XCTAssertFalse(entries.isEmpty, "\(template.name), filter mask \(mask)
    ///             must demonstrate Focus even late in the day")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testUntimedBundledExamplesPopulateEveryFocusFilterCombinationLateInTheDay() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!

        let date      =                                                                         /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-11-01", calendar: calendar))
        let late      =                                                                         /* Late comparison fixture     */
            try XCTUnwrap(calendar.date(bySettingHour: 23, minute: 45, second: 0, of: date))
        let templates =                                                                         /* Reusable planning templates */
            PlanningRoutineLibrary.seeded.templates.filter
        {
            $0.id != PlanningRoutineLibrary.jmrID
        }

        for template in templates
        {
            var original =                                              /* Baseline before changes */
                DatedPlanningWeek.make(for: date, calendar: calendar)

            original.collection.lists[0].archivedCards = [
                KanbanCard(id: 500, word: "Retained", listTitle: "Archive", checklists: [])
            ]

            let before = original                                                               /* State before the operation */
            let result = try PlanningTemplateApplication.apply(                                 /* Result being assembled     */
                template, to: original, date: date, calendar: calendar, mode: .add,
                now: calendar.startOfDay(for: date))
            let id   =                                                                          /* Dated List identifier      */
                try XCTUnwrap(result.dayListIDs[PlanningDate.key(date, calendar: calendar)])
            let list = try XCTUnwrap(result.collection.lists.first                              /* Synthetic list fixture     */
                {
                    $0.id == id
                })
            let important =                                                                     /* Importance selection state */
                PlanningTemplateApplication.exampleImportantIDs(template, in: original)

            XCTAssertTrue(important.allSatisfy
                {
                    $0 > 500
                })
            for mask in 0 ..< 8
            {
                let preferences = LocalProfilePreferences(              /* Planning and display choices */
                    todayFocusIncludesImportant: mask & 1 != 0,
                    todayFocusIncludesBookmarked: mask & 2 != 0, todayFocusIncludesUpNext: mask & 4 != 0)
                let entries = preferences.todayFocusEntries(            /* Entries being processed      */
                    in: list.cards, on: late, calendar: calendar,
                    importantCardIDs: important, bookmarkedCardIDs: result.collection.savedCardIDs)

                XCTAssertFalse(
                    entries.isEmpty,
                        """
                        \(template.name), filter mask \(mask) must demonstrate Focus even late in \
                        the day
                        """
                )
                XCTAssertTrue(entries.allSatisfy
                    {
                        !$0.card.isSectionDivider && !$0.card.isTitleChecked
                    })
            }

            XCTAssertEqual(original, before)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLegacyBundledFocusMetadataUpgradeDoesNotRewriteStoredPlansOrCustomTemplates
    /// @brief      Verify legacy bundled focus metadata upgrade does not rewrite stored plans or
    ///             custom templates
    /// @details    Exercises `PlanningRoutineStore.load`,
    ///             `upgraded.templates.dropFirst().allSatisfy`, `upgraded.templates.dropFirst`.
    ///             Checks `XCTAssertEqual(upgraded.bundledRoutineRevision, 13)`;
    ///             `XCTAssertEqual(upgraded.templates[0], custom)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLegacyBundledFocusMetadataUpgradeDoesNotRewriteStoredPlansOrCustomTemplates() throws
    {
        let suite    = "ExampleFocusMigration." + UUID().uuidString     /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        var library = PlanningRoutineLibrary.seeded     /* Retained library contents */

        for index in library.templates.indices
        {
            library.templates[index].exampleFocus = nil
        }

        library.bundledRoutineRevision = 3
        library.templates[0].name = "My custom edited week"

        let custom        = library.templates[0]                        /* User-defined configuration */
        let originalBytes = try JSONEncoder().encode(library)           /* Unmodified original bytes  */

        defaults.set(originalBytes, forKey: PlanningRoutineStore.key)

        let weekBytes = Data("unchanged calendar".utf8)         /* Week bytes */

        defaults.set(weekBytes, forKey: PlanningCalendarStore.key)

        let upgraded =                                          /* Value in the current format */
            try PlanningRoutineStore.load(from: defaults)

        XCTAssertEqual(upgraded.bundledRoutineRevision, 13)
        XCTAssertEqual(upgraded.templates[0], custom)
        XCTAssertNil(upgraded.templates[0].exampleFocus)
        XCTAssertTrue(upgraded.templates.dropFirst().allSatisfy
            {
                $0.exampleFocus != nil
            })
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), originalBytes)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), weekBytes)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCustomTemplateDoesNotInventFocusMarksOrDates
    /// @brief      Verify custom template does not invent focus marks or dates
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `PlanningDate.key`.
    ///             Checks `XCTAssertNil(custom.exampleFocus)`;
    ///             `XCTAssertTrue(PlanningTemplateApplication.exampleImportantIDs(custom, in:
    ///             blank).isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCustomTemplateDoesNotInventFocusMarksOrDates() throws
    {
        let calendar = routineCalendar()                                                        /* Date calculation calendar       */
        let date     =                                                                          /* Date used by this operation     */
            try XCTUnwrap(PlanningDate.date("2026-11-09", calendar: calendar))
        var source   =                                                                          /* Source value for this operation */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let id       =                                                                          /* Dated List identifier           */
            try XCTUnwrap(source.dayListIDs[PlanningDate.key(date, calendar: calendar)])
        let index    = try XCTUnwrap(source.collection.lists.firstIndex                         /* Element position                */
            {
                $0.id == id
            })

        source.collection.lists[index].cards = [
            KanbanCard(id: 10, word: "My unscheduled task", listTitle: "Monday", checklists: [])
        ]

        let custom =    /* User-defined configuration */
            try PlanningRoutineTemplate.capture(name: "My day", week: source, day: date, calendar: calendar)

        XCTAssertNil(custom.exampleFocus)

        let blank  = DatedPlanningWeek.make(for: date, calendar: calendar)      /* Empty initial value    */
        let result = try PlanningTemplateApplication.apply(                     /* Result being assembled */
            custom, to: blank, date: date, calendar: calendar, mode: .add)

        XCTAssertTrue(PlanningTemplateApplication.exampleImportantIDs(custom, in: blank).isEmpty)
        XCTAssertTrue(result.collection.savedCardIDs.isEmpty)

        let card = try XCTUnwrap(result.collection.lists.first          /* Synthetic card fixture */
            {
                $0.id == id
            }?.cards.first)

        XCTAssertNil(card.startDate)
        XCTAssertNil(card.dueDate)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMonthExampleRetainsFocusChoicesAndProvidesMatchingTodayItems
    /// @brief      Verify month example retains focus choices and provides matching today items
    /// @details    Verifies that the example retains Focus choices and supplies matching dated
    ///             content. Also preserves the corner-Back choice from standalone or legacy profile
    ///             preferences and honors an explicit opt-out so changing datasets does not
    ///             silently change navigation behavior
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testMonthExampleRetainsFocusChoicesAndProvidesMatchingTodayItems() throws
    {
        let calendar = routineCalendar()                                                        /* Date calculation calendar    */
        let date     =                                                                          /* Date used by this operation  */
            try XCTUnwrap(PlanningDate.date("2026-10-21", calendar: calendar))
        let late     =                                                                          /* Late comparison fixture      */
            try XCTUnwrap(calendar.date(bySettingHour: 23, minute: 45, second: 0, of: date))
        let example  =                                                                          /* Seeded example content       */
            FullMonthExample.make(now: late, calendar: calendar)
        let selected = LocalProfilePreferences(                                                 /* Current selection            */
            todayFocusItemCount: 6, todayFocusIncludesImportant: true, todayFocusIncludesBookmarked: true,
            todayFocusIncludesUpNext: true, enablesLowerCornerBack: true)
        let domain    =                                                                         /* Lookup or storage namespace  */
            try example.defaultsDomain(preserving: [PlanPreferencesStore.key: JSONEncoder().encode(selected)])
        let preserved = try JSONDecoder().decode(                                               /* Preserved comparison fixture */
            LocalProfilePreferences.self, from: XCTUnwrap(domain[PlanPreferencesStore.key] as? Data))

        XCTAssertTrue(preserved.todayFocusIncludesImportant)
        XCTAssertTrue(preserved.todayFocusIncludesBookmarked)
        XCTAssertTrue(preserved.todayFocusIncludesUpNext)
        XCTAssertEqual(preserved.todayFocusItemCount, 6)
        XCTAssertTrue(preserved.enablesLowerCornerBack)

        let legacyProfile =                                                             /* Legacy profile     */
            LocalProfile(displayName: "Synthetic", preferences: selected)
        let legacyDomain  = try example.defaultsDomain(preserving: [                    /* Legacy domain      */
                LocalProfileStore.storageKey: JSONEncoder().encode(legacyProfile)
            ])
        let legacyPreferences = try JSONDecoder().decode(                               /* Legacy preferences */
            LocalProfilePreferences.self, from: XCTUnwrap(legacyDomain[PlanPreferencesStore.key] as? Data))

        XCTAssertTrue(legacyPreferences.enablesLowerCornerBack)

        var disabled = selected         /* Disabled comparison fixture */

        disabled.enablesLowerCornerBack = false

        let disabledDomain = try example.defaultsDomain(preserving: [           /* Disabled domain      */
                PlanPreferencesStore.key: JSONEncoder().encode(disabled)
            ])
        let disabledPreferences = try JSONDecoder().decode(                     /* Disabled preferences */
            LocalProfilePreferences.self, from: XCTUnwrap(disabledDomain[PlanPreferencesStore.key] as? Data))

        XCTAssertFalse(disabledPreferences.enablesLowerCornerBack)

        let week   = try XCTUnwrap(example.document.week(for: date))                            /* Synthetic week fixture           */
        let listID =                                                                            /* Owner-local List identifier      */
            try XCTUnwrap(week.dayListIDs[PlanningDate.key(date, calendar: calendar)])
        let cards  =                                                                            /* Card records under consideration */
            try XCTUnwrap(week.collection.lists.first
            {
                $0.id == listID
            }).cards
        let importantData =                                                                     /* Important data                   */
            try XCTUnwrap(domain[LibraryImportanceSelection.key] as? Data)
        let important     =                                                                     /* Importance selection state       */
            LibraryImportanceSelection.cardIDs(collectionID: week.id, data: importantData)
        let bookmarks     =                                                                     /* Saved Card selections            */
            Set(try XCTUnwrap(domain["Plenact.SavedCardIDs.v1"] as? [Int]))

        for mask in 1 ..< 8
        {
            let preferences = LocalProfilePreferences(          /* Planning and display choices */
                todayFocusIncludesImportant: mask & 1 != 0,
                todayFocusIncludesBookmarked: mask & 2 != 0, todayFocusIncludesUpNext: mask & 4 != 0)

            XCTAssertFalse(
                preferences.todayFocusEntries(
                    in: cards, on: late, calendar: calendar,
                    importantCardIDs: important, bookmarkedCardIDs: bookmarks
                ).isEmpty, "Month filter mask \(mask)")
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleWeekUndoRetainsCalendarAndFocusFlagsWithLegacyCompatibility
    /// @brief      Verify example week undo retains calendar and focus flags with legacy
    ///             compatibility
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `ExampleLoadUndoStore.save`. Checks `XCTAssertEqual(snapshot.week, week)`;
    ///             `XCTAssertEqual(snapshot.savedCardIDs, [3])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testExampleWeekUndoRetainsCalendarAndFocusFlagsWithLegacyCompatibility() throws
    {
        let suite    = "ExampleWeekFocusUndo." + UUID().uuidString      /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let calendar = routineCalendar()                                        /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-11-09", calendar: calendar))
        let week     =                                                          /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)

        XCTAssertTrue(
            ExampleLoadUndoStore.save(
                lists: week.collection.lists, todayListID: 0, week: week,
                savedCardIDs: [3], importantCardIDs: [5], to: defaults))

        let snapshot =                                                  /* Working state snapshot */
            try XCTUnwrap(ExampleLoadUndoStore.load(from: defaults))

        XCTAssertEqual(snapshot.week, week)
        XCTAssertEqual(snapshot.savedCardIDs, [3])
        XCTAssertEqual(snapshot.importantCardIDs, [5])
        XCTAssertTrue(ExampleLoadUndoStore.save(lists: week.collection.lists, todayListID: 0, to: defaults))

        let legacy =                                                    /* Earlier-format input */
            try XCTUnwrap(ExampleLoadUndoStore.load(from: defaults))

        XCTAssertNil(legacy.week)
        XCTAssertNil(legacy.importantCardIDs)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testJmrTemplateMatchesAllRequestedTimeRangesAndDailyGymNotes
    /// @brief      Verify jmr template matches all requested time ranges and daily gym notes
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `PlanningTemplateApplication.apply`. Checks `XCTAssertEqual(template.name, "My
    ///             Week")`; `XCTAssertEqual(template.kind, .week)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testJmrTemplateMatchesAllRequestedTimeRangesAndDailyGymNotes() throws
    {
        let template = PlanningRoutineLibrary.jmr       /* Synthetic template fixture */

        XCTAssertEqual(template.name, "My Week")
        XCTAssertEqual(template.kind, .week)
        XCTAssertEqual(template.itemCount, 35)
        XCTAssertEqual(template.collection.lists.count, 7)
        XCTAssertNil(PlanningRoutineLibrary.seeded.defaultWeekID, "Jmr requires an explicit choice")
        for firstWeekday in [1, 2]
        {
            let calendar   =                                                            /* Date calculation calendar     */
                routineCalendar(firstWeekday: firstWeekday)
            let targetDate =                                                            /* Target date                   */
                try XCTUnwrap(PlanningDate.date("2026-11-01", calendar: calendar))
            let target     =                                                            /* Target under consideration    */
                DatedPlanningWeek.make(for: targetDate, calendar: calendar)
            let applied    =                                                            /* Result after applying changes */
                try PlanningTemplateApplication.apply(
                    template, to: target, date: targetDate, calendar: calendar, mode: .add)

            for day in PlanningDate.days(in: applied.startKey, calendar: calendar)
            {
                let weekday = calendar.component(.weekday, from: day)           /* Calendar weekday number          */
                let cards   =                                                   /* Card records under consideration */
                    try XCTUnwrap(applied.list(on: day)?.cards)
                var expected: [(String, Int, Int, Int, Int)]                    /* Expected operation result        */

                if weekday == 7
                {
                    expected = [
                        ("Wake", 5, 0, 5, 30), ("Morning Starbucks Pow-wow", 6, 0, 7, 30), ("Gym", 9, 0, 11, 0),
                        ("Car Wash", 12, 0, 12, 30)
                    ]
                }
                else if weekday == 1
                {
                    expected = [
                        ("Wake", 4, 0, 4, 30), ("Morning Starbucks Pow-wow", 5, 0, 6, 30), ("Gym", 7, 0, 8, 30),
                        ("Church", 9, 0, 12, 30)
                    ]
                }
                else
                {
                    expected = [
                        ("Wake", 4, 0, 4, 30), ("Morning Starbucks Pow-wow", 5, 0, 6, 30), ("Work", 7, 0, 17, 0),
                        ("Gym", 17, 0, 18, 0)
                    ]
                }

                expected.append(("Sleep", 21, 0, 21, 30))
                XCTAssertEqual(cards.count, expected.count + 1)
                XCTAssertTrue(cards[2].isSectionDivider)
                XCTAssertNil(cards[2].sectionHeading)
                for (card, slot) in zip(cards.filter { !$0.isSectionDivider }, expected)
                {
                    XCTAssertEqual(card.word, slot.0)
                    let icon = try XCTUnwrap(card.appearance?.customIcon)
                    XCTAssertFalse(icon.imageData.isEmpty)
                    let reopened = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
                    XCTAssertEqual(reopened.appearance?.customIcon, icon)

                    let start =                                                                 /* Required schedule endpoints */
                        try XCTUnwrap(card.startDate), stop = try XCTUnwrap(card.dueDate)

                    XCTAssertTrue(calendar.isDate(start, inSameDayAs: day))
                    XCTAssertTrue(calendar.isDate(stop, inSameDayAs: day))
                    XCTAssertEqual(calendar.component(.hour, from: start), slot.1)
                    XCTAssertEqual(calendar.component(.minute, from: start), slot.2)
                    XCTAssertEqual(calendar.component(.hour, from: stop), slot.3)
                    XCTAssertEqual(calendar.component(.minute, from: stop), slot.4)
                    XCTAssertLessThan(start, stop)
                    XCTAssertEqual(card.startDateKind, .dateAndTime)
                    XCTAssertEqual(card.dueDateKind, .dateAndTime)
                    XCTAssertTrue(card.showsDueDateInList)
                    XCTAssertTrue(card.usesTimeOnlySchedule(on: day, calendar: calendar))
                    XCTAssertFalse(card.isTitleChecked)
                    XCTAssertTrue(card.checklists.isEmpty)
                    if card.word == "Gym"
                    {
                        XCTAssertTrue(card.descriptionText.contains("meditation, walking, or massage"))
                    }
                    else
                    {
                        XCTAssertEqual(card.descriptionOverride, "")
                    }
                }
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryStarterFiltersScopeSearchAndExcludePersonalCollections
    /// @brief      Verify library starter filters scope search and exclude personal collections
    /// @details    Exercises `filter.includes`, `LibraryBrowseFilter.all.includes`,
    ///             `LibraryBrowseFilter.boards.includes`. Checks
    ///             `XCTAssertFalse(filter.browsesCollections)`;
    ///             `XCTAssertFalse(filter.includes(list))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibraryStarterFiltersScopeSearchAndExcludePersonalCollections() throws
    {
        let list  =                                                             /* Synthetic list fixture   */
            PersonalCollection(title: "Vacation private plans", kind: .list)
        let board =                                                             /* Board state under review */
            PersonalCollection(title: "Example private work", kind: .board)

        for filter in [LibraryBrowseFilter.templates, .examples, .labels, .help]
        {
            XCTAssertFalse(filter.browsesCollections)
            XCTAssertFalse(filter.includes(list))
            XCTAssertFalse(filter.includes(board))
        }

        XCTAssertTrue(LibraryBrowseFilter.all.includes(list))
        XCTAssertTrue(LibraryBrowseFilter.boards.includes(board))
        XCTAssertEqual(LibraryBrowseFilter.templates.searchPrompt, "Find in Templates")
        XCTAssertEqual(LibraryBrowseFilter.examples.searchPrompt, "Find in Examples")
        XCTAssertTrue(LibraryStarterSearch.matches("VACATION day", texts: ["Vacation Day",
            "Day template"]))
        XCTAssertFalse(LibraryStarterSearch.matches("vacation nonexistent", texts: ["Vacation Day"]))
        XCTAssertTrue(LibraryStarterSearch.matches("", texts: []))
        XCTAssertTrue(LibraryStarterSearch.matches("month motion", texts: ["A month in motion",
            "Full-month example"]))
        XCTAssertFalse(LibraryStarterSearch.matches("private plans", texts: ["A month in motion"]))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryTemplateCaptureUsesLiveWeekAndReservesArchivedIDs
    /// @brief      Verify library template capture uses live week and reserves archived I ds
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `week.collection.lists.firstIndex`. Checks `XCTAssertEqual(result.id, week.id)`;
    ///             `XCTAssertEqual(result.collection.lists[index].cards.count, 2)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibraryTemplateCaptureUsesLiveWeekAndReservesArchivedIDs() throws
    {
        let calendar = routineCalendar()                                        /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar))
        var week     =                                                          /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let listID   =                                                          /* Owner-local List identifier */
            try XCTUnwrap(week.dayListIDs["2026-10-12"])
        let index    = try XCTUnwrap(week.collection.lists.firstIndex           /* Element position            */
            {
                $0.id == listID
            })

        week.collection.lists[index].cards = [
            KanbanCard(id: 2, word: "Keep my work", listTitle: "Monday", isTitleChecked: true, checklists: [])
        ]
        week.collection.lists[index].archivedCards = [
            KanbanCard(id: 99, word: "Keep archive", listTitle: "Monday", checklists: [])
        ]

        let template = QuickCaptureTemplate.smallPlan                           /* Synthetic template fixture */
        let capture  = QuickCaptureSubmission(                                  /* Pending new-item capture   */
            listID: listID, title: "My custom title", body: template.body,
            subtitle: "", presentation: template.presentation, actions: template.actions, attachments: [],
            schedule: QuickCaptureSchedule(start: date, stop: nil))
        let result =                                                            /* Result being assembled     */
            try LibraryTemplateCapture.adding(capture, to: week)

        XCTAssertEqual(result.id, week.id)
        XCTAssertEqual(result.collection.lists[index].cards.count, 2)
        XCTAssertEqual(result.collection.lists[index].cards[0], week.collection.lists[index].cards[0])
        XCTAssertEqual(result.collection.lists[index].archivedCards, week.collection.lists[index].archivedCards)

        let added =                                                     /* Newly appended item */
            try XCTUnwrap(result.collection.lists[index].cards.last)

        XCTAssertEqual(added.id, 100)
        XCTAssertEqual(added.word, "My custom title")
        XCTAssertEqual(added.descriptionOverride, template.body)
        XCTAssertEqual(added.checklists.flatMap(\.items).map(\.title), template.actions)
        XCTAssertFalse(added.isTitleChecked)

        let richBody =          /* Rich body */
        PlanRichText.prefix
        + (try JSONEncoder().encode([PlanRichText.Run(text: "Keep the formatting", bold: true)]))
        .base64EncodedString()
        let note = QuickCaptureSubmission(                                                              /* Note content record */
            listID: listID, title: "My note", body: richBody, subtitle: "", presentation: .note,
            actions: nil, attachments: [], schedule: nil)

        XCTAssertEqual(
            try LibraryTemplateCapture.adding(note, to: result).collection.lists[index].cards.last?.descriptionOverride,
            richBody)

        let missing = QuickCaptureSubmission(                                                   /* Unavailable reference or input */
            listID: 98765, title: "No target", body: "", subtitle: "", presentation: .card,
            actions: nil, attachments: [], schedule: nil)

        XCTAssertThrowsError(try LibraryTemplateCapture.adding(missing, to: week))
        XCTAssertEqual(week.collection.lists[index].cards.count, 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryTemplatesAndExamplesFiltersRenderAndSearchWithoutWriting
    /// @brief      Verify library templates and examples filters render and search without writing
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertEqual(saved, 0)`; `XCTAssertEqual(keys.map {
    ///             UserDefaults.standard.data(forKey: $0) }, before)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLibraryTemplatesAndExamplesFiltersRenderAndSearchWithoutWriting() async throws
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

        let keys = [    /* Keys used by this operation */
            PlanningRoutineStore.key, PlanningCalendarStore.key, "Plenact.PersonalCollections.v1",
                "Plenact.Board.v1"
        ]
        let before = keys.map           /* State before the operation */
        {
            UserDefaults.standard.data(forKey: $0)
        }

        var saved             = 0                                               /* Saved state under review */
        let privateCollection =                                                 /* Private collection       */
            PersonalCollection(title: "Private unrelated project", kind: .list)

        for width in [393.0, 744.0]
        {
            for (filter, query) in [
                (LibraryBrowseFilter.templates, ""), (.examples, ""), (.templates, "vacation"), (.templates, "Alan"),
                (.examples, "month motion"), (.examples, "day sections")
            ]
            {
                let host = UIHostingController(         /* Synthetic SwiftUI host */
                    rootView: BoardListsView(
                        retainedWeekLists: [], collections: .constant([privateCollection]),
                        registerListNewNote:
                        {
                            _ in
                        }, onOpenSaved:
                        {
                            saved += 1
                        },
                        onLoadExampleWeek:
                        {
                            saved += 1;

                            return true
                        }, onLoadExampleMonth:
                        {
                            saved += 1
                        },
                        browseFilter: filter, searchText: query))

                window.frame = CGRect(x: 0, y: 0, width: width, height: 1024)
                window.rootViewController = host;

                window.makeKeyAndVisible()
                try await Task.sleep(for: .milliseconds(300))
                host.view.layoutIfNeeded()

                let image =                                                     /* Image used by this operation */
                    UIGraphicsImageRenderer(bounds: host.view.bounds).image
                {
                    _ in
                    host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
                }

                let url =                                                               /* Temporary fixture file URL */
                    FileManager.default.temporaryDirectory.appendingPathComponent(
                        """
                        plenact-library-\(filter.rawValue)-\(Int(width))-\(
                            query.isEmpty
                                ? "all"
                                : query.replacingOccurrences(
                                    of:
                                        " ",
                                    with:
                                        "-"
                                )
                        ).png
                        """
                    )

                try XCTUnwrap(image.pngData()).write(to: url)
                print("LIBRARY_FILTER_RENDER=" + url.path)
            }
        }

        XCTAssertEqual(saved, 0)
        XCTAssertEqual(keys.map
            {
                UserDefaults.standard.data(forKey: $0)
            }, before)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningTemplatesSeedStoreConflictAndCorruptDataRetention
    /// @brief      Verify planning templates seed store conflict and corrupt data retention
    /// @details    Exercises `PlanningRoutineStore.load`, `baseline.templates.map`,
    ///             `PlanningRoutineStore.save`. Checks `XCTAssertNil(defaults.data(forKey:
    ///             PlanningRoutineStore.key))`; Verifies bundled routine and section-example names
    ///             without writing defaults
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningTemplatesSeedStoreConflictAndCorruptDataRetention() throws
    {
        let name     = "Plenact.RoutineTests." + UUID().uuidString      /* Display or lookup name      */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: name))

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let baseline =                                          /* Original state for comparison */
            try PlanningRoutineStore.load(from: defaults)

        XCTAssertNil(defaults.data(forKey: PlanningRoutineStore.key))
        XCTAssertEqual(baseline.templates.map(\.name),
                       ["Work Week", "Vacation Day", "My Week", "A Chiropractor’s Week"]
                        + PlanningRoutineLibrary.sectionExamples.map(\.name)
                        + ["A gentle week", "Work & recovery", "Make room to create"])
        XCTAssertNil(baseline.defaultWeekID)
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults), baseline)

        var updated = baseline;         /* Edited value to publish */

        updated.templates[0].name = "My work routine";
        updated.defaultWeekID = nil

        let saved = try PlanningRoutineStore.save(updated, baseline: baseline, to: defaults)
        XCTAssertEqual(saved.templates, updated.templates)
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults), saved)
        XCTAssertThrowsError(try PlanningRoutineStore.save(baseline, baseline: baseline, to: defaults))

        let retained =                                          /* State retained for recovery */
            Data("retained damaged template bytes".utf8)

        defaults.set(retained, forKey: PlanningRoutineStore.key)
        XCTAssertThrowsError(try PlanningRoutineStore.load(from: defaults))
        XCTAssertThrowsError(try PlanningRoutineStore.save(updated, baseline: baseline, to: defaults))
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), retained)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningWeekTemplateCopiesResetCompletionAndRemapLinks
    /// @brief      Verify planning week template copies reset completion and remap links
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `source.collection.lists.firstIndex`. Checks
    ///             `XCTAssertTrue(template.collection.lists[index].archivedCards.isEmpty)`;
    ///             `XCTAssertTrue(template.collection.lists[index].cards[0].comments.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningWeekTemplateCopiesResetCompletionAndRemapLinks() throws
    {
        let calendar   = routineCalendar()                                              /* Date calculation calendar       */
        let sourceDate =                                                                /* Source date                     */
            try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar))
        var source     =                                                                /* Source value for this operation */
            DatedPlanningWeek.make(for: sourceDate, calendar: calendar)
        let mondayID   = try XCTUnwrap(source.dayListIDs["2026-10-12"])                 /* Monday ID                       */
        let index      = try XCTUnwrap(source.collection.lists.firstIndex               /* Element position                */
            {
                $0.id == mondayID
            })
        let attachment =                                                                /* Owned attachment content        */
            KanbanAttachment(fileName: "drawing-preview.png", mediaKind: .photo)
        var drawing    = attachment;                                                    /* Drawing content and originals   */

        drawing.drawingFileName = "drawing-strokes.drawing"

        let linked =    /* Value linked to another owner */
            KanbanChecklistItem(title: "Linked", isCompleted: true, content: .linkedCard(cardID: 20))

        source.collection.lists[index].cards = [
            KanbanCard(
                id: 10, word: "Work", listTitle: "Monday", isTitleChecked: true,
                checklists: [KanbanChecklist(title: "Steps", items: [linked], completedItemIndices: [0])],
                comments: [KanbanComment(author: "Me", body: "Old activity")], attachments: [drawing],
                coverAttachmentID: drawing.id, createdAt: sourceDate),
            KanbanCard(id: 20, word: "Supporting note", listTitle: "Monday", checklists: [], presentation: .note)
        ]
        source.collection.lists[index].archivedCards = [KanbanCard(id: 99, word: "Archive", listTitle:
            "Monday"
        )]

        let template =                                                                          /* Synthetic template fixture */
            try PlanningRoutineTemplate.capture(name: "Work", week: source, calendar: calendar)

        XCTAssertTrue(template.collection.lists[index].archivedCards.isEmpty)
        XCTAssertTrue(template.collection.lists[index].cards[0].comments.isEmpty)

        let targetDate  =                                                       /* Target date                */
            try XCTUnwrap(PlanningDate.date("2026-11-02", calendar: calendar))
        var target      =                                                       /* Target under consideration */
            DatedPlanningWeek.make(for: targetDate, calendar: calendar)
        let targetIndex = try XCTUnwrap(target.collection.lists.firstIndex      /* Target index               */
            {
                $0.id == target.dayListIDs["2026-11-02"]
            })

        target.collection.lists[targetIndex].cards = [
            KanbanCard(id: 100, word: "Already planned", listTitle: "Monday", checklists: [])
        ]

        let result = try PlanningTemplateApplication.apply(                                             /* Result being assembled    */
            template, to: target, date: targetDate, calendar: calendar, mode: .add, now: targetDate)
        let copied = result.collection.lists[targetIndex].cards                                         /* Copied comparison fixture */

        XCTAssertEqual(copied.map(\.word), ["Already planned", "Work", "Supporting note"])
        XCTAssertFalse(copied[1].isTitleChecked)
        XCTAssertFalse(copied[1].checklists[0].items[0].isCompleted)
        XCTAssertTrue(copied[1].checklists[0].completedItemIndices.isEmpty)
        XCTAssertNotEqual(copied[1].checklists[0].id, source.collection.lists[index].cards[0].checklists[0].id)
        XCTAssertNotEqual(copied[1].checklists[0].items[0].id, linked.id)
        if case .linkedCard(let id) = copied[1].checklists[0].items[0].content
        {
            XCTAssertEqual(id, copied[2].id)
        }
        else
        {
            XCTFail("Internal checklist links must target the copied card")
        }

        XCTAssertTrue(copied[1].comments.isEmpty)
        XCTAssertEqual(copied[1].createdAt, targetDate)
        XCTAssertEqual(copied[1].descriptionText, source.collection.lists[index].cards[0].descriptionText)
        XCTAssertEqual(copied[1].subtitle, source.collection.lists[index].cards[0].subtitle)
        XCTAssertNotEqual(copied[1].attachments?.first?.id, drawing.id)
        XCTAssertEqual(copied[1].attachments?.first?.drawingFileName, drawing.drawingFileName)
        XCTAssertEqual(copied[1].coverAttachmentID, copied[1].attachments?.first?.id)
        XCTAssertEqual(copied[2].presentation, .note)
        XCTAssertEqual(source.collection.lists[index].cards[0].isTitleChecked, true)

        var edited = template;          /* Snapshot after requested edits */

        edited.collection.lists[index].cards[0].word = "New routine"

        XCTAssertEqual(copied[1].word, "Work")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningTemplatesShiftDaysAcrossWeekStartAndDaylightSaving
    /// @brief      Verify planning templates shift days across week start and daylight saving
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `source.collection.lists.firstIndex`. Checks
    ///             `XCTAssertEqual(PlanningDate.key(try XCTUnwrap(copy.startDate), calendar:
    ///             destinationCalendar), "2026-11-02")`;
    ///             `XCTAssertEqual(destinationCalendar.component(.hour, from: try
    ///             XCTUnwrap(copy.startDate)), 9)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningTemplatesShiftDaysAcrossWeekStartAndDaylightSaving() throws
    {
        let sourceCalendar = routineCalendar(firstWeekday: 1)                                           /* Source calendar                 */
        let sourceDate     =                                                                            /* Source date                     */
            try XCTUnwrap(PlanningDate.date("2026-10-25", calendar: sourceCalendar))
        var source         =                                                                            /* Source value for this operation */
            DatedPlanningWeek.make(for: sourceDate, calendar: sourceCalendar)
        let monday         =                                                                            /* Monday comparison fixture       */
            try XCTUnwrap(PlanningDate.date("2026-10-26", calendar: sourceCalendar))
        let mondayID       = try XCTUnwrap(source.dayListIDs["2026-10-26"])                             /* Monday ID                       */
        let index          = try XCTUnwrap(source.collection.lists.firstIndex                           /* Element position                */
            {
                $0.id == mondayID
            })
        let start =                                                                                     /* Range start                     */
            try XCTUnwrap(sourceCalendar.date(bySettingHour: 9, minute: 30, second: 0, of: monday))
        let due   =                                                                                     /* Due date or time                */
            try XCTUnwrap(sourceCalendar.date(byAdding: .day, value: 1, to: start))

        source.collection.lists[index].cards = [
            KanbanCard(
                id: 7, word: "Timed", listTitle: "Monday", startDate: start, dueDate: due, checklists: [],
                startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
        ]

        let template            =                                                                       /* Synthetic template fixture    */
            try PlanningRoutineTemplate.capture(name: "Week", week: source, calendar: sourceCalendar)
        let destinationCalendar = routineCalendar()                                                     /* Destination calendar          */
        let targetDate          =                                                                       /* Target date                   */
            try XCTUnwrap(PlanningDate.date("2026-11-02", calendar: destinationCalendar))
        let target              =                                                                       /* Target under consideration    */
            DatedPlanningWeek.make(for: targetDate, calendar: destinationCalendar)
        let applied             =                                                                       /* Result after applying changes */
            try PlanningTemplateApplication.apply(
                template, to: target, date: targetDate, calendar: destinationCalendar, mode: .add)
        let copy =                                                                                      /* Independent working copy      */
            try XCTUnwrap(applied.list(on: targetDate)?.cards.first)

        XCTAssertEqual(PlanningDate.key(try XCTUnwrap(copy.startDate), calendar: destinationCalendar),
            "2026-11-02"
        )
        XCTAssertEqual(destinationCalendar.component(.hour, from: try XCTUnwrap(copy.startDate)), 9)
        XCTAssertEqual(destinationCalendar.component(.minute, from: try XCTUnwrap(copy.startDate)), 30)

        let dayTemplate = try PlanningRoutineTemplate.capture(                                  /* Day template                */
            name: "Vacation", week: source, day: monday, calendar: sourceCalendar)
        let saturday       =                                                                    /* Saturday comparison fixture */
            try XCTUnwrap(PlanningDate.date("2026-10-31", calendar: destinationCalendar))
        let saturdayTarget =                                                                    /* Saturday target             */
            DatedPlanningWeek.make(for: saturday, calendar: destinationCalendar)
        let day            = try PlanningTemplateApplication.apply(                             /* Day under consideration     */
            dayTemplate, to: saturdayTarget, date: saturday, calendar: destinationCalendar, mode: .add)
        let dayCopy = try XCTUnwrap(day.list(on: saturday)?.cards.first)                        /* Day copy                    */

        XCTAssertEqual(PlanningDate.key(try XCTUnwrap(dayCopy.startDate), calendar: destinationCalendar),
            "2026-10-31"
        )
        XCTAssertEqual(PlanningDate.key(try XCTUnwrap(dayCopy.dueDate), calendar: destinationCalendar),
            "2026-11-01"
        )
        XCTAssertEqual(destinationCalendar.component(.hour, from: try XCTUnwrap(dayCopy.dueDate)), 9)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningTemplateScreensRenderWithoutSaving
    /// @brief      Verify planning template screens render without saving
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `UserDefaults.standard.data`. Checks
    ///             `XCTAssertEqual(saves, 0)`; `XCTAssertEqual(UserDefaults.standard.data(forKey:
    ///             PlanningRoutineStore.key), before)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testPlanningTemplateScreensRenderWithoutSaving() async throws
    {
        let scene =                                                             /* Owning window scene        */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window           */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window     */
        let before   =                                                          /* State before the operation */
            UserDefaults.standard.data(forKey: PlanningRoutineStore.key)

        defer
        {
            window.isHidden = true;
            window.rootViewController = nil;

            previous?.makeKeyAndVisible()
        }

        var saves = 0           /* Number of requested saves */

        for width in [393.0, 744.0]
        {
            window.frame = CGRect(x: 0, y: 0, width: width, height: 1024)

            let host =                                                                  /* Synthetic SwiftUI host */
                UIHostingController(rootView: PlanningTemplatesView(onOpenLibrary:
            {
                XCTFail("Rendering the template settings must not navigate")
            }))

            window.rootViewController = host;

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))
            host.view.layoutIfNeeded()

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }

            let url =                                                           /* Temporary fixture file URL */
                FileManager.default.temporaryDirectory.appendingPathComponent(
                    "plenact-routines-\(Int(width)).png")

            try XCTUnwrap(image.pngData()).write(to: url)
            print("ROUTINE_RENDER=" + url.path)
        }

        let editor = UIHostingController(                                                               /* Active editing surface */
            rootView: PlanningTemplateEditor(template: PlanningRoutineLibrary.seeded.templates[0])
            {
                _ in

                saves += 1;

                return true
            })

        window.rootViewController = editor;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(saves, 0)
        XCTAssertEqual(UserDefaults.standard.data(forKey: PlanningRoutineStore.key), before)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailyPlanIsIncludedInExampleWorkspaceBackupAndRestore
    /// @brief      Verify daily plan is included in example workspace backup and restore
    /// @details    Exercises `folder.appendingPathComponent`, `DailyPlanStore.save`,
    ///             `WeeklyReviewStore.save`. Checks `XCTAssertNil(defaults.object(forKey:
    ///             DailyPlanStore.key))`; `XCTAssertNil(defaults.object(forKey:
    ///             WeeklyReviewStore.key))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDailyPlanIsIncludedInExampleWorkspaceBackupAndRestore() throws
    {
        let folder   =                                                                          /* Working folder location     */
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name     =                                                                          /* Display or lookup name      */
            "PlenactTests.DailyPlanBackup." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!                                           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name);
            try? FileManager.default.removeItem(at: folder)
        }

        let store = FullMonthExampleStore(                                              /* Persistence boundary  */
            root: folder.appendingPathComponent("Backup"), documents: folder.appendingPathComponent(
                "Documents"
            ),
            support: folder.appendingPathComponent("Support"), domainName: name)
        var plan = DailyPlan(date: .now);                                               /* Daily planning record */

        plan.intention = "My original plan"
        _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)

        let originalBytes =                                             /* Unmodified original bytes */
            try XCTUnwrap(defaults.data(forKey: DailyPlanStore.key))
        var weekly        =                                             /* Weekly review state       */
            WeeklyReviewRecord(date: .now, calendar: .current);

        weekly.highlights = "Original weekly reflection"
        _ = try WeeklyReviewStore.save(weekly, replacing: nil, to: defaults)

        let weeklyBytes = defaults.data(forKey: WeeklyReviewStore.key)          /* Weekly bytes          */
        let periodic    =                                                       /* Periodic review state */
            PeriodicReviewRecord(title: "Original checkpoint", start: .now, end: .now, calendar: .current)

        _ = try PeriodicReviewStore.save(periodic, replacing: nil, to: defaults)

        let periodicBytes = defaults.data(forKey: PeriodicReviewStore.key)      /* Periodic bytes */

        try store.loadExample(FullMonthExample.make())
        XCTAssertNil(defaults.object(forKey: DailyPlanStore.key))
        XCTAssertNil(defaults.object(forKey: WeeklyReviewStore.key))
        XCTAssertNil(defaults.object(forKey: PeriodicReviewStore.key))

        plan.intention = "Example workspace plan"
        _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)

        try store.restoreUserData()
        XCTAssertEqual(defaults.data(forKey: PeriodicReviewStore.key), periodicBytes)
        XCTAssertEqual(defaults.data(forKey: WeeklyReviewStore.key), weeklyBytes)
        XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), originalBytes)
        XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans[plan.id]?.intention,
            "My original plan"
        )
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStarterListTutorialsAreActionableAndOnlySeedTheThreeDefaultLists
    /// @brief      Verify starter list tutorials are actionable and only seed the three default
    ///             lists
    /// @details    Exercises `DefaultListTutorial.makeStarter`, `LabelLibraryStore.load`,
    ///             `card.descriptionOverride?.contains`. Checks
    ///             `XCTAssertEqual(starter.boardAppearance?.bannerBackground, expected)`;
    ///             `XCTAssertNil(list.appearance?.background)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testStarterListTutorialsAreActionableAndOnlySeedTheThreeDefaultLists() throws
    {
        let titles = ["On the Table", "In the Queue", "Scheduled"]      /* Ordered display titles */

        for title in titles
        {
            let starter              =                                                                  /* Starter comparison fixture */
                DefaultListTutorial.makeStarter(title: title)
            let list                 =                                                                  /* Synthetic list fixture     */
                try XCTUnwrap(starter.lists.first)
            let card                 =                                                                  /* Synthetic card fixture     */
                try XCTUnwrap(DefaultListTutorial.guidance(for: title))
            let expected: ItemAccent =                                                                  /* Expected operation result  */
                title == "On the Table" ? .coral : (title == "In the Queue" ? .teal : .graphite)

            XCTAssertEqual(starter.boardAppearance?.bannerBackground, expected)
            XCTAssertNil(list.appearance?.background)
            XCTAssertTrue(list.cards.isEmpty)
            XCTAssertEqual(card.presentation, .note)
            XCTAssertTrue(card.isEditingLocked)
            XCTAssertFalse(card.isTitleChecked)
            XCTAssertNil(card.startDate)
            XCTAssertNil(card.dueDate)
            XCTAssertTrue(card.members.isEmpty)
            XCTAssertEqual(card.labelIDs, [LabelLibraryStore.load().referenceLabelID])
            XCTAssertEqual(card.subtitleOverride, "'\(title)', A quick guide to this List")
            XCTAssertEqual(card.checklists.first?.title, "Try it")
            XCTAssertEqual(card.checklists.first?.items.count, 3)
            XCTAssertFalse(card.descriptionOverride?.contains("yours to edit") == true)

            let restored =      /* Recovered state under review */
                try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(starter))

            XCTAssertEqual(restored, starter)
        }

        for title in ["Shopping", "Reminders", "Up for Brew", "Misc", "My custom list"]
        {
            XCTAssertTrue(DefaultListTutorial.makeStarter(title: title).lists[0].cards.isEmpty)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryWeekExampleCreatesIndependentDraftWithoutReplacingWeek
    /// @brief      Verify library week example creates independent draft without replacing week
    /// @details    Exercises `PersonalCollection.exampleWeek`. Checks `XCTAssertEqual(first.kind,
    ///             .board)`; `XCTAssertEqual(first.lists, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibraryWeekExampleCreatesIndependentDraftWithoutReplacingWeek() throws
    {
        let original = SampleData.lists                                         /* Baseline before changes */
        let first    =                                                          /* First comparison value  */
            PersonalCollection.exampleWeek(existingTitles: ["Week View"])
        let second   =                                                          /* Second comparison value */
            PersonalCollection.exampleWeek(existingTitles: [])

        XCTAssertEqual(first.kind, .board)
        XCTAssertEqual(first.lists, original)
        XCTAssertEqual(first.lists.count, 7)
        XCTAssertNotEqual(first.title, "Week View")
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(SampleData.lists, original)
        XCTAssertEqual(try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(first)), first)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMixedListTemplatesRetainFormatsAndCreateIndependentDrafts
    /// @brief      Verify mixed list templates retain formats and create independent drafts
    /// @details    Exercises `template.makeCollection`, `cards.map`, `cards.allSatisfy`. Checks
    ///             `XCTAssertNotEqual(draft.id, second.id)`; `XCTAssertNotEqual(draft.title,
    ///             template.rawValue)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testMixedListTemplatesRetainFormatsAndCreateIndependentDrafts() throws
    {
        for template in MixedListTemplate.allCases
        {
            let draft  =                                                        /* Local editing draft     */
                template.makeCollection(existingTitles: [template.rawValue])
            let second = template.makeCollection(existingTitles: [])            /* Second comparison value */

            XCTAssertNotEqual(draft.id, second.id)
            XCTAssertNotEqual(draft.title, template.rawValue)
            XCTAssertEqual(draft.lists.count, 1)

            let cards = draft.lists[0].cards    /* Card records under consideration */

            XCTAssertEqual(Set(cards.map(\.displayFormat)), Set(ItemDisplayFormat.allCases))
            XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
            XCTAssertTrue(cards.allSatisfy
                {
                    $0.listTitle == draft.title && $0.startDate == nil && $0.dueDate == nil
                })
            XCTAssertTrue(cards.filter
                {
                    $0.displayFormat == .note
                } .allSatisfy
                {
                    $0.presentation == .note
                })

            let picture = try XCTUnwrap(cards.first     /* Picture comparison fixture */
                {
                    $0.displayFormat == .picture
                })

            XCTAssertEqual(picture.coverAttachment?.exampleImage, template.illustration)
            XCTAssertTrue(CardAttachmentStore.fileNames(in: draft.lists).isEmpty)
            XCTAssertEqual(try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(draft)), draft)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRichBoardExamplesRemainIndependentAndResolveTheirInternalLinks
    /// @brief      Verify rich board examples remain independent and resolve their internal links
    /// @details    Exercises `PlanningDate.date`, `example.makeCollection`, `draft.lists.flatMap`.
    ///             Checks `XCTAssertEqual(draft.kind, .board)`; `XCTAssertNotEqual(draft.title,
    ///             example.rawValue)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testRichBoardExamplesRemainIndependentAndResolveTheirInternalLinks() throws
    {
        let now = try XCTUnwrap(PlanningDate.date("2026-10-13"))        /* Current reference instant */

        for example in PersonalBoardExample.allCases
        {
            let draft =                                                                 /* Local editing draft */
                example.makeCollection(existingTitles: [example.rawValue], now: now)

            XCTAssertEqual(draft.kind, .board)
            XCTAssertNotEqual(draft.title, example.rawValue)
            XCTAssertNotNil(draft.boardAppearance)
            XCTAssertFalse(draft.collectionDescription?.isEmpty ?? true)

            let all = draft.lists.flatMap(\.allCards)           /* Mapped all values  */
            let ids = Set(all.map(\.id))                        /* Record identifiers */

            XCTAssertEqual(ids.count, all.count)
            XCTAssertEqual(try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(draft)), draft)
            XCTAssertEqual(Set(all.map(\.displayFormat)), Set(ItemDisplayFormat.allCases))
            XCTAssertTrue(draft.lists.contains(where: \.isArchived))
            XCTAssertTrue(draft.lists.contains
                {
                    !$0.archivedCards.isEmpty
                })
            XCTAssertFalse(draft.savedCardIDs.isEmpty)
            for card in all
            {
                if let cover = card.coverAttachment
                {
                    XCTAssertNotNil(cover.exampleImage?.url)
                }

                for item in card.checklists.flatMap(\.items)
                {
                    if case .linkedCard(let target) = item.content
                    {
                        XCTAssertTrue(ids.contains(target))
                        XCTAssertEqual(item.linkedCollectionID, draft.id)
                    }
                }
            }

            let active = draft.lists.filter     /* Active operation state */
            {
                !$0.isArchived
            }

            if example == .life
            {
                XCTAssertEqual(active.count, 12)
                XCTAssertEqual(active.prefix(3).map
                    {
                        $0.cards.count
                    }, [30, 28, 26])
                XCTAssertGreaterThan(active.flatMap(\.cards).filter
                    {
                        $0.coverAttachment != nil
                    } .count, 60)
            }

            XCTAssertNotEqual(draft.id, example.makeCollection(existingTitles: [], now: now).id)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReactionsSurviveLocationChangesAndArchiveButNotFreshTemplates
    /// @brief      Verify reactions survive location changes and archive but not fresh templates
    /// @details    Exercises `card.replacingLocation`, `list.archiveCard`,
    ///             `list.restoreArchivedCard`. Checks `XCTAssertEqual(relocated.reactions,
    ///             card.reactions)`; `XCTAssertEqual(relocated.createdAt, card.createdAt)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testReactionsSurviveLocationChangesAndArchiveButNotFreshTemplates() throws
    {
        let reaction =                                                                                  /* Reaction comparison fixture  */
            ItemEmojiReaction(emoji: "💪", authorID: UUID())
        let card     = KanbanCard(                                                                      /* Synthetic card fixture       */
            id: 1, word: "A meaningful step", listTitle: "Monday", checklists: [], createdAt: .now,
            reactions: [reaction])
        let relocated =                                                                                 /* Content after changing owner */
            card.replacingLocation(id: 99, listTitle: "In the Queue")

        XCTAssertEqual(relocated.reactions, card.reactions)
        XCTAssertEqual(relocated.createdAt, card.createdAt)

        var list = KanbanList(id: 0, title: "Monday", cards: [card])    /* Synthetic list fixture */

        list.archiveCard(id: card.id)
        XCTAssertEqual(list.archivedCards.first?.reactions, [reaction])
        list.restoreArchivedCard(id: card.id)
        XCTAssertEqual(list.cards.first?.reactions, [reaction])

        var week = DatedPlanningWeek.make(for: .now)    /* Synthetic week fixture */

        week.collection.lists[0].cards = [card]

        let template =                                                                                  /* Synthetic template fixture */
            try PlanningRoutineTemplate.capture(name: "Fresh work", week: week, calendar: .current)

        XCTAssertTrue(template.collection.lists.flatMap(\.cards).allSatisfy
            {
                $0.reactions == nil
            })
        XCTAssertEqual(week.collection.lists[0].cards[0].reactions, [reaction])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryExamplesLayoutDoesNotLoadOrRestoreWeekOnPresentation
    /// @brief      Verify library examples layout does not load or restore week on presentation
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Uses the fixture and assertions
    ///             below to verify library Examples Layout Does Not Load Or Restore Week On
    ///             Presentation
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testLibraryExamplesLayoutDoesNotLoadOrRestoreWeekOnPresentation() async throws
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

        for hasUndo in [false, true]
        {
            for textSize in [DynamicTypeSize.large, .accessibility3]
            {
                let chooser = PersonalListExamplesView(         /* Chooser comparison fixture */
                    onLoadExampleWeek:
                    {
                        XCTFail("Opening examples must not replace Week");
                        return false
                    },
                    onUndoExampleWeek:
                    {
                        XCTFail("Opening examples must not restore Week");
                        return false
                    },
                    hasUndoableWeek: hasUndo,
                    onSelect:
                    {
                        _ in
                        XCTFail("Opening examples must not create a personal List")
                    }
                )
                let controller =                                                                        /* Native view controller */
                    UIHostingController(rootView: chooser.environment(\.dynamicTypeSize, textSize))
                let size       = CGSize(width: 393, height: 852)                                        /* Content or layout size */

                window.frame = CGRect(origin: .zero, size: size)
                window.rootViewController = controller

                window.makeKeyAndVisible()
                controller.view.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(200))

                let image =                                     /* Image used by this operation */
                    UIGraphicsImageRenderer(size: size).image
                {
                    _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }

                let attachment = XCTAttachment(image: image)    /* Synthetic test evidence */

                attachment.name = "Library-Examples-undo-\(hasUndo)-\(textSize)"
                attachment.lifetime = .keepAlways

                add(attachment)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testQuickCaptureTemplatesPreserveTitleAndCreateIndependentRecords
    /// @brief      Verify quick capture templates preserve title and create independent records
    /// @details    Exercises `template.draftTitle`, `list.makeItem`,
    ///             `first.checklists.flatMap(\.items).map`. Checks
    ///             `XCTAssertEqual(template.draftTitle(capturedTitle: "My own title"), "My own
    ///             title")`; `XCTAssertEqual(first.presentation, template.presentation)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testQuickCaptureTemplatesPreserveTitleAndCreateIndependentRecords() throws
    {
        let list = KanbanList(id: 4, title: "Thursday", cards: [])      /* Synthetic list fixture */

        for template in QuickCaptureTemplate.allCases
        {
            XCTAssertEqual(template.draftTitle(capturedTitle: "My own title"), "My own title")

            let first = list.makeItem(                                  /* First comparison value */
                id: 10, title: template.draftTitle(capturedTitle: ""),
                description: template.body, presentationOverride: template.presentation,
                actions: template.actions
            )
            let second = list.makeItem(                                 /* Second comparison value */
                id: 11, title: first.word, description: template.body,
                presentationOverride: template.presentation, actions: template.actions
            )

            XCTAssertEqual(first.presentation, template.presentation)
            XCTAssertEqual(first.descriptionOverride, template.body)
            XCTAssertNil(first.startDate)
            XCTAssertNil(first.dueDate)
            XCTAssertNil(first.attachments)
            XCTAssertEqual(first.checklists.flatMap(\.items).map(\.title), template.actions)
            XCTAssertTrue(
                Set(first.checklists.flatMap(\.items).map(\.id))
                .isDisjoint(with: second.checklists.flatMap(\.items).map(\.id)))
            XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(first)), first)
        }

        var noteList = list     /* Note list */

        noteList.newItemPresentation = .note

        XCTAssertEqual(
            noteList.makeItem(id: 12, title: "Card", presentationOverride: .card, actions: []).presentation, .card)
        XCTAssertEqual(
            list.makeItem(id: 13, title: "Note", presentationOverride: .note, actions: []).presentation, .note)
        XCTAssertTrue(list.cards.isEmpty)
        XCTAssertEqual(QuickCaptureTemplate.blankCard.draftTitle(capturedTitle: ""), "")
        XCTAssertEqual(QuickCaptureTemplate.blankNote.draftTitle(capturedTitle: ""), "")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testQuickCreationKeepsTitleAndTemplateWritingAcrossLayout
    /// @brief      Verify the chosen template survives a compact-width layout change
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks
    ///             `XCTAssertTrue(textValues().contains("Keep this idea"))`;
    ///             `XCTAssertTrue(textValues().contains(QuickCaptureTemplate.smallPlan.body))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testQuickCreationKeepsTitleAndTemplateWritingAcrossLayout() async throws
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

        let host = UIHostingController(         /* Synthetic SwiftUI host */
            rootView: QuickNoteComposer(
                lists: .constant([KanbanList(id: 4, title: "Ideas", cards: [])]),
                initialListID: 4, initialTitle: "Keep this idea", template: .smallPlan
            )
            {
                _, _, _, _, _, _ in
                XCTFail("Layout changes must not create content")
            })

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host;

        window.makeKeyAndVisible()


        ///
        /// @fcn        PlenactBoardDocumentTests.testQuickCreationKeepsTitleAndTemplateWritingAcrossLayout.descendants(_:)
        /// @brief      Find descendants in the hosted view hierarchy
        /// @details    Recursively inspects native subviews. Returns all collected matches in
        ///             hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIView]) resulting values in the ordering described above
        ///
        func descendants(_ view: UIView) -> [UIView]
        {
            [view] + view.subviews.flatMap
            {
                descendants($0)
            }
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testQuickCreationKeepsTitleAndTemplateWritingAcrossLayout.textValues
        /// @brief      Prepare text values for the enclosing regression test
        /// @details    Supplies the local fixture for quick Creation Switch Keeps Title And
        ///             Template Writing. Uses `descendants(host.view).compactMap`
        ///
        /// @return     ([String]) resulting values in the ordering described above
        ///
        func textValues() -> [String]
        {
            descendants(host.view).compactMap
            {
                view in
                if let field = view as? UITextField
                {
                    return field.text
                }

                if let text = view as? UITextView
                {
                    return text.text
                }

                return nil
            }
        }


        for width in [CGFloat(393), 350, 393]
        {
            window.frame.size.width = width
            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()
            XCTAssertTrue(textValues().contains("Keep this idea"))
            XCTAssertTrue(textValues().contains(QuickCaptureTemplate.smallPlan.body))
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedTemplateComposerPrefillsTitleWithoutCreatingRecords
    /// @brief      Verify hosted template composer prefills title without creating records
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Uses the fixture and assertions
    ///             below to verify hosted Template Composer Prefills Title Without Creating Records
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testHostedTemplateComposerPrefillsTitleWithoutCreatingRecords() async throws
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
        /// @fcn        PlenactBoardDocumentTests.testHostedTemplateComposerPrefillsTitleWithoutCreatingRecords.fields(in:)
        /// @brief      Find fields in the hosted view hierarchy
        /// @details    Recursively inspects native subviews. Returns all collected matches in
        ///             hierarchy order
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     ([UIView]) resulting values in the ordering described above
        ///
        func fields(in view: UIView) -> [UIView]
        {
            let editable =                                                      /* Editable comparison fixture */
                (view is UITextField || view is UITextView) ? [view] : []

            return editable + view.subviews.flatMap
            {
                fields(in: $0)
            }
        }


        let draftKey = "InlineComposerTest." + UUID().uuidString        /* Draft key */

        defer
        {
            ListCreationDraft.clear(key: draftKey)
        }

        for template in [QuickCaptureTemplate.smallPlan, .idea, nil]
        {
            ListCreationDraft(title: "Older saved title", subtitle: "Retained subtitle", description:
                "Retained body"
            )
            .save(key: draftKey)

            let controller = UIHostingController(       /* Native view controller */
                rootView: QuickNoteComposer(
                    lists: .constant([KanbanList(id: 4, title: "Thursday", cards: [])]),
                    initialListID: 4, initialTitle: "Captured thought", draftKey: draftKey, template: template
                )
                {
                    _, _, _, _, _, _ in
                    XCTFail("Reviewing a template must not create a record")
                })

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = controller

            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            XCTAssertTrue(
                fields(in: controller.view).contains
                {
                    ($0 as? UITextField)?.text == "Captured thought" || ($0 as? UITextView)?.text ==
                        "Captured thought"
                })
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testOfflineLibraryContains400DistinctBundledIllustrations
    /// @brief      Verify the complete eight-category library is shipped with the app
    /// @details    Checks actual app resources, exact canvas dimensions, distinct bytes, and total
    ///             size. Does not enable covers or write personal media files
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Missing bundle resources, image decoding, or file-read errors
    ///
    func testOfflineLibraryContains400DistinctBundledIllustrations() throws
    {
        let categories = CoverCategory.allCases         /* Available attachment categories */

        XCTAssertEqual(categories.count, 8)

        for category in categories
        {
            XCTAssertEqual(category.images.count, 50, category.rawValue)
        }


        let images = categories.flatMap(\.images)       /* Synthetic image fixtures         */
        let names  = images.map(\.rawValue)             /* Bundled illustration asset names */

        XCTAssertEqual(names.count, 400)
        XCTAssertEqual(Set(names).count, 400)
        XCTAssertEqual(Set(images), Set(ExampleCoverImage.allCases))

        var distinctImages: Set<Data> = []      /* Distinct image fixtures  */
        var totalBytes                = 0       /* Combined image-data size */

        for name in names
        {
            let url = try XCTUnwrap(    /* Resource location */
                Bundle.main.url(        /* URL fixture for the request */

                    forResource: name, withExtension: "png", subdirectory: "CardCoverImages"

                ), "Missing bundled illustration: \(name)")

            let bytes = try Data(contentsOf: url)                                       /* Bundled illustration bytes   */
            let image = try XCTUnwrap(                                                  /* Image used by this operation */
                UIImage(data: bytes)?.cgImage, "Unreadable illustration: \(name)")      /* Decoded cropped-avatar image */

            XCTAssertEqual(image.width, 960, name)
            XCTAssertEqual(image.height, 480, name)
            XCTAssertTrue(distinctImages.insert(bytes).inserted, "Duplicate illustration: \(name)")

            totalBytes += bytes.count
        }


        XCTAssertEqual(distinctImages.count, 400)
        XCTAssertLessThan(totalBytes, 150_000_000, "Keep offline artwork within the 150 MB budget")

        let directory =                                                         /* Working directory location */
            try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent(
                "CardCoverImages")                                              /* Synthetic photo directory */

        let bundledNames = try FileManager.default.contentsOfDirectory(         /* Bundled names */
            at: directory, includingPropertiesForKeys: nil
        )                                                       /* Bundled example-photo names */
        .filter
        {
            $0.pathExtension == "png"
        }
        .map
        {
            $0.deletingPathExtension().lastPathComponent
        }


        XCTAssertEqual(Set(bundledNames), Set(names))
        XCTAssertEqual(Array(ExampleCoverImage.allCases.prefix(3)), [.garden, .mountains, .workspace])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalListExamplesContainSafeIndependentCards
    /// @brief      Verify the six example lists meet their content and compatibility contract
    /// @details    Checks card limits, unique local IDs, empty optional activity/media fields,
    ///             correct list ownership, and Codable round trips
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Collection encoding or decoding failures
    ///
    func testPersonalListExamplesContainSafeIndependentCards() throws
    {
        XCTAssertEqual(
            PersonalListExample.allCases.map(\.rawValue),
            [
                                "On the Table", "In the Queue", "Scheduled", "Shopping",
                                    "Up for Brew",
                                    "Misc"
            ])

        for example in PersonalListExample.allCases
        {
            let collection = example.makeCollection(existingTitles: [])         /* Collection state under verification */

            XCTAssertEqual(collection.kind, .list)
            XCTAssertEqual(collection.lists.count, 1)
            XCTAssertTrue(collection.isActive)
            XCTAssertTrue(collection.savedCardIDs.isEmpty)
            XCTAssertGreaterThanOrEqual(collection.cardCount, 5)
            XCTAssertLessThanOrEqual(collection.cardCount, 20)

            let cards = collection.lists[0].cards       /* Card records under inspection */

            XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
            XCTAssertEqual(Set(cards.map(\.word)).count, cards.count)

            for card in cards
            {
                XCTAssertEqual(card.listTitle, collection.title)
                XCTAssertFalse(card.word.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                XCTAssertFalse(card.descriptionOverride?.isEmpty ?? true)
                XCTAssertFalse((card.subtitleOverride ?? "").isEmpty)
                XCTAssertNotEqual(card.subtitleOverride, "Example")
                XCTAssertFalse(card.isTitleChecked)
                XCTAssertFalse(card.isSectionDivider)
                XCTAssertNil(card.startDate)
                XCTAssertNil(card.dueDate)
                XCTAssertTrue(card.checklists.isEmpty)
                XCTAssertTrue(card.comments.isEmpty)
                XCTAssertTrue(card.members.isEmpty)
                XCTAssertFalse(card.labelIDs.isEmpty)

                for attachment in card.attachments ?? []
                {
                    XCTAssertNotNil(attachment.exampleImage)
                    XCTAssertNil(attachment.fileName)
                    XCTAssertNil(attachment.url)
                }


                if card.coverAttachmentID != nil
                {
                    XCTAssertNotNil(card.coverAttachment)
                }
            }


            let restored = try JSONDecoder().decode(                            /* Restored value under verification */
                PersonalCollection.self, from: JSONEncoder().encode(collection)
            )

            XCTAssertEqual(restored, collection)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleDraftsDoNotWriteOrReplaceExistingCollections
    /// @brief      Preserve stored Week and personal work while generating or discarding examples
    /// @details    Uses isolated preferences, fresh draft identities, collision-safe naming, and an
    ///             explicit append/save; checks existing collections and Week bytes remain
    ///             unchanged
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Fixture setup, checked-save, or JSON encoding failures
    ///
    func testExampleDraftsDoNotWriteOrReplaceExistingCollections() throws
    {
        let suite    = "Plenact.PersonalExampleTests.\(UUID().uuidString)"      /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        let week = try JSONEncoder().encode(SampleData.lists)           /* Archived weekly-board fixture */

        defaults.set(week, forKey: "Plenact.Board.v1")

        var retained = PersonalCollection(      /* State retained for recovery */
            title: "Shopping", kind: .list)     /* Existing collection preserved during example drafting */

        retained.isArchived = true
        retained.lists[0].cards = [KanbanCard(id: 99, word: "Existing", listTitle: "Shopping", checklists: [])]
        retained.savedCardIDs = [99]

        try PersonalCollectionStore.saveChecked([retained], to: defaults)

        let originalBytes = defaults.data(                                                      /* Unmodified original bytes */
            forKey: "Plenact.PersonalCollections.v1")           /* Serialized bytes used by the fixture */
        let first =                                                                             /* First comparison value    */
            PersonalListExample.shopping.makeCollection(existingTitles: [retained.title]
            )                                                                                   /* First value in the comparison        */
        let second =                                                                            /* Second comparison value   */
            PersonalListExample.shopping.makeCollection(existingTitles: [retained.title, first.title]
            )           /* Second value in the comparison       */

        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.title, "Shopping (2)")
        XCTAssertEqual(second.title, "Shopping (3)")
        XCTAssertEqual(defaults.data(forKey: "Plenact.PersonalCollections.v1"), originalBytes)

        var renamed = first     /* Value after renaming */

        renamed.rename(to: "My shopping")

        XCTAssertTrue(renamed.lists[0].cards.allSatisfy
            {
                $0.listTitle == "My shopping"
            })
        XCTAssertEqual(renamed.lists[0].cards.map(\.id), first.lists[0].cards.map(\.id))

        try PersonalCollectionStore.saveChecked([retained, renamed], to: defaults)

        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), [retained, renamed])
        XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), week)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExampleLoadUndoSnapshotPersistsAndClears
    /// @brief      Round-trip the retained snapshot used by Load Example undo
    /// @details    Saves synthetic lists and today's selection in an isolated suite, then
    ///             explicitly clears them
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Preference-suite unwrap failures
    ///
    func testExampleLoadUndoSnapshotPersistsAndClears() throws
    {
        let suite    = "Plenact.ExampleLoadUndoTests.\(UUID().uuidString)"      /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        var lists    = Array(SampleData.lists.prefix(2))                        /* Ordered List records      */
        var archived =                                                          /* Archived records or state */
            KanbanList(id: 99, title: "Previous Week", cards: lists[1].cards)

        archived.isArchived = true

        lists.append(archived)
        lists[0].archiveCard(id: lists[0].cards[0].id)

        let snapshot = ExampleLoadUndoSnapshot(         /* Working state snapshot */
            lists: lists, todayListID: lists[1].id)     /* Persisted snapshot under verification */

        XCTAssertTrue(ExampleLoadUndoStore.save(lists: lists, todayListID: lists[1].id, to: defaults))
        XCTAssertEqual(ExampleLoadUndoStore.load(from: defaults), snapshot)

        ExampleLoadUndoStore.clear(from: defaults)

        XCTAssertNil(ExampleLoadUndoStore.load(from: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testStarterBoardDocumentRoundTrips
    /// @brief      Encode and decode the complete starter Board document
    /// @details    Verifies weekday lists, labels, and typed card assignees remain intact
    ///
    /// @return     (Void) succeeds when the versioned document round-trips without loss
    ///
    /// @throws     JSON encoding or decoding failures
    ///
    func testStarterBoardDocumentRoundTrips() throws
    {
        let document = PlenactBoardDocument(    /* Synthetic shared Board fixture */
            lists: SampleData.lists,
            labelLibrary: .starter
        )
        let encoded = try JSONEncoder().encode(document)                                        /* Versioned JSON */
        let decoded = try JSONDecoder().decode(PlenactBoardDocument.self, from: encoded)        /* Restored Board */

        XCTAssertEqual(decoded, document)
        XCTAssertNil(decoded.validationMessage)
        XCTAssertEqual(decoded.lists.map(\.title), SampleData.listTitles)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSampleDataSeedMapsKnownStarterAssigneeToJim
    /// @brief      Map only the known SampleData assignee to Jim's registered identity
    /// @details    Verifies the seed keeps weekday content and labels while leaving local sample
    ///             data unchanged
    ///
    /// @return     (Void) succeeds when the versioned seed remains valid and linked to Jim
    ///
    func testSampleDataSeedMapsKnownStarterAssigneeToJim()
    {
        let jim = PlenactRemoteUser(                            /* Authenticated editor identity for the seed */
            userID: "fb13a9ee-9107-47c3-bb4f-dff07fe57eba",
            username: "jim",
            displayName: "Jim",
            accountRole: "board_editor"
        )
        let document          = PlenactAPIClient.sampleDataDocument(for: jim)           /* Seed transformed for Jim */
        let seededAssignments = document.lists.flatMap(\.cards).flatMap(\.members)      /* All seed assignments     */

        XCTAssertNil(document.validationMessage)
        XCTAssertEqual(document.lists.map(\.title), SampleData.listTitles)
        XCTAssertEqual(document.labelLibrary, .starter)
        XCTAssertTrue(
            document.lists.flatMap(\.allCards).allSatisfy
            {
                $0.coverAttachmentID == nil && $0.attachments == nil && $0.listDisplayFormat == nil
            })

        XCTAssertEqual(seededAssignments.count, SampleData.lists.flatMap(\.cards).flatMap(\.members).count)
        XCTAssertTrue(
            seededAssignments.allSatisfy
            {
                $0.kind == .registeredUser && $0.userID == jim.userID && $0.displayName == jim.displayName
            })
        XCTAssertEqual(SampleData.lists[0].cards[0].members[0].kind, .manual)
    }
}


/// @section Purpose
///     Cover bundled subtitles and location-choice upgrades while retaining saved customizations
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testAllBuiltInCardsHaveAuthoredSubtitles
    /// @brief      Verify that bundled example and routine Cards have nonempty subtitles
    /// @details    Checks `subtitle.trimmingCharacters`, `subtitle` and
    ///             `PlanningRoutineLibrary.jmr.collection.lists.flatMap` against the expected
    ///             outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testAllBuiltInCardsHaveAuthoredSubtitles() throws
    {
        try PlanningRoutineStore.validate(.seeded)
        var groups = [SampleData.lists]
        groups += PlanningRoutineLibrary.seeded.templates.map { $0.collection.lists }
        groups += PersonalListExample.allCases.map { $0.makeCollection(existingTitles: []).lists }
        groups += PersonalBoardExample.allCases.map { $0.makeCollection(existingTitles: []).lists }
        groups += MixedListTemplate.allCases.map { $0.makeCollection(existingTitles: []).lists }
        let month = FullMonthExample.make()
        groups += month.document.weeks.map { $0.collection.lists }
        groups += month.collections.map(\.lists)
        for lists in groups
        {
            for card in lists.flatMap(\.cards) where !card.isSectionDivider
            {
                let subtitle = try XCTUnwrap(card.subtitleOverride, card.word)
                XCTAssertFalse(subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                               card.word)
                XCTAssertNotEqual(subtitle, "Example", card.word)
            }
        }
        XCTAssertEqual(PlanningRoutineLibrary.jmr.collection.lists.flatMap(\.cards)
            .first { $0.word == "Gym" }?.subtitleOverride, "Move your body, clear your mind")
        var custom = KanbanCard(id: 1, word: "Gym", listTitle: "My list")
        custom.subtitleOverride = "My own words"
        XCTAssertEqual(BuiltInCardSubtitles.enriched(custom), custom)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBundledSubtitleUpgradePreservesCustomTemplatesAndStoredData
    /// @brief      Verify subtitle upgrades preserve customized templates and do not rewrite saved
    ///             bytes on load
    /// @details    Checks `upgraded.bundledRoutineRevision`, `upgraded.templates.last` and
    ///             `upgraded.templates` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testBundledSubtitleUpgradePreservesCustomTemplatesAndStoredData() throws
    {
        let suite = "SubtitleUpgrade." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var library = PlanningRoutineLibrary.seeded
        library.bundledRoutineRevision = 7
        for index in library.templates.indices
        {
            for listIndex in library.templates[index].collection.lists.indices
            {
                for cardIndex in library.templates[index].collection.lists[listIndex].cards.indices
                {
                    library.templates[index].collection.lists[listIndex]
                        .cards[cardIndex].subtitleOverride = ""
                }
            }
        }
        var custom = library.templates[0]
        custom.id = UUID()
        custom.name = "My own routine"
        library.templates.append(custom)
        library.templates[0].collection.lists[0].cards[0].subtitleOverride = "Keep my subtitle"
        let original = try JSONEncoder().encode(library)
        defaults.set(original, forKey: PlanningRoutineStore.key)
        let calendarBytes = Data("Do not touch my scheduled cards".utf8)
        defaults.set(calendarBytes, forKey: PlanningCalendarStore.key)
        let upgraded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(upgraded.bundledRoutineRevision, 13)
        try PlanningRoutineStore.validate(upgraded)
        XCTAssertEqual(upgraded.templates.last, custom)
        XCTAssertEqual(upgraded.templates[0].collection.lists[0].cards[0].subtitleOverride,
                       "Keep my subtitle")
        XCTAssertTrue(upgraded.templates.dropLast().flatMap { $0.collection.lists }
            .flatMap(\.cards).filter { !$0.isSectionDivider }
            .allSatisfy { !($0.subtitleOverride ?? "").isEmpty })
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), original)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), calendarBytes)
    }
}


/// @section Purpose
///     Cover bundled subtitles and location-choice upgrades while retaining saved customizations
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBundledJmrLocationChoicesPreserveCustomTemplatesDuringUpgrade
    /// @brief      Verify seeded Jmr location choices and the in-memory upgrade without rewriting
    ///             stored data
    /// @details    Checks that `candidates.isEmpty` is false
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testBundledJmrLocationChoicesPreserveCustomTemplatesDuringUpgrade() throws
    {
        var library = PlanningRoutineLibrary.seeded
        let candidates = library.templates.enumerated().flatMap
        {
            index, template in
            template.collection.lists.flatMap(\.cards).filter
                { $0.word == "Morning Starbucks Pow-wow" }.map { (index, $0) }
        }
        XCTAssertFalse(candidates.isEmpty)
        for (_, card) in candidates
        {
            XCTAssertEqual(card.location, ExampleCardLocations.starbucks)
            XCTAssertEqual(card.locationOptions, ExampleCardLocations.morningLocationOptions)
        }
        let index = try XCTUnwrap(candidates.first?.0)
        library.bundledRoutineRevision = 8
        for list in library.templates[index].collection.lists.indices
        {
            for item in library.templates[index].collection.lists[list].cards.indices
            {
                library.templates[index].collection.lists[list].cards[item].locationOptions = nil
            }
        }
        let suite = "Plenact.LocationTemplateUpgrade." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let bytes = try JSONEncoder().encode(library)
        defaults.set(bytes, forKey: PlanningRoutineStore.key)
        let upgraded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(upgraded.bundledRoutineRevision, 13)
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), bytes,
                       "Loading must not rewrite saved templates")
        XCTAssertTrue(upgraded.templates[index].collection.lists.flatMap(\.cards)
            .filter { $0.word == "Morning Starbucks Pow-wow" }
            .allSatisfy { $0.locationOptions == ExampleCardLocations.morningLocationOptions })
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testAllBuiltInExamplesAndTemplatesHaveResolvableLabels
    /// @brief      Verify all built in examples and templates have resolvable labels
    /// @details    Checks that `card.labelIDs.isEmpty` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testAllBuiltInExamplesAndTemplatesHaveResolvableLabels() throws
    {
        let catalog = Set(LabelLibrary.starter.includingDayAreas.labels.map(\.id))
        var groups = [SampleData.lists]
        groups += PlanningRoutineLibrary.seeded.templates.map { $0.collection.lists }
        groups += PersonalListExample.allCases.map { $0.makeCollection(existingTitles: []).lists }
        groups += PersonalBoardExample.allCases.map { $0.makeCollection(existingTitles: []).lists }
        groups += MixedListTemplate.allCases.map { $0.makeCollection(existingTitles: []).lists }
        let month = FullMonthExample.make()
        groups += month.document.weeks.map { $0.collection.lists }
        groups += month.collections.map(\.lists)
        for lists in groups
        {
            for card in lists.flatMap(\.allCards) where !card.isSectionDivider
            {
                XCTAssertFalse(card.labelIDs.isEmpty, card.word)
                XCTAssertTrue(Set(card.labelIDs).isSubset(of: catalog), card.word)
            }
        }
        var custom = KanbanCard(id: 1, word: "Gym", listTitle: "Work", checklists: [])
        custom.labelIDs = ["my-own-label"]
        XCTAssertEqual(BuiltInCardLabels.enriched(custom), custom)
        custom.labelIDs = []
        XCTAssertEqual(BuiltInCardLabels.enriched(custom).labelIDs, ["day-health"])
        let divider = KanbanCard(id: 2, word: "--- Morning", listTitle: "Monday", checklists: [])
        XCTAssertEqual(BuiltInCardLabels.enriched(divider), divider)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testBundledTemplateHeadersSurviveApplicationWithFreshIdentities
    /// @brief      Verify bundled template headers survive application with fresh identities
    /// @details    Checks that `source.isEmpty` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testBundledTemplateHeadersSurviveApplicationWithFreshIdentities() throws
    {
        let now = Date.now
        let calendar = Calendar.current
        for template in PlanningRoutineLibrary.seeded.templates
        {
            let source = template.collection.lists.flatMap(\.cards).filter { !$0.isSectionDivider && $0.presentation != .note }
            XCTAssertFalse(source.isEmpty)
            for card in source
            {
                let header = try XCTUnwrap(card.headerAttachment, "Missing header: \(template.name) / \(card.word)")
                XCTAssertTrue(CardHeaderImageLibrary.defaults.contains(try XCTUnwrap(header.exampleImage)))
            }
            let result = try PlanningTemplateApplication.apply(template,
                to: DatedPlanningWeek.make(for: now, calendar: calendar), date: now,
                calendar: calendar, mode: .add)
            for card in result.collection.lists.flatMap(\.cards).filter({ !$0.isSectionDivider && $0.presentation != .note })
            {
                let header = try XCTUnwrap(card.headerAttachment, "Copied header: \(card.word)")
                XCTAssertFalse(source.flatMap { $0.attachments ?? [] }.contains { $0.id == header.id })
                XCTAssertEqual(header.exampleImage, BuiltInTemplateHeaders.image(for: card.word))
            }
        }
        XCTAssertEqual(BuiltInTemplateHeaders.image(for: "Gym"), .strengthSession)
        XCTAssertEqual(BuiltInTemplateHeaders.image(for: "Sleep"), .sleepHabit)
        XCTAssertEqual(BuiltInTemplateHeaders.image(for: "Morning Starbucks Pow-wow"), .coffeeBreak)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHeaderUpgradePreservesChosenHeadersAndStoredBytes
    /// @brief      Verify header upgrade preserves chosen headers and stored bytes
    /// @details    Checks `loaded.templates`, `defaults.data` and `loaded.bundledRoutineRevision`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testHeaderUpgradePreservesChosenHeadersAndStoredBytes() throws
    {
        let suite = "HeaderUpgrade." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var library = PlanningRoutineLibrary.seeded
        library.bundledRoutineRevision = 9
        var template = library.templates[0]
        let list = try XCTUnwrap(template.collection.lists.indices.first)
        let item = try XCTUnwrap(template.collection.lists[list].cards.indices.first {
            !template.collection.lists[list].cards[$0].isSectionDivider
        })
        var card = template.collection.lists[list].cards[item]
        let chosen = KanbanAttachment(mediaKind: .photo, exampleImage: .garden)
        card.attachments = (card.attachments ?? []) + [chosen]
        try card.setHeaderPhoto(CardHeaderPhoto(attachmentID: chosen.id))
        template.collection.lists[list].cards[item] = card
        library.templates[0] = template
        let data = try JSONEncoder().encode(library)
        defaults.set(data, forKey: PlanningRoutineStore.key)
        let baseline = try JSONDecoder().decode(PlanningRoutineLibrary.self, from: data)
        let loaded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(loaded.templates[0].collection.lists[list].cards[item],
                       baseline.templates[0].collection.lists[list].cards[item])
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), data)
        XCTAssertEqual(loaded.bundledRoutineRevision, 13)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testQuietPaperFolds
    /// @brief      Verify quiet paper folds
    /// @details    Checks `PaperFold.allCases.map`, `PaperFold.key` and `InactiveCardStyle.resolve`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testQuietPaperFolds()
    {
        XCTAssertEqual(PaperFold.allCases.map(\.size), [12, 16, 14])
        let profile = UUID()
        XCTAssertNotEqual(PaperFold.key(for: profile), PaperFold.key(for: UUID()))
        XCTAssertNotEqual(PaperFold.key(for: profile), PaperFold.key(for: nil))
        var card = KanbanCard(id: 1, word: "Gym", listTitle: "Today")
        let choice = InactiveCardStyle.quietPaper.rawValue
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: choice), .original)
        card.isInactive = true
        var appearance = ItemAppearance()
        appearance.inactiveStyle = .compactPaperItalics
        card.appearance = appearance
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: choice), .quietPaper)
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "original"), .compactPaperItalics)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInactiveStyleResolutionAndJmrTemplateOverride
    /// @brief      Verify inactive style resolution and jmr template override
    /// @details    Checks that `appearance.isEmpty` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInactiveStyleResolutionAndJmrTemplateOverride() throws
    {
        var card = KanbanCard(id: 1, word: "Gym", listTitle: "Today")
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "paperItalics"), .original)
        card.isInactive = true
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "unknown"), .original)
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "paperItalics"), .paperItalics)
        var appearance = ItemAppearance()
        appearance.inactiveStyle = .compactPaperItalics
        XCTAssertFalse(appearance.isEmpty)
        card.appearance = appearance
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "original"), .compactPaperItalics)
        let copy = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(copy.appearance?.inactiveStyle, .compactPaperItalics)
        let jmr = PlanningRoutineLibrary.jmr
        XCTAssertTrue(jmr.collection.lists.flatMap(\.cards).filter { !$0.isSectionDivider }
            .allSatisfy { $0.appearance?.inactiveStyle == .compactPaperItalics })
        let now = Date.now
        let applied = try PlanningTemplateApplication.apply(jmr, to: DatedPlanningWeek.make(for: now),
            date: now, calendar: .current, mode: .add)
        XCTAssertTrue(applied.collection.lists.flatMap(\.cards).filter { !$0.isSectionDivider }
            .allSatisfy { $0.appearance?.inactiveStyle == .compactPaperItalics })
        for template in PlanningRoutineLibrary.seeded.templates where template.id != PlanningRoutineLibrary.jmrID
        {
            XCTAssertTrue(template.collection.lists.flatMap(\.cards).allSatisfy { $0.appearance?.inactiveStyle == nil })
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInactiveStylesRenderWithoutChangingCardAndCompactRowsShrink
    /// @brief      Verify inactive styles render without changing card and compact rows shrink
    /// @details    Checks `XCTUnwrap` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testInactiveStylesRenderWithoutChangingCardAndCompactRowsShrink() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKey() }
        var heights: [InactiveCardStyle: CGFloat] = [:]
        for style in InactiveCardStyle.allCases
        {
            var card = KanbanCard(id: 1, word: "Gym", listTitle: "Today", checklists: [],
                subtitleOverride: "Move your body, clear your mind")
            card.isInactive = true
            var appearance = ItemAppearance()
            appearance.inactiveStyle = style
            card.appearance = appearance
            let controller = UIHostingController(rootView: VStack {
                Text(style.title)
                KanbanCardView(card: card, height: 180, displaySettings: BoardDisplaySettings(),
                    labelLibrary: .starter, onUpdateCard: { _ in XCTFail("Display must not edit") },
                    onDeleteCard: { XCTFail("Display must not delete") }, onArchiveCard: {}, onToggle: {})
                    .environment(\.inactiveCardSelection, .constant(style.rawValue))
            }.padding().frame(maxHeight: .infinity, alignment: .top))
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = controller
            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            let preview = UIHostingController(rootView: KanbanCardView(card: card, height: 180,
                displaySettings: BoardDisplaySettings(), labelLibrary: .starter,
                onUpdateCard: { _ in }, onDeleteCard: {}, onArchiveCard: {}, onToggle: {})
                    .environment(\.inactiveCardSelection, .constant(style.rawValue)))
            heights[style] = preview.sizeThatFits(in: CGSize(width: 350, height: 1000)).height
            let image = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = style.title
            attachment.lifetime = .keepAlways
            add(attachment)
            if style == .compactPaperItalics {
                try image.pngData()?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("plenact-inactive-style.png"))
            }
        }
        XCTAssertLessThan(try XCTUnwrap(heights[.quietPaper]), try XCTUnwrap(heights[.compactPaperItalics]))
        XCTAssertLessThan(try XCTUnwrap(heights[.compactPaperItalics]), try XCTUnwrap(heights[.original]))
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testJmrInactiveStyleUpgradeFillsOnlyMissingTemplatePreferences
    /// @brief      Verify jmr inactive style upgrade fills only missing template preferences
    /// @details    Checks `upgraded.templates` and `WorkspacePayload.read` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testJmrInactiveStyleUpgradeFillsOnlyMissingTemplatePreferences() throws
    {
        let suite = "JmrInactiveStyle." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var library = PlanningRoutineLibrary.seeded
        library.bundledRoutineRevision = 10
        let index = try XCTUnwrap(library.templates.firstIndex { $0.id == PlanningRoutineLibrary.jmrID })
        for list in library.templates[index].collection.lists.indices
        {
            for card in library.templates[index].collection.lists[list].cards.indices
            {
                library.templates[index].collection.lists[list].cards[card].appearance?.inactiveStyle = nil
            }
        }
        let list = 0
        let first = try XCTUnwrap(library.templates[index].collection.lists[list].cards.indices.first {
            !library.templates[index].collection.lists[list].cards[$0].isSectionDivider
        })
        library.templates[index].collection.lists[list].cards[first].appearance?.inactiveStyle = .sideRail
        let bytes = try JSONEncoder().encode(library)
        try WorkspacePayload.write(bytes, key: PlanningRoutineStore.key, in: defaults)
        let upgraded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(upgraded.templates[index].collection.lists[list].cards[first].appearance?.inactiveStyle, .sideRail)
        XCTAssertTrue(upgraded.templates[index].collection.lists.dropFirst().flatMap(\.cards)
            .filter { !$0.isSectionDivider }.allSatisfy { $0.appearance?.inactiveStyle == .compactPaperItalics })
        XCTAssertEqual(try WorkspacePayload.read(PlanningRoutineStore.key, in: defaults), bytes)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInactiveStylesFitDarkModeAndAccessibilityText
    /// @brief      Verify inactive styles fit dark mode and accessibility text
    /// @details    Checks `size.height.isFinite` and `size.width` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testInactiveStylesFitDarkModeAndAccessibilityText() throws
    {
        for style in InactiveCardStyle.allCases
        {
            var card = KanbanCard(id: 1, word: "Morning Starbucks Pow-wow", listTitle: "Today",
                checklists: [], subtitleOverride: "Coffee, conversation, and a little direction")
            card.isInactive = true
            var appearance = ItemAppearance()
            appearance.inactiveStyle = style
            card.appearance = appearance
            let controller = UIHostingController(rootView:
                KanbanCardView(card: card, height: 180, displaySettings: BoardDisplaySettings(),
                    labelLibrary: .starter, onUpdateCard: { _ in XCTFail("Render only") },
                    onDeleteCard: {}, onArchiveCard: {}, onToggle: {})
                    .environment(\.inactiveCardSelection, .constant(style.rawValue))
                    .environment(\.colorScheme, .dark)
                    .environment(\.dynamicTypeSize, .accessibility3))
            let size = controller.sizeThatFits(in: CGSize(width: 320, height: 2000))
            XCTAssertTrue(size.height.isFinite && size.height > 0)
            XCTAssertLessThanOrEqual(size.width, 320)
        }
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedCardStyleCanBeDisabledWithoutChangingInactiveState
    /// @brief      Verify completed card style can be disabled without changing inactive state
    /// @details    Checks that `card.isInactive` is false and `card.isTitleChecked` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletedCardStyleCanBeDisabledWithoutChangingInactiveState() throws
    {
        var card = KanbanCard(id: 1, word: "Gym", listTitle: "Today")
        card.isTitleChecked = true
        var appearance = ItemAppearance()
        appearance.inactiveStyle = .compactPaperItalics
        card.appearance = appearance
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "original"), .compactPaperItalics)
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "paperItalics", applyToCompleted: false), .original)
        XCTAssertFalse(card.isInactive)
        XCTAssertTrue(card.isTitleChecked)
        card.isInactive = true
        XCTAssertEqual(InactiveCardStyle.resolve(card: card, defaultValue: "original", applyToCompleted: false), .compactPaperItalics)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedCardFilteringMapsReorderingWithoutDeletingHiddenRows
    /// @brief      Verify completed card filtering maps reordering without deleting hidden rows
    /// @details    Checks `DaySections.visible`, `move.id` and `move.index` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletedCardFilteringMapsReorderingWithoutDeletingHiddenRows() throws
    {
        var completed = KanbanCard(id: 0, word: "Done", listTitle: "Today")
        completed.isTitleChecked = true
        let unfinished = KanbanCard(id: 1, word: "Next", listTitle: "Today")
        let last = KanbanCard(id: 2, word: "Later", listTitle: "Today")
        var note = KanbanCard(id: 3, word: "Notes", listTitle: "Today")
        note.presentation = .note
        note.isTitleChecked = true
        let cards = [completed, unfinished, last, note]
        XCTAssertEqual(DaySections.visible(cards, hidingCompleted: true).map(\.id), [1, 2])
        XCTAssertEqual(DaySections.visible(cards).map(\.id), [0, 1, 2, 3])
        let move = try XCTUnwrap(DaySections.visibleMove(cards, sourceOffsets: IndexSet(integer: 0),
            destinationOffset: 2, hidingCompleted: true))
        XCTAssertEqual(move.id, 1)
        XCTAssertEqual(move.index, 3)
        XCTAssertEqual(cards[0], completed)
        let list = KanbanList(id: 9, title: "Today", cards: cards)
        XCTAssertEqual(BoardGalleryGroup.groups(in: list, hidingCompleted: true).flatMap { $0.cards.map(\.id) }, [1, 2])
        XCTAssertFalse(CompletedCardDisplay.allComplete(cards))
        let divider = KanbanCard(id: 4, word: "--- Tasks", listTitle: "Today", isDivider: true)
        XCTAssertFalse(CompletedCardDisplay.allComplete([]))
        XCTAssertFalse(CompletedCardDisplay.allComplete([divider]))
        XCTAssertTrue(CompletedCardDisplay.allComplete([divider, completed, note]))
        XCTAssertTrue(DaySections.visible([divider, completed, note], hidingCompleted: true).isEmpty)
        // Today’s Focus and Library retain their existing Card-only setting.
        XCTAssertFalse(CompletedCardDisplay.hides(note, enabled: true))
        XCTAssertFalse(CompletedCardDisplay.hides(completed, enabled: false))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionVisibilityScopesSeparateBoardsListsAndDates
    /// @brief      Verify completion visibility scopes separate boards lists and dates
    /// @details    Checks `keys` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testCompletionVisibilityScopesSeparateBoardsListsAndDates()
    {
        let owner = UUID()
        let other = UUID()
        let keys = [
            CompletedCardDisplay.workspaceKey(owner: owner),
            CompletedCardDisplay.workspaceKey(owner: other),
            CompletedCardDisplay.workspaceKey(owner: owner, listID: 1),
            CompletedCardDisplay.workspaceKey(owner: owner, listID: 2),
            CompletedCardDisplay.workspaceKey(owner: other, listID: 1),
            CompletedCardDisplay.workspaceKey(owner: owner, listID: 1, day: "2026-12-18"),
            CompletedCardDisplay.workspaceKey(owner: owner, listID: 1, day: "2026-12-19")
        ]
        XCTAssertEqual(Set(keys).count, keys.count)
        XCTAssertEqual(keys[5], CompletedCardDisplay.workspaceKey(owner: nil, day: "2026-12-18"))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletedDaysAreCalendarDatesBeforeTodayNotTaskCompletion
    /// @brief      Verify completed days are calendar dates before today not task completion
    /// @details    Checks `CompletedCardDisplay.isPastDay` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCompletedDaysAreCalendarDatesBeforeTodayNotTaskCompletion() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        ///
        /// @fcn        PlenactBoardDocumentTests.testCompletedDaysAreCalendarDatesBeforeTodayNotTaskCompletion.date(_:)
        /// @brief      Resolve date
        /// @details    Returns `try XCTUnwrap(PlanningDate.date(text, calendar: calendar))`
        ///
        /// @param[in]  text  Text to process
        ///
        /// @return     (Date) date
        ///
        /// @throws     Propagates errors from the throwing calls in date
        ///
        func date(_ text: String) throws -> Date { try XCTUnwrap(PlanningDate.date(text, calendar: calendar)) }


        let today = try date("2026-02-01")
        XCTAssertTrue(CompletedCardDisplay.isPastDay(try date("2026-01-01"), now: today, calendar: calendar))
        XCTAssertTrue(CompletedCardDisplay.isPastDay(try date("2026-01-31"), now: today, calendar: calendar))
        XCTAssertFalse(CompletedCardDisplay.isPastDay(calendar.startOfDay(for: today), now: today, calendar: calendar))
        XCTAssertFalse(CompletedCardDisplay.isPastDay(try date("2026-02-02"), now: today, calendar: calendar))
        XCTAssertFalse(CompletedCardDisplay.isPastDay(nil, now: today, calendar: calendar))
        let afterDST = try date("2026-03-09")
        XCTAssertTrue(CompletedCardDisplay.isPastDay(try date("2026-03-08"), now: afterDST, calendar: calendar))
        XCTAssertTrue(CompletedCardDisplay.isPastDay(try date("2025-12-31"), now: try date("2026-01-01"), calendar: calendar))
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testMyWeekRenamePreservesIdentityDefaultAndPersonalizedContent
    /// @brief      Verify my week rename preserves identity default and personalized content
    /// @details    Checks `loaded.templates`, `loaded.defaultWeekID` and
    ///             `PlanningRoutineStore.load` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMyWeekRenamePreservesIdentityDefaultAndPersonalizedContent() throws
    {
        let suite = "PlenactTests.MyWeekRename." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var library = PlanningRoutineLibrary.seeded
        let index = try XCTUnwrap(library.templates.firstIndex { $0.id == PlanningRoutineLibrary.jmrID })
        library.templates[index].name = "Jmr"
        library.templates[index].collection.lists[0].cards[0].word = "My personal morning"
        library.defaultWeekID = PlanningRoutineLibrary.jmrID
        library.bundledRoutineRevision = 11
        let original = library.templates[index]
        defaults.set(try JSONEncoder().encode(library), forKey: PlanningRoutineStore.key)
        let loaded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(loaded.templates[index].name, "My Week")
        XCTAssertEqual(loaded.templates[index].id, original.id)
        XCTAssertEqual(loaded.templates[index].collection, original.collection)
        XCTAssertEqual(loaded.defaultWeekID, library.defaultWeekID)
        library.templates[index].name = "Justin's custom routine"
        defaults.set(try JSONEncoder().encode(library), forKey: PlanningRoutineStore.key)
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults).templates[index].name, "Justin's custom routine")
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testAdditionalWeekRoutinesUpgradeOnceWithoutChangingDefaultOrExistingContent
    /// @brief      Verify additional week routines upgrade once without changing default or
    ///             existing content
    /// @details    Checks `additions.map`, `routine.kind` and `routine.weekdays.count` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testAdditionalWeekRoutinesUpgradeOnceWithoutChangingDefaultOrExistingContent() throws
    {
        let suite = "PlenactTests.AdditionalRoutines." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let additions = PlanningRoutineLibrary.additionalWeekRoutines
        XCTAssertEqual(additions.map(\.name), ["A gentle week", "Work & recovery", "Make room to create"])
        XCTAssertEqual(Set(additions.map(\.id)).count, 3)
        for routine in additions
        {
            XCTAssertEqual(routine.kind, .week)
            XCTAssertEqual(routine.weekdays.count, 7)
            XCTAssertGreaterThan(routine.itemCount, 0)
            XCTAssertTrue(routine.collection.lists.flatMap(\.cards).allSatisfy
                { !$0.isTitleChecked && $0.startDate == nil && $0.dueDate == nil })
        }
        var legacy = PlanningRoutineLibrary.seeded
        legacy.templates.removeAll { item in additions.contains { $0.id == item.id } }
        legacy.defaultWeekID = PlanningRoutineLibrary.jmrID
        legacy.bundledRoutineRevision = 11
        let original = legacy.templates
        let data = try JSONEncoder().encode(legacy)
        defaults.set(data, forKey: PlanningRoutineStore.key)
        let loaded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(Array(loaded.templates.prefix(original.count)), original)
        XCTAssertEqual(loaded.templates.count, original.count + 3)
        XCTAssertEqual(loaded.defaultWeekID, legacy.defaultWeekID)
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), data)
        var edited = loaded
        edited.templates.removeAll { $0.id == additions[0].id }
        _ = try PlanningRoutineStore.save(edited, baseline: loaded, to: defaults)
        XCTAssertFalse(try PlanningRoutineStore.load(from: defaults).templates.contains { $0.id == additions[0].id })
    }
}

///
/// Completion filter probe
///
/// @section    Purpose
///     Report the current completion filter to the host test
///
private struct CompletionFilterProbe: View
{
    @Environment(\.workspaceCompletionFilter) private var filter
    let report: (WorkspaceCompletionFilter?) -> Void

    ///
    /// @fcn        CompletionFilterProbe.body
    /// @brief      Build the completion filter probe interface
    /// @details    Composes `CompletionFilterButton` for CompletionFilterProbe
    ///
    /// @return     (some View) completion filter probe content
    ///
    var body: some View
    {
        CompletionFilterButton()
            .onChange(of: filter?.hidden, initial: true) { report(filter) }
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionFilterInheritsThenRemembersEachLocalChoice
    /// @brief      Verify completion filter inherits then remembers each local choice
    /// @details    Checks `XCTUnwrap`, `defaults.bool` and `defaults.object` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletionFilterInheritsThenRemembersEachLocalChoice() async throws
    {
        let suite = "CompletionFilter." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: CompletedCardDisplay.hideCardsKey)
        let owner = UUID()
        let board = CompletedCardDisplay.workspaceKey(owner: owner)
        let list = CompletedCardDisplay.workspaceKey(owner: owner, listID: 1)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil }
        var current: WorkspaceCompletionFilter?

        ///
        /// @fcn        PlenactBoardDocumentTests.testCompletionFilterInheritsThenRemembersEachLocalChoice.mount(_:)
        /// @brief      Handle mount
        /// @details    Uses `window.rootViewController?.view.layoutIfNeeded` and `Task.sleep`
        ///
        /// @param[in]  key  Lookup key
        ///
        /// @return     (Void) No return value
        ///
        /// @throws     Propagates errors from the throwing calls in mount
        ///
        func mount(_ key: String) async throws
        {
            current = nil
            let view = CompletionFilterScope(key: key, lists: { [] }) { _ in
                CompletionFilterProbe { current = $0 }
            }.defaultAppStorage(defaults)
            window.rootViewController = UIHostingController(rootView: view)
            window.isHidden = false
            window.rootViewController?.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
        }


        try await mount(board)
        XCTAssertTrue(try XCTUnwrap(current).hidden)
        try XCTUnwrap(current).toggle()
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertFalse(try XCTUnwrap(current).hidden)
        XCTAssertTrue(defaults.bool(forKey: CompletedCardDisplay.hideCardsKey))
        try await mount(list)
        XCTAssertTrue(try XCTUnwrap(current).hidden)
        XCTAssertNil(defaults.object(forKey: list))
        try await mount(board)
        XCTAssertFalse(try XCTUnwrap(current).hidden)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCompletionPresentationAndExit
    /// @brief      Verify completion presentation and exit
    /// @details    Checks `CompletedCardStyle.preference`, `style.layout` and
    ///             `CompletedCardStyle.sageCompact.layout` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCompletionPresentationAndExit() async throws {
        var card = KanbanCard(id: 1, word: "Morning walk", listTitle: "Today", checklists: [],
            subtitleOverride: "Take the long way home")
        let active = card
        card.isTitleChecked = true
        XCTAssertEqual(CompletedCardStyle.preference("", legacyEnabled: false), .original)
        XCTAssertEqual(CompletedCardStyle.preference("", legacyEnabled: true), .sageCompact)
        for style in CompletedCardStyle.allCases {
            XCTAssertEqual(CompletedCardStyle.preference(style.rawValue, legacyEnabled: false), style)
            XCTAssertEqual(style.layout(for: active, inactiveDefault: "sideRail"), .original)
        }
        XCTAssertEqual(CompletedCardStyle.sageCompact.layout(for: card, inactiveDefault: "sideRail"), .compact)
        XCTAssertEqual(CompletedCardStyle.matchInactive.layout(for: card, inactiveDefault: "sideRail"), .sideRail)
        var previous = KanbanCard(id: 2, word: "Earlier", listTitle: "Today")
        previous.isTitleChecked = true
        XCTAssertEqual(DaySections.visible([previous, card], hidingCompleted: true, retaining: [1]).map { $0.id }, [1])
        XCTAssertTrue(DaySections.visible([previous, card], hidingCompleted: true).isEmpty)
        XCTAssertEqual(DaySections.visible([previous, active], hidingCompleted: true).map { $0.id }, [1])

        let content = VStack(spacing: 10) {
            ForEach([active, card], id: \.isTitleChecked) { item in
                KanbanCardView(card: item, height: 180, displaySettings: BoardDisplaySettings(),
                    labelLibrary: .starter, onUpdateCard: { _ in XCTFail("Display must not edit") },
                    onDeleteCard: { XCTFail("Display must not delete") }, onArchiveCard: {}, onToggle: {})
            }
        }.padding().frame(width: 360).background(Color(.systemGroupedBackground))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let key = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; key?.makeKey() }
        let controller = UIHostingController(rootView: content.ignoresSafeArea())
        let size = controller.sizeThatFits(in: CGSize(width: 360, height: 1000))
        XCTAssertGreaterThan(size.height, 100)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        for mode in [UIUserInterfaceStyle.light, .dark] {
            window.overrideUserInterfaceStyle = mode
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            let image = UIGraphicsImageRenderer(size: size).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let snapshot = XCTAttachment(image: image)
            snapshot.name = mode == .light ? "Completion light" : "Completion dark"
            snapshot.lifetime = .keepAlways
            add(snapshot)
        }
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testAlanClinicRoutineUpgradeAndSchedule
    /// @brief      Verify alan clinic routine upgrade and schedule
    /// @details    Checks that `withoutJustin.defaultWeekID` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testAlanClinicRoutineUpgradeAndSchedule() throws {
        let suite = "PlenactTests.Alan." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = try PlanningRoutineStore.load(from: defaults)
        let justin = try XCTUnwrap(fresh.templates.firstIndex { $0.id == PlanningRoutineLibrary.jmrID })
        let alan = try XCTUnwrap(fresh.templates.first { $0.id == PlanningRoutineLibrary.alanID })
        XCTAssertEqual(fresh.templates[justin + 1], alan)
        XCTAssertTrue(fresh.templates[justin].exampleSubtitle?.contains("Justin") == true)
        XCTAssertTrue(alan.exampleSubtitle?.contains("Alan") == true)
        XCTAssertEqual(alan.kind, .week)
        XCTAssertEqual(alan.weekdays.count, 7)
        XCTAssertEqual(alan.itemCount, 37)
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let monday = try XCTUnwrap(PlanningDate.date("2027-03-15", calendar: calendar))
        let week = try PlanningTemplateApplication.apply(alan,
            to: DatedPlanningWeek.make(for: monday, calendar: calendar), date: monday,
            calendar: calendar, mode: .add, now: monday)
        let expectedStarts = [1: [1020], 2: [420, 480, 510, 720, 780, 1020],
                              3: [420, 480, 510, 720, 780, 1020], 4: [480, 600, 720, 840],
                              5: [420, 480, 510, 720, 780, 1020], 6: [420, 480, 510, 720, 780, 840], 7: [540]]
        for date in PlanningDate.days(in: week.startKey, calendar: calendar) {
            let id = try XCTUnwrap(week.dayListIDs[PlanningDate.key(date, calendar: calendar)])
            let list = try XCTUnwrap(week.collection.lists.first { $0.id == id })
            let timed = list.cards.compactMap(\.startDate)
            XCTAssertTrue(timed.allSatisfy { calendar.isDate($0, inSameDayAs: date) })
            let minutes = timed.map { calendar.component(.hour, from: $0) * 60 + calendar.component(.minute, from: $0) }
            XCTAssertEqual(minutes.sorted(), expectedStarts[calendar.component(.weekday, from: date)])
        }
        let day = try XCTUnwrap(week.dayListIDs["2027-03-15"])
        let cards = try XCTUnwrap(week.collection.lists.first { $0.id == day }).cards
        let visit = try XCTUnwrap(cards.first { $0.word == "Morning patient visits" })
        let start = try XCTUnwrap(visit.startDate)
        XCTAssertEqual(calendar.component(.hour, from: start), 8)
        XCTAssertEqual(calendar.component(.minute, from: start), 30)
        XCTAssertEqual(try XCTUnwrap(visit.dueDate).timeIntervalSince(start), 3 * 3600)
        XCTAssertEqual(visit.routineOrigin?.templateID, alan.id)

        var legacy = fresh
        legacy.templates.removeAll { $0.id == alan.id }
        legacy.templates[justin].name = "Personal week"
        legacy.defaultWeekID = PlanningRoutineLibrary.jmrID
        legacy.bundledRoutineRevision = 12
        let bytes = try JSONEncoder().encode(legacy)
        defaults.set(bytes, forKey: PlanningRoutineStore.key)
        let upgraded = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(upgraded.templates[justin + 1], alan)
        XCTAssertEqual(upgraded.templates.filter { $0.id != alan.id }, legacy.templates)
        XCTAssertEqual(upgraded.defaultWeekID, legacy.defaultWeekID)
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), bytes)
        var removed = upgraded
        removed.templates.removeAll { $0.id == alan.id }
        _ = try PlanningRoutineStore.save(removed, baseline: upgraded, to: defaults)
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults).templates, legacy.templates)

        legacy.templates.remove(at: justin)
        legacy.defaultWeekID = nil
        defaults.set(try JSONEncoder().encode(legacy), forKey: PlanningRoutineStore.key)
        let withoutJustin = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(withoutJustin.templates, legacy.templates + [alan])
        XCTAssertNil(withoutJustin.defaultWeekID)
    }
}

///
/// Paper preference probe
///
/// @section    Purpose
///     Observe how fold preferences affect the selected paper treatment
///
private struct PaperPreferenceProbe: View {
    @Environment(\.inactiveCardSelection) var selection
    @Environment(\.quietPaperFold) var fold
    let observed: () -> Void

    ///
    /// @fcn        PaperPreferenceProbe.body
    /// @brief      Build the paper preference probe interface
    /// @details    Composes `XCTAssertEqual` for PaperPreferenceProbe
    ///
    /// @return     (some View) paper preference probe content
    ///
    var body: some View {
        Color.clear
            .onAppear {
                XCTAssertEqual(fold.wrappedValue, .natural)
                XCTAssertEqual(selection.wrappedValue, InactiveCardStyle.quietPaper.rawValue)
                selection.wrappedValue = InactiveCardStyle.original.rawValue
                fold.wrappedValue = .warm
            }
            .onChange(of: selection.wrappedValue == "original" && fold.wrappedValue == .warm) { _, applied in
                if applied { observed() }
            }
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testPaperSelectionUpdatesProfile
    /// @brief      Verify paper selection updates profile
    /// @details    Checks `defaults.string` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testPaperSelectionUpdatesProfile() async throws {
        let profile = UUID()
        let suite = "Paper-\(profile)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let changed = expectation(description: "Profile preference propagated to previews")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil }
        window.rootViewController = UIHostingController(rootView:
            PaperPreferenceProbe { changed.fulfill() }
                .modifier(InactiveAppearanceScope(profile: profile, defaults: defaults))
                .defaultAppStorage(defaults))
        window.isHidden = false
        await fulfillment(of: [changed], timeout: 3)
        XCTAssertEqual(defaults.string(forKey: PaperFold.key(for: profile)), "warm")
        XCTAssertEqual(defaults.string(forKey: InactiveCardStyle.preferenceKey + "." + profile.uuidString), "original")
        XCTAssertNil(defaults.string(forKey: PaperFold.key(for: nil)))
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testQuietPaperFoldPreviews
    /// @brief      Verify quiet paper fold previews
    /// @details    Checks `card` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testQuietPaperFoldPreviews() throws {
        var card = KanbanCard(id: 1, word: "Gym", listTitle: "Today", checklists: [])
        card.isInactive = true
        card.startDate = Date(timeIntervalSince1970: 1800000000)
        card.dueDate = card.startDate?.addingTimeInterval(3600)
        let before = card
        let renderer = ImageRenderer(content: VStack(alignment: .leading, spacing: 12) {
            ForEach(PaperFold.allCases) { option in
                Text(option.title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                KanbanCardView(card: card, height: 180, displaySettings: BoardDisplaySettings(),
                    labelLibrary: .starter, onUpdateCard: { _ in XCTFail("Display must not edit") },
                    onDeleteCard: {}, onArchiveCard: {}, onToggle: {})
                    .environment(\.inactiveCardSelection, .constant("quietPaper"))
                    .environment(\.quietPaperFold, .constant(option))
            }
        }.padding(20).frame(width: 375).background(Color(.systemGroupedBackground)).environment(\.colorScheme, .light))
        renderer.scale = 2
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = "Fold comparison"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(card, before)
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testExamplePanelListDraftsStayIndependent
    /// @brief      Verify example panel list drafts stay independent
    /// @details    Checks that `list.archivedCards.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testExamplePanelListDraftsStayIndependent() throws {
        for example in PersonalBoardExample.allCases {
            let summaries = example.listSummaries
            XCTAssertNil(example.listDraft(at: summaries.count, existingTitles: []))
            for (index, summary) in summaries.enumerated() {
                let page = LibraryExamplePage.column(example, index)
                XCTAssertEqual(page.title, summary.title)
                let draft = try XCTUnwrap(example.listDraft(at: index, existingTitles: [summary.title]))
                XCTAssertEqual(draft.kind, .list)
                XCTAssertNotEqual(draft.title, summary.title)
                XCTAssertEqual(draft.lists.count, 1)
                let list = try XCTUnwrap(draft.lists.first)
                XCTAssertEqual(list.title, draft.title)
                XCTAssertEqual(list.cards.count, summary.count)
                XCTAssertTrue(list.archivedCards.isEmpty)
                XCTAssertTrue(list.cards.allSatisfy { $0.listTitle == draft.title })
                XCTAssertTrue(draft.savedCardIDs.isSubset(of: Set(list.cards.map(\.id))))
                for step in list.cards.flatMap(\.checklists).flatMap(\.items) {
                    if case .linkedCard = step.content { XCTFail("Standalone example links outside its List") }
                }
            }
        }
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryDrillsIntoGardenAndReturnsToFilteredExamples
    /// @brief      Verify library drills into garden and returns to filtered examples
    /// @details    Checks `nav.viewControllers.count`,
    ///             `nav.topViewController?.navigationItem.title` and
    ///             `root.indexPathsForVisibleItems.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testLibraryDrillsIntoGardenAndReturnsToFilteredExamples() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let host = UIHostingController(rootView: BoardListsView(retainedWeekLists: [], collections: .constant([]),
            registerListNewNote: { _ in }, onOpenSaved: {}, browseFilter: .examples, searchText: "Zoom playground"))
        window.rootViewController = host
        window.makeKeyAndVisible()

        ///
        /// @fcn        PlenactBoardDocumentTests.testLibraryDrillsIntoGardenAndReturnsToFilteredExamples.navigation(_:)
        /// @brief      Resolve navigation
        /// @details    Uses `controller.children.lazy.compactMap`
        ///
        /// @param[in]  controller  Controller (UIViewController)
        ///
        /// @return     (UINavigationController?) navigation when available
        ///
        func navigation(_ controller: UIViewController) -> UINavigationController? {
            if let nav = controller as? UINavigationController { return nav }
            return controller.children.lazy.compactMap { navigation($0) }.first
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testLibraryDrillsIntoGardenAndReturnsToFilteredExamples.rows(_:)
        /// @brief      Resolve rows
        /// @details    Uses `view.subviews.lazy.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UICollectionView?) rows when available
        ///
        func rows(_ view: UIView) -> UICollectionView? {
            if let list = view as? UICollectionView, list.numberOfSections > 0 { return list }
            return view.subviews.lazy.compactMap { rows($0) }.first
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testLibraryDrillsIntoGardenAndReturnsToFilteredExamples.settle(_:)
        /// @brief      Handle settle
        /// @details    Uses `Task.sleep`, `host.view.layoutIfNeeded` and `host.view.drawHierarchy`
        ///
        /// @param[in]  name  Name to use
        ///
        /// @return     (Void) No return value
        ///
        /// @throws     Propagates errors from the throwing calls in settle
        ///
        func settle(_ name: String) async throws {
            try await Task.sleep(for: .milliseconds(650))
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("library-\(name).png")
            try XCTUnwrap(image.pngData()).write(to: url)
            print("PANEL=" + url.path)
        }


        try await settle("root")
        let nav = try XCTUnwrap(navigation(host))
        for (index, name) in ["board", "garden"].enumerated() {
            let list = try XCTUnwrap(nav.topViewController.flatMap { rows($0.view) })
            let row = try XCTUnwrap(list.indexPathsForVisibleItems.sorted().dropFirst(index).first)
            list.delegate?.collectionView?(list, didSelectItemAt: row)
            try await settle(name)
            XCTAssertEqual(nav.viewControllers.count, index + 2)
        }
        XCTAssertEqual(nav.topViewController?.navigationItem.title, "Garden")
        nav.popViewController(animated: false)
        try await settle("back")
        XCTAssertEqual(nav.topViewController?.navigationItem.title, PersonalBoardExample.life.rawValue)
        nav.popViewController(animated: false)
        try await settle("returned")
        let root = try XCTUnwrap(nav.topViewController.flatMap { rows($0.view) })
        XCTAssertEqual(root.indexPathsForVisibleItems.count, 1)
    }
}

#if DEBUG
extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryHeaderStackWithMyWeek
    /// @brief      Verify library header stack with my week
    /// @details    Checks `peak` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testLibraryHeaderStackWithMyWeek() async throws {
        let routine = try XCTUnwrap(PlanningRoutineLibrary.seeded.templates.first { $0.id == PlanningRoutineLibrary.jmrID })
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer {
            BoardListsView.libraryStackProbe = nil
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        for filter in [LibraryBrowseFilter.all, .examples] {
            var peaks: [String: Int] = [:]
            BoardListsView.libraryStackProbe = { stage in
                var marker = 0
                let address = withUnsafePointer(to: &marker) { Int(bitPattern: $0) }
                peaks[stage] = max(peaks[stage, default: 0], Int(bitPattern: pthread_get_stackaddr_np(pthread_self())) - address)
            }
            window.rootViewController = UIHostingController(rootView: BoardListsView(
                retainedWeekLists: routine.collection.lists, collections: .constant([]),
                registerListNewNote: { _ in }, onOpenSaved: {}, browseFilter: filter))
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))
            window.layoutIfNeeded()
            for stage in ["inset", "header"] {
                let peak = try XCTUnwrap(peaks[stage], stage)
                print("LIBRARY_HEADER_DEPTH", filter.rawValue, stage, peak)
                StackBudget.verify(peak)
                #if arch(arm64)
                XCTAssertLessThan(peak, 512 * 1024, "\(filter.rawValue) \(stage)")
                #endif
            }
        }
    }
}
#endif
