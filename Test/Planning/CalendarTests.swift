// -------------------------------------------------------------------------------------------------
// @file       CalendarTests.swift
// @brief      Calendar regression tests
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
/// Calendar regression coverage for the shared workspace test suite
///
/// @section    Purpose
///     Verify related model and presentation contracts with isolated synthetic fixtures
///
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSwitchedCalendarDayTargetsItsOwnWeekAndCurrentListMapping
    /// @brief      Verify switched calendar day targets its own week and current list mapping
    /// @details    A date switched inside Day View targets the active List in that date's current
    ///             Week snapshot A date switched inside Day View targets the active List in that
    ///             date's current Week snapshot
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testSwitchedCalendarDayTargetsItsOwnWeekAndCurrentListMapping() throws
    {
        var calendar = Calendar.current         /* Same local date context used by the document */

        calendar.firstWeekday = 2

        let originalDate = try XCTUnwrap(PlanningDate.date("2026-10-29", calendar: calendar))
        let switchedDate = try XCTUnwrap(PlanningDate.date("2026-11-05", calendar: calendar))
        let original = DatedPlanningWeek.make(for: originalDate, calendar: calendar)
        var switched = DatedPlanningWeek.make(for: switchedDate, calendar: calendar)
        let document = PlanningCalendarDocument(currentWeekKey: original.startKey,
            firstWeekday: calendar.firstWeekday, weeks: [original, switched])
        let selected = try XCTUnwrap(PlanningDaySelection.resolve(switchedDate, document: document))
        let index    = try XCTUnwrap(switched.collection.lists.firstIndex { $0.id == selected.listID })
        let list     = switched.collection.lists[index]         /* List from the switched date */

        switched.collection.lists[index] = KanbanList(id: 90, title: list.title, cards: list.cards)
        switched.dayListIDs[PlanningDate.key(switchedDate, calendar: calendar)] = 90

        let target = try XCTUnwrap(PlanningDaySelection.resolve(selected.date, in: switched, calendar: calendar))

        XCTAssertEqual(target.week.id, switched.id)
        XCTAssertEqual(target.date, calendar.startOfDay(for: switchedDate))
        XCTAssertEqual(target.listID, 90)
        XCTAssertNil(PlanningDaySelection.resolve(selected.date, in: original, calendar: calendar))
        switched.collection.lists[index].isArchived = true
        XCTAssertNil(PlanningDaySelection.resolve(selected.date, in: switched, calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusChronologyHonorsTimeOnlyDateOnlyAndDueFallback
    /// @brief      Verify focus chronology honors time only date only and due fallback
    /// @details    Exercises `(1...5).map`, `preferences.todayFocusEntries`, `entries.map`. Checks
    ///             `XCTAssertEqual(entries.map(\.id), [3, 2, 4, 1, 5])`;
    ///             `XCTAssertEqual(entries[1].scheduleDate(on: day, calendar: calendar), time(9,
    ///             day: 19))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusChronologyHonorsTimeOnlyDateOnlyAndDueFallback() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        let day =                                                                               /* Day under consideration */
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 19)))


        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusChronologyHonorsTimeOnlyDateOnlyAndDueFallback.time(_:day:)
        /// @brief      Prepare time for the enclosing regression test
        /// @details    Supplies the local fixture for focus Chronology Honors Time Only Date Only
        ///             And Due Fallback. Uses `calendar.date`
        ///
        /// @param[in]  hour  Hour-of-day component used by the fixture
        /// @param[in]  date  Represented date for the operation
        ///
        /// @return     (Date) result described by this operation's contract
        ///
        func time(_ hour: Int, day date: Int) -> Date
        {
            calendar.date(from: DateComponents(year: 2026, month: 10, day: date, hour: hour))!
        }


        var cards = (1 ... 5).map       /* Card records under consideration */
        {
            KanbanCard(id: $0, word: "Item \($0)", listTitle: "Monday", checklists: [])
        }

        cards[0].startDate = time(17, day: 1);
        cards[0].startDateKind = .time
        cards[1].dueDate = time(9, day: 25);
        cards[1].dueDateKind = .time
        cards[2].startDate = time(22, day: 19);
        cards[2].startDateKind = .date
        cards[3].startDate = time(12, day: 19);
        cards[3].startDateKind = .dateAndTime

        let preferences =                                                                       /* Planning and display choices */
            LocalProfilePreferences(todayFocusItemCount: 0, todayFocusOrder: .chronological, keepsDayListsInTimeOrder: false)
        let entries     =                                                                       /* Entries being processed      */
            preferences.todayFocusEntries(in: cards, on: day, calendar: calendar)

        XCTAssertEqual(entries.map(\.id), [3, 2, 4, 1, 5])
        XCTAssertEqual(entries[1].scheduleDate(on: day, calendar: calendar), time(9, day: 19))
        XCTAssertTrue(try XCTUnwrap(entries[1].scheduleLabel).hasPrefix("Due · "))
        XCTAssertNil(entries.last?.scheduleLabel)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningWeekReplacementPreservesUndatedAndArchivedContent
    /// @brief      Verify planning week replacement preserves undated and archived content
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `week.collection.lists.firstIndex`. Checks
    ///             `XCTAssertEqual(applied.collection.lists.first { $0.id == 50 }, undated)`;
    ///             `XCTAssertEqual(applied.collection.lists[monday].archivedCards,
    ///             week.collection.lists[monday].archivedCards)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningWeekReplacementPreservesUndatedAndArchivedContent() throws
    {
        let calendar = routineCalendar()                                        /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-11-02", calendar: calendar))
        var week     =                                                          /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let monday   =                                                          /* Monday comparison fixture   */
            try XCTUnwrap(week.collection.lists.firstIndex
            {
                $0.id == week.dayListIDs["2026-11-02"]
            })

        week.collection.lists[monday].cards = [
            KanbanCard(id: 100, word: "Replace this", listTitle: "Monday", checklists: [])
        ]
        week.collection.lists[monday].archivedCards = [
            KanbanCard(id: 101, word: "Retain archive", listTitle: "Monday", checklists: [])
        ]

        let undated = KanbanList(               /* Undated Card example */
            id: 50, title: "Other plans",
            cards: [KanbanCard(id: 102, word: "Keep undated", listTitle: "Other plans", checklists: [])])

        week.collection.lists.append(undated)

        let applied = try PlanningTemplateApplication.apply(    /* Result after applying changes */
            PlanningRoutineLibrary.seeded.templates[0], to: week, date: date, calendar: calendar, mode: .replace)

        XCTAssertEqual(applied.collection.lists.first
            {
                $0.id == 50
            }, undated)
        XCTAssertEqual(applied.collection.lists[monday].archivedCards, week.collection.lists[monday].archivedCards)
        XCTAssertFalse(applied.collection.lists.flatMap(\.cards).contains
            {
                $0.word == "Replace this"
            })
        XCTAssertEqual(applied.collection.lists.flatMap(\.cards).filter
            {
                !$0.isSectionDivider
            } .count, 43)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testDailyPlanPreservesUnreadableAndUnsupportedStoredData
    /// @brief      Verify daily plan preserves unreadable and unsupported stored data
    /// @details    Exercises `DailyPlanStore.load`, `DailyPlanStore.save`. Checks
    ///             `XCTAssertThrowsError(try DailyPlanStore.load(from: defaults))`;
    ///             `XCTAssertThrowsError(try DailyPlanStore.save(DailyPlan(date: .now), replacing:
    ///             nil, to: defaults))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testDailyPlanPreservesUnreadableAndUnsupportedStoredData() throws
    {
        let name     = "PlenactTests.DailyPlan." + UUID().uuidString    /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                   /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name)
        }

        for bytes in [Data("broken".utf8), Data(#"{"version":99,"plans":{}}"#.utf8)]
        {
            defaults.set(bytes, forKey: DailyPlanStore.key)
            XCTAssertThrowsError(try DailyPlanStore.load(from: defaults))
            XCTAssertThrowsError(try DailyPlanStore.save(DailyPlan(date: .now), replacing: nil, to: defaults))
            XCTAssertEqual(defaults.data(forKey: DailyPlanStore.key), bytes)
        }

        defaults.set("unexpected preference type", forKey: DailyPlanStore.key)
        XCTAssertThrowsError(try DailyPlanStore.load(from: defaults))
        XCTAssertEqual(defaults.string(forKey: DailyPlanStore.key), "unexpected preference type")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFullMonthBackupRestoresAllPreferencesAndLocalFilesAndKeepsOriginal
    /// @brief      Verify full month backup restores all preferences and local files and keeps
    ///             original
    /// @details    Exercises `folder.appendingPathComponent`,
    ///             `store.documents.appendingPathComponent`,
    ///             `store.support.appendingPathComponent`. Checks
    ///             `XCTAssertTrue(store.hasUserData)`; `XCTAssertNotNil(try
    ///             PlanningCalendarStore.load(from: defaults))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFullMonthBackupRestoresAllPreferencesAndLocalFilesAndKeepsOriginal() throws
    {
        let folder   =                                                                          /* Working folder location     */
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name     = "PlenactTests.Month." + UUID().uuidString                                /* Display or lookup name      */
        let defaults = UserDefaults(suiteName: name)!                                           /* Preference store under test */

        defer
        {
            defaults.removePersistentDomain(forName: name);
            try? FileManager.default.removeItem(at: folder)
        }

        let store = FullMonthExampleStore(      /* Persistence boundary */
            root: folder.appendingPathComponent("Backup"), documents: folder.appendingPathComponent(
                "Documents"
            ),
            support: folder.appendingPathComponent("Support"), domainName: name)

        try FileManager.default.createDirectory(at: store.documents, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: store.support, withIntermediateDirectories: true)

        let attachment =                                                /* Owned attachment content       */
            store.documents.appendingPathComponent("photo.bin")
        let background =                                                /* Resolved background appearance */
            store.support.appendingPathComponent("background.bin")

        try Data([1, 2, 3]).write(to: attachment)
        try Data([4, 5, 6]).write(to: background)

        let original: [String: Any] = [         /* Baseline before changes */
                        "Plenact.PersonalCollections.v1": Data([9]), "Plenact.CustomSetting":
                            "original",
                        "AnUnknownFutureKey": ["one", "two"]
        ]

        defaults.setPersistentDomain(original, forName: name)

        let example = FullMonthExample.make()           /* Seeded example content */

        try store.loadExample(example)
        XCTAssertTrue(store.hasUserData)
        XCTAssertNotNil(try PlanningCalendarStore.load(from: defaults))
        defaults.set("example edit", forKey: "Plenact.CustomSetting")
        try FileManager.default.removeItem(at: attachment)
        try Data([7]).write(to: background)
        try store.loadExample(example)
        try store.restoreUserData()
        XCTAssertFalse(store.hasUserData)
        XCTAssertTrue(NSDictionary(dictionary: defaults.persistentDomain(forName: name) ?? [:]).isEqual(to: original))
        XCTAssertEqual(try Data(contentsOf: attachment), Data([1, 2, 3]))
        XCTAssertEqual(try Data(contentsOf: background), Data([4, 5, 6]))
        // A later session creates a new backup of the newly current user workspace
        defaults.set("new user edit", forKey: "Plenact.CustomSetting")
        try store.loadExample(example)
        try store.restoreUserData()
        XCTAssertEqual(defaults.string(forKey: "Plenact.CustomSetting"), "new user edit")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCollectionBackgroundsPersistAndExcludeDatedViews
    /// @brief      Verify collection backgrounds persist and exclude dated views
    /// @details    Exercises `CollectionBackground.isAllowed`. Checks
    ///             `XCTAssertTrue(CollectionBackground.isAllowed(collectionID: personalID,
    ///             datedWeekIDs: [weekID], isDatedView: false))`;
    ///             `XCTAssertFalse(CollectionBackground.isAllowed(collectionID: nil, datedWeekIDs:
    ///             [weekID], isDatedView: false))`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCollectionBackgroundsPersistAndExcludeDatedViews() throws
    {
        let personalID = UUID(), weekID = UUID()        /* Distinct collection and Week IDS */

        XCTAssertTrue(
            CollectionBackground.isAllowed(collectionID: personalID, datedWeekIDs: [weekID], isDatedView: false))
        XCTAssertFalse(CollectionBackground.isAllowed(collectionID: nil, datedWeekIDs: [weekID], isDatedView: false))
        XCTAssertFalse(CollectionBackground.isAllowed(collectionID: weekID, datedWeekIDs: [weekID], isDatedView: false))
        XCTAssertFalse(CollectionBackground.isAllowed(collectionID: personalID, datedWeekIDs: [], isDatedView: true))

        let legacy =                                                                    /* Earlier-format input */
            try JSONDecoder().decode(BoardAppearance.self, from: Data("{}".utf8))

        XCTAssertNil(legacy.collectionBackground)
        for preset in CollectionBackgroundPreset.allCases
        {
            var collection =                                                    /* Synthetic collection fixture */
                PersonalCollection(title: "Personal space", kind: .board)

            collection.boardAppearance = BoardAppearance()
            collection.boardAppearance?.collectionBackground = CollectionBackground(
                preset: preset,
                photoFileName: preset == .photo ? "example.jpg" : nil)

            let originalLists = collection.lists        /* Original lists      */
            let decoded       =                         /* Decoded input value */
                try JSONDecoder().decode(PersonalCollection.self, from: JSONEncoder().encode(collection))

            XCTAssertEqual(decoded, collection)
            XCTAssertEqual(decoded.lists, originalLists)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFreshInstallationSeedsTutorialListsAndOrderedShortcutsOnlyOnce
    /// @brief      Verify empty starter Lists and ordered shortcuts are seeded only once
    /// @details    Exercises `TodayListPins.loadInitialCollections`, `seeded.map`,
    ///             `seeded.allSatisfy`. Checks `XCTAssertEqual(seeded.map(\.title), ["On the
    ///             Table", "In the Queue", "Scheduled"])`; `XCTAssertTrue(seeded.allSatisfy {
    ///             $0.kind == .list && $0.lists.count == 1 && $0.lists[0].allCards.isEmpty })`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFreshInstallationSeedsTutorialListsAndOrderedShortcutsOnlyOnce() throws
    {
        let suite    =                                          /* Isolated preference domain  */
            "Plenact.FreshInstallTests." + UUID().uuidString
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let seeded =                                                    /* Built-in initial content */
            TodayListPins.loadInitialCollections(from: defaults)

        XCTAssertEqual(seeded.map(\.title), ["On the Table", "In the Queue", "Scheduled"])
        XCTAssertTrue(seeded.allSatisfy
            {
                $0.kind == .list && $0.lists.count == 1 && $0.lists[0].allCards.isEmpty
            })

        let pins =                                                                              /* Ordered pinned shortcuts */
            TodayListPins.decode(try XCTUnwrap(defaults.data(forKey: TodayListPins.key)))

        XCTAssertEqual(pins, seeded.map
            {
                WorkspaceListReference(ownerID: $0.id, listID: $0.lists[0].id)
            })
        XCTAssertEqual(TodayListPins.loadInitialCollections(from: defaults), seeded)

        var cleared = seeded    /* Value after clearing choices */

        // Starter Lists are intentionally empty; exercise retained edits with explicit user content
        cleared[1].lists[0].cards = [
            cleared[1].lists[0].makeItem(id: 0, title: "My first plan")
        ]
        cleared[1].lists[0].cards[0].isTitleChecked = true

        try PersonalCollectionStore.saveChecked(cleared, to: defaults)
        XCTAssertEqual(TodayListPins.loadInitialCollections(from: defaults), cleared)

        try PersonalCollectionStore.saveChecked([], to: defaults)
        defaults.set(TodayListPins.encode([]), forKey: TodayListPins.key)
        XCTAssertTrue(TodayListPins.loadInitialCollections(from: defaults).isEmpty)
        XCTAssertTrue(TodayListPins.decode(try XCTUnwrap(defaults.data(forKey: TodayListPins.key))).isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSameDayDateOnlySchedulesDoNotRepeatTheListDate
    /// @brief      Verify same day date only schedules do not repeat the list date
    /// @details    Exercises `card.scheduleBadges`. Checks `XCTAssertTrue(card.scheduleBadges(on:
    ///             day, calendar: calendar).isEmpty)`; `XCTAssertEqual(card, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testSameDayDateOnlySchedulesDoNotRepeatTheListDate() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))

        let day      =                                                                          /* Day under consideration */
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 15)))
        let tomorrow =                                                                          /* Following local day     */
            try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))
        var card     = KanbanCard(                                                              /* Synthetic card fixture  */
            id: 77, word: "Same-day task", listTitle: "My renamed day", startDate: day, dueDate: day,
            showsDueDateInList: true, startDateKind: .date, dueDateKind: .date)
        let original = card                                                                     /* Baseline before changes */

        XCTAssertTrue(card.scheduleBadges(on: day, calendar: calendar).isEmpty)
        XCTAssertEqual(card, original, "Preview formatting must retain the editable dates")
        XCTAssertEqual(card.scheduleBadges(on: tomorrow, calendar: calendar).count, 2)
        XCTAssertFalse(
            card.scheduleBadges(on: nil, calendar: calendar).isEmpty,
                "Undated Lists still need date context"
            )

        card.dueDate = nil

        XCTAssertTrue(card.scheduleBadges(on: day, calendar: calendar).isEmpty)

        card.startDate = nil;
        card.dueDate = day

        XCTAssertTrue(card.scheduleBadges(on: day, calendar: calendar).isEmpty)

        card.startDate = day;
        card.dueDate = tomorrow

        XCTAssertEqual(card.scheduleBadges(on: day, calendar: calendar).count, 2,
            "Cross-day ranges retain their dates"
        )
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekCalendarGridAlignsRowsAcrossMonthsAndWeekStarts
    /// @brief      Verify week calendar grid aligns rows across months and week starts
    /// @details    Exercises `PlanningDate.date`, `PlanningWeekSelector.monthDays`, `days[(row *
    ///             7)..<(row * 7 + 7)].map`. Checks `XCTAssertEqual(days.count, 42)`;
    ///             `XCTAssertEqual(calendar.component(.weekday, from: days[0]), firstWeekday)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testWeekCalendarGridAlignsRowsAcrossMonthsAndWeekStarts() throws
    {
        for firstWeekday in [1, 2]
        {
            var calendar = Calendar(identifier: .gregorian)     /* Date calculation calendar */

            calendar.firstWeekday = firstWeekday

            for key in ["2026-10-14", "2026-12-31", "2027-01-01", "2028-02-29"]
            {
                let date =                                                      /* Date used by this operation */
                    try XCTUnwrap(PlanningDate.date(key, calendar: calendar))
                let days =                                                      /* Dates in the selected range */
                    PlanningWeekSelector.monthDays(date, calendar: calendar)

                XCTAssertEqual(days.count, 42)
                XCTAssertEqual(calendar.component(.weekday, from: days[0]), firstWeekday)
                for row in 0 ..< 6
                {
                    let keys =                                          /* Keys used by this operation */
                        Set(days[(row * 7) ..< (row * 7 + 7)].map
                        {
                            PlanningDate.weekKey($0, calendar: calendar)
                        })

                    XCTAssertEqual(keys.count, 1)
                }

                let month =                                                                     /* Calendar month component */
                    try XCTUnwrap(calendar.dateInterval(of: .month, for: date))
                let count =                                                                     /* Number of entries        */
                    try XCTUnwrap(calendar.range(of: .day, in: .month, for: date)).count

                XCTAssertEqual(days.filter
                    {
                        month.contains($0) && $0 < month.end
                    } .count, count)
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCalendarContentMatchesPlannedAndScheduledItemsAcrossWeekBoundaries
    /// @brief      Verify calendar content matches planned and scheduled items across week
    ///             boundaries
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `week.list`. Checks
    ///             `XCTAssertEqual(Set(today.map { $0.card.word }), ["Planned and scheduled",
    ///             "Starts today"])`; `XCTAssertEqual(today.count, 2)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCalendarContentMatchesPlannedAndScheduledItemsAcrossWeekBoundaries() throws
    {
        for firstWeekday in [1, 2]
        {
            var calendar = Calendar.current;    /* Date calculation calendar */

            calendar.firstWeekday = firstWeekday

            let date     =                                                              /* Date used by this operation */
                try XCTUnwrap(PlanningDate.date("2026-10-17", calendar: calendar))
            let nextDate =                                                              /* Next date                   */
                try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: date))
            var week     =                                                              /* Synthetic week fixture      */
                DatedPlanningWeek.make(for: date, calendar: calendar)
            let listID   = try XCTUnwrap(week.list(on: date)?.id)                       /* Owner-local List identifier */
            let index    = try XCTUnwrap(week.collection.lists.firstIndex               /* Element position            */
                {
                    $0.id == listID
                })

            week.collection.lists[index].cards = [
                KanbanCard(
                    id: 1, word: "Planned and scheduled", listTitle: "Saturday", startDate: date, dueDate: date,
                    checklists: [], startDateKind: .date, dueDateKind: .date)
            ]

            var library =                                               /* Retained library contents */
                PersonalCollection(title: "Scheduled", kind: .list)

            library.lists[0].cards = [
                KanbanCard(
                    id: 1, word: "Note due tomorrow", listTitle: "Scheduled", dueDate: nextDate, checklists: [],
                    presentation: .note, dueDateKind: .date),
                KanbanCard(
                    id: 2, word: "Time only", listTitle: "Scheduled", startDate: date, dueDate: nextDate,
                    checklists: [], startDateKind: .time, dueDateKind: .time),
                KanbanCard(
                    id: 3, word: "Starts today", listTitle: "Scheduled", startDate: date, checklists: [],
                    startDateKind: .dateAndTime)
            ]
            library.lists[0].archivedCards = [
                KanbanCard(
                    id: 4, word: "Archived", listTitle: "Scheduled", dueDate: date, checklists: [], dueDateKind: .date)
            ]

            let document = PlanningCalendarDocument(                                            /* Working calendar document   */
                currentWeekKey: week.startKey, firstWeekday: firstWeekday, weeks: [week])
            let access = PlanningCalendarAccess(                                                /* Scoped workspace operations */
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
            let sources = access.searchableItems                                                /* Source records or files     */
            let today   =                                                                       /* Current local day           */
                PlanningCalendarContent.items(on: date, document: document, sources: sources)

            XCTAssertEqual(Set(today.map
                    {
                        $0.card.word
                    }), ["Planned and scheduled", "Starts today"])
            XCTAssertEqual(today.count, 2)                              // A Card with both dates and day membership still counts once
            XCTAssertEqual(
                PlanningCalendarContent.items(on: nextDate, document: document, sources: sources).map
                {
                    $0.card.word
                },
                ["Note due tomorrow"])

            let empty =                                                                 /* Empty comparison fixture */
                try XCTUnwrap(calendar.date(byAdding: .month, value: 1, to: date))

            XCTAssertTrue(PlanningCalendarContent.items(on: empty, document: document, sources: sources).isEmpty)
            XCTAssertEqual(access.document, document)
            XCTAssertEqual(access.library, [library])
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testWeekCalendarPickerRendersSelectedWeekAndDay
    /// @brief      Verify week calendar picker renders selected week and day
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `week.collection.lists.firstIndex`. Uses the fixture and assertions below to
    ///             verify week Calendar Picker Renders Selected Week And Day
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testWeekCalendarPickerRendersSelectedWeekAndDay() async throws
    {
        let date     =                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-10-14"))
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar   */

        calendar.firstWeekday = 1

        var week  =                                                     /* Synthetic week fixture */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let index = try XCTUnwrap(week.collection.lists.firstIndex      /* Element position       */
            {
                $0.id == week.list(on: date)?.id
            })

        week.collection.lists[index].cards = [
            KanbanCard(id: 1, word: "Planned work", listTitle: "Wednesday", checklists: [])
        ]

        let tomorrow  =                                                         /* Following local day */
            try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: date))
        let nextIndex = try XCTUnwrap(week.collection.lists.firstIndex          /* Next index          */
            {
                $0.id == week.list(on: tomorrow)?.id
            })

        week.collection.lists[nextIndex].cards = [
            KanbanCard(id: 2, word: "Tomorrow's work", listTitle: "Thursday", checklists: [])
        ]

        let document =                                                                                  /* Working calendar document   */
            PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 1, weeks: [week])
        let access   = PlanningCalendarAccess(                                                          /* Scoped workspace operations */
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
        let scene =                                                                                     /* Owning window scene         */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap
            {
                $0 as? UIWindowScene
            } .first)
        let previous = scene.windows.first(where: \.isKeyWindow)                                        /* Prior key window            */
        let window   = UIWindow(windowScene: scene)                                                     /* Synthetic scene window      */
        let host     = UIHostingController(                                                             /* Synthetic SwiftUI host      */
            rootView: PlanningWeekSelector(
                initialDate: date, document: document, selectedWeekKey: week.startKey, sources: access.searchableItems
            )
            {
                _, _ in
            })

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

        let path =      /* Filesystem or navigation path */
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "plenact-week-calendar-preview.png"
            )

        try XCTUnwrap(image.pngData()).write(to: path)
        print("Week calendar preview: " + path.path)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLaunchProgressRevealsOnlyStartedStagesAndKeepsCompletedStagesSteady
    /// @brief      Verify launch progress reveals only started stages and keeps completed stages
    ///             steady
    /// @details    Exercises `progress.status`, `PlenactLaunchStage.allCases.allSatisfy`,
    ///             `finished.status`. Checks `XCTAssertEqual(progress.status(for: step),
    ///             step.rawValue < stage.rawValue ? .complete : (step == stage ? .running :
    ///             .waiting))`; `XCTAssertTrue(PlenactLaunchStage.allCases.allSatisfy {
    ///             finished.status(for: $0) == .complete })`
    ///
    /// @return     (Void) no return value
    ///
    func testLaunchProgressRevealsOnlyStartedStagesAndKeepsCompletedStagesSteady()
    {
        for stage in PlenactLaunchStage.allCases
        {
            let progress = PlenactLaunchProgress(stage: stage)          /* Operation progress state */

            for step in PlenactLaunchStage.allCases
            {
                XCTAssertEqual(
                    progress.status(for: step),
                    step.rawValue < stage.rawValue ? .complete : (step == stage ? .running : .waiting))
            }
        }

        let finished =                                                  /* Operation completion state */
            PlenactLaunchProgress(stage: .welcome, finished: true)

        XCTAssertTrue(PlenactLaunchStage.allCases.allSatisfy
            {
                finished.status(for: $0) == .complete
            })
        XCTAssertEqual(
            PlenactLaunchStage.allCases.map(\.symbol), ["folder", "calendar", "slider.horizontal.3",
                "sun.max"])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLibraryPlateRanksUrgencyAndExcludesCompletedArchivedAndUndatedItems
    /// @brief      Verify library plate ranks urgency and excludes completed archived and undated
    ///             items
    /// @details    Exercises `PlanningDate.date`, `LibraryPlateSelection.items`, `selected.map`.
    ///             Checks Verifies today's items exclude future dates and suppress undated
    ///             Important fallback
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testLibraryPlateRanksUrgencyAndExcludesCompletedArchivedAndUndatedItems() throws
    {
        let calendar = Calendar.current                         /* Date calculation calendar */
        let now      =                                          /* Current reference instant */
            try XCTUnwrap(PlanningDate.date("2026-10-11"))


        ///
        /// @fcn        PlenactBoardDocumentTests.testLibraryPlateRanksUrgencyAndExcludesCompletedArchivedAndUndatedItems.due(_:)
        /// @brief      Prepare due for the enclosing regression test
        /// @details    Supplies the local fixture for library Plate Ranks Urgency And Excludes
        ///             Completed Archived And Undated Items. Uses `calendar.date`
        ///
        /// @param[in]  days  Calendar-day offset used by the regression fixture
        ///
        /// @return     (Date) result described by this operation's contract
        ///
        func due(_ days: Int) -> Date
        {
            calendar.date(byAdding: .day, value: days, to: now)!
        }


        var collection =                                                /* Synthetic collection fixture */
            PersonalCollection(title: "Projects", kind: .list)
        var important  =                                                /* Importance selection state   */
            KanbanCard(id: 1, word: "Important", listTitle: "Projects")

        important.isTitleChecked = false


        ///
        /// @fcn        PlenactBoardDocumentTests.testLibraryPlateRanksUrgencyAndExcludesCompletedArchivedAndUndatedItems.task(_:_:)
        /// @brief      Prepare task for the enclosing regression test
        /// @details    Supplies the local fixture for library Plate Ranks Urgency And Excludes
        ///             Completed Archived And Undated Items
        ///
        /// @param[in]  id    Starting numeric card ID or owner-local content identity
        /// @param[in]  days  Calendar-day offset used by the regression fixture
        ///
        /// @return     (KanbanCard) result described by this operation's contract
        ///
        func task(_ id: Int, _ days: Int) -> KanbanCard
        {
            var card =                                                                                  /* Synthetic card fixture */
                KanbanCard(id: id, word: "Task \(id)", listTitle: "Projects", dueDate: due(days))

            card.isTitleChecked = false

            return card
        }


        var completed = task(5, -4);    /* Completion state */

        completed.isTitleChecked = true

        var timeOnly = task(6, -5);     /* Time only */

        timeOnly.dueDateKind = .time

        let normal =                                                            /* Normal Card example */
            KanbanCard(id: 7, word: "No deadline", listTitle: "Projects")

        collection.lists[0].cards = [
            important, task(2, 2), task(3, 0), task(4, -1), completed, timeOnly, normal, task(8, 30)
        ]

        let marked   =                                                                  /* Owner-qualified importance state */
            [LibraryRecentItem(collectionID: collection.id, cardID: 1)]
        let selected =                                                                  /* Current selection                */
            LibraryPlateSelection.items(in: [collection], important: marked, now: now)

        XCTAssertEqual(selected.map(\.card.id), [3])
        XCTAssertEqual(selected.map(\.rank), [1])
        collection.lists[0].cards.append(task(9, -2))
        XCTAssertEqual(
            LibraryPlateSelection.items(in: [collection], important: marked, now: now).map(\.card.id), [3])

        collection.lists[0].isArchived = true

        XCTAssertTrue(LibraryPlateSelection.items(in: [collection], important: marked, now: now).isEmpty)

        collection.lists[0].isArchived = false
        collection.isArchived = true

        XCTAssertTrue(LibraryPlateSelection.items(in: [collection], important: marked, now: now).isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testListCreationDraftSurvivesRecreationAndStaysInItsCollection
    /// @brief      Verify list creation draft survives recreation and stays in its collection
    /// @details    Exercises `ListCreationDraft.key`, `draft.save`, `ListCreationDraft.load`.
    ///             Checks `XCTAssertEqual(ListCreationDraft.load(key: key, defaults: defaults),
    ///             draft)`; `XCTAssertEqual(ListCreationDraft.load(key: other, defaults: defaults),
    ///             ListCreationDraft())`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testListCreationDraftSurvivesRecreationAndStaysInItsCollection() throws
    {
        let suite    = "ListDraftTests.\(UUID().uuidString)"    /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        let key   =                                                                     /* Lookup or persistence key    */
            ListCreationDraft.key(collectionID: UUID(), listID: 1)
        let other =                                                                     /* Independent comparison value */
            ListCreationDraft.key(collectionID: UUID(), listID: 1)
        let draft =                                                                     /* Local editing draft          */
            ListCreationDraft(title: "A\nB", subtitle: "Subtitle", description: "Body")

        draft.save(key: key, defaults: defaults)
        XCTAssertEqual(ListCreationDraft.load(key: key, defaults: defaults), draft)
        XCTAssertEqual(ListCreationDraft.load(key: other, defaults: defaults), ListCreationDraft())
        ListCreationDraft.clear(key: key, defaults: defaults)
        XCTAssertEqual(ListCreationDraft.load(key: key, defaults: defaults), ListCreationDraft())
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCardDateKindsPersistAndCopyWithoutInventingDates
    /// @brief      Verify card date kinds persist and copy without inventing dates
    /// @details    Exercises `decoded.startDateLabel.contains`,
    ///             `decoded.listDueDateLabel?.contains`, `decoded.dueDateLabel.contains`. Checks
    ///             `XCTAssertEqual(decoded.startDateKind, kind)`;
    ///             `XCTAssertEqual(decoded.dueDateKind, kind)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCardDateKindsPersistAndCopyWithoutInventingDates() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone.current

        let date = try XCTUnwrap(       /* Date used by this operation */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 13, hour: 20, minute: 45)))

        for kind in CardDateKind.allCases
        {
            var card = KanbanCard(                                                              /* Synthetic card fixture */
                id: 1, word: "Scheduled", listTitle: "Monday", startDate: date, dueDate: date,
                showsDueDateInList: true, startDateKind: kind, dueDateKind: kind)
            let decoded =                                                                       /* Decoded input value    */
                try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

            XCTAssertEqual(decoded.startDateKind, kind)
            XCTAssertEqual(decoded.dueDateKind, kind)
            XCTAssertEqual(decoded.startDate, date)
            XCTAssertEqual(decoded.dueDate, date)
            if kind.includesTime
            {
                XCTAssertTrue(decoded.startDateLabel.contains("8:45 PM"))
                XCTAssertTrue(decoded.listDueDateLabel?.contains("8:45 PM") ?? false)
            }
            else
            {
                XCTAssertFalse(decoded.dueDateLabel.contains("PM"))
            }

            let relocated =                                                     /* Content after changing owner */
                decoded.replacingLocation(id: 20, listTitle: "Thursday")

            XCTAssertEqual(relocated.startDateKind, kind)
            XCTAssertEqual(relocated.dueDateKind, kind)

            let list   =                                                        /* Synthetic list fixture    */
                KanbanList(id: 0, title: "Monday", cards: [decoded])
            let copied =                                                        /* Copied comparison fixture */
                ListCopying.copy(list, into: [list], crossBoard: true).cards[0]

            XCTAssertEqual(copied.startDateKind, kind)
            XCTAssertEqual(copied.dueDateKind, kind)

            card.dueDate = nil

            XCTAssertNil(card.listDueDateLabel)

            card.startDate = nil

            XCTAssertEqual(card.startDateLabel, "")
        }

        XCTAssertEqual(calendar.component(.hour, from: CardDateKind.date.normalized(date, calendar: calendar)), 0)
        XCTAssertEqual(calendar.component(.minute, from: CardDateKind.date.normalized(date, calendar: calendar)), 0)
        XCTAssertEqual(CardDateKind.dateAndTime.normalized(date, calendar: calendar), date)

        var legacy = try XCTUnwrap(             /* Earlier-format input */
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(KanbanCard(id: 0, word: "Legacy", listTitle: "Monday", dueDate: date)))
            as? [String: Any])

        legacy.removeValue(forKey: "startDateKind");
        legacy.removeValue(forKey: "dueDateKind")

        let decoded =           /* Decoded input value */
            try JSONDecoder().decode(KanbanCard.self, from: JSONSerialization.data(withJSONObject: legacy))

        XCTAssertEqual(decoded.startDateKind, .date)
        XCTAssertEqual(decoded.dueDateKind, .date)
        XCTAssertFalse(decoded.dueDateLabel.contains("PM"))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNewCardDueDateDefaultPreferencesPersistAndLegacyDefaultsToTrue
    /// @brief      Verify new card due date default preferences persist and legacy defaults to true
    /// @details    Exercises `KanbanCard.defaultDueDateVisibility`, `LocalProfileStore.save`,
    ///             `LocalProfileStore.load`. Checks
    ///             `XCTAssertTrue(KanbanCard.defaultDueDateVisibility(from: defaults))`;
    ///             `XCTAssertTrue(profile.preferences.showsDueDatesOnNewCards)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testNewCardDueDateDefaultPreferencesPersistAndLegacyDefaultsToTrue() throws
    {
        let suite    = UUID().uuidString                        /* Isolated preference domain  */
        let defaults =                                          /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }

        XCTAssertTrue(KanbanCard.defaultDueDateVisibility(from: defaults))

        var profile = LocalProfile(displayName: "Synthetic")    /* Synthetic profile fixture */

        XCTAssertTrue(profile.preferences.showsDueDatesOnNewCards)

        profile.preferences.showsDueDatesOnNewCards = false

        LocalProfileStore.save(profile, to: defaults)
        XCTAssertFalse(KanbanCard.defaultDueDateVisibility(from: defaults))
        XCTAssertFalse(try XCTUnwrap(LocalProfileStore.load(from: defaults)).preferences.showsDueDatesOnNewCards)

        let explicit =                                                                          /* Explicit Card example */
            KanbanCard(id: 1, word: "Override", listTitle: "Monday", showsDueDateInList: true)

        XCTAssertTrue(explicit.showsDueDateInList)

        profile.preferences.showsDueDatesOnNewCards = true

        LocalProfileStore.save(profile, to: defaults)
        XCTAssertTrue(KanbanCard.defaultDueDateVisibility(from: defaults))

        var legacy = try XCTUnwrap(     /* Earlier-format input */
            JSONSerialization.jsonObject(with: JSONEncoder().encode(profile.preferences)) as? [String: Any])

        legacy.removeValue(forKey: "showsDueDatesOnNewCards")

        let decoded = try JSONDecoder().decode(                                                 /* Decoded input value */
            LocalProfilePreferences.self, from: JSONSerialization.data(withJSONObject: legacy))

        XCTAssertTrue(decoded.showsDueDatesOnNewCards)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMondayWeekStartAcrossYearBoundaryAndStoredReload
    /// @brief      Verify monday week start across year boundary and stored reload
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`,
    ///             `document.changeFirstWeekday`. Checks `XCTAssertEqual(document.currentWeekKey,
    ///             "2026-12-28")`; `XCTAssertEqual(document.week(for:
    ///             date)?.collection.lists.first?.title, "Monday")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testMondayWeekStartAcrossYearBoundaryAndStoredReload() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 1

        let date     =                                                                                  /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2027-01-03", calendar: calendar))
        let week     =                                                                                  /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        var document =                                                                                  /* Working calendar document   */
            PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 1, weeks: [week])

        try document.changeFirstWeekday(to: 2, now: date)
        XCTAssertEqual(document.currentWeekKey, "2026-12-28")
        XCTAssertEqual(document.week(for: date)?.collection.lists.first?.title, "Monday")

        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))

        defer
        {
            defaults.removeObject(forKey: PlanningCalendarStore.key)
        }

        try PlanningCalendarStore.save(document, to: defaults)
        XCTAssertEqual(try PlanningCalendarStore.load(from: defaults), document)

        let next = document.rollForward(                                                /* Candidate next state */
            to: try XCTUnwrap(PlanningDate.date("2027-01-04", calendar: calendar)),
            currentLists: document.week(for: date)!.collection.lists, saved: [])

        XCTAssertEqual(next.startKey, "2027-01-04")
        XCTAssertEqual(next.collection.lists.first?.title, "Monday")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningHostedCalendarLayoutDoesNotPersistBrowsing
    /// @brief      Verify planning hosted calendar layout does not persist browsing
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertEqual(saveCount,
    ///             0)`; `XCTAssertEqual(access.document, original)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testPlanningHostedCalendarLayoutDoesNotPersistBrowsing() async throws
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

        let week      =                                                                 /* Synthetic week fixture      */
            DatedPlanningWeek.make(for: .now, lists: SampleData.lists)
        let original  =                                                                 /* Baseline before changes     */
            PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        var saveCount = 0                                                               /* Save count                  */
        let access    = PlanningCalendarAccess(                                         /* Scoped workspace operations */
            document: original, library: [],
            saveWeek:
            {
                _ in

                saveCount += 1;

                return true
            },
            openCurrentWeek:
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

                saveCount += 1;

                return true
            })

        for size in [DynamicTypeSize.large, .accessibility3]
        {
            let controller = UIHostingController(                                               /* Native view controller */
                rootView: PlanningCalendarView().environment(\.planningCalendarAccess, access)
                .environment(\.dynamicTypeSize, size))

            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = controller

            window.makeKeyAndVisible()
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(300))

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(size: window.bounds.size).image
            {
                _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }

            let attachment = XCTAttachment(image: image)        /* Synthetic test evidence */

            attachment.name = "Planning-Calendar-\(size)"
            attachment.lifetime = .keepAlways

            add(attachment)
            XCTAssertEqual(saveCount, 0,
                "Opening and laying out the Calendar must never save a week"
            )
            XCTAssertEqual(access.document, original)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningDateKeysAcrossDSTAndYearBoundary
    /// @brief      Verify planning date keys across DST and year boundary
    /// @details    Exercises `PlanningDate.date`, `PlanningDate.days`, `PlanningDate.weekKey`.
    ///             Checks `XCTAssertEqual(PlanningDate.weekKey(yearEnd, calendar: calendar),
    ///             "2026-12-27")`; `XCTAssertEqual(PlanningDate.days(in: "2026-12-27", calendar:
    ///             calendar).last.map { PlanningDate.key($0, calendar: calendar) }, "2027-01-02")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningDateKeysAcrossDSTAndYearBoundary() throws
    {
        let calendar = planningTestCalendar()                                   /* Date calculation calendar   */
        let date     =                                                          /* Date used by this operation */
            try XCTUnwrap(PlanningDate.date("2026-11-01", calendar: calendar))
        let days     =                                                          /* Dates in the selected range */
            PlanningDate.days(in: PlanningDate.weekKey(date, calendar: calendar), calendar: calendar)

        XCTAssertEqual(
            days.map
            {
                PlanningDate.key($0, calendar: calendar)
            },
            ["2026-11-01", "2026-11-02", "2026-11-03", "2026-11-04", "2026-11-05", "2026-11-06",
                "2026-11-07"])

        let yearEnd =                                                           /* Year end */
            try XCTUnwrap(PlanningDate.date("2026-12-31", calendar: calendar))

        XCTAssertEqual(PlanningDate.weekKey(yearEnd, calendar: calendar), "2026-12-27")
        XCTAssertEqual(
            PlanningDate.days(in: "2026-12-27", calendar: calendar).last.map
            {
                PlanningDate.key($0, calendar: calendar)
            }, "2027-01-02")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningCardsMoveBetweenDatedWeekLibraryAndCurrentWeek
    /// @brief      Verify planning cards move between dated week library and current week
    /// @details    Exercises `PlanningDate.date`, `DatedPlanningWeek.make`, `future.list`. Checks
    ///             `XCTAssertEqual(moved, original.replacingLocation(id: original.id, listTitle:
    ///             destination.title))`; `XCTAssertTrue(current[0].cards.isEmpty)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testPlanningCardsMoveBetweenDatedWeekLibraryAndCurrentWeek() throws
    {
        let calendar = planningTestCalendar()                                   /* Date calculation calendar     */
        let date     =                                                          /* Date used by this operation   */
            try XCTUnwrap(PlanningDate.date("2026-12-25", calendar: calendar))
        var future   =                                                          /* Future-dated comparison value */
            DatedPlanningWeek.make(for: date, calendar: calendar)
        let original = SampleData.lists[0].cards[0]                             /* Baseline before changes       */
        var current  =                                                          /* Current operation snapshot    */
            [KanbanList(id: 1, title: "Monday", cards: [original])]
        var library  =                                                          /* Retained library contents     */
            PersonalCollection(title: "Research", kind: .list)

        library.lists[0].cards = []

        var owners          = [future.collection, library]      /* Qualified record owners       */
        var saved: Set<Int> = [original.id]                     /* Saved state under review      */
        let destination     =                                   /* Destination for the operation */
            try XCTUnwrap(future.list(on: date))

        try CrossBoardCardMovement.move(
            original, from: nil,
            to: CardMoveDestination(
                collectionID: future.id, listID: destination.id, title: destination.title, group:
                    "Calendar"
                ),
            week: &current, collections: &owners, saved: &saved)

        future.collection = owners[0]

        let moved = try XCTUnwrap(future.list(on: date)?.cards.first)           /* Item after transfer */

        XCTAssertEqual(moved, original.replacingLocation(id: original.id, listTitle: destination.title))
        XCTAssertTrue(current[0].cards.isEmpty)
        XCTAssertTrue(future.collection.savedCardIDs.contains(moved.id))
        try CrossBoardCardMovement.move(
            moved, from: future.id,
            to: CardMoveDestination(
                collectionID: library.id, listID: library.lists[0].id, title: library.title, group:
                    "Library"
                ),
            week: &current, collections: &owners, saved: &saved)

        let inLibrary = try XCTUnwrap(owners[1].lists[0].cards.first)           /* In library */

        try CrossBoardCardMovement.move(
            inLibrary, from: library.id,
            to: CardMoveDestination(collectionID: nil, listID: 1, title: "Monday", group: "Week"),
            week: &current, collections: &owners, saved: &saved)
        XCTAssertEqual(current[0].cards.first, original.replacingLocation(id: original.id, listTitle:
            "Monday"
        ))
        XCTAssertEqual(saved, [original.id])
        XCTAssertTrue(owners[1].lists[0].cards.isEmpty)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testFocusTrailingTimePrefersTimedStartAndSkipsDateOnlyValues
    /// @brief      Verify focus trailing time prefers timed start and skips date only values
    /// @details    Exercises `start.addingTimeInterval`. Checks
    ///             `XCTAssertNil(entry().previewTime)`; `XCTAssertEqual(entry().previewTime?.date,
    ///             due)`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testFocusTrailingTimePrefersTimedStartAndSkipsDateOnlyValues() throws
    {
        let start = Date(timeIntervalSince1970: 1700000000)                             /* Range start            */
        let due   = start.addingTimeInterval(3600)                                      /* Due date or time       */
        var card  = KanbanCard(                                                         /* Synthetic card fixture */
            id: 1, word: "Work", listTitle: "Today", startDate: start, dueDate: due,
            startDateKind: .date, dueDateKind: .date)


        ///
        /// @fcn        PlenactBoardDocumentTests.testFocusTrailingTimePrefersTimedStartAndSkipsDateOnlyValues.entry
        /// @brief      Prepare entry for the enclosing regression test
        /// @details    Supplies the local fixture for focus Trailing Time Prefers Timed Start And
        ///             Skips Date Only Values
        ///
        /// @return     (TodayFocusEntry) result described by this operation's contract
        ///
        func entry() -> TodayFocusEntry
        {
            TodayFocusEntry(card: card, sectionID: nil, heading: nil)
        }


        XCTAssertNil(entry().previewTime)

        card.dueDateKind = .time

        XCTAssertEqual(entry().previewTime?.date, due)
        XCTAssertEqual(entry().previewTime?.isStart, false)

        card.startDateKind = .dateAndTime

        XCTAssertEqual(entry().previewTime?.date, start)
        XCTAssertEqual(entry().previewTime?.isStart, true)
        XCTAssertFalse(try XCTUnwrap(entry().previewTimeLabel).isEmpty)

        card.startDate = nil

        XCTAssertEqual(entry().previewTime?.date, due)

        card.dueDate = nil

        XCTAssertNil(entry().previewTimeLabel)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCanonicalListEditorSaveRetainsLatestRecordsAndWeekdayRecreation
    /// @brief      Verify canonical list editor save retains latest records and weekday recreation
    /// @details    Exercises `lists[0].makeItem`, `lists[0].cards.append`,
    ///             `TodayListSelection.ensureCurrentDayList`. Checks
    ///             `XCTAssertTrue(editBoardList(4, title: "My plans", subtitle: defaultSubtitle,
    ///             in: &lists))`; `XCTAssertNil(lists[0].subtitleOverride, "Unchanged generated
    ///             text must keep the legacy optional-field shape")`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testCanonicalListEditorSaveRetainsLatestRecordsAndWeekdayRecreation() throws
    {
        var lists           =                                                                   /* Ordered List records */
            [KanbanList(id: 4, title: "Thursday", cards: [])]
        let defaultSubtitle = lists[0].subtitle                                                 /* Default subtitle     */
        let note            =                                                                   /* Note content record  */
            lists[0].makeItem(id: 10, title: "Retain this", presentationOverride: .note)

        lists[0].cards.append(note)
        XCTAssertTrue(editBoardList(4, title: "My plans", subtitle: defaultSubtitle, in: &lists))
        XCTAssertNil(lists[0].subtitleOverride,
            "Unchanged generated text must keep the legacy optional-field shape"
        )
        XCTAssertEqual(lists[0].cards[0].id, note.id)
        XCTAssertEqual(lists[0].cards[0].listTitle, "My plans")

        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        let thursday  =                                                                         /* Thursday comparison fixture  */
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 8)))
        let recreated =                                                                         /* Recreated comparison fixture */
            TodayListSelection.ensureCurrentDayList(lists: lists, date: thursday, calendar: calendar)

        XCTAssertEqual(recreated.lists.first, lists.first)
        XCTAssertEqual(recreated.dayList.title, "Thursday")
        XCTAssertTrue(recreated.dayList.cards.isEmpty)
        XCTAssertNotEqual(recreated.dayList.id, lists[0].id)

        let retained = lists    /* State retained for recovery */

        XCTAssertFalse(editBoardList(999, title: "Missing", subtitle: "", in: &lists))
        XCTAssertFalse(editBoardList(4, title: " \n ", subtitle: "", in: &lists))
        XCTAssertEqual(lists, retained)

        let json =      /* JSON representation */
            try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(lists[0])) as? [String: Any])

        XCTAssertNil(json["subtitleOverride"])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testCaptureStartStopDatesAreOptionalValidatedAndPersistAsCalendarDates
    /// @brief      Verify capture start stop dates are optional validated and persist as calendar
    ///             dates
    /// @details    Exercises `schedule.isValid`, `schedule.apply`, `pair.0.map`. Checks
    ///             `XCTAssertTrue(schedule.isValid(calendar: calendar))`;
    ///             `XCTAssertEqual(saved.startDate, pair.0.map { times ? $0 :
    ///             calendar.startOfDay(for: $0) })`
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    func testCaptureStartStopDatesAreOptionalValidatedAndPersistAsCalendarDates() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Date calculation calendar */

        calendar.timeZone = TimeZone(identifier: "America/Chicago")!

        let start =                                                             /* Range start    */
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 10)))
        let stop  =                                                             /* Range endpoint */
            try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: start))

        for times in [false, true]
        {
            for pair: (Date?, Date?) in [(nil, nil), (start, nil), (nil, stop), (start, stop)]
            {
                let schedule =                                                                  /* Item date and time settings */
                    QuickCaptureSchedule(start: pair.0, stop: pair.1, includesTime: times)

                XCTAssertTrue(schedule.isValid(calendar: calendar))

                var card =                                                              /* Synthetic card fixture */
                    KanbanCard(id: 1, word: "Scheduled capture", listTitle: "Today")

                schedule.apply(to: &card, calendar: calendar)

                let saved =                                                                     /* Saved state under review */
                    try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))

                XCTAssertEqual(saved.startDate, pair.0.map
                    {
                        times ? $0 : calendar.startOfDay(for: $0)
                    })
                XCTAssertEqual(saved.dueDate, pair.1.map
                    {
                        times ? $0 : calendar.startOfDay(for: $0)
                    })
                XCTAssertEqual(saved.startDateKind, times ? .dateAndTime : .date)
                XCTAssertEqual(saved.dueDateKind, times ? .dateAndTime : .date)
            }
        }

        XCTAssertFalse(QuickCaptureSchedule(start: stop, stop: start).isValid(calendar: calendar))

        let earlierToday = start.addingTimeInterval(-60)        /* Earlier today */

        XCTAssertTrue(QuickCaptureSchedule(start: start, stop: earlierToday).isValid(calendar: calendar))
        XCTAssertFalse(
            QuickCaptureSchedule(start: start, stop: earlierToday, includesTime: true).isValid(calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testHostedStandardBoardCentersRequestedListWithEqualNeighborPreviews
    /// @brief      Verify hosted standard board centers requested list with equal neighbor previews
    /// @details    Exercises `UIApplication.shared.connectedScenes.compactMap`,
    ///             `scene.windows.first`, `previous?.makeKey`. Checks `XCTAssertEqual(frames.count,
    ///             3)`; `XCTAssertEqual(center.width, 329)`.
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    @MainActor
    func testHostedStandardBoardCentersRequestedListWithEqualNeighborPreviews() async throws
    {
        let suite    = "Plenact.CenteredBoard.\(UUID().uuidString)"     /* Isolated preference domain  */
        let defaults =                                                  /* Preference store under test */
            try XCTUnwrap(UserDefaults(suiteName: suite))

        defaults.set(BoardPresentation.standard.rawValue, forKey: BoardPresentation.storageKey)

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
            defaults.removePersistentDomain(forName: suite)
        }


        ///
        /// @fcn        PlenactBoardDocumentTests.testHostedStandardBoardCentersRequestedListWithEqualNeighborPreviews.collections(in:)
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
            if let collection = view as? UICollectionView
            {
                return [collection]
            }

            return view.subviews.flatMap
            {
                collections(in: $0)
            }
        }


        let lists = (1 ... 3).map       /* Ordered List records */
        {
            KanbanList(id: $0, title: "Synthetic \($0)", cards: [])
        }

        var targetListID: Int? = 2                              /* Target list ID         */
        let controller         = UIHostingController(           /* Native view controller */
            rootView: ContentView(
                lists: .constant(lists),
                boardTargetListID: Binding(get:
                    {
                        targetListID
                    }, set:
                    {
                        targetListID = $0
                    }),
                onListsChanged:
                {
                    _ in
                    XCTFail("Layout must not change records")
                }
            ).defaultAppStorage(defaults))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = controller

        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))

        // The native card collection is inset four points inside each List panel
        let frames = collections(in: controller.view).map       /* Ordered frames entries */
        {
            $0.convert($0.bounds, to: window).insetBy(dx: -4, dy: 0)
        } .sorted
        {
            $0.minX < $1.minX
        }

        XCTAssertEqual(frames.count, 3)

        let center = try XCTUnwrap(frames.first         /* Layout center point */
            {
                abs($0.midX - 196.5) < 2
            })

        XCTAssertEqual(center.width, 329, accuracy: 1)
        XCTAssertEqual(center.minX, 32, accuracy: 1)
        XCTAssertEqual(393 - center.maxX, 32, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(frames.first).maxX, 15, accuracy: 1)
        XCTAssertEqual(393 - (try XCTUnwrap(frames.last).minX), 15, accuracy: 1)
        XCTAssertEqual(center.minX - (try XCTUnwrap(frames.first).maxX), 17, accuracy: 1)
        XCTAssertEqual((try XCTUnwrap(frames.last).minX) - center.maxX, 17, accuracy: 1)
        XCTAssertNil(targetListID)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPersonalBoardArchiveSavesBeforeReturningUpdatedState
    /// @brief      Confirm successful archive commits return the saved collection state
    /// @details    Keeps the input and unrelated collection unchanged while checking persisted
    ///             output
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Preference-suite unwrap or checked-save failures
    ///
    func testPersonalBoardArchiveSavesBeforeReturningUpdatedState() throws
    {
        let suite    = "Plenact.ArchiveCommitTests.\(UUID().uuidString)"        /* Isolated preferences-suite key */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Isolated test preferences      */

        defer
        {
            defaults.removePersistentDomain(forName: suite)
        }


        let board = PersonalCollection(                                 /* Board state under review                    */
            title: "Project", kind: .board)     /* Board state under verification              */
        let other = PersonalCollection(                                 /* Independent comparison value                */
            title: "Shopping", kind: .list)     /* Unrelated model fixture                     */
        let original = [board, other]                                   /* Pre-operation value for preservation checks */
        let updated  = try PersonalCollectionStore.archiveBoard(        /* Edited value to publish                     */
            id: board.id, in: original, to: defaults)                   /* Updated state after mutation                */

        XCTAssertTrue(original[0].isActive)
        XCTAssertFalse(updated[0].isActive)
        XCTAssertEqual(updated[1], other)
        XCTAssertEqual(PersonalCollectionStore.load(from: defaults), updated)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayFocusFollowsEveryLocalWeekdayWithoutChangingRecords
    /// @brief      Resolve each day's canonical Week list independently of display order
    /// @details    Uses a fixed Gregorian calendar and synthetic dates, including midnight rollover
    ///             and a time-zone change, with unchanged card records
    ///
    /// @return     (Void) records assertion failures for wrong-day selection or mutations
    ///
    /// @throws     Calendar fixture construction failures
    ///
    func testTodayFocusFollowsEveryLocalWeekdayWithoutChangingRecords() throws
    {
        var calendar = Calendar(identifier: .gregorian)         /* Fixed calendar for date assertions */

        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        let lists    = Array(SampleData.lists.reversed())                                               /* Board lists under verification              */
        let original = lists                                                                            /* Pre-operation value for preservation checks */
        let names    = [                                                                                /* Names used by this operation                */
                        "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
        ]                                                                                               /* Expected weekday title sequence             */

        for (offset, name) in names.enumerated()
        {
            let date = try XCTUnwrap(                                                           /* Date used by this operation */
                calendar.date(from: DateComponents(year: 2026, month: 10, day: 5 + offset)))    /* Date value for boundary checks */

            XCTAssertEqual(TodayListSelection.currentDayList(in: lists, date: date, calendar: calendar)?.title, name)
        }


        let midnight = try XCTUnwrap(                                           /* Local calendar-day boundary */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 6)))         /* Calendar-day boundary timestamp */

        XCTAssertEqual(
            TodayListSelection.currentDayList(in: lists, date: midnight.addingTimeInterval(-1), calendar: calendar)?
            .title, "Monday")
        XCTAssertEqual(
            TodayListSelection.currentDayList(in: lists, date: midnight, calendar: calendar)?.title,
                "Tuesday"
            )

        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -3600))

        XCTAssertEqual(
            TodayListSelection.currentDayList(in: lists, date: midnight, calendar: calendar)?.title,
                "Monday"
            )
        XCTAssertEqual(lists, original)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testQuickCaptureCreatesMissingCurrentWeekdayList
    /// @brief      Recreate a missing weekday list without replacing retained Week work
    /// @details    Reserves IDs across active and archived lists and returns an existing
    ///             current-weekday list unchanged when it is already available
    ///
    /// @return     (Void) records assertion failures for the behavior described above
    ///
    /// @throws     Fixture setup, decoding, or checked creation errors propagate to XCTest
    ///
    func testQuickCaptureCreatesMissingCurrentWeekdayList() throws
    {
        let renamed = KanbanList(                       /* Item after renaming */
            id: 7, title: "Renamed Thursday",
            cards: [
                KanbanCard(id: 14, word: "Keep this card", listTitle: "Renamed Thursday", checklists: [])
            ])                                  /* Previously renamed weekday list retained without modification */
        var archivedThursday = KanbanList(              /* Archived thursday   */
            id: 20, title: "Thursday", cards: [])       /* Archived weekday list reserves its old ID                     */

        archivedThursday.isArchived = true

        let lists    = [renamed, archivedThursday]              /* Complete Week fixture                              */
        var calendar = Calendar(identifier: .gregorian)         /* Fixed calendar for deterministic weekday selection */

        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))

        let thursday = try XCTUnwrap(                                           /* Thursday comparison fixture */
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 8)))         /* Thursday selection date              */
        let result = TodayListSelection.ensureCurrentDayList(                   /* Result being assembled      */
            lists: lists, date: thursday, calendar: calendar)           /* Recreated active weekday destination */

        XCTAssertEqual(result.dayList.id, 21)
        XCTAssertEqual(result.dayList.title, "Thursday")
        XCTAssertTrue(result.dayList.cards.isEmpty)
        XCTAssertEqual(result.lists, lists + [result.dayList])
        XCTAssertEqual(result.lists.first(where:
                {
                    $0.id == renamed.id
                })?.cards.first?.word, "Keep this card")

        let existingResult = TodayListSelection.ensureCurrentDayList(           /* Existing result */
            lists: result.lists,
            date: thursday,
            calendar: calendar
        )

        XCTAssertEqual(existingResult.dayList.id, result.dayList.id)
        XCTAssertEqual(existingResult.lists, result.lists)
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonResolvesTimeOnlyOnOwningDay
    /// @brief      Verify coming soon resolves time only on owning day
    /// @details    Checks `shelf` and `tomorrow.map` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testComingSoonResolvesTimeOnlyOnOwningDay() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let day = calendar.startOfDay(for: try XCTUnwrap(PlanningDate.date("2026-12-18", calendar: calendar)))
        let now = day.addingTimeInterval(15 * 3600)
        var week = DatedPlanningWeek.make(for: day, calendar: calendar)
        let id = try XCTUnwrap(week.dayListIDs["2026-12-18"])
        let otherID = try XCTUnwrap(week.dayListIDs["2026-12-19"])
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == id })
        let other = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == otherID })
        var a = KanbanCard(id: 1, word: "A", listTitle: "Friday")
        a.presentation = .note
        a.isTitleChecked = false
        var b = KanbanCard(id: 2, word: "B", listTitle: "Friday",
                           startDate: day.addingTimeInterval(16 * 3600 + 35 * 60), startDateKind: .dateAndTime)
        b.isTitleChecked = false
        week.collection.lists[index].cards = [a, b]
        let snapshot = week.collection

        ///
        /// @fcn        PlenactBoardDocumentTests.testComingSoonResolvesTimeOnlyOnOwningDay.shelf
        /// @brief      Resolve shelf
        /// @details    Uses `LibraryPlateSelection.items`
        ///
        /// @return     ([LibraryPlateItem]) shelf
        ///
        func shelf() -> [LibraryPlateItem]
        {
            LibraryPlateSelection.items(in: [snapshot], weeks: [week], important: [],
                                        now: now, calendar: calendar, limit: nil)
        }


        XCTAssertEqual(shelf().map(\.card.word), ["B"])
        a.presentation = .card
        // A stored clock's placeholder date must never determine eligibility.
        a.startDate = day.addingTimeInterval(-86400 + 18 * 3600 + 35 * 60)
        a.startDateKind = .time
        week.collection.lists[index].cards[0] = a
        XCTAssertEqual(shelf().map(\.card.word), ["B", "A"])
        XCTAssertEqual(shelf().last?.date, day.addingTimeInterval(18 * 3600 + 35 * 60))
        XCTAssertEqual(shelf().last?.card.startDate, a.startDate)
        week.collection.lists[index].cards[0].startDate = now.addingTimeInterval(-600)
        XCTAssertEqual(shelf().first?.scheduleStatus, .started)
        week.collection.lists[index].cards[0].dueDate = now.addingTimeInterval(-60)
        week.collection.lists[index].cards[0].dueDateKind = .time
        XCTAssertEqual(shelf().first?.scheduleStatus, .overdue)
        let moved = week.collection.lists[index].cards.removeFirst()
        week.collection.lists[other].cards = [moved]
        XCTAssertEqual(shelf().map(\.card.word), ["B"])
        let tomorrow = LibraryPlateSelection.items(in: [], weeks: [week], important: [],
            now: day.addingTimeInterval(86400), calendar: calendar)
        XCTAssertEqual(tomorrow.map(\.card.word), ["A"])
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonRanksCardsAndNotesAcrossOwnersWithTenItemLimit
    /// @brief      Verify coming soon ranks cards and notes across owners with ten item limit
    /// @details    Checks `results.count`, `results.contains` and `results.map` against the
    ///             expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testComingSoonRanksCardsAndNotesAcrossOwnersWithTenItemLimit() throws
    {
        let now = try XCTUnwrap(PlanningDate.date("2026-11-29"))
        var week = PersonalCollection(title: "Week", kind: .board)
        var library = PersonalCollection(title: "Personal notes", kind: .list)
        week.lists[0].cards = (0..<7).map
        {
            id in
            var card = KanbanCard(id: id, word: "Week \(id)", listTitle: "Week", dueDate: now)
            card.isTitleChecked = false
            return card
        }
        library.lists[0].cards = (0..<7).map
        {
            id in
            var note = KanbanCard(id: id, word: "Note \(id)", listTitle: "Personal notes",
                                  dueDate: now)
            note.presentation = .note
            note.isTitleChecked = false
            return note
        }
        let important = library.lists[0].cards.map
        {
            LibraryRecentItem(collectionID: library.id, cardID: $0.id)
        }
        let results = LibraryPlateSelection.items(
            in: [week, library], important: important, now: now, limit: 10)
        XCTAssertEqual(results.count, 10)
        XCTAssertTrue(results.contains { $0.card.presentation == .note })
        XCTAssertEqual(Set(results.map(\.id)).count, 10)
        XCTAssertEqual(results.map(\.rank), Array(repeating: 1, count: 10))
        library.isArchived = true
        XCTAssertEqual(LibraryPlateSelection.items(
            in: [week, library], important: important, now: now, limit: 10).count, 7)
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonUsesEarlierStartOrEndAndListsEachItemOnce
    /// @brief      Verify earliest eligible endpoint selection without duplicate Coming Soon items
    /// @details    Checks `items.count`, `item.date` and `XCTUnwrap` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testComingSoonUsesEarlierStartOrEndAndListsEachItemOnce() throws
    {
        let day = try XCTUnwrap(PlanningDate.date("2026-11-29"))
        let now = Calendar.current.startOfDay(for: day).addingTimeInterval(12 * 3600)
        var owner = PersonalCollection(title: "Schedule", kind: .list)
        let dates: [(Double?, Double?)] = [(-3600, 3600), (3600, 7200),
                                          (7200, 3600), (nil, 3600), (3600, nil)]
        owner.lists[0].cards = dates.enumerated().map
        {
            index, dates in
            var card = KanbanCard(id: index, word: "Item \(index)", listTitle: "Schedule")
            card.isTitleChecked = false
            card.startDate = dates.0.map { now.addingTimeInterval($0) }
            card.dueDate = dates.1.map { now.addingTimeInterval($0) }
            card.startDateKind = .dateAndTime
            card.dueDateKind = .dateAndTime
            if index == 4 { card.presentation = .note }
            return card
        }
        let items = LibraryPlateSelection.items(
            in: [owner], important: [], now: now, limit: 10)
        XCTAssertEqual(items.count, 5)
        XCTAssertEqual(Set(items.map(\.id)).count, 5)
        for item in items
        {
            let dates = [item.card.startDate, item.card.dueDate].compactMap { $0 }
            XCTAssertEqual(item.date, dates.min())
        }
        XCTAssertTrue(try XCTUnwrap(items.first { $0.card.id == 0 }).reason.hasPrefix("Started"))
        XCTAssertTrue(try XCTUnwrap(items.first { $0.card.id == 1 }).reason.hasPrefix("Starts"))
        XCTAssertTrue(try XCTUnwrap(items.first { $0.card.id == 2 }).reason.hasPrefix("Due"))
        owner.lists[0].cards[4].startDateKind = .time
        XCTAssertEqual(LibraryPlateSelection.items(
            in: [owner], important: [], now: now, limit: 10).count, 4)
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonFiltersAtLocalMidnightBeforeApplyingLimit
    /// @brief      Verify that local-midnight filtering occurs before the Coming Soon limit is
    ///             applied
    /// @details    Checks `results.allSatisfy` and `XCTUnwrap` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testComingSoonFiltersAtLocalMidnightBeforeApplyingLimit() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let midnight = try XCTUnwrap(calendar.date(
            from: DateComponents(year: 2026, month: 11, day: 29)))
        let now = midnight.addingTimeInterval(12 * 3600)
        var owner = PersonalCollection(title: "Midnight boundary", kind: .list)
        owner.lists[0].cards = (0..<20).map
        {
            id in
            var card = KanbanCard(id: id, word: "Yesterday", listTitle: "List")
            card.isTitleChecked = false
            card.startDateKind = .dateAndTime
            card.startDate = midnight.addingTimeInterval(-1)
            return card
        }
        for (id, offset) in [(20, 0.0), (21, 5 * 3600.0), (22, 13 * 3600.0)]
        {
            var card = KanbanCard(id: id, word: "Today", listTitle: "List")
            card.isTitleChecked = false
            card.startDateKind = .dateAndTime
            card.startDate = midnight.addingTimeInterval(offset)
            owner.lists[0].cards.append(card)
        }
        // A past start must not hide an ongoing item's eligible end date
        owner.lists[0].cards[0].dueDateKind = .dateAndTime
        owner.lists[0].cards[0].dueDate = now.addingTimeInterval(7200)
        let marked = [LibraryRecentItem(collectionID: owner.id, cardID: 1)]
        let results = LibraryPlateSelection.items(
            in: [owner], important: marked, now: now, calendar: calendar, limit: 10)
        XCTAssertEqual(Set(results.map(\.card.id)), Set([0, 20, 21, 22]))
        XCTAssertTrue(results.allSatisfy { $0.date >= midnight })
        XCTAssertEqual(try XCTUnwrap(results.first { $0.card.id == 0 }).date,
                       now.addingTimeInterval(7200))
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testUndatedListScheduleRetainsStartAndFinishWithTheirPrecision
    /// @brief      Verify that personal-List schedules retain both endpoints and their assigned
    ///             precision
    /// @details    Checks `badges.map`, `card` and `card.scheduleBadges` against the expected
    ///             outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testUndatedListScheduleRetainsStartAndFinishWithTheirPrecision() throws
    {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let finish = start.addingTimeInterval(3_600)
        var card = KanbanCard(
            id: 77, word: "Plan", listTitle: "On the Table", startDate: start, dueDate: finish,
            showsDueDateInList: true, startDateKind: .dateAndTime, dueDateKind: .date)
        let original = card
        let badges = card.scheduleBadges(on: nil)
        XCTAssertEqual(badges.map(\.title), ["Start date", "Due date"])
        XCTAssertEqual(badges.map(\.value), [card.startDateLabel, card.dueDateLabel])
        XCTAssertEqual(card, original, "Preview formatting must not modify stored schedules")

        card.dueDate = nil
        XCTAssertEqual(card.scheduleBadges(on: nil).map(\.value), [card.startDateLabel])
        card.startDateKind = .time
        XCTAssertEqual(card.scheduleBadges(on: nil).map(\.value),
                       [CardDateKind.time.label(for: start)])
        card.startDate = nil
        card.dueDate = finish
        XCTAssertEqual(card.scheduleBadges(on: nil).map(\.value), [card.dueDateLabel])
        card.showsDueDateInList = false
        XCTAssertTrue(card.scheduleBadges(on: nil).isEmpty)
        card.dueDate = nil
        card.showsDueDateInList = true
        XCTAssertTrue(card.scheduleBadges(on: nil).isEmpty)
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonUsesUndatedImportantOnlyWhenTodayIsEmpty
    /// @brief      Verify that undated Important items appear only when today's dated candidates
    ///             are exhausted
    /// @details    Checks `selected` against the expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testComingSoonUsesUndatedImportantOnlyWhenTodayIsEmpty() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let today = try XCTUnwrap(calendar.date(from:
            DateComponents(year: 2026, month: 12, day: 2)))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: today))
        var owner = PersonalCollection(title: "Plans", kind: .list)

        ///
        /// @fcn        PlenactBoardDocumentTests.testComingSoonUsesUndatedImportantOnlyWhenTodayIsEmpty.card(_:start:end:)
        /// @brief      Build a synthetic Card with optional dated endpoints for Coming Soon
        ///             selection
        /// @details    Uses `KanbanCard`
        ///
        /// @param[in]  id     Synthetic Card identity
        /// @param[in]  start  Optional Start endpoint
        /// @param[in]  end    Optional Finish endpoint for the synthetic Card
        ///
        /// @return     (KanbanCard) Card carrying the fixture schedule
        ///
        func card(_ id: Int, start: Date? = nil, end: Date? = nil) -> KanbanCard
        {
            KanbanCard(id: id, word: "Item \(id)", listTitle: "Plans",
                       startDate: start, dueDate: end, startDateKind: .dateAndTime,
                       dueDateKind: .dateAndTime)
        }


        owner.lists[0].cards = [card(1, start: today), card(2),
                              card(3, start: tomorrow), card(4, start: tomorrow, end: today),
                              card(5, start: today.addingTimeInterval(-1)), card(6, start: tomorrow)]
        let marked = [2, 3, 5].map { LibraryRecentItem(collectionID: owner.id, cardID: $0) }

        ///
        /// @fcn        PlenactBoardDocumentTests.testComingSoonUsesUndatedImportantOnlyWhenTodayIsEmpty.selected(_:now:)
        /// @brief      Return selected Coming Soon Card IDs for the fixture at the requested clock
        ///             and limit
        /// @details    Uses `LibraryPlateSelection.items` and `today.addingTimeInterval`
        ///
        /// @param[in]  limit  Maximum number of Coming Soon items to return
        /// @param[in]  now    Optional clock override for Coming Soon eligibility
        ///
        /// @return     ([Int]) Selected fixture Card IDs in Coming Soon order
        ///
        func selected(_ limit: Int? = 10, now: Date? = nil) -> [Int]
        {
            LibraryPlateSelection.items(in: [owner], important: marked,
                now: now ?? today.addingTimeInterval(12 * 3600), calendar: calendar, limit: limit)
                .map(\.card.id)
        }


        XCTAssertEqual(Set(selected()), [1, 4])
        XCTAssertEqual(selected(1).count, 1)
        XCTAssertEqual(selected(0), [])
        owner.lists[0].cards[0].isTitleChecked = true
        XCTAssertEqual(selected(), [4], "Undated priorities must not fill spare slots")
        owner.lists[0].cards[3].isTitleChecked = true
        XCTAssertEqual(selected(), [2], "Future and past Important dates stay excluded")
        XCTAssertEqual(Set(selected(now: tomorrow)), [3, 6], "Reevaluate at local midnight")
        owner.lists[0].cards[1].isTitleChecked = true
        XCTAssertTrue(selected().isEmpty)
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testScheduleEditingRejectsEqualAndReversedTimesButAllowsSameDayDates
    /// @brief      Verify strict timed endpoint ordering while allowing equal date-only days
    /// @details    Checks `CardScheduleRules.isValid` and `QuickCaptureSchedule` against the
    ///             expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testScheduleEditingRejectsEqualAndReversedTimesButAllowsSameDayDates() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2)))
        let start = day.addingTimeInterval(9 * 3600)
        let finish = start.addingTimeInterval(90 * 60)
        for kind in [CardDateKind.time, .dateAndTime]
        {
            XCTAssertTrue(CardScheduleRules.isValid(start: start, startKind: kind,
                finish: finish, finishKind: kind, calendar: calendar))
            XCTAssertFalse(CardScheduleRules.isValid(start: start, startKind: kind,
                finish: start, finishKind: kind, calendar: calendar))
            XCTAssertFalse(CardScheduleRules.isValid(start: finish, startKind: kind,
                finish: start, finishKind: kind, calendar: calendar))
        }
        XCTAssertTrue(CardScheduleRules.isValid(start: start, startKind: .date,
            finish: day, finishKind: .date, calendar: calendar))
        XCTAssertTrue(CardScheduleRules.isValid(start: nil, startKind: .dateAndTime,
            finish: finish, finishKind: .dateAndTime, calendar: calendar))
        XCTAssertTrue(CardScheduleRules.isValid(start: start, startKind: .dateAndTime,
            finish: day.addingTimeInterval(25 * 3600), finishKind: .dateAndTime, calendar: calendar))
        XCTAssertFalse(QuickCaptureSchedule(start: start, stop: start, includesTime: true)
            .isValid(calendar: calendar))
        XCTAssertTrue(QuickCaptureSchedule(start: start, stop: start).isValid(calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testExplicitDateShiftPreservesTimedDurationAcrossDaylightSaving
    /// @brief      Verify that an explicit day shift preserves elapsed timed duration across a DST
    ///             change
    /// @details    Checks `XCTUnwrap`, `calendar.component` and `original.dueDate` against the
    ///             expected outcome
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    func testExplicitDateShiftPreservesTimedDurationAcrossDaylightSaving() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let start = try XCTUnwrap(calendar.date(from:
            DateComponents(year: 2026, month: 3, day: 7, hour: 1, minute: 30)))
        let original = KanbanCard(id: 99, word: "Timed Note", listTitle: "Saturday",
            startDate: start, dueDate: start.addingTimeInterval(2 * 3600),
            presentation: .note, startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
        let shifted = CardScheduleRules.shifting(original, byDays: 1, calendar: calendar)
        XCTAssertEqual(try XCTUnwrap(shifted.dueDate).timeIntervalSince(
            try XCTUnwrap(shifted.startDate)), 2 * 3600)
        XCTAssertEqual(calendar.component(.hour, from: try XCTUnwrap(shifted.startDate)), 1)
        XCTAssertEqual(calendar.component(.hour, from: try XCTUnwrap(shifted.dueDate)), 4)
        XCTAssertEqual(original.dueDate, start.addingTimeInterval(2 * 3600))
        XCTAssertEqual(CardScheduleRules.shifting(original, byDays: 0), original)
        var timeOnly = original
        timeOnly.startDateKind = .time
        timeOnly.dueDateKind = .time
        XCTAssertEqual(CardScheduleRules.shifting(timeOnly, byDays: 1, calendar: calendar), timeOnly)
    }
}


/// @section Purpose
///     Cover Coming Soon selection, local-day cutoffs, and schedule precision with synthetic
///     records
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonDeleteRequiresDeliberateUpwardSwipe
    /// @brief      Verify upward intent and travel thresholds independently of horizontal shelf
    ///             browsing
    /// @details    Checks `LibraryPlateSwipe.commits` and `LibraryPlateSwipe.isUpward` against the
    ///             expected outcome
    ///
    /// @return     (Void) No return value
    ///
    func testComingSoonDeleteRequiresDeliberateUpwardSwipe()
    {
        XCTAssertFalse(LibraryPlateSwipe.commits(CGSize(width: -150, height: -20)))
        XCTAssertFalse(LibraryPlateSwipe.commits(CGSize(width: 0, height: -40)))
        XCTAssertFalse(LibraryPlateSwipe.commits(CGSize(width: 0, height: 100)))
        XCTAssertTrue(LibraryPlateSwipe.commits(CGSize(width: 10, height: -80)))
        XCTAssertFalse(LibraryPlateSwipe.isUpward(CGSize(width: 100, height: -25)))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonDeletesOriginalAndUndoRestoresPositionAndBookmark
    /// @brief      Verify source-item deletion and Undo restoration of content, position, and
    ///             bookmark
    /// @details    Checks that `undo.deletions.isEmpty` is true
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Fixture setup, decoding, or checked operations fail
    ///
    @MainActor
    func testComingSoonDeletesOriginalAndUndoRestoresPositionAndBookmark() throws
    {
        var owner = PersonalCollection(title: "Ideas", kind: .list)
        let card = KanbanCard(id: 7, word: "My Note", listTitle: owner.title,
                              presentation: .note, createdAt: Date(timeIntervalSince1970: 100))
        owner.lists[0].cards = [KanbanCard(id: 6, word: "Before", listTitle: owner.title), card,
                               KanbanCard(id: 8, word: "After", listTitle: owner.title)]
        owner.savedCardIDs = [7]
        let original = owner
        let item = LibraryPlateItem(collection: owner, list: owner.lists[0], card: card,
                                    reason: "Today", rank: 1, date: .now)
        var undo = ListSwipeUndo()
        defer { undo.expire() }
        let next = try XCTUnwrap(LibraryPlateLifecycle.deleting(item, from: owner))
        undo.delete(card, from: owner.lists[0], bookmarks: owner.savedCardIDs,
                    reduceMotion: true, cleanMedia: nil, save: { _ in owner = next; return true })
        XCTAssertEqual(owner.lists[0].cards.map(\.id), [6, 8])
        XCTAssertFalse(owner.savedCardIDs.contains(7))
        let deletion = try XCTUnwrap(undo.deletions.last)
        undo.undo(deletion)
        {
            record in
            guard let restored = record.restoring(in: owner.lists, bookmarks: owner.savedCardIDs)
            else { return false }
            owner.lists = restored.0
            owner.savedCardIDs = restored.1
            return true
        }
        XCTAssertEqual(owner, original)
        XCTAssertTrue(undo.deletions.isEmpty)
        undo.delete(card, from: owner.lists[0], bookmarks: owner.savedCardIDs,
                    reduceMotion: true, cleanMedia: nil, save: { _ in false })
        XCTAssertTrue(undo.deletions.isEmpty, "Rejected saves must not offer a successful-delete Undo")
        XCTAssertEqual(owner, original)
        var differentOwner = original
        differentOwner = PersonalCollection(title: "Other", kind: .list)
        differentOwner.lists[0].cards = [card]
        XCTAssertNil(LibraryPlateLifecycle.deleting(item, from: differentOwner))
        var locked = owner
        locked.lists[0].cards[1].isEditingLocked = true
        XCTAssertNil(LibraryPlateLifecycle.deleting(item, from: locked))
        var archived = owner
        archived.lists[0].isArchived = true
        XCTAssertNil(LibraryPlateLifecycle.deleting(item, from: archived))
    }
}


/// @section Purpose
///     Cover uncommitted timed drops, section placement, endpoint validation, and stale edits
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropRescheduleSuggestsGapAndPreservesDurationAndMetadata
    /// @brief      Verify a conflicting drop suggests a gap without changing data until applied
    /// @details    Checks that `updated.revisions.isEmpty` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture dates or expected draft records cannot be constructed
    ///
    func testTimedDropRescheduleSuggestsGapAndPreservesDurationAndMetadata() throws
    {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        let source = (1...5).map { index -> KanbanCard in
            var card = KanbanCard(id: index, word: "Card \(index)", listTitle: "Wednesday",
                                  checklists: [], descriptionOverride: "Keep writing")
            card.startDate = calendar.date(bySettingHour: 12 + index, minute: 0, second: 0, of: day)
            card.startDateKind = .dateAndTime
            card.subtitleOverride = "Keep subtitle"
            return card
        }
        var baseline = source
        baseline[1].dueDate = baseline[1].startDate?.addingTimeInterval(2700)
        baseline[1].dueDateKind = .dateAndTime
        baseline[1].location = "Cafe"
        let proposed = [baseline[0], baseline[2], baseline[3], baseline[1], baseline[4]]
        let request = try XCTUnwrap(DayDropReschedule(source: baseline, proposed: proposed,
            movedCardID: 2, ownerID: UUID(), listID: 9, day: day, calendar: calendar))
        XCTAssertEqual(baseline.map(\.id), [1, 2, 3, 4, 5],
            "Opening or canceling the draft does not move data")
        XCTAssertEqual(calendar.component(.hour, from: request.initialStart), 16)
        XCTAssertEqual(calendar.component(.minute, from: request.initialStart), 5)
        XCTAssertEqual(request.initialFinish.timeIntervalSince(request.initialStart), 2700)
        let applied = try XCTUnwrap(request.applying(to: baseline, start: request.initialStart,
                                                   finish: request.initialFinish))
        XCTAssertEqual(applied.map(\.id), [1, 3, 4, 2, 5])
        let updated = try XCTUnwrap(applied.first { $0.id == 2 })
        XCTAssertEqual(updated.location, "Cafe")
        XCTAssertEqual(updated.subtitleOverride, "Keep subtitle")
        XCTAssertEqual(updated.descriptionOverride, "Keep writing")
        XCTAssertFalse(updated.revisions.isEmpty)
        XCTAssertNil(request.updatedCard(start: request.initialStart, finish: request.initialStart))
        XCTAssertNil(request.updatedCard(start: nil, finish: nil))
        var stale = baseline
        stale[1].startDate = request.initialStart
        XCTAssertNil(request.applying(to: stale,
            start: request.initialStart, finish: request.initialFinish))
        XCTAssertNil(request.applying(to: Array(baseline.dropLast()), start: request.initialStart,
                                     finish: request.initialFinish))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropFitsDurationAndRemovesClocksWithoutLosingPlacement
    /// @brief      Verify timed drop fits duration and removes clocks without losing placement
    /// @details    Checks that `request.suggestedTime` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTimedDropFitsDurationAndRemovesClocksWithoutLosingPlacement() throws
    {
        let calendar = Calendar.current
        let day = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        var week = DatedPlanningWeek.make(for: day, calendar: calendar)
        let target = week.prepareDay(day)
        let origin = week.prepareDay(day.addingTimeInterval(-86400))

        ///
        /// @fcn        PlenactBoardDocumentTests.testTimedDropFitsDurationAndRemovesClocksWithoutLosingPlacement.block(_:_:_:)
        /// @brief      Resolve block
        /// @details    Uses `calendar.date` and `card.startDate?.addingTimeInterval`
        ///
        /// @param[in]  id       Identifier of the target
        /// @param[in]  hour     Hour (Int)
        /// @param[in]  minutes  Minutes (Int)
        ///
        /// @return     (KanbanCard) block
        ///
        func block(_ id: Int, _ hour: Int, _ minutes: Int) -> KanbanCard
        {
            var card = KanbanCard(id: id, word: "Block", listTitle: "Wednesday")
            card.startDate = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)
            card.startDateKind = .dateAndTime
            card.dueDate = card.startDate?.addingTimeInterval(Double(minutes * 60))
            card.dueDateKind = .dateAndTime
            return card
        }


        let lower = block(1, 9, 30), upper = block(2, 10, 30)
        var moving = block(3, 17, 45)
        var reminders = PlanItemReminder()
        reminders.startReminderMinutes = [0, 15]
        moving.planReminder = reminders

        ///
        /// @fcn        PlenactBoardDocumentTests.testTimedDropFitsDurationAndRemovesClocksWithoutLosingPlacement.draft(_:)
        /// @brief      Resolve draft
        /// @details    Uses `DayDropReschedule`
        ///
        /// @param[in]  card  Card to process
        ///
        /// @return     (DayDropReschedule) draft
        ///
        /// @throws     Propagates errors from the throwing calls in draft
        ///
        func draft(_ card: KanbanCard) throws -> DayDropReschedule
        {
            try XCTUnwrap(DayDropReschedule(source: [lower, upper, card], proposed: [lower, card, upper],
                movedCardID: card.id, ownerID: week.id, listID: target, day: day, calendar: calendar))
        }


        var request = try draft(moving)
        XCTAssertNil(request.suggestedTime)
        request.originListID = origin
        request.removingTimes = true
        let from = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == origin })
        let to = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == target })
        week.collection.lists[from].cards = [moving]
        week.collection.lists[to].cards = [lower, upper]
        let beforeDrop = week
        let staged = try XCTUnwrap(request.stagingMove(in: week))
        XCTAssertEqual(week, beforeDrop)
        let saved = try XCTUnwrap(request.saving(in: staged, start: nil, finish: nil) { _ in true })
        XCTAssertTrue(saved.collection.lists[from].cards.isEmpty)
        let result = saved.collection.lists[to].cards
        XCTAssertEqual(result.map(\.id), [1, 3, 2])
        XCTAssertEqual(result[1].startDateKind, .date)
        XCTAssertEqual(result[1].dueDateKind, .date)
        XCTAssertEqual(result[1].startDate, calendar.startOfDay(for: day))
        XCTAssertEqual(result[1].planReminder, reminders)
        moving.dueDate = moving.startDate?.addingTimeInterval(1800)
        let fits = try draft(moving)
        XCTAssertEqual(fits.suggestedTime, lower.dueDate)
        XCTAssertEqual(fits.initialFinish, upper.startDate)
        let first = try XCTUnwrap(DayDropReschedule(source: [lower, moving], proposed: [moving, lower],
            movedCardID: moving.id, ownerID: week.id, listID: target, day: day, calendar: calendar))
        XCTAssertEqual(first.initialFinish, lower.startDate)
        XCTAssertEqual(fits.updatedCard(start: fits.initialStart, finish: fits.initialFinish)?.planReminder, reminders)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropRescheduleHandlesInvertedNeighborsFinishOnlyAndLockedItems
    /// @brief      Verify impossible gaps are explicit and finish-only schedules remain supported
    /// @details    Checks that `request.suggestedTime` is nil and `result.startDate` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture dates or draft records cannot be constructed
    ///
    func testTimedDropRescheduleHandlesInvertedNeighborsFinishOnlyAndLockedItems() throws
    {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        var source = (1...5).map { index -> KanbanCard in
            var card = KanbanCard(id: index, word: "Card \(index)", listTitle: "Wednesday")
            card.dueDate = calendar.date(bySettingHour: index >= 4 ? 13 : 12 + index,
                                        minute: 0, second: 0, of: day)
            card.dueDateKind = .dateAndTime
            return card
        }
        let proposed = [source[0], source[2], source[1], source[3], source[4]]
        let request = try XCTUnwrap(DayDropReschedule(source: source, proposed: proposed,
            movedCardID: 2, ownerID: UUID(), listID: 9, day: day, calendar: calendar))
        XCTAssertNil(request.suggestedTime, "A 3pm to 1pm gap has no chronological suggestion")
        let result = try XCTUnwrap(request.updatedCard(start: nil, finish: request.initialFinish))
        XCTAssertNil(result.startDate)
        XCTAssertNotNil(result.dueDate)
        source[1].dueDate = nil
        XCTAssertNil(DayDropReschedule(source: source, proposed: source, movedCardID: 2,
            ownerID: UUID(), listID: 9, day: day, calendar: calendar))
        source[1] = proposed[2]
        source[1].isEditingLocked = true
        var lockedProposal = proposed
        lockedProposal[2] = source[1]
        XCTAssertNil(DayDropReschedule(source: source, proposed: lockedProposal, movedCardID: 2,
            ownerID: UUID(), listID: 9, day: day, calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropReschedulePreservesTimeOnlyDurationAcrossStoredDates
    /// @brief      Verify time-only storage dates do not accidentally create a multi-day duration
    /// @details    Checks `request.initialFinish.timeIntervalSince` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture dates or the pending rescheduling draft cannot be constructed
    ///
    func testTimedDropReschedulePreservesTimeOnlyDurationAcrossStoredDates() throws
    {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        let otherDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 10, to: day))
        var card = KanbanCard(id: 1, word: "Time only", listTitle: "Wednesday")
        card.startDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
        card.dueDate = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: otherDay)
        card.startDateKind = .time
        card.dueDateKind = .time
        var later = KanbanCard(id: 2, word: "Later", listTitle: "Wednesday")
        later.startDate = calendar.date(bySettingHour: 11, minute: 0, second: 0, of: day)
        later.startDateKind = .dateAndTime
        let request = try XCTUnwrap(DayDropReschedule(
            source: [card, later], proposed: [later, card],
            movedCardID: 1, ownerID: UUID(), listID: 9, day: day, calendar: calendar))
        XCTAssertEqual(request.initialFinish.timeIntervalSince(request.initialStart), 3600)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropRescheduleKeepsSectionsAndRejectsFailedOrWrongOwnerSaves
    /// @brief      Verify section placement is saved atomically and rejects stale or failed owners
    /// @details    Checks that `rejected` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture dates, Week mapping, or rescheduling drafts cannot be constructed
    ///
    func testTimedDropRescheduleKeepsSectionsAndRejectsFailedOrWrongOwnerSaves() throws
    {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        var week = DatedPlanningWeek.make(for: day, calendar: calendar)
        let listID = week.prepareDay(day)
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == listID })
        let first = KanbanCard(id: 1, word: "Morning", listTitle: "Wednesday", isDivider: true)
        let second = KanbanCard(id: 2, word: "Afternoon", listTitle: "Wednesday", isDivider: true)
        var moving = KanbanCard(id: 3, word: "Move", listTitle: "Wednesday")
        moving.startDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
        moving.startDateKind = .dateAndTime
        var lower = KanbanCard(id: 4, word: "Lower", listTitle: "Wednesday")
        lower.startDate = calendar.date(bySettingHour: 13, minute: 0, second: 0, of: day)
        lower.startDateKind = .dateAndTime
        var upper = KanbanCard(id: 5, word: "Upper", listTitle: "Wednesday")
        upper.startDate = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: day)
        upper.startDateKind = .dateAndTime
        week.collection.lists[index].cards = [first, moving, second, lower, upper]
        let baseline = week
        let request = try XCTUnwrap(DayDropReschedule(source: week.collection.lists[index].cards,
            proposed: [first, second, lower, moving, upper], movedCardID: 3,
            ownerID: week.id, listID: listID, day: day, calendar: calendar))
        var calls = 0
        let rejected = request.saving(in: week, start: request.initialStart, finish: nil)
        { candidate in
            calls += 1
            XCTAssertEqual(candidate.collection.lists[index].cards.map(\.id), [1, 2, 4, 3, 5])
            return false
        }
        XCTAssertNil(rejected)
        XCTAssertEqual(week, baseline,
            "Rejected saves and canceled drafts retain the original Week")
        XCTAssertEqual(calls, 1)
        let accepted = try XCTUnwrap(request.saving(in: week, start: request.initialStart,
                                                  finish: nil, save: { _ in true }))
        XCTAssertEqual(accepted.collection.lists[index].cards.map(\.id), [1, 2, 4, 3, 5])
        var wrongOwner = week
        wrongOwner.collection = PersonalCollection(title: "Another Week", kind: .board)
        XCTAssertNil(request.saving(in: wrongOwner, start: request.initialStart, finish: nil)
        { _ in XCTFail("Wrong owner must never reach persistence"); return true })
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropRescheduleUsesLiveOwnerAndPreservesUnrelatedCardEdits
    /// @brief      Reproduce metadata changes after a presentation captured its Week snapshot
    /// @details    Checks `live.collection.lists`, `access.document.weeks` and
    ///             `edited.subtitleOverride` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture dates, live Week resolution, or the saved result cannot be constructed
    ///
    func testTimedDropRescheduleUsesLiveOwnerAndPreservesUnrelatedCardEdits() throws
    {
        let calendar = Calendar(identifier: .gregorian)
        let day = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        var baseline = DatedPlanningWeek.make(for: day, calendar: calendar)
        let listID = baseline.prepareDay(day)
        let index = try XCTUnwrap(baseline.collection.lists.firstIndex { $0.id == listID })
        var early = KanbanCard(id: 1, word: "Earlier", listTitle: "Wednesday")
        early.startDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
        early.startDateKind = .dateAndTime
        var later = KanbanCard(id: 2, word: "Later", listTitle: "Wednesday")
        later.startDate = calendar.date(bySettingHour: 11, minute: 0, second: 0, of: day)
        later.startDateKind = .dateAndTime
        baseline.collection.lists[index].cards = [early, later]
        let request = try XCTUnwrap(DayDropReschedule(
            source: baseline.collection.lists[index].cards,
            proposed: [later, early], movedCardID: 1, ownerID: baseline.id,
            listID: listID, day: day, calendar: calendar))
        var live = baseline
        let frozen = PlanningCalendarDocument(currentWeekKey: baseline.startKey, weeks: [baseline])
        let access = PlanningCalendarAccess(document: frozen, library: [],
            saveWeek: { live = $0; return true }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { _ in false },
            resolveWeek: { id in live.id == id ? live : nil })
        live.collection.lists[index].cards[0].subtitleOverride = "Retain the live subtitle"
        live.collection.lists[index].cards[0].location = "Live location"
        live.collection.lists[index].cards[0].locationOptions = ["Live location", "Alternative"]
        XCTAssertNotEqual(live.collection.lists[index].cards[0], request.original,
            "Unrelated edits and generated history make whole-Card equality too strict")
        XCTAssertEqual(access.document.weeks[0], baseline, "The presentation snapshot is older")
        let resolved = try XCTUnwrap(access.resolveWeek?(request.ownerID))
        let saved = try XCTUnwrap(request.saving(in: resolved, start: request.initialStart,
            finish: nil, save: access.saveWeek))
        let edited = try XCTUnwrap(saved.collection.lists[index].cards.first { $0.id == 1 })
        XCTAssertEqual(edited.subtitleOverride, "Retain the live subtitle")
        XCTAssertEqual(edited.locationOptions, ["Live location", "Alternative"])
        XCTAssertEqual(saved.collection.lists[index].cards.map(\.id), [2, 1])
        XCTAssertEqual(live, saved)
        var conflicting = baseline
        conflicting.collection.lists[index].cards[0].startDate = request.initialStart
        XCTAssertEqual(request.validationFailure(in: conflicting,
            start: request.initialStart, finish: nil), .schedule)
        conflicting = baseline
        conflicting.collection.lists[index].cards[0].isEditingLocked = true
        XCTAssertEqual(request.validationFailure(in: conflicting,
            start: request.initialStart, finish: nil), .schedule)
        XCTAssertNil(access.resolveWeek?(UUID()),
            "A removed owner cannot fall back to the old snapshot")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTimedDropRescheduleAcceptsTodayRedrawTimestampsButRejectsAnotherDay
    /// @brief      Reproduce Today's Date.now entry path across redraws while preserving Day
    ///             isolation
    /// @details    Checks `openedAt`, `request.day` and `request.matches` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture dates or the rescheduling draft cannot be constructed
    ///
    func testTimedDropRescheduleAcceptsTodayRedrawTimestampsButRejectsAnotherDay() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let weekDay = try XCTUnwrap(PlanningDate.date("2026-12-02", calendar: calendar))
        let midnight = calendar.startOfDay(for: weekDay)
        let openedAt = midnight.addingTimeInterval(6 * 3600 + 55 * 60)
        let redrawnAt = openedAt.addingTimeInterval(0.25)
        var week = DatedPlanningWeek.make(for: openedAt, calendar: calendar)
        let listID = week.prepareDay(openedAt)
        let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == listID })
        var sleep = KanbanCard(id: 1, word: "Sleep", listTitle: "Wednesday")
        sleep.startDate = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: openedAt)
        sleep.dueDate = calendar.date(bySettingHour: 21, minute: 30, second: 0, of: openedAt)
        sleep.startDateKind = .dateAndTime
        sleep.dueDateKind = .dateAndTime
        var gym = KanbanCard(id: 2, word: "Gym", listTitle: "Wednesday")
        gym.startDate = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: openedAt)
        gym.startDateKind = .dateAndTime
        week.collection.lists[index].cards = [gym, sleep]
        let request = try XCTUnwrap(DayDropReschedule(
            source: week.collection.lists[index].cards, proposed: [sleep, gym], movedCardID: 1,
            ownerID: week.id, listID: listID, day: openedAt, calendar: calendar))
        XCTAssertNotEqual(openedAt, redrawnAt, "Exact timestamp equality rejects a normal redraw")
        XCTAssertEqual(request.day, midnight, "Requests retain a stable local-day identity")
        XCTAssertTrue(request.matches(representedDay: redrawnAt, listID: listID))
        XCTAssertTrue(request.matches(representedDay: midnight, listID: listID))
        XCTAssertTrue(request.matches(representedDay: weekDay, listID: listID),
            "Week navigation uses a local-noon date for the same Day")
        XCTAssertFalse(request.matches(
            representedDay: midnight.addingTimeInterval(-1), listID: listID))
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: midnight))
        XCTAssertFalse(request.matches(representedDay: tomorrow, listID: listID))
        XCTAssertFalse(request.matches(representedDay: redrawnAt, listID: listID + 1))
        XCTAssertFalse(request.matches(representedDay: nil, listID: listID))
        let start = try XCTUnwrap(calendar.date(
            bySettingHour: 16, minute: 0, second: 0, of: openedAt))
        let finish = start.addingTimeInterval(15 * 60)
        var saved: DatedPlanningWeek?
        if request.matches(representedDay: redrawnAt, listID: listID)
        {
            saved = request.saving(in: week, start: start, finish: finish, save: { _ in true })
        }
        let result = try XCTUnwrap(saved?.collection.lists[index].cards.first { $0.id == sleep.id })
        XCTAssertEqual(result.startDate, start)
        XCTAssertEqual(result.dueDate, finish)
        XCTAssertEqual(saved?.collection.lists[index].cards.map(\.id), [1, 2])
    }

}


/// @section Purpose
///     Keep toolbar creation defaults tied to the current local weekday instead of List order
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testToolbarCreationDefaultsToTodayWeekday
    /// @brief      Resolve Friday in current and other Weeks even when its List has been renamed
    /// @details    Checks `TodayListSelection.toolbarDay` and `week` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixed calendar fixture construction fails
    ///
    func testToolbarCreationDefaultsToTodayWeekday() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let friday = try XCTUnwrap(calendar.date(from:
            DateComponents(year: 2026, month: 12, day: 4, hour: 12)))
        for offset in [0, 7, -7]
        {
            let anchor = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: friday))
            var week = DatedPlanningWeek.make(for: anchor, calendar: calendar)
            let original = try XCTUnwrap(week.list(on: anchor))
            let index = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == original.id })
            try week.collection.lists[index].edit(title: "My Friday", subtitle: nil)
            let before = week
            XCTAssertEqual(TodayListSelection.toolbarDay(
                in: week, on: friday, calendar: calendar)?.id, original.id)
            XCTAssertEqual(week, before)
            week.collection.lists[index].isArchived = true
            XCTAssertNil(TodayListSelection.toolbarDay(in: week, on: friday, calendar: calendar))
        }
    }
}


/// @section Purpose
///     Verify composer presentation freezes a usable destination alongside its visible List choices
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testToolbarComposerRequestRetainsFridaySelection
    /// @brief      Resolve a missing or stale initial selection to Friday and preserve a mapped
    ///             rename
    /// @details    Checks `request.initialListID`, `request.lists.contains` and
    ///             `request.presentation` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixed calendar fixture creation fails
    ///
    func testToolbarComposerRequestRetainsFridaySelection() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let friday = try XCTUnwrap(calendar.date(from:
            DateComponents(year: 2026, month: 12, day: 4, hour: 12)))
        let week = DatedPlanningWeek.make(for: friday, calendar: calendar)
        let target = try XCTUnwrap(TodayListSelection.toolbarDay(
            in: week, on: friday, calendar: calendar))
        for selected in [nil, -999, target.id] as [Int?]
        {
            let request = ToolbarComposerRequest(lists: week.collection.lists,
                selectedListID: selected, presentation: .card, scheduleDate: nil,
                calendar: calendar, now: friday)
            XCTAssertEqual(request.initialListID, target.id)
            XCTAssertTrue(request.lists.contains { $0.id == request.initialListID })
        }
        var renamed = week.collection.lists
        let index = try XCTUnwrap(renamed.firstIndex { $0.id == target.id })
        try renamed[index].edit(title: "Personal Friday", subtitle: nil)
        let request = ToolbarComposerRequest(lists: renamed, selectedListID: target.id,
            presentation: .note, scheduleDate: friday, calendar: calendar, now: friday)
        XCTAssertEqual(request.initialListID, target.id)
        XCTAssertEqual(request.presentation, .note)
        XCTAssertEqual(request.scheduleDate, friday)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSingleSchedulePreviewOmitsContextAndPreservesEndpointIdentity
    /// @brief      Single endpoints show only their value while retaining semantic Start/Finish
    ///             editor context
    /// @details    Checks `start.label`, `start.title.hasPrefix` and `card` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSingleSchedulePreviewOmitsContextAndPreservesEndpointIdentity() throws
    {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        for presentation in [ItemPresentation.card, .note]
        {
            for kind in [CardDateKind.date, .time, .dateAndTime]
            {
                var card = KanbanCard(id: 994, word: "Synthetic", listTitle: "List",
                                      startDate: date, presentation: presentation,
                                      showsDueDateInList: true, startDateKind: kind)
                let original = card
                let start = try XCTUnwrap(card.scheduleBadges(on: nil).first)
                XCTAssertEqual(start.label, kind.label(for: date))
                XCTAssertTrue(start.title.hasPrefix("Start"))
                XCTAssertEqual(card, original)
                card.startDate = nil
                card.dueDate = date
                card.dueDateKind = kind
                let finish = try XCTUnwrap(card.scheduleBadges(on: nil).first)
                XCTAssertEqual(finish.label, kind.label(for: date))
                XCTAssertFalse(finish.title.hasPrefix("Start"))
            }
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testSingleSchedulePreviewKeepsDayRulesAndBothEndpointLabels
    /// @brief      Dated Lists keep same-day suppression and both-endpoint context; formatting
    ///             never edits dates
    /// @details    Checks `startOnly.label`, `startOnly.title.hasPrefix` and `both.count` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSingleSchedulePreviewKeepsDayRulesAndBothEndpointLabels() throws
    {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        var card = KanbanCard(id: 995, word: "Synthetic", listTitle: "Day", startDate: date,
                              showsDueDateInList: true, startDateKind: .dateAndTime)
        let startOnly = try XCTUnwrap(card.scheduleBadges(on: date).first)
        XCTAssertEqual(startOnly.label, CardDateKind.time.label(for: date))
        XCTAssertTrue(startOnly.title.hasPrefix("Start"))
        card.dueDate = date.addingTimeInterval(3_600)
        card.dueDateKind = .dateAndTime
        let original = card
        let both = card.scheduleBadges(on: nil)
        XCTAssertEqual(both.count, 2)
        XCTAssertTrue(both.allSatisfy { $0.label == $0.title + " · " + $0.value })
        XCTAssertEqual(card, original)
        card.dueDate = nil
        card.startDateKind = .date
        XCTAssertTrue(card.scheduleBadges(on: date).isEmpty)
        card.showsDueDateInList = false
        XCTAssertTrue(card.scheduleBadges(on: nil).isEmpty)
    }
}


/// @section Purpose
///     Protect selective recent-deletion recovery from ordering and checked-save regressions
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSelectiveDeletionUndoPreservesOrderAndPendingItems
    /// @brief      Restore C and D individually, preserving other deletions, bookmarks, and later
    ///             edits
    /// @details    Checks that `list.cards.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     A retained deletion or restoration fixture cannot be resolved
    ///
    @MainActor
    func testSelectiveDeletionUndoPreservesOrderAndPendingItems() throws
    {
        for (deletionOrder, order) in [
            ([0, 1, 2, 3, 4], [2, 3]), ([0, 1, 2, 3, 4], [3, 2]),
            ([0, 1, 2, 3, 4], [4, 2, 0, 3, 1]), ([1, 3, 4, 0, 2], [3, 4, 1, 0, 2])
        ]
        {
            var list = KanbanList(id: 7, title: "Today", cards: (0..<5).map {
                KanbanCard(id: $0, word: ["A", "B", "C", "D", "E"][$0], listTitle: "Today",
                    presentation: $0 == 2 ? .note : .card)
            })
            var bookmarks: Set<Int> = [2, 4]
            var history = ListSwipeUndo()
            defer { history.expire() }
            for id in deletionOrder
            {
                let card = try XCTUnwrap(list.cards.first { $0.id == id })
                history.delete(card, from: list, bookmarks: bookmarks, reduceMotion: true,
                    cleanMedia: nil, save: { removed in
                        list.cards.removeAll { $0.id == removed }
                        bookmarks.remove(removed)
                        return true
                    })
            }
            XCTAssertTrue(list.cards.isEmpty)
            let c = try XCTUnwrap(history.deletions.first { $0.card.id == 2 })
            history.undo(c, restore: { _ in false })
            XCTAssertEqual(history.deletions.count, 5, "A rejected restore must remain available")
            var restoredIDs: Set<Int> = []
            for id in order
            {
                let deletion = try XCTUnwrap(history.deletions.first { $0.card.id == id })
                history.undo(deletion)
                {
                    record in
                    guard let restored = record.restoring(in: [list], bookmarks: bookmarks)
                    else { return false }
                    list = restored.0[0]
                    bookmarks = restored.1
                    return true
                }
                restoredIDs.insert(id)
                XCTAssertEqual(list.cards.map(\.id), restoredIDs.sorted())
                XCTAssertEqual(history.deletions.count, 5 - restoredIDs.count)
                XCTAssertEqual(bookmarks, restoredIDs.intersection([2, 4]))
            }
            let count = history.deletions.count
            history.undo(c, restore: { _ in
                XCTFail("Stale selection must not restore twice")
                return true
            })
            XCTAssertEqual(history.deletions.count, count)
            XCTAssertEqual(list.cards.first { $0.id == 2 }?.presentation, .note)
        }
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSelectiveDeletionUndoSeparatesOwnersWithMatchingListIDs
    /// @brief      Neighbor reconstruction must not borrow Cards from another Coming Soon owner
    /// @details    Checks that `deletion.precedingIDs.isEmpty` is true and
    ///             `deletion.followingIDs.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     A retained deletion cannot be found
    ///
    @MainActor
    func testSelectiveDeletionUndoSeparatesOwnersWithMatchingListIDs() throws
    {
        var history = ListSwipeUndo()
        defer { history.expire() }
        let firstOwner = UUID()
        let secondOwner = UUID()
        let first = KanbanList(id: 0, title: "First", cards: [
            KanbanCard(id: 41, word: "Different owner", listTitle: "First")])
        history.delete(first.cards[0], from: first, bookmarks: [], reduceMotion: true,
            cleanMedia: nil, ownerID: firstOwner, save: { _ in true })
        let second = KanbanList(id: 0, title: "Second", cards: [
            KanbanCard(id: 42, word: "Restore here", listTitle: "Second")])
        history.delete(second.cards[0], from: second, bookmarks: [], reduceMotion: true,
            cleanMedia: nil, ownerID: secondOwner, save: { _ in true })
        let deletion = try XCTUnwrap(history.deletions.last)
        XCTAssertEqual(deletion.ownerID, secondOwner)
        XCTAssertTrue(deletion.precedingIDs.isEmpty)
        XCTAssertTrue(deletion.followingIDs.isEmpty)
        XCTAssertEqual(history.deletions.count, 2)
    }
}


/// @section Purpose
///     Preserve exact-day Week routing from Today without changing the live planning date
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayHeaderCalendarRoutesExistingAndUnpreparedWeeksWithoutSaving
    /// @brief      Dispatch the selected day to its exact Week; browsing itself never saves
    /// @details    Checks `access.navigateToWeek`, `routed.last?.0.id` and `routed.last?.1` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Calendar fixture construction fails
    ///
    func testTodayHeaderCalendarRoutesExistingAndUnpreparedWeeksWithoutSaving() throws
    {
        let calendar = routineCalendar()
        let today = try XCTUnwrap(PlanningDate.date("2026-12-10", calendar: calendar))
        let chosen = try XCTUnwrap(PlanningDate.date("2026-12-17", calendar: calendar))
        let current = DatedPlanningWeek.make(for: today, calendar: calendar)
        let future = DatedPlanningWeek.make(for: chosen, calendar: calendar)
        let document = PlanningCalendarDocument(currentWeekKey: current.startKey,
            firstWeekday: calendar.firstWeekday, weeks: [current, future])
        var saves = 0
        var routed: [(DatedPlanningWeek, Date)] = []
        var access = PlanningCalendarAccess(document: document, library: [],
            saveWeek: { _ in saves += 1; return true }, openCurrentWeek: {}, openToday: {},
            openLibraryCard: { _ in }, saveLibrary: { _ in saves += 1; return true })
        access.openWeekOnDay = { routed.append(($0, $1)) }
        XCTAssertTrue(access.navigateToWeek(on: chosen))
        XCTAssertEqual(routed.last?.0.id, future.id)
        XCTAssertEqual(routed.last?.1, chosen)
        XCTAssertEqual(access.document.currentWeekKey, current.startKey)
        let unprepared = try XCTUnwrap(calendar.date(byAdding: .day, value: 21, to: chosen))
        XCTAssertTrue(access.navigateToWeek(on: unprepared))
        XCTAssertEqual(routed.last?.0.startKey, PlanningDate.weekKey(unprepared, calendar: calendar))
        XCTAssertEqual(routed.last?.1, unprepared)
        XCTAssertEqual(saves, 0)
        XCTAssertEqual(access.document, document)
        access.openWeekOnDay = nil
        XCTAssertFalse(access.navigateToWeek(on: today))
        XCTAssertEqual(routed.count, 2)
    }
}


/// @section Purpose
///     Keep the Today date picker free of confirmation steps without navigating on presentation
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTodayImmediateCalendarStartsUnselectedAndDispatchesTodayOnce
    /// @brief      Month browsing leaves navigation untouched; the first selected day dispatches
    ///             once
    /// @details    Checks that `state.hasSelected` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Native calendar or synthetic window setup fails
    ///
    @MainActor
    func testTodayImmediateCalendarStartsUnselectedAndDispatchesTodayOnce() async throws
    {
        let calendar = routineCalendar()
        let today = try XCTUnwrap(PlanningDate.date("2026-12-10", calendar: calendar))
        var state = PlenactCalendarNavigationState(initialDate: today, calendar: calendar)
        state.moveMonth(by: 1)
        XCTAssertFalse(state.hasSelected)
        XCTAssertEqual(calendar.component(.month, from: state.visibleMonth), 1)
        state.showToday(today)
        XCTAssertFalse(state.hasSelected)
        XCTAssertEqual(state.select(today), calendar.startOfDay(for: today))
        XCTAssertNil(state.select(today), "A second callback must not navigate again")

        var selections: [Date] = []
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap {
            $0 as? UIWindowScene
        }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView:
            PlanningDaySelector(initialDate: today) { selections.append($0) }
                .environment(\.calendar, calendar))
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 680)
        window.makeKeyAndVisible()
        defer { window.isHidden = true; previous?.makeKeyAndVisible() }
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()
        XCTAssertTrue(selections.isEmpty, "Presentation and dismissal do not confirm navigation")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNavigationWeekReopensItsExplicitSelectedWeek
    /// @brief      Verify navigation week reopens its explicit selected week
    /// @details    Checks `PlanningDate.weekKey` and `daySelector.initialDate` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNavigationWeekReopensItsExplicitSelectedWeek() throws
    {
        let calendar = routineCalendar()
        let initial = try XCTUnwrap(PlanningDate.date("2026-12-13", calendar: calendar))
        let selected = try XCTUnwrap(PlanningDate.date("2027-01-18", calendar: calendar))
        let week = DatedPlanningWeek.make(for: selected, calendar: calendar)
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey,
            firstWeekday: calendar.firstWeekday, weeks: [week])
        let selector = PlanningWeekSelector(initialDate: initial, document: document,
            selectedWeekKey: week.startKey) { _, _ in XCTFail("Opening must not select") }
        XCTAssertEqual(PlanningDate.weekKey(selector.initialDate, calendar: document.calendar), week.startKey)
        let daySelector = PlanningWeekSelector(initialDate: initial, document: document,
            selectedWeekKey: week.startKey, opensDay: true) { _, _ in XCTFail("Opening must not select") }
        XCTAssertEqual(daySelector.initialDate, initial)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testNavigationCalendarMonthBoundariesAndCivilDays
    /// @brief      Verify navigation calendar month boundaries and civil days
    /// @details    Checks `PlanningDate.key`, `PlanningWeekSelector.monthDays` and `state.select`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNavigationCalendarMonthBoundariesAndCivilDays() throws
    {
        var calendar = routineCalendar()
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let january = try XCTUnwrap(PlanningDate.date("2028-01-31", calendar: calendar))
        var state = PlenactCalendarNavigationState(initialDate: january, calendar: calendar)
        state.moveMonth(by: 1)
        XCTAssertEqual(PlanningDate.key(state.visibleMonth, calendar: calendar), "2028-02-01")
        state.moveMonth(by: 1)
        XCTAssertEqual(PlanningDate.key(state.visibleMonth, calendar: calendar), "2028-03-01")
        state.moveMonth(by: -1)
        XCTAssertEqual(PlanningDate.key(state.visibleMonth, calendar: calendar), "2028-02-01")
        XCTAssertEqual(PlanningWeekSelector.monthDays(state.visibleMonth, calendar: calendar).count, 42)
        let dstDay = try XCTUnwrap(PlanningDate.date("2028-03-12", calendar: calendar))
        XCTAssertEqual(state.select(calendar.startOfDay(for: dstDay).addingTimeInterval(12 * 3600)), calendar.startOfDay(for: dstDay))
    }

}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testLaunchCalendarPreparationIsReadOnlyAndKeepsLegacyCards
    /// @brief      Verify launch calendar preparation is read only and keeps legacy cards
    /// @details    Checks that `result.1` is true and `result.0.seedsFreshDemoImportance` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLaunchCalendarPreparationIsReadOnlyAndKeepsLegacyCards() async throws
    {
        let name = "Plenact.LaunchPreparation.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let legacy = [KanbanList(id: 1, title: "My list", cards: [KanbanCard(id: 2, word: "Keep me", listTitle: "My list")])]
        let bytes = try JSONEncoder().encode(legacy)
        defaults.set(bytes, forKey: "Plenact.Board.v1")
        let result = try await Task.detached
        {
            let offMain = !Thread.isMainThread
            return (try PlenactLaunchPreparation.calendar(legacy: legacy, saved: [], defaults: defaults), offMain)
        }.value
        XCTAssertTrue(result.1)
        XCTAssertEqual(result.0.week.collection.lists.flatMap(\.cards).map(\.word), ["Keep me"])
        XCTAssertFalse(result.0.seedsFreshDemoImportance)
        XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), bytes)
        XCTAssertNil(defaults.object(forKey: PlanningCalendarStore.key))
        XCTAssertNil(defaults.object(forKey: DailyReviewTransaction.key))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMatchingWeekLaunchRetainsCompactDatesWithoutRewritingBoard
    /// @brief      Verify matching week launch retains compact dates without rewriting board
    /// @details    Checks that `result.requiresSave` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMatchingWeekLaunchRetainsCompactDatesWithoutRewritingBoard() throws
    {
        let suite = "Plenact.MatchingWeek." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let day = try XCTUnwrap(PlanningDate.date("2026-12-19", calendar: calendar))
        let start = day.addingTimeInterval(5 * 3600)
        var card = KanbanCard(id: 30, word: "Wake", listTitle: "Saturday",
            startDate: start, dueDate: start.addingTimeInterval(1800))
        card.startDateKind = .dateAndTime
        card.dueDateKind = .dateAndTime
        let week = DatedPlanningWeek.make(for: day,
            lists: [KanbanList(id: 5, title: PlanningDate.weekdayTitle(day, calendar: calendar), cards: [card])],
            calendar: calendar)
        let document = PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
        let lists = week.collection.lists
        defaults.set(try JSONEncoder().encode(document), forKey: PlanningCalendarStore.key)
        defaults.set(try JSONEncoder().encode(lists), forKey: "Plenact.Board.v1")
        let result = try PlenactLaunchPreparation.calendar(legacy: lists, saved: [], date: day, defaults: defaults)
        XCTAssertFalse(result.requiresSave)
        let key = try XCTUnwrap(result.week.dayListIDs.first { $0.value == 5 }?.key)
        let date = try XCTUnwrap(PlanningDate.date(key, calendar: calendar))
        XCTAssertEqual(date, day)
        XCTAssertTrue(card.usesTimeOnlySchedule(on: date, calendar: calendar))
        XCTAssertFalse(card.usesTimeOnlySchedule(on: day.addingTimeInterval(86400), calendar: calendar))
        XCTAssertTrue(try PlenactLaunchPreparation.calendar(legacy: [], saved: [], date: day, defaults: defaults).requiresSave)
        XCTAssertTrue(try PlenactLaunchPreparation.calendar(legacy: lists, saved: [],
            date: day.addingTimeInterval(7 * 86400), defaults: defaults).requiresSave)
        defaults.removeObject(forKey: "Plenact.Board.v1")
        XCTAssertTrue(try PlenactLaunchPreparation.calendar(legacy: lists, saved: [], date: day, defaults: defaults).requiresSave)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testLaunchCalendarPreparationRejectsCorruptionWithoutReplacingIt
    /// @brief      Verify launch calendar preparation rejects corruption without replacing it
    /// @details    Checks `PlenactLaunchPreparation.calendar`, `defaults.data` and
    ///             `defaults.object` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLaunchCalendarPreparationRejectsCorruptionWithoutReplacingIt() throws
    {
        let name = "Plenact.LaunchCorruption.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let bytes = Data("unreadable calendar".utf8)
        defaults.set(bytes, forKey: PlanningCalendarStore.key)
        XCTAssertThrowsError(try PlenactLaunchPreparation.calendar(legacy: [], saved: [], defaults: defaults))
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), bytes)
        XCTAssertNil(defaults.object(forKey: "Plenact.Board.v1"))
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonDistinguishesStartedFromOverdueFinish
    /// @brief      Verify coming soon distinguishes started from overdue finish
    /// @details    Checks `inProgress?.scheduleStatus`, `inProgress?.scheduleStatus.symbol` and
    ///             `late?.scheduleStatus` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testComingSoonDistinguishesStartedFromOverdueFinish()
    {
        let now = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        var owner = PersonalCollection(title: "Timing", kind: .list)
        var started = KanbanCard(id: 1, word: "In progress", listTitle: "Timing", isTitleChecked: false,
            startDate: now.addingTimeInterval(-3600), dueDate: now.addingTimeInterval(3600))
        started.startDateKind = .dateAndTime
        started.dueDateKind = .dateAndTime
        var overdue = KanbanCard(id: 2, word: "Late finish", listTitle: "Timing", isTitleChecked: false,
            startDate: started.startDate, dueDate: now.addingTimeInterval(-600))
        overdue.startDateKind = .dateAndTime
        overdue.dueDateKind = .dateAndTime
        var dateOnly = KanbanCard(id: 3, word: "Due today", listTitle: "Timing", isTitleChecked: false,
            dueDate: Calendar.current.startOfDay(for: now))
        dateOnly.dueDateKind = .date
        owner.lists[0].cards = [started, overdue, dateOnly]
        let items = LibraryPlateSelection.items(in: [owner], important: [], now: now, limit: nil)
        let inProgress = items.first { $0.card.id == 1 }
        let late = items.first { $0.card.id == 2 }
        XCTAssertEqual(inProgress?.scheduleStatus, .started)
        XCTAssertEqual(inProgress?.scheduleStatus.symbol, "clock")
        XCTAssertEqual(late?.scheduleStatus, .overdue)
        XCTAssertEqual(late?.scheduleStatus.symbol, "exclamationmark.circle.fill")
        XCTAssertTrue(late?.reason.hasPrefix("Overdue") == true)
        XCTAssertEqual(items.first { $0.card.id == 3 }?.scheduleStatus, .upcoming)
    }
}


extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testCardOutcomeTransitionsPreserveHistorySchedulesAndPlanning
    /// @brief      Verify card outcome transitions preserve history schedules and planning
    /// @details    Checks that `card.completionEvents?.last?.reopenedAt` is present and
    ///             `inactive.isOutsideActivePlan` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testCardOutcomeTransitionsPreserveHistorySchedulesAndPlanning() throws
    {
        let original = KanbanCard(id: 5, word: "Church", listTitle: "Sunday", startDate: .now,
                                  planReminder: .init(mode: .alarm))
        for from in CardOutcome.allCases {
            for to in CardOutcome.allCases {
                var card = original
                card.setOutcome(from, note: "Home chores")
                let baseline = card
                card.setOutcome(to, note: "Home chores")
                XCTAssertEqual(card.outcome, to)
                XCTAssertEqual(card.isTitleChecked, to == .completed)
                XCTAssertEqual(card.missedNote, to == .missed ? "Home chores" : nil)
                XCTAssertEqual(card.closedWithoutCompletion, ![.completed, .open].contains(to))
                XCTAssertEqual(card.startSchedule, original.startSchedule)
                XCTAssertEqual(card.planReminder, original.planReminder)
                XCTAssertEqual(card.completionEvents?.count ?? 0, from == .completed || to == .completed ? 1 : 0)
                if from == .completed && to != .completed { XCTAssertNotNil(card.completionEvents?.last?.reopenedAt) }
                if from == to { XCTAssertEqual(card, baseline) }
                let saved = card.recordingEdits(from: baseline)
                XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(saved)), saved)
                XCTAssertEqual(saved.replacingLocation(id: 9, listTitle: "Another list").outcome, to)
                if card.closedWithoutCompletion {
                    XCTAssertTrue(LocalProfilePreferences().todayFocusEntries(in: [card]).isEmpty)
                    var library = PersonalCollection(title: "Sunday", kind: .list)
                    library.lists[0].cards = [card]
                    XCTAssertTrue(PlanReminderPlanner.items(document: nil, library: [library]).isEmpty)
                    XCTAssertEqual(card.replacingLocation(id: 10, listTitle: "Sunday", creationDate: .now).outcome, .open)
                }
                if from != to && from != .completed && to != .completed {
                    let revision = try XCTUnwrap(saved.revisions.last)
                    XCTAssertEqual(try revision.undo(on: saved).outcome, from)
                }
            }
        }
        var locked = original
        locked.isEditingLocked = true
        locked.setOutcome(.skipped)
        XCTAssertEqual(locked.outcome, .open)
        var inactive = original
        inactive.isInactive = true
        inactive.setOutcome(.canceled)
        inactive.setOutcome(.open)
        XCTAssertFalse(inactive.isOutsideActivePlan)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testMissedOccurrencePreservesPlansAndCanBeUndone
    /// @brief      Verify missed occurrence preserves plans and can be undone
    /// @details    Checks that `item.isMissed` is true and `item.isInactive` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testMissedOccurrencePreservesPlansAndCanBeUndone() throws
    {
        for format in [ItemPresentation.card, .note] {
            let day = Calendar.current.startOfDay(for: .now)
            var original = KanbanCard(id: 7, word: "Church", listTitle: "Sunday",
                startDate: day.addingTimeInterval(36000), dueDate: day.addingTimeInterval(39600),
                presentation: format, startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
            original.planReminder = .init(mode: .alarm)
            var item = original
            item.setMissedNote("  Home chores  ")
            XCTAssertTrue(item.isMissed)
            XCTAssertFalse(item.isInactive)
            XCTAssertFalse(item.isTitleChecked)
            XCTAssertNil(item.completionEvents)
            XCTAssertEqual(item.missedNote, "Home chores")
            let saved = item.recordingEdits(from: original)
            XCTAssertEqual(saved.revisions.last?.changes.map(\.field), ["missedNote"])
            let restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(saved))
            XCTAssertEqual(restored, saved)
            let revision = try XCTUnwrap(restored.revisions.last)
            XCTAssertFalse(try revision.undo(on: restored).isMissed)
            XCTAssertFalse(ActivityFocusSelection.isDueSoon(restored, now: day))
            XCTAssertTrue(restored.replacingLocation(id: 9, listTitle: "Sunday").isMissed)
            XCTAssertFalse(restored.replacingLocation(id: 10, listTitle: "Sunday", creationDate: .now).isMissed)
            var library = PersonalCollection(title: "Sunday", kind: .list)
            library.lists[0].cards = [restored]
            XCTAssertTrue(PlanReminderPlanner.items(document: nil, library: [library]).isEmpty)
            XCTAssertTrue(LocalProfilePreferences().todayFocusEntries(in: [item]).isEmpty)
            XCTAssertTrue(LibraryPlateSelection.items(in: [library], important: [], now: day).isEmpty)
            item.setMissedNote(nil)
            XCTAssertEqual(item, original)
            item.isInactive = true
            item.setMissedNote(" ")
            XCTAssertEqual(item.missedNote, "")
            item.setMissedNote(nil)
            XCTAssertTrue(item.isInactive)
            item.setMissedNote("Later corrected")
            item.isTitleChecked = true
            XCTAssertFalse(item.isMissed)
            item.setMissedNote("Cannot mark completed")
            XCTAssertFalse(item.isMissed)
            XCTAssertEqual(item.completionEvents?.count, 1)
            var locked = original
            locked.isEditingLocked = true
            locked.setMissedNote("")
            XCTAssertFalse(locked.isMissed)
        }
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInactiveItemsRoundTripAndRetainStateAcrossMoves
    /// @brief      Verify inactive items round trip and retain state across moves
    /// @details    Checks that `copy.isInactive` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testInactiveItemsRoundTripAndRetainStateAcrossMoves() throws
    {
        let active = KanbanCard(id: 1, word: "Legacy", listTitle: "List")
        let bytes = try JSONEncoder().encode(active)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertNil(raw["inactive"])
        XCTAssertFalse(try JSONDecoder().decode(KanbanCard.self, from: bytes).isInactive)
        var inactive = active
        inactive.isInactive = true
        let copy = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(inactive))
        XCTAssertTrue(copy.isInactive)
        XCTAssertTrue(copy.replacingLocation(id: 2, listTitle: "Moved").isInactive)
        let native = try JSONSerialization.jsonObject(with: JSONEncoder().encode(inactive))
        // Inactive now round-trips. Future flags must still fail closed.
        XCTAssertNoThrow(try MigrationContentGuard.check(native, type: "KanbanCard"))
        var future = try XCTUnwrap(native as? [String: Any])
        future["futureInactivePolicy"] = true
        XCTAssertThrowsError(try MigrationContentGuard.check(future, type: "KanbanCard"))
        var activated = inactive
        activated.isInactive = false
        XCTAssertEqual(activated, active)
        XCTAssertTrue(activated.recordingEdits(from: inactive).revisions.last?.changes.contains { $0.field == "inactive" } == true)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testTemplateInactivatesOnlyElapsedNewInstancesAndRetainsOngoingFutureAndUndatedItems
    /// @brief      Verify template inactivates only elapsed new instances and retains ongoing
    ///             future and undated items
    /// @details    Checks `XCTUnwrap`, `source.lists` and `original.collection.lists.flatMap`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTemplateInactivatesOnlyElapsedNewInstancesAndRetainsOngoingFutureAndUndatedItems() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        let day = calendar.startOfDay(for: try XCTUnwrap(PlanningDate.date("2026-12-12", calendar: calendar)))
        let now = day.addingTimeInterval(15.5 * 3600)

        ///
        /// @fcn        PlenactBoardDocumentTests.testTemplateInactivatesOnlyElapsedNewInstancesAndRetainsOngoingFutureAndUndatedItems.card(_:_:_:_:note:)
        /// @brief      Resolve card
        /// @details    Uses `start.map`, `day.addingTimeInterval` and `finish.map`
        ///
        /// @param[in]  id      Identifier of the target
        /// @param[in]  name    Name to use
        /// @param[in]  start   Start (Double?)
        /// @param[in]  finish  Finish (Double?)
        /// @param[in]  note    Note (Bool)
        ///
        /// @return     (KanbanCard) card
        ///
        func card(_ id: Int, _ name: String, _ start: Double?, _ finish: Double?, note: Bool = false) -> KanbanCard
        {
            KanbanCard(id: id, word: name, listTitle: "Routine", startDate: start.map { day.addingTimeInterval($0 * 3600) },
                dueDate: finish.map { day.addingTimeInterval($0 * 3600) },
                presentation: note ? .note : .card, startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
        }


        var source = PersonalCollection(title: "Routine", kind: .list)
        source.lists[0].cards = [card(1, "Wake", 5, 5.5), card(2, "Still underway", 14, 17),
            card(3, "Sleep", 21, 22), card(4, "Past start only", 6, nil, note: true),
            card(5, "Undated", nil, nil)]
        source.lists[0].cards[0].setMissedNote("Previous occurrence")
        let template = PlanningRoutineTemplate(name: "Routine", kind: .day,
            anchorKey: PlanningDate.key(day, calendar: calendar), timeZoneID: calendar.timeZone.identifier,
            firstWeekday: 2, collection: source, weekdays: [calendar.component(.weekday, from: day): source.lists[0].id])
        var original = DatedPlanningWeek.make(for: day, calendar: calendar)
        original.collection.lists[0].cards = [card(20, "Existing overdue", 5, 6)]
        let applied = try PlanningTemplateApplication.apply(template, to: original, date: day, calendar: calendar,
            mode: .add, now: now)
        let cards = applied.collection.lists.flatMap(\.cards)
        XCTAssertFalse(try XCTUnwrap(cards.first { $0.word == "Wake" }).isMissed)
        XCTAssertTrue(try XCTUnwrap(cards.first { $0.word == "Wake" }).isInactive)
        XCTAssertTrue(try XCTUnwrap(cards.first { $0.word == "Past start only" }).isInactive)
        for name in ["Still underway", "Sleep", "Undated", "Existing overdue"]
        { XCTAssertFalse(try XCTUnwrap(cards.first { $0.word == name }).isInactive) }
        XCTAssertFalse(source.lists[0].cards.contains(where: \.isInactive))
        XCTAssertFalse(original.collection.lists.flatMap(\.cards).contains(where: \.isInactive))
        var dateOnly = card(30, "Today", nil, 0)
        dateOnly.dueDateKind = .date
        XCTAssertFalse(dateOnly.templateScheduleHasElapsed(at: now, calendar: calendar))
        dateOnly.dueDate = day.addingTimeInterval(-86400)
        XCTAssertTrue(dateOnly.templateScheduleHasElapsed(at: now, calendar: calendar))
        var timeOnly = card(31, "Clock times", 5, 6)
        timeOnly.startDateKind = .time
        timeOnly.dueDateKind = .time
        XCTAssertTrue(timeOnly.templateScheduleHasElapsed(at: now, calendar: calendar, on: day))
        XCTAssertFalse(timeOnly.templateScheduleHasElapsed(at: now, calendar: calendar))
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testInactiveItemsAreExcludedFromFocusShelfRemindersAndPlannedTimeUntilActivated
    /// @brief      Verify inactive items are excluded from focus shelf reminders and planned time
    ///             until activated
    /// @details    Checks `LocalProfilePreferences`, `LibraryPlateSelection.items` and
    ///             `distribution.total` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInactiveItemsAreExcludedFromFocusShelfRemindersAndPlannedTimeUntilActivated() throws
    {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: .now)
        let now = day.addingTimeInterval(15.5 * 3600)
        var inactive = KanbanCard(id: 1, word: "Past routine", listTitle: "Routine",
            startDate: day.addingTimeInterval(5 * 3600), dueDate: day.addingTimeInterval(6 * 3600),
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime, isInactive: true)
        let active = KanbanCard(id: 2, word: "Later", listTitle: "Routine",
            startDate: day.addingTimeInterval(16 * 3600), dueDate: day.addingTimeInterval(17 * 3600),
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
        var owner = PersonalCollection(title: "Routine", kind: .list)
        owner.lists[0].cards = [inactive, active]
        XCTAssertEqual(LocalProfilePreferences().todayFocusEntries(in: owner.lists[0].cards).map { $0.card.id }, [2])
        XCTAssertEqual(LibraryPlateSelection.items(in: [owner], important: [], now: now).map { $0.card.id }, [2])
        let distribution = DayTimeDistribution(cards: owner.lists[0].cards, labels: .starter, day: day, calendar: calendar)
        XCTAssertEqual(distribution.total, 3600, accuracy: 0.01)
        XCTAssertEqual(distribution.taskCount, 1)
        XCTAssertEqual(PlanReminderPlanner.items(document: nil, library: [owner]).map { $0.source.card.id }, [2])
        let direct = PlanReminderItem(source: PlanningSearchResult(weekKey: nil, collectionID: owner.id,
            collectionTitle: owner.title, listID: owner.lists[0].id, listTitle: "Routine", card: inactive), day: day)
        var preferences = PlanReminderPreferences()
        preferences.enabled = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [direct], preferences: preferences, now: now).isEmpty)
        inactive.isInactive = false
        owner.lists[0].cards[0] = inactive
        XCTAssertEqual(LocalProfilePreferences().todayFocusEntries(in: owner.lists[0].cards).count, 2)
        XCTAssertEqual(LibraryPlateSelection.items(in: [owner], important: [], now: now).count, 2)
        XCTAssertEqual(DayTimeDistribution(cards: owner.lists[0].cards, labels: .starter, day: day, calendar: calendar).taskCount, 2)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testScheduleDaySelectionPreservesClockAcrossDaylightSaving
    /// @brief      Verify schedule day selection preserves clock across daylight saving
    /// @details    Checks `parts.year`, `parts.month` and `parts.day` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testScheduleDaySelectionPreservesClockAcrossDaylightSaving() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let original = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 9, minute: 35)))
        let destination = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let selected = CardScheduleDaySelection.replacingDay(of: original, with: destination, calendar: calendar)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: selected)
        XCTAssertEqual(parts.year, 2026)
        XCTAssertEqual(parts.month, 3)
        XCTAssertEqual(parts.day, 8)
        XCTAssertEqual(parts.hour, 9)
        XCTAssertEqual(parts.minute, 35)
        XCTAssertEqual(selected.timeIntervalSince(original), 23 * 3600, accuracy: 0.01)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testScheduleDaySelectionRetainsRepeatedClockInstant
    /// @brief      Verify schedule day selection retains repeated clock instant
    /// @details    Checks `selected`, `calendar.isDate` and `calendar.component` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testScheduleDaySelectionRetainsRepeatedClockInstant() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let formatter = ISO8601DateFormatter()
        let repeated = try XCTUnwrap(formatter.date(from: "2026-11-01T07:30:00Z"))
        let selected = CardScheduleDaySelection.replacingDay(of: repeated,
            with: calendar.startOfDay(for: repeated), calendar: calendar)
        XCTAssertEqual(selected, repeated)
        let springClock = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 2, minute: 30)))
        let springDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let adjusted = CardScheduleDaySelection.replacingDay(of: springClock, with: springDay, calendar: calendar)
        XCTAssertTrue(calendar.isDate(adjusted, inSameDayAs: springDay))
        XCTAssertEqual(calendar.component(.hour, from: adjusted), 3)
        XCTAssertEqual(calendar.component(.minute, from: adjusted), 30)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testDestinationCalendarPresentationDoesNotConfirmOrChangeOwner
    /// @brief      Verify destination calendar presentation does not confirm or change owner
    /// @details    Checks `owner` and `confirmations` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testDestinationCalendarPresentationDoesNotConfirmOrChangeOwner() async throws
    {
        let calendar = routineCalendar()
        let initial = try XCTUnwrap(PlanningDate.date("2026-12-13", calendar: calendar))
        var owner = initial
        var confirmations = 0
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        for opensWeek in [false, true]
        {
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            let host = UIHostingController(rootView:
                PlenactCalendarDestinationSheet(title: opensWeek ? "Destination week" : "Destination day",
                    initialDate: initial, opensWeek: opensWeek) { owner = $0; confirmations += 1 }
                    .environment(\.calendar, calendar))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()
            XCTAssertEqual(owner, initial)
            XCTAssertEqual(confirmations, 0, "Rendering and releasing a destination draft must not apply it")
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(
                opensWeek ? "plenact-destination-week.png" : "plenact-destination-day.png")
            try image.pngData()?.write(to: url)
            print("Destination calendar preview: \(url.path)")
            window.rootViewController = nil
            XCTAssertEqual(confirmations, 0)
        }
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testTimeOnlyScheduleSheetAndTemplateDraftRenderWithoutSaving
    /// @brief      Verify time only schedule sheet and template draft render without saving
    /// @details    Checks `picker.datePickerMode`, `picker.preferredDatePickerStyle` and
    ///             `picker.minuteInterval` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testTimeOnlyScheduleSheetAndTemplateDraftRenderWithoutSaving() async throws
    {
        let calendar = routineCalendar()
        let initial = try XCTUnwrap(PlanningDate.date("2026-12-13", calendar: calendar))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        var saves = 0
        let sheet = CardDateEditorSheet(title: "Evening time", date: initial, kind: .time,
            allowsPrecisionSelection: false, allowsRemoval: false) { _, _ in saves += 1; return true }
        let host = UIHostingController(rootView: sheet.environment(\.calendar, calendar))
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()

        ///
        /// @fcn        PlenactBoardDocumentTests.testTimeOnlyScheduleSheetAndTemplateDraftRenderWithoutSaving.findPicker(_:)
        /// @brief      Find picker
        /// @details    Uses `view.subviews.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UIDatePicker?) find picker when available
        ///
        func findPicker(_ view: UIView) -> UIDatePicker?
        { (view as? UIDatePicker) ?? view.subviews.compactMap { findPicker($0) }.first }


        let picker = try XCTUnwrap(findPicker(host.view))
        XCTAssertEqual(picker.datePickerMode, .time)
        XCTAssertEqual(picker.preferredDatePickerStyle, .wheels)
        XCTAssertEqual(picker.minuteInterval, 5)
        XCTAssertEqual(saves, 0)
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("plenact-time-only-calendar.png")
        try image.pngData()?.write(to: url)
        print("Time-only preview: \(url.path)")
        var card = KanbanCard(id: 197, word: "Synthetic template item", listTitle: "Synthetic day")
        card.startDate = initial
        card.startDateKind = .dateAndTime
        card.dueDate = initial.addingTimeInterval(3600)
        card.dueDateKind = .dateAndTime
        let baseline = card
        for guided in [false, true]
        {
            let editor = UIHostingController(rootView: NavigationStack {
                PlanningTemplateCardEditor(card: Binding(get: { card }, set: { card = $0 }),
                    anchor: initial, isGuided: guided)
            }.environment(\.calendar, calendar))
            window.rootViewController = editor
            try await Task.sleep(for: .milliseconds(200))
            editor.view.layoutIfNeeded()
            XCTAssertEqual(card, baseline, "Opening either template editor must not rewrite its draft")
        }
        XCTAssertEqual(saves, 0)
    }
}

extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testSharedRescheduleSheetRendersLargeTextAndDarkWithoutSaving
    /// @brief      Verify shared reschedule sheet renders large text and dark without saving
    /// @details    Checks `summary.summaryLabel`, `saves` and `picker.timeZone?.identifier` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testSharedRescheduleSheetRendersLargeTextAndDarkWithoutSaving() async throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Africa/Lagos"))
        calendar.locale = Locale(identifier: "en_NG")
        let day = try XCTUnwrap(PlanningDate.date("2026-12-13", calendar: calendar))
        let cards = try (1...3).map { id -> KanbanCard in
            var card = KanbanCard(id: id, word: "Synthetic \(id)", listTitle: "Sunday")
            card.startDate = try XCTUnwrap(calendar.date(bySettingHour: 8 + id, minute: 0, second: 0, of: day))
            card.startDateKind = .dateAndTime
            card.dueDate = card.startDate?.addingTimeInterval(1800)
            card.dueDateKind = .dateAndTime
            return card
        }
        let request = try XCTUnwrap(DayDropReschedule(source: cards, proposed: [cards[0], cards[2], cards[1]],
            movedCardID: 2, ownerID: UUID(), listID: 9, day: day, calendar: calendar))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var saves = 0
        let summary = DayDropRescheduleSheet(request: request, failureMessage: .constant(nil)) { _, _ in false }
        XCTAssertTrue(summary.summaryLabel(for: day).contains("Sunday"))
        XCTAssertTrue(summary.summaryLabel(for: cards[1].startDate!, kind: .dateAndTime).contains("10:00"))
        for dark in [false, true]
        {
            window.frame = CGRect(x: 0, y: 0, width: 320, height: 680)
            let host = UIHostingController(rootView:
                DayDropRescheduleSheet(request: request, failureMessage: .constant(nil)) { _, _ in
                    saves += 1; return false
                }
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.dynamicTypeSize, dark ? .accessibility2 : .large))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()
            XCTAssertEqual(saves, 0)
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(
                dark ? "plenact-reschedule-dark-large.png" : "plenact-reschedule-light.png")
            try image.pngData()?.write(to: url)
            print("Reschedule preview: \(url.path)")
        }
        let clock = UIHostingController(rootView:
            CardDateEditorSheet(title: "Time", date: request.initialStart, kind: .time,
                allowsPrecisionSelection: false, allowsRemoval: false) { _, _ in saves += 1; return true }
                .environment(\.calendar, calendar).environment(\.timeZone, calendar.timeZone)
                .environment(\.locale, Locale(identifier: "en_NG")))
        window.rootViewController = clock
        try await Task.sleep(for: .milliseconds(250))
        clock.view.layoutIfNeeded()

        ///
        /// @fcn        PlenactBoardDocumentTests.testSharedRescheduleSheetRendersLargeTextAndDarkWithoutSaving.findPicker(_:)
        /// @brief      Find picker
        /// @details    Uses `view.subviews.compactMap`
        ///
        /// @param[in]  view  View (UIView)
        ///
        /// @return     (UIDatePicker?) find picker when available
        ///
        func findPicker(_ view: UIView) -> UIDatePicker?
        { (view as? UIDatePicker) ?? view.subviews.compactMap { findPicker($0) }.first }


        let picker = try XCTUnwrap(findPicker(clock.view))
        XCTAssertEqual(picker.timeZone?.identifier, calendar.timeZone.identifier)
        XCTAssertEqual(picker.locale?.identifier, "en_NG")
        XCTAssertEqual(picker.minuteInterval, 5)
        XCTAssertEqual(picker.date, request.initialStart)
        XCTAssertEqual(saves, 0)
    }
}

extension PlenactBoardDocumentTests {
    ///
    /// @fcn        PlenactBoardDocumentTests.testComingSoonDustFitsBesideTileAndYieldsToLargeText
    /// @brief      Verify coming soon dust fits beside tile and yields to large text
    /// @details    Checks `space.intersects`, `space.minX` and `ComingSoonDust.sweepDuration`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testComingSoonDustFitsBesideTileAndYieldsToLargeText() throws {
        let size = CGSize(width: 350, height: 173)
        let tile = CGRect(x: 16, y: 4, width: 132, height: 165)
        let space = try XCTUnwrap(ComingSoonDust.space(beside: tile, in: size, rtl: false))
        XCTAssertFalse(space.intersects(tile))
        XCTAssertEqual(space.minX - tile.maxX, 4)
        XCTAssertEqual(ComingSoonDust.sweepDuration * 0.75, 6.5, accuracy: 0.001)
        XCTAssertEqual(ComingSoonDustDrawing.horizontal(20, halfWidth: 84), 40)
        XCTAssertEqual(ComingSoonDustDrawing.horizontal(-20, halfWidth: 84), -40)
        XCTAssertLessThan(abs(ComingSoonDustDrawing.horizontal(-95, halfWidth: 84)), 84)
        XCTAssertLessThanOrEqual(space.maxX, size.width - CardShelfEdgeFade.edgeWidth)
        XCTAssertNil(ComingSoonDust.space(beside: tile.insetBy(dx: -120, dy: 0), in: size, rtl: false))
        let mirrored = tile.offsetBy(dx: size.width - tile.maxX - tile.minX, dy: 0)
        let other = try XCTUnwrap(ComingSoonDust.space(beside: mirrored, in: size, rtl: true))
        XCTAssertEqual(mirrored.minX - other.maxX, 4)
        XCTAssertEqual(space.width, other.width)
        for phase in [0.0, 0.5, 1.0, 1.5] {
            let drawing = ComingSoonDustDrawing(progress: phase).frame(width: 168, height: 165)
                .background(Color(red: 0.84, green: 0.75, blue: 0.66))
            let renderer = ImageRenderer(content: drawing)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.uiImage)
            let snapshot = XCTAttachment(image: image)
            snapshot.name = "Coming Soon dust \(phase)"
            snapshot.lifetime = .keepAlways
            add(snapshot)
        }
    }
}
