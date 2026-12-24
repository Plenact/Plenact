// -------------------------------------------------------------------------------------------------
// @file       PlanningReviewTests.swift
// @brief      Planning Review regression tests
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
/// PlanningReview regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testMainLibraryListsUseTheSameFocusedDestinationAsToday
    /// @brief      Verify main library lists use the same focused destination as today
    /// @details    Exercises `DefaultListTutorial.makeStarter`. Checks
    ///             `XCTAssertEqual(collection.preferredFocusedListID, collection.lists[0].id)`;
    ///             `XCTAssertEqual(WorkspaceListReference(ownerID: collection.id, listID:
    ///             collection.preferredFocusedListID!).listID, collection.lists[0].id)`
    ///
    /// @return     (Void) no return value
    ///
    func testMainLibraryListsUseTheSameFocusedDestinationAsToday()
    {
        for title in ["On the Table", "In the Queue", "Scheduled"]
        {
            let collection =                                    /* Synthetic collection fixture */
                DefaultListTutorial.makeStarter(title: title)

            XCTAssertEqual(collection.preferredFocusedListID, collection.lists[0].id)
            XCTAssertEqual(
                WorkspaceListReference(ownerID: collection.id, listID: collection.preferredFocusedListID!).listID,
                collection.lists[0].id)
        }

        XCTAssertNil(PersonalCollection(title: "Custom", kind: .list).preferredFocusedListID)
        XCTAssertNil(PersonalCollection(title: "On the Table", kind: .board).preferredFocusedListID)

        var archived =                                                  /* Archived records or state */
            DefaultListTutorial.makeStarter(title: "On the Table")

        archived.lists[0].isArchived = true

        XCTAssertNil(archived.preferredFocusedListID)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayFocusPreferenceDefaultsAndPersistsWithoutChangingOlderSettings
    /// @brief      Verify today focus preference defaults and persists without changing older
    ///             settings
    /// @details    Checks `XCTAssertEqual(restored.todayFocusItemCount, 4)`;
    ///             `XCTAssertEqual(restored.defaultListID, 3)`.
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testTodayFocusPreferenceDefaultsAndPersistsWithoutChangingOlderSettings() throws
    {
        let legacy   =                                                                  /* Earlier-format input         */
            Data(#"{"defaultListID":3,"usesReducedContent":true,"showsDueDatesOnNewCards":false}"#.utf8)
        let restored =                                                                  /* Recovered state under review */
            try JSONDecoder().decode(LocalProfilePreferences.self, from: legacy)

        XCTAssertEqual(restored.todayFocusItemCount, 4)
        XCTAssertEqual(restored.defaultListID, 3)
        XCTAssertTrue(restored.usesReducedContent)
        XCTAssertFalse(restored.showsDueDatesOnNewCards)
        for count in 0 ... 12
        {
            var preferences = restored          /* Planning and display choices */

            preferences.todayFocusItemCount = count

            let decoded = try JSONDecoder().decode(                                     /* Decoded input value */
                LocalProfilePreferences.self, from: JSONEncoder().encode(preferences))

            XCTAssertEqual(decoded, preferences)
        }

        XCTAssertEqual(LocalProfilePreferences(todayFocusItemCount: -1).todayFocusItemCount, 4)
        XCTAssertEqual(LocalProfilePreferences(todayFocusItemCount: 500).todayFocusItemCount, 4)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusFiltersCombineAsUnionAndKeepAllMatchesInCanonicalOrder
    /// @brief      Verify focus filters combine as union and keep all matches in canonical order
    /// @details    Exercises `(0..<7).map`, `cards.insert`, `entries().map`. Checks
    ///             `XCTAssertEqual(entries().map(\.id), [1, 4])`;
    ///             `XCTAssertEqual(entries().first?.heading, "Important to me")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusFiltersCombineAsUnionAndKeepAllMatchesInCanonicalOrder() throws
    {
        var cards = (0 ..< 7).map       /* Card records under consideration */
        {
            KanbanCard(id: $0, word: "Item \($0)", listTitle: "Today", checklists: [])
        }

        cards[2].isTitleChecked = true

        cards.insert(
            KanbanCard(id: 90, word: "--- Important to me", listTitle: "Today", isDivider: true, checklists: []), at: 1)

        let original            = cards                                 /* Baseline before changes      */
        let important: Set<Int> = [1, 2, 4, 90]                         /* Importance selection state   */
        let saved: Set<Int>     = [3, 4]                                /* Saved state under review     */
        var preferences         = LocalProfilePreferences(              /* Planning and display choices */
            todayFocusItemCount: 0, todayFocusGroupsBySection: true,
            todayFocusIncludesImportant: true)


        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusFiltersCombineAsUnionAndKeepAllMatchesInCanonicalOrder.entries
        /// @brief      Prepare entries for the enclosing regression test
        /// @details    Supplies the local fixture for focus Filters Combine As Union And Keep All
        ///             Matches In Canonical Order. Uses `preferences.todayFocusEntries`
        ///
        /// @return     ([TodayFocusEntry]) resulting values in the ordering described above
        ///
        func entries() -> [TodayFocusEntry]
        {
            preferences.todayFocusEntries(in: cards, importantCardIDs: important, bookmarkedCardIDs: saved)
        }


        XCTAssertEqual(entries().map(\.id), [1, 4])
        XCTAssertEqual(entries().first?.heading, "Important to me")

        preferences.todayFocusIncludesBookmarked = true

        XCTAssertEqual(entries().map(\.id), [1, 3, 4])

        preferences.todayFocusItemCount = 2

        XCTAssertEqual(entries().map(\.id), [1, 3, 4])

        preferences.todayFocusItemCount = 0
        preferences.todayFocusHidesCompleted = false

        XCTAssertEqual(entries().map(\.id), [1, 2, 3, 4])

        preferences.todayFocusIncludesImportant = false

        XCTAssertEqual(entries().map(\.id), [3, 4])

        preferences.todayFocusIncludesBookmarked = false

        XCTAssertEqual(entries().count, 7)

        preferences.todayFocusIncludesImportant = true

        XCTAssertTrue(preferences.todayFocusEntries(in: cards).isEmpty)
        XCTAssertEqual(cards, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusUpNextSkipsEndedSlotsAndKeepsCurrentUpcomingAndExplicitChoices
    /// @brief      Verify focus up next skips ended slots and keeps current upcoming and explicit
    ///             choices
    /// @details    Exercises `(0..<8).map`, `preferences.todayFocusEntries(in: cards, on: now,
    ///             calendar: calendar).map`, `preferences.todayFocusEntries`. Checks
    ///             `XCTAssertEqual(preferences.todayFocusEntries(in: cards, on: now, calendar:
    ///             calendar).map(\.id), [1, 2, 4, 5])`;
    ///             `XCTAssertEqual(preferences.todayFocusEntries(in: cards, on: time(20), calendar:
    ///             calendar).map(\.id), [5])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusUpNextSkipsEndedSlotsAndKeepsCurrentUpcomingAndExplicitChoices() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))


        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusUpNextSkipsEndedSlotsAndKeepsCurrentUpcomingAndExplicitChoices.time(_:day:)
        /// @brief      Prepare time for the enclosing regression test
        /// @details    Supplies the local fixture for focus Up Next Skips Ended Slots And Keeps
        ///             Current Upcoming And Explicit Choices. Uses `calendar.date`
        ///
        /// @param[in]  hour  Hour-of-day component used by the fixture
        /// @param[in]  day   Calendar day represented by the result
        ///
        /// @return     (Date) result described by this operation's contract
        ///
        func time(_ hour: Int, day: Int = 19) -> Date
        {
            calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
        }


        var cards = (0 ..< 8).map       /* Card records under consideration */
        {
            KanbanCard(id: $0, word: "Item \($0)", listTitle: "Today", checklists: [])
        }

        cards[0].startDate = time(4);
        cards[0].dueDate = time(5)
        cards[1].startDate = time(7);
        cards[1].dueDate = time(17)
        cards[2].startDate = time(18);
        cards[2].dueDate = time(19)
        cards[3].startDate = time(9, day: 1);
        cards[3].dueDate = time(10, day: 1)
        cards[4].startDate = time(15, day: 1);
        cards[4].startDateKind = .time
        cards[5].dueDate = time(0);
        cards[5].dueDateKind = .date
        cards[6].startDate = time(8, day: 20)

        for index in [0, 1, 2, 3, 6]
        {
            cards[index].startDateKind = .dateAndTime;
            cards[index].dueDateKind = .dateAndTime
        }

        var preferences = LocalProfilePreferences(                                                      /* Planning and display choices */
            todayFocusItemCount: 0, todayFocusIncludesUpNext: true, keepsDayListsInTimeOrder: false)
        let now = time(12)                                                                              /* Current reference instant    */

        XCTAssertEqual(preferences.todayFocusEntries(in: cards, on: now, calendar: calendar).map(\.id), [1, 2, 4, 5])

        preferences.todayFocusIncludesImportant = true
        preferences.todayFocusIncludesBookmarked = true

        XCTAssertEqual(
            preferences.todayFocusEntries(
                in: cards, on: now, calendar: calendar,
                importantCardIDs: [0], bookmarkedCardIDs: [7]
            ).map(\.id), [0, 1, 2, 4, 5, 7])

        preferences.todayFocusIncludesImportant = false;
        preferences.todayFocusIncludesBookmarked = false

        XCTAssertEqual(preferences.todayFocusEntries(in: cards, on: time(20), calendar: calendar).map(\.id), [5])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusShapePreferencesKeepLegacyDefaultsAndPersistWithoutProfile
    /// @brief      Verify focus shape preferences keep legacy defaults and persist without profile
    /// @details    Exercises `PlanPreferencesStore.save`, `PlanPreferencesStore.load`,
    ///             `LocalProfileStore.load`. Checks `XCTAssertEqual(legacy.todayFocusOrder,
    ///             .dayList)`; `XCTAssertFalse(legacy.todayFocusGroupsBySection)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusShapePreferencesKeepLegacyDefaultsAndPersistWithoutProfile() throws
    {
        let legacy =                                                                            /* Earlier-format input */
            try JSONDecoder().decode(LocalProfilePreferences.self, from: Data("{}".utf8))

        XCTAssertEqual(legacy.todayFocusOrder, .dayList)
        XCTAssertFalse(legacy.todayFocusGroupsBySection)
        XCTAssertTrue(legacy.todayFocusHidesCompleted)

        let suite    = "FocusShape." + UUID().uuidString        /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let preferences = LocalProfilePreferences(      /* Planning and display choices */
            todayFocusItemCount: 0,
            todayFocusOrder: .chronological, todayFocusGroupsBySection: true, todayFocusHidesCompleted: false)

        PlanPreferencesStore.save(preferences, to: defaults)
        XCTAssertEqual(PlanPreferencesStore.load(from: defaults), preferences)
        XCTAssertNil(LocalProfileStore.load(from: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayFocusRowCapacityNeverTruncatesOrderedUnfinishedMatches
    /// @brief      Verify today focus row capacity never truncates ordered unfinished matches
    /// @details    Exercises `(0..<16).map`, `cards.insert`, `cards.filter`. Checks
    ///             `XCTAssertEqual(open.count, 14)`;
    ///             `XCTAssertEqual(LocalProfilePreferences().todayFocusItems(in: cards).map(\.id),
    ///             open.map(\.id))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testTodayFocusRowCapacityNeverTruncatesOrderedUnfinishedMatches() throws
    {
        var cards = (0 ..< 16).map      /* Card records under consideration */
        {
            KanbanCard(
                id: $0, word: "Item \($0)", listTitle: "Monday", isTitleChecked: $0 == 0 || $0 == 5, checklists: [])
        }

        cards.insert(KanbanCard(id: 99, word: "Break", listTitle: "Monday", isDivider: true, checklists: []), at: 3)

        let original = cards            /* Baseline before changes */
        let open     = cards.filter     /* Filtered open entries   */
        {
            !$0.isSectionDivider && !$0.isTitleChecked
        }

        XCTAssertEqual(open.count, 14)
        XCTAssertEqual(LocalProfilePreferences().todayFocusItems(in: cards).map(\.id), open.map(\.id))
        for count in 1 ... 12
        {
            XCTAssertEqual(
                LocalProfilePreferences(todayFocusItemCount: count).todayFocusItems(in: cards).map(\.id), open.map(\.id)
            )
        }

        XCTAssertEqual(LocalProfilePreferences(todayFocusItemCount: 0).todayFocusItems(in: cards), open)
        XCTAssertTrue(LocalProfilePreferences().todayFocusItems(in: []).isEmpty)
        XCTAssertEqual(cards, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningDefaultWeekAppliesOnceAndCanBeDisabled
    /// @brief      Verify planning default week applies once and can be disabled
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `PlanningRoutineStore.newWeek`. Checks `XCTAssertTrue(prepared.hasContent)`;
    ///             `XCTAssertTrue(prepared.collection.lists.flatMap(\.cards).allSatisfy {
    ///             !$0.isTitleChecked && $0.comments.isEmpty })`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningDefaultWeekAppliesOnceAndCanBeDisabled() throws
    {
        let name     =                                          /* Display or lookup name      */
            "Plenact.RoutineDefaultTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: name))

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let freshLibrary = try PlanningRoutineStore.load(from: defaults)
        var chosenLibrary = freshLibrary
        chosenLibrary.defaultWeekID = PlanningRoutineLibrary.jmrID
        try PlanningRoutineStore.save(chosenLibrary, baseline: freshLibrary, to: defaults)

        let calendar    = routineCalendar()                                                             /* Date calculation calendar  */
        let currentDate =                                                                               /* Current date               */
            try XCTUnwrap(PlanningDate.date("2026-10-12", calendar: calendar))
        let nextDate    =                                                                               /* Next date                  */
            try XCTUnwrap(PlanningDate.date("2026-10-19", calendar: calendar))
        let current     =                                                                               /* Current operation snapshot */
            DatedPlanningWeek.make(for: currentDate, calendar: calendar)
        var document    =                                                                               /* Working calendar document  */
            PlanningCalendarDocument(currentWeekKey: current.startKey, firstWeekday: 2, weeks: [current])
        let prepared    =                                                                               /* Prepared operation input   */
            try PlanningRoutineStore.newWeek(for: nextDate, calendar: calendar, defaults: defaults)

        XCTAssertTrue(prepared.hasContent)
        XCTAssertTrue(
            prepared.collection.lists.flatMap(\.cards).allSatisfy
            {
                !$0.isTitleChecked && $0.comments.isEmpty
            })

        let rolled = document.rollForward(      /* Rolled comparison fixture */
            to: nextDate, currentLists: current.collection.lists, saved: [], calendar: calendar, newWeek: prepared)

        XCTAssertEqual(rolled, prepared)

        let repeated = document.rollForward(                                                    /* Result of the repeated operation */
            to: nextDate, currentLists: rolled.collection.lists,
            saved: rolled.collection.savedCardIDs, calendar: calendar,
            newWeek: try PlanningRoutineStore.newWeek(for: nextDate, calendar: calendar, defaults: defaults))

        XCTAssertEqual(repeated, rolled)
        XCTAssertEqual(document.weeks.count, 2)

        let baseline =                                          /* Original state for comparison */
            try PlanningRoutineStore.load(from: defaults)
        var disabled = baseline;                                /* Disabled comparison fixture   */

        disabled.defaultWeekID = nil

        try PlanningRoutineStore.save(disabled, baseline: baseline, to: defaults)
        XCTAssertFalse(
            try PlanningRoutineStore.newWeek(for: nextDate, calendar: calendar, defaults: defaults).hasContent)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPeriodicReviewCarriesObjectivesWithoutRewritingPriorCheckpoints
    /// @brief      Verify periodic review carries objectives without rewriting prior checkpoints
    /// @details    Exercises `PeriodicReviewStore.save`, `PeriodicReviewStore.load`,
    ///             `PeriodicReviewStore.previous`. Checks `XCTAssertEqual(next.startingObjectives,
    ///             saved.objectives)`; `XCTAssertEqual(next.objectives[0].id,
    ///             saved.objectives[0].id)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testPeriodicReviewCarriesObjectivesWithoutRewritingPriorCheckpoints() throws
    {
        let name     = "PlenactTests.Periodic." + UUID().uuidString     /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        var calendar = Calendar(identifier: .gregorian);        /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!


        ///
        /// @fcn        PlenactBoardDocumentTests.testPeriodicReviewCarriesObjectivesWithoutRewritingPriorCheckpoints.date(_:)
        /// @brief      Prepare date for the enclosing regression test
        /// @details    Supplies the local fixture for periodic Review Carries Objectives Without
        ///             Rewriting Prior Checkpoints. Uses `PlanningDate.date`
        ///
        /// @param[in]  key  Storage key or stable lookup key used by this operation
        ///
        /// @return     (Date) result described by this operation's contract
        ///
        func date(_ key: String) -> Date
        {
            PlanningDate.date(key, calendar: calendar)!
        }


        var prior = PeriodicReviewRecord(       /* Prior comparison fixture */
            title: "First quarter", start: date("2026-01-01"), end: date("2026-03-31"), calendar: calendar)

        prior.objectives = [
            ReviewObjective(
                title: "Build a sustainable routine", progress: "Found a useful morning rhythm",
                nextStep: "Protect time to reflect")
        ]

        let saved     =                                                                         /* Saved state under review        */
            try PeriodicReviewStore.save(prior, replacing: nil, to: defaults)
        let document  = try PeriodicReviewStore.load(from: defaults)                            /* Source document snapshot        */
        let inherited =                                                                         /* Appearance inherited from owner */
            try XCTUnwrap(PeriodicReviewStore.previous(before: "2026-04-01", in: document))
        var next      = PeriodicReviewRecord(                                                   /* Candidate next state            */
            title: "Second quarter", start: date("2026-04-01"), end: date("2026-06-30"), calendar: calendar,
            previous: inherited)

        XCTAssertEqual(next.startingObjectives, saved.objectives)
        XCTAssertEqual(next.objectives[0].id, saved.objectives[0].id)
        XCTAssertEqual(next.objectives[0].progress, "")

        next.objectives[0].status = .achieved;
        next.step = 2;
        next.completedAt = .now

        let nextSaved =                                                         /* Next saved */
            try PeriodicReviewStore.save(next, replacing: nil, to: defaults)

        XCTAssertEqual(try PeriodicReviewStore.load(from: defaults).records[saved.id.uuidString], saved)
        XCTAssertEqual(try PeriodicReviewStore.load(from: defaults).records[next.id.uuidString], nextSaved)
        XCTAssertThrowsError(try PeriodicReviewStore.save(next, replacing: nil, to: defaults))
        XCTAssertNil(PeriodicReviewStore.previous(before: "2026-01-01", in: document))

        var invalid = nextSaved;        /* Input expected to be rejected */

        invalid.title = " "

        let bytes = defaults.data(forKey: PeriodicReviewStore.key)      /* Stored preference bytes */

        XCTAssertThrowsError(try PeriodicReviewStore.save(invalid, replacing: nextSaved, to: defaults))
        XCTAssertEqual(defaults.data(forKey: PeriodicReviewStore.key), bytes)

        var weeks   = WeeklyReviewStore.Document()                              /* Retained dated Weeks        */
        let overlap =                                                           /* Intersecting schedule range */
            WeeklyReviewRecord(date: date("2026-03-30"), calendar: calendar)
        let outside =                                                           /* Outside comparison fixture  */
            WeeklyReviewRecord(date: date("2026-07-12"), calendar: calendar)

        weeks.records[overlap.id] = overlap;
        weeks.records[outside.id] = outside

        XCTAssertEqual(next.weeks(in: weeks).map(\.id), [overlap.id])
        defaults.set(Data("corrupt".utf8), forKey: PeriodicReviewStore.key)
        XCTAssertThrowsError(try PeriodicReviewStore.load(from: defaults))
        XCTAssertEqual(defaults.data(forKey: PeriodicReviewStore.key), Data("corrupt".utf8))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReviewRhythmDefaultsTimingAndIndependentNotifications
    /// @brief      Verify review rhythm defaults timing and independent notifications
    /// @details    Exercises `ReviewRhythmStore.notificationRequests`,
    ///             `ReviewRhythmStore.periodID`, `preferences.normalized`. Checks
    ///             `XCTAssertTrue(preferences.dailyInvitations)`;
    ///             `XCTAssertTrue(preferences.weeklyInvitations)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testReviewRhythmDefaultsTimingAndIndependentNotifications() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"));
        calendar.firstWeekday = 2


        ///
        /// @fcn        PlenactBoardDocumentTests.testReviewRhythmDefaultsTimingAndIndependentNotifications.date(_:_:_:)
        /// @brief      Prepare date for the enclosing regression test
        /// @details    Supplies the local fixture for review Rhythm Defaults Timing And Independent
        ///             Notifications. Uses `calendar.date`
        ///
        /// @param[in]  day     Calendar day represented by the result
        /// @param[in]  hour    Hour-of-day component used by the fixture
        /// @param[in]  minute  Minute-of-hour component used by the fixture
        ///
        /// @return     (Date) result described by this operation's contract
        ///
        func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date
        {
            calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
        }


        var preferences = ReviewRhythmPreferences()     /* Planning and display choices */

        XCTAssertTrue(preferences.dailyInvitations);
        XCTAssertTrue(preferences.weeklyInvitations)
        XCTAssertFalse(preferences.dailyNotifications);
        XCTAssertFalse(preferences.weeklyNotifications)
        XCTAssertTrue(ReviewRhythmStore.notificationRequests(preferences).isEmpty)


        ///
        /// @fcn        PlenactBoardDocumentTests.testReviewRhythmDefaultsTimingAndIndependentNotifications.due(_:_:completed:deferred:)
        /// @brief      Prepare due for the enclosing regression test
        /// @details    Supplies the local fixture for review Rhythm Defaults Timing And Independent
        ///             Notifications. Uses `ReviewRhythmStore.isDue`
        ///
        /// @param[in]  kind       Date, review, or collection kind selecting this operation's
        ///                        behavior
        /// @param[in]  now        Reference time used instead of an implicit clock read
        /// @param[in]  completed  Whether the represented review period is already complete
        /// @param[in]  deferred   Optional deferral deadline used by the review timing fixture
        ///
        /// @return     (Bool) result of the validation, lookup, or checked operation described
        ///             above
        ///
        func due(_ kind: ReviewRhythmKind, _ now: Date, completed: Bool = false, deferred: Date? = nil) -> Bool
        {
            ReviewRhythmStore.isDue(
                kind, now: now, preferences: preferences, calendar: calendar, completed: completed,
                deferredUntil: deferred)
        }


        XCTAssertFalse(due(.daily, date(19, 20, 29)))
        XCTAssertTrue(due(.daily, date(19, 20, 30)))
        XCTAssertFalse(due(.daily, date(19, 21), completed: true))
        XCTAssertFalse(due(.daily, date(19, 21), deferred: date(19, 22)))
        XCTAssertTrue(due(.daily, date(19, 22), deferred: date(19, 22)))
        XCTAssertFalse(due(.weekly, date(18, 17, 59)))
        XCTAssertTrue(due(.weekly, date(18, 18)))
        XCTAssertFalse(due(.weekly, date(19, 18)), "No pile of missed Sunday invitations on Monday")
        XCTAssertNotEqual(
            ReviewRhythmStore.periodID(.daily, date: date(19, 21), calendar: calendar),
            ReviewRhythmStore.periodID(.daily, date: date(20, 21), calendar: calendar))

        preferences.dailyInvitations = false;
        preferences.dailyNotifications = true

        XCTAssertFalse(due(.daily, date(19, 21)))
        XCTAssertEqual(ReviewRhythmStore.notificationRequests(preferences).count, 1)

        preferences.dailyMinutes = -2;
        preferences.weeklyMinutes = 9999;
        preferences.weeklyWeekday = 0

        XCTAssertEqual(preferences.normalized().dailyMinutes, 1230)
        XCTAssertEqual(preferences.normalized().weeklyMinutes, 1080)
        XCTAssertEqual(preferences.normalized().weeklyWeekday, 1)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReviewRhythmNotificationRequestsAreStableLocalAndContainOnlyReviewRoutes
    /// @brief      Verify review rhythm notification requests are stable local and contain only
    ///             review routes
    /// @details    Exercises `ReviewRhythmStore.notificationRequests`, `requests.map`,
    ///             `ReviewRhythmKind.allCases.map`. Checks
    ///             `XCTAssertEqual(Set(requests.map(\.identifier)),
    ///             Set(ReviewRhythmKind.allCases.map(\.notificationID)))`;
    ///             `XCTAssertTrue(dailyTrigger.repeats)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testReviewRhythmNotificationRequestsAreStableLocalAndContainOnlyReviewRoutes() throws
    {
        var preferences = ReviewRhythmPreferences()     /* Planning and display choices */

        preferences.dailyNotifications = true;
        preferences.weeklyNotifications = true
        preferences.dailyMinutes = 21 * 60 + 15;
        preferences.weeklyMinutes = 17 * 60 + 45;
        preferences.weeklyWeekday = 7

        let requests =                                          /* Requests comparison fixture */
            ReviewRhythmStore.notificationRequests(preferences)

        XCTAssertEqual(Set(requests.map(\.identifier)), Set(ReviewRhythmKind.allCases.map(\.notificationID)))

        let daily = try XCTUnwrap(requests.first                                /* Daily planning state */
            {
                $0.identifier == ReviewRhythmKind.daily.notificationID
            })
        let weekly = try XCTUnwrap(requests.first                               /* Weekly review state  */
            {
                $0.identifier == ReviewRhythmKind.weekly.notificationID
            })
        let dailyTrigger  =                                                     /* Daily trigger        */
            try XCTUnwrap(daily.trigger as? UNCalendarNotificationTrigger)
        let weeklyTrigger =                                                     /* Weekly trigger       */
            try XCTUnwrap(weekly.trigger as? UNCalendarNotificationTrigger)

        XCTAssertTrue(dailyTrigger.repeats);
        XCTAssertTrue(weeklyTrigger.repeats)
        XCTAssertEqual(dailyTrigger.dateComponents.hour, 21);
        XCTAssertEqual(dailyTrigger.dateComponents.minute, 15)
        XCTAssertNil(dailyTrigger.dateComponents.weekday);
        XCTAssertNil(dailyTrigger.dateComponents.timeZone)
        XCTAssertEqual(weeklyTrigger.dateComponents.weekday, 7)
        XCTAssertEqual(weeklyTrigger.dateComponents.hour, 17);
        XCTAssertEqual(weeklyTrigger.dateComponents.minute, 45)
        XCTAssertEqual(daily.content.userInfo["plenactReview"] as? String, "daily")
        XCTAssertEqual(weekly.content.userInfo.count, 1)
        XCTAssertNil(daily.content.badge)
        XCTAssertNotNil(daily.content.sound)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testReviewRhythmSaveSkipAndSnoozeAreLocalAndPreserveCorruptSettings
    /// @brief      Verify review rhythm save skip and snooze are local and preserve corrupt
    ///             settings
    /// @details    Exercises `ReviewRhythmStore.load`, `ReviewRhythmStore.save`,
    ///             `ReviewRhythmStore.deferInvitation`. Checks
    ///             `XCTAssertEqual(ReviewRhythmStore.load(from: defaults),
    ///             ReviewRhythmPreferences())`; `XCTAssertNil(defaults.object(forKey:
    ///             ReviewRhythmStore.key))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testReviewRhythmSaveSkipAndSnoozeAreLocalAndPreserveCorruptSettings() throws
    {
        let suite    = "ReviewRhythmTests." + UUID().uuidString         /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        XCTAssertEqual(ReviewRhythmStore.load(from: defaults), ReviewRhythmPreferences())
        XCTAssertNil(defaults.object(forKey: ReviewRhythmStore.key))

        var settings = ReviewRhythmPreferences();       /* Workspace settings snapshot */

        settings.dailyMinutes = 19 * 60;
        settings.weeklyWeekday = 6

        try ReviewRhythmStore.save(settings, to: defaults)
        XCTAssertEqual(ReviewRhythmStore.load(from: defaults), settings)

        let calendar = Calendar.current         /* Date calculation calendar */
        let now      = Date()                   /* Current reference instant */

        ReviewRhythmStore.deferInvitation(
            .daily, date: now, calendar: calendar, until: now.addingTimeInterval(3600), defaults: defaults)
        ReviewRhythmStore.deferInvitation(
            .weekly, date: now, calendar: calendar, until: .distantFuture, defaults: defaults)

        let values = try JSONDecoder().decode(          /* Values being processed */
            [String: Date].self, from: XCTUnwrap(defaults.data(forKey: ReviewRhythmStore.dismissalsKey)))

        XCTAssertEqual(
            values[ReviewRhythmStore.periodID(.daily, date: now, calendar: calendar)], now.addingTimeInterval(3600))
        XCTAssertEqual(values[ReviewRhythmStore.periodID(.weekly, date: now, calendar: calendar)], .distantFuture)
        XCTAssertNil(defaults.object(forKey: DailyPlanStore.key))
        XCTAssertNil(defaults.object(forKey: WeeklyReviewStore.key))
        defaults.set(Data("future or broken".utf8), forKey: ReviewRhythmStore.key)
        XCTAssertThrowsError(try ReviewRhythmStore.save(settings, to: defaults))
        XCTAssertEqual(defaults.data(forKey: ReviewRhythmStore.key), Data("future or broken".utf8))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCheckInMoodsRoundTripWithoutCarryingForwardOrChangingOlderEntries
    /// @brief      Verify check in moods round trip without carrying forward or changing older
    ///             entries
    /// @details    Exercises `plan.recordCheckIn`, `DailyPlanStore.save`, `String(decoding: bytes,
    ///             as: UTF8.self).contains`. Checks `XCTAssertFalse(String(decoding: bytes, as:
    ///             UTF8.self).contains("\"mood\""))`; `XCTAssertNil(try DailyPlanStore.load(from:
    ///             defaults).plans[plan.id]?.checkInHistory.first?.mood)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCheckInMoodsRoundTripWithoutCarryingForwardOrChangingOlderEntries() throws
    {
        let name     = "PlenactTests.Moods." + UUID().uuidString        /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        var plan = DailyPlan(date: .now)        /* Daily planning record */

        plan.recordCheckIn(changed: "Before moods existed", sources: [])

        let old   =                                                     /* Previous operation state */
            try DailyPlanStore.save(plan, replacing: nil, to: defaults)
        let bytes =                                                     /* Stored preference bytes  */
            try XCTUnwrap(defaults.data(forKey: DailyPlanStore.key))

        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("\"mood\""))
        XCTAssertNil(try DailyPlanStore.load(from: defaults).plans[plan.id]?.checkInHistory.first?.mood)

        let custom =                                                                            /* User-defined configuration */
            try XCTUnwrap(CheckInMood.custom(emoji: " 🌤️ ", label: " Quietly hopeful "))

        XCTAssertEqual(custom.label, "Quietly hopeful")
        XCTAssertEqual(custom.emoji, "🌤️")
        for choice in CheckInMoodChoice.allCases where choice.mood != nil
        {
            plan.recordCheckIn(changed: "", sources: [], mood: choice.mood)
        }

        plan.recordCheckIn(changed: "", sources: [], mood: custom)
        plan.recordCheckIn(changed: "A fresh Check-in without mood", sources: [])

        let saved    =                                                          /* Saved state under review     */
            try DailyPlanStore.save(plan, replacing: old, to: defaults)
        let restored =                                                          /* Recovered state under review */
            try XCTUnwrap(DailyPlanStore.load(from: defaults).plans[plan.id])

        XCTAssertEqual(restored, saved)
        XCTAssertEqual(restored.checkInHistory.count, 8)
        XCTAssertEqual(restored.checkInHistory[0], old.checkInHistory[0])
        XCTAssertEqual(restored.checkInHistory[6].mood, custom)
        XCTAssertNil(restored.checkInHistory[7].mood)
        XCTAssertEqual(restored.checkInHistory[1].mood?.display, "😊 Great")
        XCTAssertNil(CheckInMoodChoice.none.mood)
        XCTAssertNil(CheckInMoodChoice.custom.mood)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCheckInHistoryRetainsLegacySnapshotsAndOtherDays
    /// @brief      Verify check in history retains legacy snapshots and other days
    /// @details    Exercises `Calendar.current.date`, `DailyPlanStore.save`, `String(decoding:
    ///             bytes, as: UTF8.self).contains`. Checks `XCTAssertFalse(String(decoding: bytes,
    ///             as: UTF8.self).contains("checkIns"))`;
    ///             `XCTAssertEqual(restored.checkInHistory.count, 1)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCheckInHistoryRetainsLegacySnapshotsAndOtherDays() throws
    {
        let name     =                                          /* Display or lookup name      */
            "PlenactTests.CheckInHistory." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let today     = Date.now                                                /* Current local day            */
        let yesterday =                                                         /* Yesterday comparison fixture */
            Calendar.current.date(byAdding: .day, value: -1, to: today)!
        var legacy    = DailyPlan(date: yesterday)                              /* Earlier-format input         */

        legacy.checkIn = DailyCheckIn(changed: "Original note", savedAt: yesterday)

        let first =                                                             /* First comparison value */
            try DailyPlanStore.save(legacy, replacing: nil, to: defaults)
        // Real old documents omit the new optional key entirely
        let bytes =                                                     /* Stored preference bytes */
            try XCTUnwrap(defaults.data(forKey: DailyPlanStore.key))

        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("checkIns"))

        var restored =                                                          /* Recovered state under review */
            try XCTUnwrap(DailyPlanStore.load(from: defaults).plans[first.id])

        XCTAssertEqual(restored.checkInHistory.count, 1)
        XCTAssertEqual(restored.checkInHistory.first?.id, "legacy:" + first.id)
        XCTAssertTrue(restored.checkInHistory[0].legacy)
        XCTAssertNil(restored.checkInHistory[0].completedTasks)
        XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), bytes)

        restored.intention = "A smaller plan"

        restored.recordCheckIn(changed: "Less time", sources: [], at: yesterday.addingTimeInterval(60))

        let second =                                                            /* Second comparison value */
            try DailyPlanStore.save(restored, replacing: first, to: defaults)

        restored.intention = "The next step"

        restored.recordCheckIn(changed: "", sources: [], at: yesterday.addingTimeInterval(120))

        let third =                                                             /* Third comparison fixture */
            try DailyPlanStore.save(restored, replacing: second, to: defaults)

        XCTAssertEqual(third.checkInHistory.map(\.changed), ["Original note", "Less time", ""])
        XCTAssertEqual(third.checkInHistory.map(\.intention), ["", "A smaller plan", "The next step"])
        XCTAssertEqual(Set(third.checkInHistory.map(\.id)).count, 3)
        XCTAssertEqual(third.checkIn?.changed, "")

        var current = DailyPlan(date: today)    /* Current operation snapshot */

        current.recordCheckIn(changed: "Today", sources: [])

        _ = try DailyPlanStore.save(current, replacing: nil, to: defaults)

        let beforeConflict = defaults.data(forKey: DailyPlanStore.key)          /* Before conflict          */
        var stale          = second;                                            /* Stale comparison fixture */

        stale.recordCheckIn(changed: "Stale", sources: [])
        XCTAssertThrowsError(try DailyPlanStore.save(stale, replacing: second, to: defaults))
        XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), beforeConflict)

        let document = try DailyPlanStore.load(from: defaults)          /* Source document snapshot */

        XCTAssertEqual(document.plans[first.id], third)
        XCTAssertEqual(document.plans[current.id]?.checkInHistory.count, 1)

        var duplicate = third           /* Repeated identity fixture */

        duplicate.checkIns?.append(third.checkInHistory[0])
        XCTAssertThrowsError(try DailyPlanStore.save(duplicate, replacing: third, to: defaults))
        XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), beforeConflict)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCheckInSnapshotsDoNotFollowLaterCompletionOrPlanEdits
    /// @brief      Verify check in snapshots do not follow later completion or plan edits
    /// @details    Exercises `DatedPlanningWeek.make`, `sources.map`, `plan.recordCheckIn`. Checks
    ///             `XCTAssertEqual(first.completedTasks, 0)`; `XCTAssertEqual(first.totalTasks, 1)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCheckInSnapshotsDoNotFollowLaterCompletionOrPlanEdits() throws
    {
        var table =                                                     /* Table content under review */
            PersonalCollection(title: "On the Table", kind: .list)

        table.lists[0].cards = [KanbanCard(id: 0, word: "Make a useful start", listTitle: table.title, checklists: [])]

        let week   = DatedPlanningWeek.make(for: .now)          /* Synthetic week fixture      */
        let access = PlanningCalendarAccess(                    /* Scoped workspace operations */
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
        var sources = access.searchableItems                    /* Source records or files     */
        var plan    = DailyPlan(date: .now)                     /* Daily planning record       */

        plan.priorities = sources.map(DailyPlanPriority.init)
        plan.checkIn = DailyCheckIn(focus: plan.priorities.first)

        plan.recordCheckIn(changed: "Starting", sources: sources)

        let first = plan.checkInHistory[0]      /* First comparison value */

        XCTAssertEqual(first.completedTasks, 0)
        XCTAssertEqual(first.totalTasks, 1)
        XCTAssertEqual(first.focus, plan.priorities.first)

        let old  = try XCTUnwrap(sources.first)         /* Previous operation state */
        var card = old.card;                            /* Synthetic card fixture   */

        card.isTitleChecked = true;
        card.word = "Renamed after finishing"
        sources[0] = PlanningSearchResult(
            weekKey: old.weekKey, collectionID: old.collectionID, collectionTitle: old.collectionTitle,
            listID: old.listID, listTitle: old.listTitle, card: card)
        plan.intention = "Now rest"

        plan.recordCheckIn(changed: "Finished", sources: sources)
        XCTAssertEqual(plan.checkInHistory[0], first)
        XCTAssertEqual(first.priorities.first?.title, "Make a useful start")
        XCTAssertEqual(plan.checkInHistory[1].completedTasks, 1)
        XCTAssertNil(plan.checkInHistory[1].focus)
        XCTAssertNil(plan.checkIn?.focus)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testEveningReviewPersistsReflectionAndSkipsDecidedAndReferenceItems
    /// @brief      Verify evening review persists reflection and skips decided and reference items
    /// @details    Exercises `DatedPlanningWeek.make`, `DailyPlanStore.save`,
    ///             `DailyPlanStore.load`. Checks `XCTAssertNil(try DailyPlanStore.load(from:
    ///             defaults).plans[plan.id]?.eveningReview)`; `XCTAssertEqual(Set(items.map {
    ///             $0.card.word }), ["Keep", "Finished"])`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testEveningReviewPersistsReflectionAndSkipsDecidedAndReferenceItems() throws
    {
        let name     = "PlenactTests.Evening." + UUID().uuidString      /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let week  = DatedPlanningWeek.make(for: .now)                   /* Synthetic week fixture     */
        var table =                                                     /* Table content under review */
            PersonalCollection(title: "On the Table", kind: .list)

        table.lists[0].cards = [
            KanbanCard(id: 0, word: "Keep", listTitle: table.title, checklists: []),
            KanbanCard(id: 1, word: "Reference", listTitle: table.title, checklists: [], labelIDs: [
                "reference"]),
            KanbanCard(id: 2, word: "Finished", listTitle: table.title, isTitleChecked: true, checklists: [])
        ]

        let access = PlanningCalendarAccess(                            /* Scoped workspace operations */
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
        var plan   = DailyPlan(date: .now)                              /* Daily planning record       */
        let legacy =                                                    /* Earlier-format input        */
            try DailyPlanStore.save(plan, replacing: nil, to: defaults)

        XCTAssertNil(try DailyPlanStore.load(from: defaults).plans[plan.id]?.eveningReview)

        let items = TodayReviewSelection.items(         /* Items being processed */
            plan: plan, date: .now, access: access, referenceLabelIDs: ["reference"], calendar: .current)

        XCTAssertEqual(Set(items.map
                {
                    $0.card.word
                }), ["Keep", "Finished"])

        let keep = DailyPlanPriority(try XCTUnwrap(items.first          /* Keep comparison fixture       */
                {
                    $0.card.word == "Keep"
                }))
        var review = DailyEveningReview()                               /* Review record being inspected */

        review.step = 2;
        review.helped = "A small step";
        review.tomorrow = "Begin gently"
        review.decisions = [DailyReviewDecision(source: keep, result: keep, action: .keep)]
        plan.eveningReview = review

        let saved =                                                             /* Saved state under review */
            try DailyPlanStore.save(plan, replacing: legacy, to: defaults)

        XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans[plan.id]?.eveningReview, review)
        XCTAssertTrue(TodayReviewSelection.pending(items, review: review).isEmpty)
        XCTAssertEqual(access.library[0].lists[0].cards.count, 3,
            "Leaving in place does not delete source content"
        )

        var invalid = saved;    /* Input expected to be rejected */

        invalid.eveningReview?.step = 8
        _ = try DailyPlanStore.save(invalid, replacing: saved, to: defaults)

        XCTAssertThrowsError(try DailyPlanStore.load(from: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayVisionCandidatesUseRealDatesAndExcludeReferenceAndCompletedItems
    /// @brief      Verify today vision candidates use real dates and exclude reference and
    ///             completed items
    /// @details    Exercises `DatedPlanningWeek.make`, `PlanningDate.key`,
    ///             `week.collection.lists.firstIndex`. Checks `XCTAssertEqual(Set(found.map {
    ///             $0.card.word }), ["Day priority", "Due today", "Spans today"])`;
    ///             `XCTAssertEqual(Set(found.map(\.id)).count, 3)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testTodayVisionCandidatesUseRealDatesAndExcludeReferenceAndCompletedItems() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!

        let date   =                                                                    /* Date used by this operation */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 16))!
        var week   =                                                                    /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let listID =                                                                    /* Owner-local List identifier */
            try XCTUnwrap(week.dayListIDs[PlanningDate.key(date, calendar: calendar)])
        let index  = try XCTUnwrap(week.collection.lists.firstIndex                     /* Element position            */
            {
                $0.id == listID
            })

        week.collection.lists[index].cards = [
            KanbanCard(id: 0, word: "Day priority", listTitle: "Renamed day", checklists: []),
            KanbanCard(id: 1, word: "Reference", listTitle: "Renamed day", checklists: [], labelIDs: [
                "reference"]),
            KanbanCard(id: 2, word: "Already finished", listTitle: "Renamed day", isTitleChecked: true, checklists: [])
        ]

        var scheduled =                                         /* Items with scheduled dates */
            PersonalCollection(title: "Scheduled", kind: .list)

        scheduled.lists[0].cards = [
            KanbanCard(id: 0, word: "Due today", listTitle: scheduled.title, dueDate: date, checklists: []),
            KanbanCard(id: 1, word: "Undated", listTitle: scheduled.title, checklists: []),
            KanbanCard(
                id: 2, word: "Tomorrow", listTitle: scheduled.title,
                dueDate: calendar.date(byAdding: .day, value: 1, to: date), checklists: []),
            KanbanCard(
                id: 3, word: "Spans today", listTitle: scheduled.title,
                startDate: calendar.date(byAdding: .day, value: -1, to: date),
                dueDate: calendar.date(byAdding: .day, value: 1, to: date), checklists: [])
        ]

        let document =                                                                          /* Working calendar document   */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        let access   = PlanningCalendarAccess(                                                  /* Scoped workspace operations */
            document: document, library: [scheduled], saveWeek:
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
        let found = TodayVisionSelection.candidates(                                            /* Found comparison fixture    */
            date: date, access: access, referenceLabelIDs: ["reference"], calendar: calendar)

        XCTAssertEqual(Set(found.map
                {
                    $0.card.word
                }), ["Day priority", "Due today", "Spans today"])
        XCTAssertEqual(Set(found.map(\.id)).count, 3)
        XCTAssertEqual(access.library[0], scheduled)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayVisionProgressResumesAndLegacyDailyPlansStayCompatible
    /// @brief      Verify today vision progress resumes and legacy daily plans stay compatible
    /// @details    Exercises `DailyPlanStore.save`, `JSONSerialization.jsonObject`,
    ///             `plans[plan.id]?.removeValue`. Checks `XCTAssertNil(legacy.visionStep)`;
    ///             `XCTAssertNil(legacy.visionCompletedAt)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTodayVisionProgressResumesAndLegacyDailyPlansStayCompatible() throws
    {
        let name     = "PlenactTests.Vision." + UUID().uuidString       /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        let plan  = DailyPlan(date: .now)                               /* Daily planning record        */
        let saved =                                                     /* Saved state under review     */
            try DailyPlanStore.save(plan, replacing: nil, to: defaults)
        var json  = try XCTUnwrap(                                      /* JSON representation          */
            JSONSerialization.jsonObject(with: XCTUnwrap(defaults.data(forKey: DailyPlanStore.key))) as? [String: Any])
        var plans =                                                     /* Saved daily planning records */
            try XCTUnwrap(json["plans"] as? [String: [String: Any]])

        plans[plan.id]?.removeValue(forKey: "visionStep")
        plans[plan.id]?.removeValue(forKey: "visionCompletedAt")

        json["plans"] = plans

        defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: DailyPlanStore.key)

        let legacy =                                                            /* Earlier-format input */
            try XCTUnwrap(DailyPlanStore.load(from: defaults).plans[plan.id])

        XCTAssertNil(legacy.visionStep)
        XCTAssertNil(legacy.visionCompletedAt)

        var progress = legacy           /* Operation progress state */

        progress.visionStep = 2
        progress.intention = "A manageable morning"

        let resumed =                                                           /* Resumed comparison fixture */
            try DailyPlanStore.save(progress, replacing: legacy, to: defaults)

        XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans[plan.id]?.visionStep, 2)

        var complete = resumed          /* Complete comparison fixture */

        complete.visionStep = nil
        complete.visionCompletedAt = Date(timeIntervalSince1970: 100)
        _ = try DailyPlanStore.save(complete, replacing: resumed, to: defaults)

        XCTAssertEqual(
            try DailyPlanStore.load(from: defaults).plans[plan.id]?.visionCompletedAt, complete.visionCompletedAt)
        XCTAssertThrowsError(try DailyPlanStore.save(saved, replacing: legacy, to: defaults))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailyPlanRoundTripsAndPreservesOtherDaysAndConflictingEdits
    /// @brief      Verify daily plan round trips and preserves other days and conflicting edits
    /// @details    Exercises `DailyPlanStore.load`, `DailyPlanStore.save`, `PlanningDate.key`.
    ///             Checks `XCTAssertEqual(first.id, "2026-10-16")`;
    ///             `XCTAssertEqual(first.timeZoneID, "America/Chicago")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDailyPlanRoundTripsAndPreservesOtherDaysAndConflictingEdits() throws
    {
        let name     = "PlenactTests.DailyPlan." + UUID().uuidString    /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!

        let today =                                                                     /* Current local day      */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 16))!
        var first = DailyPlan(date: today, calendar: calendar)                          /* First comparison value */

        first.intention = "Make a useful start"
        first.constraints = "One focused hour"
        first.concerns = "Leave room for a late appointment"

        XCTAssertEqual(first.id, "2026-10-16")
        XCTAssertEqual(first.timeZoneID, "America/Chicago")
        XCTAssertTrue(try DailyPlanStore.load(from: defaults).plans.isEmpty)

        let saved =                                                             /* Saved state under review */
            try DailyPlanStore.save(first, replacing: nil, to: defaults)

        XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans[first.id], saved)

        let tomorrow =                                                                                  /* Following local day */
            DailyPlan(date: calendar.date(byAdding: .day, value: 1, to: today)!, calendar: calendar)

        _ = try DailyPlanStore.save(tomorrow, replacing: nil, to: defaults)

        var update = saved;     /* Update comparison fixture */

        update.intention = "A revised intention"

        let revised =                                                           /* Revised comparison fixture */
            try DailyPlanStore.save(update, replacing: saved, to: defaults)

        XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans.count, 2)
        XCTAssertThrowsError(try DailyPlanStore.save(first, replacing: saved, to: defaults))
        XCTAssertEqual(try DailyPlanStore.load(from: defaults).plans[first.id], revised)
        for offset in [-220, -1, 0, 1, 80]
        {
            let date =                                                          /* Date used by this operation */
                calendar.date(byAdding: .day, value: offset, to: today)!

            XCTAssertEqual(DailyPlan(date: date, calendar: calendar).id, PlanningDate.key(date, calendar: calendar))
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailyPlanPrioritiesResolveLiveOwnerAndWithinBoardMovesWithoutCopyingCards
    /// @brief      Verify daily plan priorities resolve live owner and within board moves without
    ///             copying cards
    /// @details    Exercises `reference.resolve`. Checks `XCTAssertEqual(reference.title,
    ///             card.word)`; `XCTAssertNil(reference.resolve(in: []))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testDailyPlanPrioritiesResolveLiveOwnerAndWithinBoardMovesWithoutCopyingCards() throws
    {
        let first = UUID(), other = UUID()              /* Independent comparison records  */
        let card = KanbanCard(                          /* Synthetic card fixture          */
            id: 5, word: "A useful priority", listTitle: "Before", createdAt: Date(timeIntervalSince1970: 123))
        let source = PlanningSearchResult(              /* Source value for this operation */
            weekKey: nil, collectionID: first, collectionTitle: "Projects", listID: 1, listTitle:
                "Before", card: card)
        let reference = DailyPlanPriority(source)       /* Qualified record reference      */

        XCTAssertEqual(reference.title, card.word)
        XCTAssertNil(reference.resolve(in: []))

        let wrong = PlanningSearchResult(       /* Wrong comparison fixture */
            weekKey: nil, collectionID: other, collectionTitle: "Other", listID: 1, listTitle:
                "Before", card: card)

        XCTAssertNil(reference.resolve(in: [wrong]))

        var updated = card;     /* Edited value to publish */

        updated.isTitleChecked = true

        let moved = PlanningSearchResult(       /* Item after transfer */
            weekKey: nil, collectionID: first, collectionTitle: "Projects", listID: 7, listTitle:
                "After", card: updated
        )

        XCTAssertEqual(reference.resolve(in: [wrong, moved])?.listID, 7)
        XCTAssertEqual(reference.resolve(in: [moved])?.card.isTitleChecked, true)
        XCTAssertFalse(card.isTitleChecked)

        let reused = KanbanCard(                        /* Reused Card example          */
            id: card.id, word: card.word, listTitle: card.listTitle, createdAt: Date(timeIntervalSince1970: 456))
        let replacement = PlanningSearchResult(         /* Replacement content or state */
            weekKey: nil, collectionID: first, collectionTitle: "Projects", listID: 1, listTitle:
                "Before", card: reused
        )

        XCTAssertNil(reference.resolve(in: [replacement]))

        let decoded =                                                                                   /* Decoded input value */
            try JSONDecoder().decode(DailyPlanPriority.self, from: JSONEncoder().encode(reference))

        XCTAssertEqual(decoded, reference)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPreviewTextColorsInheritIndependentlyFromBoardListAndItem
    /// @brief      Verify preview text colors inherit independently from board list and item
    /// @details    Exercises `board.resolvedTitleColor`, `board.resolvedTextColor`. Checks
    ///             `XCTAssertNil(board.cardTitleColor)`; `XCTAssertNil(board.cardTextColor)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPreviewTextColorsInheritIndependentlyFromBoardListAndItem() throws
    {
        var board =                                                                     /* Board state under review */
            try JSONDecoder().decode(BoardAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(board.cardTitleColor)
        XCTAssertNil(board.cardTextColor)

        board.cardTitleColor = .teal
        board.cardTextColor = .plum

        var list = ItemAppearance()     /* Synthetic list fixture */

        list.cardTitleColor = .blue

        var item = ItemAppearance()     /* Item under consideration */

        item.cardTextColor = .rose

        XCTAssertEqual(board.resolvedTitleColor(card: item, list: list), .blue)
        XCTAssertEqual(board.resolvedTextColor(card: item, list: list), .rose)

        item.cardTitleColor = .amber

        XCTAssertEqual(board.resolvedTitleColor(card: item, list: list), .amber)

        item.cardTextColor = nil

        XCTAssertEqual(board.resolvedTextColor(card: item, list: list), .plum)
        XCTAssertEqual(board.resolvedTitleColor(card: nil, list: nil), .teal)

        let restored =                                                                          /* Recovered state under review */
            try JSONDecoder().decode(BoardAppearance.self, from: JSONEncoder().encode(board))

        XCTAssertEqual(restored, board)
        for presentation in [ItemPresentation.card, .note]
        {
            let card = KanbanCard(                                                              /* Synthetic card fixture */
                id: 123, word: "Custom colors", listTitle: "Plans", presentation: presentation, appearance: item)
            let restoredCard =                                                                  /* Restored card          */
                try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

            XCTAssertEqual(restoredCard.appearance?.cardTitleColor, .amber)
            XCTAssertNil(restoredCard.appearance?.cardTextColor)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListPreviewTextColorsPersistIndependentlyAndDecodeLegacyDefaults
    /// @brief      Verify list preview text colors persist independently and decode legacy defaults
    /// @details    Exercises `BoardAppearance.inheritingLists`. Checks
    ///             `XCTAssertNil(legacy.cardTitleColor)`; `XCTAssertNil(legacy.cardTextColor)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testListPreviewTextColorsPersistIndependentlyAndDecodeLegacyDefaults() throws
    {
        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(ItemAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.cardTitleColor);
        XCTAssertNil(legacy.cardTextColor)
        XCTAssertTrue(legacy.isEmpty)
        for color in ListPreviewTextColor.allCases
        {
            var appearance = ItemAppearance()           /* Resolved appearance choices */

            appearance.cardTitleColor = color

            XCTAssertFalse(appearance.isEmpty)

            var list =                                                  /* Synthetic list fixture */
                KanbanList(id: 9, title: "Personal List", cards: [])

            list.appearance = appearance

            let decoded =                                                                       /* Decoded input value */
                try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

            XCTAssertEqual(decoded.appearance?.cardTitleColor, color)
            XCTAssertNil(decoded.appearance?.cardTextColor)

            appearance.cardTitleColor = nil;
            appearance.cardTextColor = color
            list.appearance = appearance

            XCTAssertFalse(appearance.isEmpty)

            let inherited =                             /* Appearance inherited from owner */
                BoardAppearance.inheritingLists([list])

            XCTAssertNil(inherited[0].appearance?.cardTextColor)

            let roundTrip =                                                                     /* Round trip */
                try JSONDecoder().decode(KanbanList.self, from: JSONEncoder().encode(list))

            XCTAssertEqual(roundTrip.appearance?.cardTextColor, color)
            XCTAssertNil(roundTrip.appearance?.cardTitleColor)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTransferToastIsVisibleWithoutTakingFocusOrInterceptingTouches
    /// @brief      Verify transfer toast is visible without taking focus or intercepting touches
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `presenter.show`. Checks
    ///             `XCTAssertFalse(window.isKeyWindow)`; `XCTAssertTrue(scene.windows.first(where:
    ///             \.isKeyWindow) === keyWindow)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testTransferToastIsVisibleWithoutTakingFocusOrInterceptingTouches() async throws
    {
        let scene =                                                             /* Owning window scene          */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let keyWindow = scene.windows.first(where: \.isKeyWindow)               /* Key window                   */
        let presenter = TransferConfirmationPresenter.shared                    /* Presenter comparison fixture */

        presenter.show(TransferConfirmation(title: "Sketch a garden path", destination:
            "Garden seasons / Ideas"
        ))
        defer
        {
            presenter.dismiss()
        }

        try await Task.sleep(for: .milliseconds(300))

        let window = try XCTUnwrap(scene.windows.first          /* Synthetic scene window */
            {
                $0.windowLevel > .alert && !$0.isHidden
            })

        XCTAssertFalse(window.isKeyWindow)
        XCTAssertTrue(scene.windows.first(where: \.isKeyWindow) === keyWindow)
        XCTAssertNil(window.hitTest(CGPoint(x: 100, y: window.bounds.height - 150), with: nil))

        let view = try XCTUnwrap(window.rootViewController?.view)       /* View being rendered */

        view.layoutIfNeeded()

        let image =                                             /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: view.bounds).image
        {
            _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }

        let path =      /* Filesystem or navigation path */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-transfer-toast-preview.png"
            )

        try XCTUnwrap(image.pngData()).write(to: path)
        print("Transfer preview: " + path.path)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testRichEditorDefersFocusAndIgnoresStaleRequests
    /// @brief      Verify rich editor defers focus and ignores stale requests
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKeyAndVisible`. Checks
    ///             `XCTAssertFalse(textView.isFirstResponder, "Focus must not change inside the
    ///             SwiftUI update")`; `XCTAssertFalse(textView.isFirstResponder, "An obsolete
    ///             description-focus request must not steal title focus")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testRichEditorDefersFocusAndIgnoresStaleRequests() async throws
    {
        let scene =                                                             /* Owning window scene    */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                /* Prior key window       */
        let window   = UIWindow(windowScene: scene)                             /* Synthetic scene window */

        window.rootViewController = UIViewController()

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true;

            previous?.makeKeyAndVisible()
        }

        let textView =                                                          /* Text view */
            UITextView(frame: CGRect(x: 20, y: 100, width: 300, height: 150))

        window.rootViewController?.view.addSubview(textView)

        var requestedFocus = true                               /* Requested focus              */
        var writing        = "Review: Sketch a garden path"     /* Writing display text         */
        let parent         = RichTextEditor(                    /* Owning view or model         */
            placeholder: "Description",
            text: Binding(get:
                {
                    writing
                }, set:
                {
                    writing = $0
                }),
            focus: Binding(get:
                {
                    requestedFocus
                }, set:
                {
                    requestedFocus = $0
                }))
        let coordinator = parent.makeCoordinator()              /* Native view lifecycle bridge */

        textView.delegate = coordinator
        textView.attributedText = PlanRichText.attributed(writing)

        coordinator.scheduleFocusUpdate(textView)
        XCTAssertFalse(textView.isFirstResponder, "Focus must not change inside the SwiftUI update")

        requestedFocus = false

        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(textView.isFirstResponder,
            "An obsolete description-focus request must not steal title focus"
        )
        for _ in 0 ..< 3
        {
            requestedFocus = true

            coordinator.scheduleFocusUpdate(textView)
            coordinator.scheduleFocusUpdate(textView)
            XCTAssertFalse(textView.isFirstResponder)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertTrue(textView.isFirstResponder)

            textView.attributedText = PlanRichText.attributed(writing + " edited")

            coordinator.textViewDidChange(textView)
            XCTAssertTrue(writing.hasSuffix(" edited"))

            requestedFocus = false

            coordinator.scheduleFocusUpdate(textView)
            XCTAssertTrue(textView.isFirstResponder)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertFalse(textView.isFirstResponder)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningMigrationPreservesExistingContentAndAssociatesSevenDates
    /// @brief      Verify planning migration preserves existing content and associates seven dates
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `week.list`. Checks
    ///             `XCTAssertEqual(week.startKey, "2026-10-04")`;
    ///             `XCTAssertEqual(week.collection.lists, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningMigrationPreservesExistingContentAndAssociatesSevenDates() throws
    {
        let calendar        = planningTestCalendar()                                                    /* Date calculation calendar   */
        let date            =                                                                           /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-10", calendar: calendar))
        let original        = SampleData.lists                                                          /* Baseline before changes     */
        let saved: Set<Int> = [original[0].cards[0].id]                                                 /* Saved state under review    */
        let week            =                                                                           /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, lists: original, saved: saved, calendar: calendar)

        XCTAssertEqual(week.startKey, "2026-10-04")
        XCTAssertEqual(week.collection.lists, original)
        XCTAssertEqual(week.collection.savedCardIDs, saved)
        XCTAssertEqual(week.dayListIDs.count, 7)
        XCTAssertEqual(week.list(on: date)?.title, "Saturday")
        XCTAssertEqual(Set(week.dayListIDs.values).count, 7)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningDateAssociationSurvivesRenamingAndDoesNotOverwriteArchivedDay
    /// @brief      Verify planning date association survives renaming and does not overwrite
    ///             archived day
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `week.collection.lists.firstIndex`. Checks `XCTAssertEqual(week.list(on:
    ///             date)?.title, "Family plans")`; `XCTAssertNotEqual(replacement, id)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningDateAssociationSurvivesRenamingAndDoesNotOverwriteArchivedDay() throws
    {
        let calendar = planningTestCalendar()                                   /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-10", calendar: calendar))
        var week     =                                                          /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let id       = try XCTUnwrap(week.dayListIDs["2026-10-10"])             /* Dated List identifier       */
        let index    = try XCTUnwrap(week.collection.lists.firstIndex           /* Element position            */
            {
                $0.id == id
            })

        try week.collection.lists[index].edit(title: "Family plans", subtitle: nil)
        XCTAssertEqual(week.list(on: date)?.title, "Family plans")

        week.collection.lists[index].isArchived = true

        let retained    = week.collection.lists[index]          /* State retained for recovery  */
        let replacement = week.prepareDay(date)                 /* Replacement content or state */

        XCTAssertNotEqual(replacement, id)
        XCTAssertEqual(week.collection.lists[index], retained)
        XCTAssertEqual(week.list(on: date)?.id, replacement)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningRolloverPreservesPreviousWeekAndReusesFuturePlans
    /// @brief      Verify planning rollover preserves previous week and reuses future plans
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `future.list`. Checks
    ///             `XCTAssertEqual(next.id, future.id)`; `XCTAssertEqual(next.collection,
    ///             future.collection)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningRolloverPreservesPreviousWeekAndReusesFuturePlans() throws
    {
        let calendar = planningTestCalendar()                                           /* Date calculation calendar     */
        let today    =                                                                  /* Current local day             */
            try XCTUnwrap(PlanningDate.date("2026-10-10", calendar: calendar))
        let nextDate =                                                                  /* Next date                     */
            try XCTUnwrap(PlanningDate.date("2026-10-11", calendar: calendar))
        let current  = DatedPlanningWeek.make(                                          /* Current operation snapshot    */
            for: today, lists: SampleData.lists, saved: [SampleData.lists[0].cards[0].id], calendar: calendar)
        var future =                                                                    /* Future-dated comparison value */
            DatedPlanningWeek.make(for: nextDate, calendar: calendar)
        let dayID  = try XCTUnwrap(future.list(on: nextDate)?.id)                       /* Day ID                        */
        let index  = try XCTUnwrap(future.collection.lists.firstIndex                   /* Element position              */
            {
                $0.id == dayID
            })
        let card =                                                                      /* Synthetic card fixture        */
            SampleData.lists[0].cards[0].replacingLocation(id: 90, listTitle: "Sunday")

        future.collection.lists[index].cards = [card]
        future.collection.savedCardIDs = [90]

        var document = PlanningCalendarDocument(                                                /* Working calendar document */
            currentWeekKey: current.startKey, firstWeekday: 1, weeks: [current, future])
        let next = document.rollForward(                                                        /* Candidate next state      */
            to: nextDate, currentLists: current.collection.lists, saved: current.collection.savedCardIDs,
            calendar: calendar)

        XCTAssertEqual(next.id, future.id)
        XCTAssertEqual(next.collection, future.collection)
        XCTAssertEqual(document.weeks.count, 2)
        XCTAssertEqual(document.weeks.first
            {
                $0.startKey == current.startKey
            }, current)
        XCTAssertEqual(document.currentWeekKey, "2026-10-11")

        let repeated = document.rollForward(    /* Result of the repeated operation */
            to: nextDate, currentLists: next.collection.lists, saved: next.collection.savedCardIDs, calendar: calendar)

        XCTAssertEqual(repeated.id, next.id)
        XCTAssertEqual(document.weeks.count, 2)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningEmptyBrowsingDoesNotPersistAndExplicitSaveRoundTrips
    /// @brief      Verify planning empty browsing does not persist and explicit save round trips
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `PlanningCalendarStore.save`. Checks `XCTAssertNil(document.week(for:
    ///             futureDate, calendar: calendar))`; `XCTAssertFalse(preview.hasContent)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningEmptyBrowsingDoesNotPersistAndExplicitSaveRoundTrips() throws
    {
        let calendar   = planningTestCalendar()                                 /* Date calculation calendar   */
        let date       =                                                        /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-10", calendar: calendar))
        let futureDate =                                                        /* Future date                 */
            try XCTUnwrap(PlanningDate.date("2026-12-25", calendar: calendar))
        let current    =                                                        /* Current operation snapshot  */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        var document   =                                                        /* Working calendar document   */
            PlanningCalendarDocument(currentWeekKey: current.startKey, firstWeekday: 1, weeks: [current])
        let suite      = "Plenact.PlanningTests.\(UUID())"                      /* Isolated preference domain  */
        let defaults   =                                                        /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        try PlanningCalendarStore.save(document, to: defaults)

        let bytes = defaults.data(forKey: PlanningCalendarStore.key)    /* Stored preference bytes */

        XCTAssertNil(document.week(for: futureDate, calendar: calendar))

        var preview =                                                   /* Prepared template preview */
            DatedPlanningWeek.make(for: futureDate, calendar: calendar)

        XCTAssertFalse(preview.hasContent)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), bytes)

        preview.explicitlySaved = true

        document.upsert(preview)
        try PlanningCalendarStore.save(document, to: defaults)
        XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), document)
        XCTAssertEqual(document.currentWeekKey, current.startKey)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningPersistenceRetainsCorruptDocumentWithoutOverwrite
    /// @brief      Verify planning persistence retains corrupt document without overwrite
    /// @details    Exercises `DatedPlanningWeek.make`, `PlanningCalendarStore.save`. Checks
    ///             `XCTAssertThrowsError(try PlanningCalendarStore.save(document, to: defaults))`;
    ///             `XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), bytes)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningPersistenceRetainsCorruptDocumentWithoutOverwrite() throws
    {
        let suite    = "Plenact.PlanningCorruption.\(UUID())"           /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let bytes = Data("retained unreadable calendar".utf8)           /* Serialized or original bytes */

        defaults.set(bytes, forKey: PlanningCalendarStore.key)

        let week     = DatedPlanningWeek.make(for: .now)                                /* Synthetic week fixture    */
        let document =                                                                  /* Working calendar document */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])

        XCTAssertThrowsError(try PlanningCalendarStore.save(document, to: defaults))
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), bytes)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCollectionPreviewsPreferDescriptionsAndReadOlderCollections
    /// @brief      Verify collection previews prefer descriptions and read older collections
    /// @details    Exercises `JSONSerialization.jsonObject`, `legacy.removeValue`,
    ///             `JSONSerialization.data`. Checks `XCTAssertEqual(collection.contentPreview,
    ///             "Garden plans · Desk project · Weekend ideas")`;
    ///             `XCTAssertEqual(collection.contentPreview, "Personal projects and plans")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCollectionPreviewsPreferDescriptionsAndReadOlderCollections() throws
    {
        var collection =                                        /* Synthetic collection fixture */
            PersonalCollection(title: "Ideas", kind: .list)

        collection.lists[0].cards = [
            KanbanCard(id: 1, word: "Garden plans", listTitle: "Ideas"),
            KanbanCard(id: 2, word: "Divider", listTitle: "Ideas", isDivider: true),
            KanbanCard(id: 3, word: "Desk project", listTitle: "Ideas"),
            KanbanCard(id: 4, word: "Weekend ideas", listTitle: "Ideas"),
            KanbanCard(id: 5, word: "Later", listTitle: "Ideas")
        ]

        XCTAssertEqual(collection.contentPreview, "Garden plans · Desk project · Weekend ideas")

        collection.collectionDescription = "  Personal projects and plans  "

        XCTAssertEqual(collection.contentPreview, "Personal projects and plans")

        let data = try JSONEncoder().encode(collection)         /* Encoded record bytes */

        XCTAssertEqual(
            try JSONDecoder().decode(PersonalCollection.self, from: data).collectionDescription,
            collection.collectionDescription)

        var legacy =                                                                    /* Earlier-format input */
            try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        legacy.removeValue(forKey: "collectionDescription")

        let decoded = try JSONDecoder().decode(                                                 /* Decoded input value */
            PersonalCollection.self, from: JSONSerialization.data(withJSONObject: legacy))

        XCTAssertNil(decoded.collectionDescription)
        XCTAssertEqual(decoded.contentPreview, "Garden plans · Desk project · Weekend ideas")

        collection.collectionDescription = "  "
        collection.lists[0].isArchived = true

        XCTAssertEqual(collection.contentPreview, "")
        for example in PersonalListExample.allCases
        {
            XCTAssertEqual(example.makeCollection(existingTitles: []).contentPreview, example.summary)
        }

        for template in MixedListTemplate.allCases
        {
            XCTAssertEqual(template.makeCollection(existingTitles: []).contentPreview, template.summary)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningSharedSearchRetainsScopesAndOwnerQualifiedIdentities
    /// @brief      Verify planning shared search retains scopes and owner qualified identities
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `PlanningSharedSearchIndex.results`. Checks `XCTAssertEqual(results.count, 2)`;
    ///             `XCTAssertNotEqual(results[0].id, results[1].id)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningSharedSearchRetainsScopesAndOwnerQualifiedIdentities() throws
    {
        let calendar = planningTestCalendar()                                   /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-10", calendar: calendar))
        var week     =                                                          /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        var library  =                                                          /* Retained library contents   */
            PersonalCollection(title: "Research", kind: .list)
        let card     = SampleData.lists[0].cards[0]                             /* Synthetic card fixture      */

        week.collection.lists[0].cards = [card]
        library.lists[0].cards = [card]

        let access = PlanningCalendarAccess(                                                    /* Scoped workspace operations */
            document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: [library], saveWeek:
            {
                _ in
                true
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
                true
            })
        let results = PlanningSharedSearchIndex.results(                                        /* Collected operation results */
            query: card.word, scope: .all, access: access, labels: LabelLibraryStore.load())

        XCTAssertEqual(results.count, 2)
        XCTAssertNotEqual(results[0].id, results[1].id)
        XCTAssertEqual(Set(results.compactMap(\.ownerID)), [week.id, library.id])
        XCTAssertEqual(results.filter
            {
                $0.weekKey != nil
            } .count, 1)

        let boardResults = PlanningSharedSearchIndex.results(           /* Board results */
            query: library.lists[0].title, scope: .boards, access: access, labels: LabelLibraryStore.load())

        XCTAssertTrue(boardResults.contains
            {
                $0.ownerID == library.id && $0.cardID == nil
            })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusSelectionContextFadesWithoutEditingItems
    /// @brief      Let selection context fade after its reading interval without editing items
    /// @details    Hosts Focus through its three-second pause and soft fade, then checks the
    ///             subtitle space is reclaimed while mutation callbacks remain uninvoked
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testFocusSelectionContextFadesWithoutEditingItems() async throws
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

        let list               =                                /* Synthetic list fixture */
            KanbanList(id: 1, title: "Today", cards: [])
        var heights: [CGFloat] = []                             /* Heights lookup entries */
        let host               = UIHostingController(           /* Synthetic SwiftUI host */
            rootView: TodayFocusSection(
                list: list, cards: [], entries: [],
                groupsBySection: false, chronological: false, includesImportant: true, includesUpNext: true,
                filtersChangedAt: .now,
                onChangeFilters:
                {
                    _, _, _ in
                    XCTFail("Rendering must not change filters")
                },
                onToggleCard:
                {
                    _ in
                    XCTFail("Rendering must not edit items")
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
            .onGeometryChange(for: CGFloat.self)
            {
                $0.size.height
            }
            action:
            {
                heights.append($0)
            })

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host;

        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(350))

        let expanded = try XCTUnwrap(heights.last)                      /* Expanded comparison fixture  */
        let image    =                                                  /* Image used by this operation */
            UIGraphicsImageRenderer(bounds: host.view.bounds).image
        {
            _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }

        try XCTUnwrap(image.pngData()).write(
            to: FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-focus-filter-summary.png"
            ))
        try await Task.sleep(for: .seconds(3.8))
        XCTAssertLessThan(try XCTUnwrap(heights.last), expanded)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusFilterPaletteUsesDistinctReadableCombinationColors
    /// @brief      Verify focus filter palette uses distinct readable combination colors
    /// @details    Exercises `TodayFocusFilterColor.rgb`, `colors.insert`. Checks
    ///             `XCTAssertNil(TodayFocusFilterColor.rgb(upNext: false, important: false,
    ///             bookmarked: false, dark: dark))`; `XCTAssertGreaterThanOrEqual((max(ink,
    ///             background) + 0.05) / (min(ink, background) + 0.05), 4.5)`.
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusFilterPaletteUsesDistinctReadableCombinationColors() throws
    {
        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusFilterPaletteUsesDistinctReadableCombinationColors.luminance(_:)
        /// @brief      Calculate relative luminance for the filter-palette test
        /// @details    Linearizes the supplied sRGB components and combines them using the red,
        ///             green, and blue luminance weights
        ///
        /// @param[in]  values  Values to summarize in their supplied order
        ///
        /// @return     (Double) result described by this operation's contract
        ///
        func luminance(_ values: [Double]) -> Double
        {
            zip(values, [0.2126, 0.7152, 0.0722]).reduce(0)
            {
                result, pair in

                let v = pair.0          /* V comparison fixture */

                return result + (v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)) * pair.1
            }
        }


        for dark in [false, true]
        {
            XCTAssertNil(TodayFocusFilterColor.rgb(upNext: false, important: false, bookmarked: false, dark: dark))

            var colors     = Set<String>()                                                      /* Colors used by this appearance */
            let background =                                                                    /* Resolved background appearance */
                luminance(dark ? [0.12, 0.12, 0.14] : [245.0 / 255, 229.0 / 255, 212.0 / 255])

            for selection in 1 ... 7
            {
                let rgb = try XCTUnwrap(        /* Encoded RGB color */
                    TodayFocusFilterColor.rgb(
                        upNext: selection & 1 != 0,
                        important: selection & 2 != 0, bookmarked: selection & 4 != 0, dark: dark))

                colors.insert("\(rgb.red),\(rgb.green),\(rgb.blue)")

                let ink = luminance([rgb.red, rgb.green, rgb.blue])     /* Drawing stroke content */

                XCTAssertGreaterThanOrEqual(
                    (max(ink, background) + 0.05) / (min(ink, background) + 0.05), 4.5,
                    "Selection \(selection), dark \(dark)")
            }

            XCTAssertEqual(colors.count, 7)
        }

        let purple =    /* Purple comparison fixture */
            try XCTUnwrap(TodayFocusFilterColor.rgb(upNext: true, important: true, bookmarked: false))

        XCTAssertEqual(purple.red, 126.0 / 255, accuracy: 0.000001)
        XCTAssertEqual(purple.green, 34.0 / 255, accuracy: 0.000001)
        XCTAssertEqual(purple.blue, 206.0 / 255, accuracy: 0.000001)
    }
}


/// @section Purpose
///     Cover Day History rollback and recovery-journal compatibility using isolated preferences
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDayHistoryPersistsDeletionAndRestoresContentPositionAndBookmark
    /// @brief      Verify persisted Day deletion history restores the Card, neighboring position,
    ///             and bookmark
    /// @details    Checks `DayListHistoryStore.load`, `deletion.ownerID` and `deletion.dayKey`
    ///             against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testDayHistoryPersistsDeletionAndRestoresContentPositionAndBookmark() throws
    {
        let suite = "Plenact.DayHistoryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let date = Date.now
        var week = DatedPlanningWeek.make(for: date)
        let dayKey = PlanningDate.key(date)
        let listID = try XCTUnwrap(week.dayListIDs[dayKey])
        let index = try XCTUnwrap(week.collection.lists.firstIndex(where: { $0.id == listID }))
        let list = week.collection.lists[index]
        let first = list.makeItem(id: 101, title: "First")
        var deleted = list.makeItem(id: 102, title: "Retained note", presentationOverride: .note)
        deleted.attachments = [KanbanAttachment(fileName: "day-history-synthetic.txt")]
        let last = list.makeItem(id: 103, title: "Last")
        week.collection.lists[index].cards = [first, deleted, last]
        week.collection.savedCardIDs = [deleted.id]
        var document = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        try PlanningCalendarStore.save(document, to: defaults)
        XCTAssertTrue(try DayListHistoryStore.load(from: defaults).isEmpty)

        document.weeks[0].collection.lists[index].cards.remove(at: 1)
        document.weeks[0].collection.savedCardIDs = []
        try PlanningCalendarStore.save(document, to: defaults)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        let deletion = try XCTUnwrap(DayListHistoryStore.load(from: reopened).first(where: { $0.action ==
            "Deleted"
         }))
        XCTAssertEqual(deletion.ownerID, week.id)
        XCTAssertEqual(deletion.dayKey, dayKey)
        XCTAssertEqual(deletion.deletedCard?.attachments, deleted.attachments)
        XCTAssertEqual(try DayListHistoryStore.retainedFiles(from: reopened), [
            "day-history-synthetic.txt"])
        let (restored, bookmarks) = try XCTUnwrap(deletion.restoring(in: document.weeks[0].collection.lists, bookmarks: []))
        XCTAssertEqual(restored[index].cards.map(\.id), [101, 102, 103])
        XCTAssertEqual(bookmarks, [102])
        XCTAssertNil(deletion.restoring(in: restored, bookmarks: bookmarks))
        document.weeks[0].collection.lists = restored
        document.weeks[0].collection.savedCardIDs = bookmarks
        try PlanningCalendarStore.save(document, to: reopened)
        let history = try DayListHistoryStore.load(from: reopened)
        XCTAssertTrue(history.contains(where: { $0.action == "Restored" }))
        XCTAssertNotNil(history.first(where: { $0.id == deletion.id })?.restoredAt)
        XCTAssertTrue(try DayListHistoryStore.retainedFiles(from: reopened).isEmpty)
        XCTAssertTrue(try DayListHistoryStore.load(from: reopened, now: .now.addingTimeInterval(31 * 86400)).isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayHistoryTracksEditsAndMovesWithoutTreatingMovesAsDeletions
    /// @brief      Verify Day history records edits and moves without misclassifying moved items as
    ///             deleted
    /// @details    Checks `history.contains` and `history.allSatisfy` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testDayHistoryTracksEditsAndMovesWithoutTreatingMovesAsDeletions() throws
    {
        let suite = "Plenact.DayHistoryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var week = DatedPlanningWeek.make(for: .now)
        let ids = week.dayListIDs.sorted(by: { $0.key < $1.key }).prefix(2).map(\.value)
        let first = try XCTUnwrap(week.collection.lists.firstIndex(where: { $0.id == ids[0] }))
        let second = try XCTUnwrap(week.collection.lists.firstIndex(where: { $0.id == ids[1] }))
        let card = week.collection.lists[first].makeItem(id: 201, title: "A task")
        week.collection.lists[first].cards = [card]
        var document = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        try PlanningCalendarStore.save(document, to: defaults)
        document.weeks[0].collection.lists[first].cards[0].isTitleChecked = true
        try PlanningCalendarStore.save(document, to: defaults)
        let moved = document.weeks[0].collection.lists[first].cards.removeFirst()
        document.weeks[0].collection.lists[second].cards.append(moved)
        try PlanningCalendarStore.save(document, to: defaults)
        let history = try DayListHistoryStore.load(from: defaults)
        XCTAssertTrue(history.contains(where: { $0.action == "Completed" }))
        XCTAssertTrue(history.contains(where: { $0.action == "Moved out" }))
        XCTAssertTrue(history.contains(where: { $0.action == "Moved in" }))
        XCTAssertFalse(history.contains(where: { $0.deletedCard != nil }))
        XCTAssertTrue(history.allSatisfy { $0.ownerID == week.id })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDayHistoryRollsBackWithFailedCalendarTransaction
    /// @brief      Verify a failed calendar transaction rolls history back together with its source
    ///             content
    /// @details    Checks `DailyReviewTransaction.perform`, `PlanningCalendarStore.load` and
    ///             `DayListHistoryStore.load` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testDayHistoryRollsBackWithFailedCalendarTransaction() throws
    {
        let suite = "Plenact.DayHistoryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var week = DatedPlanningWeek.make(for: .now)
        let listID = try XCTUnwrap(week.dayListIDs.values.first)
        let index = try XCTUnwrap(week.collection.lists.firstIndex(where: { $0.id == listID }))
        week.collection.lists[index].cards = [week.collection.lists[index].makeItem(id: 301, title:
            "Keep me"
        )]
        let original = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        try PlanningCalendarStore.save(original, to: defaults)
        var deleted = original
        deleted.weeks[0].collection.lists[index].cards = []
        XCTAssertThrowsError(try DailyReviewTransaction.perform(in: defaults)
        {
            try PlanningCalendarStore.save(deleted, to: defaults)
            throw CocoaError(.fileWriteUnknown)
        })
        XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), original)
        XCTAssertTrue(try DayListHistoryStore.load(from: defaults).isEmpty)
        defaults.set(Data("invalid history".utf8), forKey: DayListHistoryStore.key)
        XCTAssertThrowsError(try PlanningCalendarStore.save(deleted, to: defaults))
        XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), original)
    }
}


/// @section Purpose
///     Cover Day History rollback and recovery-journal compatibility using isolated preferences
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDayHistoryDoesNotBreakRecoveryOfOlderTransactionJournals
    /// @brief      Verify recovery remains compatible with journals written before Day History was
    ///             tracked
    /// @details    Checks `DailyReviewTransaction.recover` and `defaults.data` against the expected
    ///             outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testDayHistoryDoesNotBreakRecoveryOfOlderTransactionJournals() throws
    {
        let suite = "Plenact.DayHistoryLegacyTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let data = try DailyReviewTransaction.begin(in: defaults)
        var journal = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        journal["keys"] = DailyReviewTransaction.keys.filter { $0 != DayListHistoryStore.key }
        var previous = try XCTUnwrap(journal["previous"] as? [String: Any])
        previous.removeValue(forKey: DayListHistoryStore.key)
        journal["previous"] = previous
        defaults.set(try PropertyListSerialization.data(fromPropertyList: journal, format: .binary, options: 0),
                     forKey: DailyReviewTransaction.key)
        XCTAssertNoThrow(try DailyReviewTransaction.recover(in: defaults))
        XCTAssertNil(defaults.data(forKey: DailyReviewTransaction.key))
    }
}


///
/// Journal preparation test defaults
///
/// @section    Purpose
///     Inject a failed preference synchronization while preparing a recovery journal
///
@MainActor
private final class JournalPreparationTestDefaults: UserDefaults
{
    var acceptsSynchronization = true

    ///
    /// @fcn        JournalPreparationTestDefaults.synchronize
    /// @brief      Inject synchronization rejection while retaining normal UserDefaults behavior
    ///             when enabled
    /// @details    Evaluates `acceptsSynchronization && super.synchronize()`
    ///
    /// @return     (Bool) True only when synchronization is enabled and the superclass accepts it
    ///
    override func synchronize() -> Bool
    {
        acceptsSynchronization && super.synchronize()
    }
}


/// @section Purpose
///     Cover Day History rollback and recovery-journal compatibility using isolated preferences
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testFailedJournalPreparationRetainsContentAndIdentifiesRecoveryBeforeRetry
    /// @brief      Verify journal-preparation failure preserves content and blocks retry until
    ///             pending recovery is handled
    /// @details    Checks that `attemptedDeletion` is false
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testFailedJournalPreparationRetainsContentAndIdentifiesRecoveryBeforeRetry() throws
    {
        let suite = "Plenact.JournalPreparation." + UUID().uuidString
        let defaults = try XCTUnwrap(JournalPreparationTestDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = Data("synthetic content".utf8)
        defaults.set(original, forKey: PlanningCalendarStore.key)
        defaults.acceptsSynchronization = false
        var attemptedDeletion = false
        XCTAssertThrowsError(try DailyReviewTransaction.perform(in: defaults)
        {
            attemptedDeletion = true
            defaults.removeObject(forKey: PlanningCalendarStore.key)
        })
        {
            XCTAssertEqual($0 as? DailyReviewTransaction.SaveFailure, .prepareRecovery,
                           String(describing: $0))
        }
        XCTAssertFalse(attemptedDeletion)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), original)
        XCTAssertNotNil(defaults.data(forKey: DailyReviewTransaction.key))

        defaults.acceptsSynchronization = true
        XCTAssertThrowsError(try DailyReviewTransaction.perform(in: defaults) { attemptedDeletion = true })
        {
            XCTAssertEqual($0 as? DailyReviewTransaction.SaveFailure, .pendingRecovery)
        }
        XCTAssertFalse(attemptedDeletion)
        try DailyReviewTransaction.recover(in: defaults)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), original)
        XCTAssertNil(defaults.object(forKey: DailyReviewTransaction.key))
        XCTAssertNoThrow(try DailyReviewTransaction.perform(in: defaults) {})
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testWhatBelongsNextIncludesDatedNotesAndOptionalQueueWithoutInactiveOrReferenceItems
    /// @brief      Verify what belongs next includes dated notes and optional queue without
    ///             inactive or reference items
    /// @details    Checks `library.lists` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testWhatBelongsNextIncludesDatedNotesAndOptionalQueueWithoutInactiveOrReferenceItems() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 20))!
        let week = DatedPlanningWeek.make(for: date, calendar: calendar)
        var library = PersonalCollection(title: "Ideas", kind: .list)
        var overdue = KanbanCard(id: 1, word: "Earlier", listTitle: "Ideas")
        overdue.dueDate = calendar.date(byAdding: .day, value: -1, to: date)
        var note = KanbanCard(id: 2, word: "Scheduled note", listTitle: "Ideas")
        note.presentation = .note
        note.startDate = date
        var inactive = overdue; inactive.isInactive = true
        var reference = KanbanCard(id: 3, word: "Reference", listTitle: "Ideas", labelIDs: ["reference"])
        reference.dueDate = overdue.dueDate
        var completed = overdue
        completed.isTitleChecked = true
        var finished = PersonalCollection(title: "Finished", kind: .list)
        finished.lists[0].cards = [completed]
        library.lists[0].cards = [overdue, note, reference]
        var queue = PersonalCollection(title: "In the Queue", kind: .list)
        queue.lists[0].cards = [KanbanCard(id: 4, word: "Optional", listTitle: queue.title)]
        var dormant = PersonalCollection(title: "Dormant", kind: .list)
        var missed = KanbanCard(id: 5, word: "Church", listTitle: "Dormant")
        missed.dueDate = overdue.dueDate
        missed.setMissedNote("Home chores")
        dormant.lists[0].cards = [inactive, missed]
        let access = PlanningCalendarAccess(document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: [library, queue, dormant, finished], saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { _ in false })
        let plan = DailyPlan(date: date)
        let normal = TodayReviewSelection.items(plan: plan, date: date, access: access,
            referenceLabelIDs: ["reference"], calendar: calendar)
        XCTAssertEqual(Set(normal.map(\.card.word)), ["Earlier", "Scheduled note"])
        let expanded = TodayReviewSelection.items(plan: plan, date: date, access: access,
            referenceLabelIDs: ["reference"], calendar: calendar, includesQueue: true)
        XCTAssertEqual(Set(expanded.map(\.card.word)), ["Earlier", "Scheduled note", "Optional"])
        XCTAssertEqual(library.lists[0].cards.count, 3, "Candidate selection does not mutate the workspace")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBrewQuietDestinationAndCapture
    /// @brief      Verify brew quiet destination and capture
    /// @details    Checks that `owner.isPrimaryList` is true and `updated.appearsInLibrary` is
    ///             false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testBrewQuietDestinationAndCapture() throws
    {
        let library = BrewSpace.includingDestination(QuickListNavigation.names.map {
            DefaultListTutorial.makeStarter(title: $0)
        })
        let owner = try XCTUnwrap(BrewSpace.available(in: library))
        XCTAssertEqual(BrewSpace.includingDestination(library), library)
        XCTAssertFalse(LibraryBrowseFilter.all.includes(owner))
        XCTAssertFalse(LibraryBrowseFilter.lists.includes(owner))
        XCTAssertTrue(owner.isPrimaryList)
        XCTAssertEqual(owner.icon, .brew)
        XCTAssertTrue(try XCTUnwrap(DefaultListTutorial.guidance(for: owner.title)).isEditingLocked)
        let catalog = LabelLibrary.starter.includingBrew
        XCTAssertEqual(catalog.includingBrew, catalog)
        XCTAssertEqual(Set(LabelLibrary.brewLabels.map(\.id)).count, 6)
        for format in [ItemPresentation.card, .note]
        {
            let capture = QuickCaptureSubmission(listID: owner.lists[0].id, title: "Someday",
                body: "Interior", subtitle: "A possibility", presentation: format,
                actions: [], attachments: [], schedule: nil)
            var updated = try SchedulingCaptureDestination.add(capture, to: owner.id,
                library: library, calendar: .current)
            XCTAssertTrue(LibraryBrowseFilter.all.includes(updated))
            XCTAssertTrue(LibraryBrowseFilter.lists.includes(updated))
            XCTAssertEqual(updated.lists[0].cards.first?.presentation, format)
            let data = try JSONEncoder().encode(updated)
            XCTAssertEqual(try JSONDecoder().decode(PersonalCollection.self, from: data), updated)
            updated.lists[0].cards.removeAll()
            XCTAssertFalse(updated.appearsInLibrary)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testBrewMovePreservesScheduleAndRediscoveryIsOptional
    /// @brief      Verify brew move preserves schedule and rediscovery is optional
    /// @details    Checks `lists`, `library` and `moved.planReminder` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testBrewMovePreservesScheduleAndRediscoveryIsOptional() throws
    {
        let date = Date()
        let week = DatedPlanningWeek.make(for: date, calendar: .current)
        var card = KanbanCard(id: 11, word: "Visit family", listTitle: "Monday")
        card.startDate = date
        card.dueDate = date.addingTimeInterval(3600)
        card.planReminder = PlanItemReminder()
        var lists = [KanbanList(id: 1, title: "Monday", cards: [card])]
        var saved: Set<Int> = [11]
        var library = BrewSpace.includingDestination([])
        let owner = library[0]
        let moved = try CrossBoardCardMovement.move(lists[0].cards[0], from: nil,
            to: CardMoveDestination(collectionID: owner.id, listID: owner.lists[0].id,
                title: owner.title, group: "Plans"), week: &lists, collections: &library, saved: &saved)
        XCTAssertTrue(lists[0].cards.isEmpty)
        XCTAssertTrue(library[0].savedCardIDs.contains(moved.id))
        XCTAssertEqual(moved.planReminder, card.planReminder)
        XCTAssertEqual(moved.startDate, card.startDate)
        XCTAssertTrue(PlanReminderPlanner.items(document: nil, library: library).isEmpty)
        XCTAssertTrue(LibraryPlateSelection.items(in: library, important: [], now: date).isEmpty)
        let access = PlanningCalendarAccess(document: PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week]),
            library: library, saveWeek: { _ in false }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { _ in false })
        XCTAssertTrue(TodayReviewSelection.items(plan: DailyPlan(date: date), date: date, access: access,
            referenceLabelIDs: [], calendar: .current, includesQueue: true).isEmpty)
        var review = WeeklyReviewRecord(date: date, calendar: .current)
        let idea = try XCTUnwrap(WeeklyReviewView.brewSuggestion(for: review, access: access))
        let priority = DailyPlanPriority(idea)
        review.decisions.append(DailyReviewDecision(source: priority, result: priority, action: .keep))
        XCTAssertNil(WeeklyReviewView.brewSuggestion(for: review, access: access))
        let encoded = try JSONEncoder().encode(DailyReviewAction.brew)
        XCTAssertEqual(try JSONDecoder().decode(DailyReviewAction.self, from: encoded), .brew)
        let restored = try CrossBoardCardMovement.move(moved, from: owner.id,
            to: CardMoveDestination(collectionID: nil, listID: 1, title: "Monday", group: "Week"),
            week: &lists, collections: &library, saved: &saved)
        XCTAssertEqual(restored.planReminder, card.planReminder)
        XCTAssertFalse(library[0].appearsInLibrary)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNextRecommendationsUseDatesAndOwnerQualifiedMoveHistory
    /// @brief      Verify next recommendations use dates and owner qualified move history
    /// @details    Checks `NextStepRecommendation.message` and `NextStepRecommendation.carryCount`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testNextRecommendationsUseDatesAndOwnerQualifiedMoveHistory()
    {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let calendar = Calendar(identifier: .gregorian)
        var card = KanbanCard(id: 1, word: "Synthetic", listTitle: "Ideas")
        card.dueDate = calendar.date(byAdding: .day, value: -1, to: date)
        XCTAssertTrue(NextStepRecommendation.message(for: card, on: date, calendar: calendar).contains("date has passed"))
        card.dueDateKind = .time
        XCTAssertFalse(NextStepRecommendation.message(for: card, on: date, calendar: calendar).contains("date has passed"))
        let item = PlanningSearchResult(weekKey: nil, collectionID: UUID(), collectionTitle: "Ideas", listID: 1, listTitle: "Ideas", card: card)
        let priority = DailyPlanPriority(item)
        let moves = (0..<3).map { _ in DailyReviewDecision(source: priority, result: priority, action: .tomorrow) }
        XCTAssertEqual(NextStepRecommendation.carryCount(for: item, decisions: moves), 3)
        let other = PlanningSearchResult(weekKey: nil, collectionID: UUID(), collectionTitle: "Other", listID: 1, listTitle: "Ideas", card: card)
        XCTAssertEqual(NextStepRecommendation.carryCount(for: other, decisions: moves), 0)
        let transferred = DailyReviewDecision(source: priority, result: DailyPlanPriority(other), action: .tomorrow)
        XCTAssertEqual(NextStepRecommendation.carryCount(for: other, decisions: moves + [transferred]), 4,
            "Carry-forward history follows recorded moves across owners")
        XCTAssertTrue(NextStepRecommendation.message(for: card, on: date, calendar: calendar, carryCount: 3).contains("smaller next step"))
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testLargeNextReviewCoversAllEightyItemsAndExportsIsolatedScenario
    /// @brief      Verify large next review covers all eighty items and exports isolated scenario
    /// @details    Checks `candidates.count`, `candidates.filter` and `batch.count` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testLargeNextReviewCoversAllEightyItemsAndExportsIsolatedScenario() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        let date = Date()
        var week = DatedPlanningWeek.make(for: date, calendar: calendar)
        let key = PlanningDate.key(date, calendar: calendar)
        let listID = try XCTUnwrap(week.dayListIDs[key])
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == listID })
        let names = ["Plan a weekend walk", "Call someone I miss", "Make time for reading", "Prepare a good meal", "Organize my desk"]
        week.collection.lists[index].cards = (1...30).map
        { number in
            var card = KanbanCard(id: 1000 + number, word: "Day \(number) · \(names[(number - 1) % names.count])", listTitle: week.collection.lists[index].title, createdAt: date)
            if number <= 10
            {
                card.startDate = calendar.date(bySettingHour: 8 + number, minute: 0, second: 0, of: date)
                card.startDateKind = .dateAndTime
                card.dueDate = card.startDate?.addingTimeInterval(1800)
                card.dueDateKind = .dateAndTime
            }
            return card
        }
        var table = PersonalCollection(title: "On the Table", kind: .list)
        table.lists[0].cards = (1...50).map
        { KanbanCard(id: $0, word: "Table \($0) · \(names[($0 - 1) % names.count])", listTitle: table.title, createdAt: date) }
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        let access = PlanningCalendarAccess(document: document, library: [table], saveWeek: { _ in false },
            openCurrentWeek: {}, openToday: {}, openLibraryCard: { _ in }, saveLibrary: { _ in false })
        let plan = DailyPlan(date: date)
        let candidates = TodayReviewSelection.pending(TodayReviewSelection.items(plan: plan, date: date,
            access: access, referenceLabelIDs: [], calendar: calendar), review: nil)
        XCTAssertEqual(candidates.count, 80)
        XCTAssertEqual(candidates.filter { $0.card.startDate != nil }.count, 10)
        XCTAssertEqual(candidates.filter { $0.collectionID == week.id && $0.card.startDate == nil }.count, 20)
        var seen = Set<String>()
        var batches = 0
        while true
        {
            let batch = NextReviewBatch.identities(candidates, excluding: seen)
            if batch.isEmpty { break }
            XCTAssertEqual(batch.count, 5)
            XCTAssertTrue(seen.isDisjoint(with: batch))
            seen.formUnion(batch)
            batches += 1
        }
        XCTAssertEqual(batches, 16)
        XCTAssertEqual(seen, Set(candidates.map(\.id)), "Every eligible item is reachable exactly once")
        XCTAssertEqual(NextReviewBatch.identities(candidates + candidates, excluding: []).count, 5)
        XCTAssertEqual(candidates.count, 80, "Session navigation never removes content")

        // Export an explicit synthetic QA workspace without touching the user's standard defaults.
        let suite = "PlenactTests.LargeNext." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try PlanningCalendarStore.save(document, to: defaults)
        try PersonalCollectionStore.saveChecked([table], to: defaults)
        _ = try DailyPlanStore.save(plan, replacing: nil, to: defaults)
        try FirstRunSetup.skip(FirstRunSetup.Progress(freshWorkspace: true), in: defaults)
        let values = try XCTUnwrap(defaults.persistentDomain(forName: suite))
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
        let destination = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LargeReviewScenario.plist")
        try data.write(to: destination, options: .atomic)
        print("Large review QA scenario: \(destination.path)")
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testVisionReturnAdvancesThenDismissesWithoutSaving
    /// @brief      Verify vision return advances then dismisses without saving
    /// @details    Checks that `view.isFirstResponder` is true and `view.isFirstResponder` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testVisionReturnAdvancesThenDismissesWithoutSaving() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var plan = DailyPlan(date: .now)
        plan.visionStep = 2
        var saves = 0
        let binding = Binding(get: { plan }, set: { plan = $0 })
        let host = UIHostingController(rootView: TodayVisionView(plan: binding, date: .now,
            onSave: { saves += 1; return true }))
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(500))

        ///
        /// @fcn        PlenactBoardDocumentTests.testVisionReturnAdvancesThenDismissesWithoutSaving.descendants(_:)
        /// @brief      Resolve descendants
        /// @details    Returns `[view] + view.subviews.flatMap(descendants)`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     ([UIView]) descendants
        ///
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }


        ///
        /// @fcn        PlenactBoardDocumentTests.testVisionReturnAdvancesThenDismissesWithoutSaving.field(_:)
        /// @brief      Resolve field
        /// @details    Uses `descendants`
        ///
        /// @param[in]  name  Name to use
        ///
        /// @return     (UITextView) field
        ///
        /// @throws     Propagates errors from the throwing calls in field
        ///
        func field(_ name: String) throws -> UITextView
        {
            try XCTUnwrap(descendants(host.view).compactMap { $0 as? UITextView }
                .first { $0.accessibilityIdentifier == "vision." + name })
        }


        let first = try field("intention")
        XCTAssertTrue(first.becomeFirstResponder())
        try await Task.sleep(for: .milliseconds(400))
        first.insertText("Walk\nRead")
        for name in ["intention", "constraints", "concerns"]
        {
            let view = try field(name)
            XCTAssertTrue(view.isFirstResponder, name)
            XCTAssertEqual(view.returnKeyType, name == "concerns" ? .done : .next)
            view.insertText("\n")
            try await Task.sleep(for: .milliseconds(400))
            XCTAssertFalse(view.isFirstResponder, name)
        }
        XCTAssertEqual(plan.intention, "Walk\nRead")
        XCTAssertEqual(plan.constraints, "")
        XCTAssertEqual(plan.concerns, "")
        XCTAssertEqual(saves, 0)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testPriorityPickerGroupsRoutineByLiveDayAndPreservesSelections
    /// @brief      Verify priority picker groups routine by live day and preserves selections
    /// @details    Checks `result.routines.count`, `result.other` and `wake.primary.source` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testPriorityPickerGroupsRoutineByLiveDayAndPreservesSelections() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let date = try XCTUnwrap(PlanningDate.date("2026-12-14", calendar: calendar))
        let week = DatedPlanningWeek.make(for: date, calendar: calendar)
        let template = UUID()

        ///
        /// @fcn        PlenactBoardDocumentTests.testPriorityPickerGroupsRoutineByLiveDayAndPreservesSelections.item(_:_:routine:title:completed:inactive:)
        /// @brief      Resolve item
        /// @details    Sets `card` and `card.routineOrigin` before returning
        ///
        /// @param[in]  id         Identifier of the target
        /// @param[in]  day        Planning day to use
        /// @param[in]  routine    Routine (UUID?)
        /// @param[in]  title      Text to display as the title
        /// @param[in]  completed  Completed (Bool)
        /// @param[in]  inactive   Inactive (Bool)
        ///
        /// @return     (PlanningSearchResult) item
        ///
        /// @throws     Propagates errors from the throwing calls in item
        ///
        func item(_ id: Int, _ day: String, routine: UUID?, title: String = "Wake",
                  completed: Bool = false, inactive: Bool = false) throws -> PlanningSearchResult
        {
            var card = KanbanCard(id: id, word: title, listTitle: day, isTitleChecked: completed, isInactive: inactive)
            if let routine
            {
                card.routineOrigin = RoutineOrigin(templateID: routine, activityID: id, revisionID: nil,
                    routineName: "Morning", activityName: "Wake", day: "2026-12-14",
                    start: card.startSchedule, finish: card.finishSchedule)
            }
            return PlanningSearchResult(weekKey: week.startKey, collectionID: week.id,
                collectionTitle: week.rangeTitle, listID: try XCTUnwrap(week.dayListIDs[day]), listTitle: day, card: card)
        }


        let monday = try item(1, "2026-12-14", routine: template)
        let tuesday = try item(2, "2026-12-15", routine: template)
        let friday = try item(3, "2026-12-18", routine: template)
        let independent = try item(4, "2026-12-15", routine: nil)
        let second = try item(5, "2026-12-15", routine: UUID())
        let renamed = try item(6, "2026-12-15", routine: template, title: "Wake early")
        let done = try item(7, "2026-12-16", routine: template, completed: true)
        let inactive = try item(8, "2026-12-17", routine: template, inactive: true)
        let sources = [monday, friday, independent, second, renamed, done, inactive, tuesday]
        let day = PriorityChoices.Target.day("2026-12-15")

        ///
        /// @fcn        PlenactBoardDocumentTests.testPriorityPickerGroupsRoutineByLiveDayAndPreservesSelections.choices(_:selected:query:)
        /// @brief      Resolve choices
        /// @details    Uses `PriorityChoices`
        ///
        /// @param[in]  target    Target (PriorityChoices.Target)
        /// @param[in]  selected  Selected ([DailyPlanPriority])
        /// @param[in]  query     Search text to match
        ///
        /// @return     (PriorityChoices) choices
        ///
        func choices(_ target: PriorityChoices.Target, selected: [DailyPlanPriority] = [], query: String = "") -> PriorityChoices
        {
            PriorityChoices(sources: sources, weeks: [week], target: target, priorities: selected, query: query)
        }


        let result = choices(day)
        XCTAssertEqual(result.routines.count, 3)
        XCTAssertEqual(result.other, [independent])
        let wake = try XCTUnwrap(result.routines.first)
        XCTAssertEqual(wake.primary.source, tuesday)
        XCTAssertEqual(Set(wake.others.map(\.id)), Set([monday.id, friday.id, done.id, inactive.id]))
        XCTAssertEqual(choices(.after("2026-12-15")).routines.first?.primary.source, friday)
        XCTAssertEqual(choices(day, query: "2026-12-14").routines.first?.primary.source, monday)
        let open = PriorityChoices(sources: sources, weeks: [week], target: day,
            priorities: [DailyPlanPriority(friday)], query: "", expanded: [wake.id: tuesday.id])
        XCTAssertEqual(open.routines.first?.primary.source, tuesday)
        XCTAssertEqual(open.routines.first?.others.map(\.id), wake.others.map(\.id))
        let saved = choices(day, selected: [DailyPlanPriority(friday), DailyPlanPriority(monday)])
        XCTAssertEqual(saved.routines.first?.primary.source, friday)
        XCTAssertEqual(saved.routines.first?.selectedCount, 2)
        XCTAssertEqual(choices(day, query: "unrelated").routines.count, 0)
    }
}
