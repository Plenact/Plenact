// -------------------------------------------------------------------------------------------------
// @file       PlanReminderTests.swift
// @brief      Scheduling semantics, identity, migration, notification payloads and native rendering
// @details    Checks scheduling choices after date edits and suppression of ineligible reminders
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import XCTest
import SwiftUI
import UserNotifications

///
/// Plan reminder tests
///
/// @section    Purpose
///     Exercise plan reminder with `testRemovingStartKeepsFinishAndUnrelatedReminderChoices` and
///     `testStartEarlyAndFollowUpWaitForFinish`
///
@MainActor
final class PlanReminderTests: XCTestCase
{
    ///
    /// @fcn        PlanReminderTests.testRecurringTimesSurviveCompletionAndReload
    /// @brief      Verify one check-off preserves later notifications and tomorrow's schedule
    /// @details    Exercise an undated item, saved history, request identity and whole-item cancellation
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Encoding, decoding or notification construction fails
    ///
    func testRecurringTimesSurviveCompletionAndReload() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let day = calendar.startOfDay(for: now)
        var card = timedCard()
        card.startDate = nil
        card.dueDate = nil
        var reminder = PlanItemReminder(mode: .notification)
        reminder.recurrence = PlanRecurrence(frequency: .times, start: PlanningDate.key(day, calendar: calendar),
                                             times: [1200, 480, 840])
        card.planReminder = reminder
        let before = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: day, calendar: calendar)
        XCTAssertEqual(before.count, 60)
        XCTAssertEqual(Set(before.map(\.id)).count, 60)
        XCTAssertEqual(before.prefix(4).map { calendar.component(.hour, from: $0.date) }, [8, 14, 20, 8])
        let first = try XCTUnwrap(before.first)
        let request = try PlanReminderNotifications.request(for: first)
        XCTAssertTrue(request.content.categoryIdentifier.isEmpty)
        card.planReminder?.recurrence?.completed.insert(PlanRecurrence.key(first.date, calendar: calendar))
        let restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertFalse(restored.isTitleChecked)
        XCTAssertEqual(restored.planReminder, card.planReminder)
        let after = PlanReminderPlanner.events(items: [item(restored)], preferences: enabled, now: day, calendar: calendar)
        XCTAssertEqual(Array(after.prefix(3)), Array(before.dropFirst().prefix(3)))
        let changes = PlanReminderNotifications.pendingChanges(events: after, identifiers: before.map(\.id), authorized: true)
        XCTAssertEqual(changes.stale, [first.id])
        card.isTitleChecked = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: day).isEmpty)
        card.isTitleChecked = false
        card.planReminder?.mode = .off
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: day).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testRecurringIntervalBoundaries
    /// @brief      Check interval windows and calendar boundaries
    /// @details    Exercise sparse weekdays, duplicate prevention and both daylight saving transitions
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     A calendar fixture is unavailable
    ///
    func testRecurringIntervalBoundaries() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let spring = try XCTUnwrap(PlanningDate.date("2026-03-08", calendar: calendar))
        let autumn = try XCTUnwrap(PlanningDate.date("2026-11-01", calendar: calendar))
        var rule = PlanRecurrence(frequency: .interval, start: "2026-03-08", end: "2026-03-15",
                                  weekdays: [1], first: 480, last: 1200, hours: 4)
        XCTAssertEqual(rule.minutes, [480, 720, 960, 1200])
        XCTAssertEqual(rule.upcoming(after: calendar.startOfDay(for: spring), calendar: calendar).count, 8)
        XCTAssertEqual(rule.upcoming(after: spring, calendar: calendar).count, 6)
        rule.frequency = .times
        rule.end = nil
        rule.times = [90, 150, 210]
        XCTAssertEqual(rule.slots(on: spring, calendar: calendar).count, 2)
        XCTAssertEqual(rule.slots(on: autumn, calendar: calendar).count, 3)
        rule.times = [90, 90]
        XCTAssertFalse(rule.valid)
        var invalid = PlanItemReminder()
        invalid.recurrence = rule
        let data = try JSONEncoder().encode(invalid)
        XCTAssertThrowsError(try JSONDecoder().decode(PlanItemReminder.self, from: data))
        rule.times = [90]
        rule.hours = 0
        XCTAssertFalse(rule.valid)
    }


    ///
    /// @fcn        PlanReminderTests.testResponseHistoryControlsOneFollowUp
    /// @brief      Test the opt-in action category and unanswered follow-up policy
    /// @details    Check foreground refresh, late responses, independent slots and copy isolation
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     A fixture, notification request or encoded journal cannot be created
    ///
    func testResponseHistoryControlsOneFollowUp() throws
    {
        let series = UUID()
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: now)
        var card = timedCard()
        var reminder = PlanItemReminder()
        reminder.recurrence = PlanRecurrence(frequency: .times, start: PlanningDate.key(day), end: PlanningDate.key(day),
                                             times: [480, 900], responseID: series, recordsResponses: true, responseDelay: 10)
        card.planReminder = reminder
        let items = [item(card)]
        let events = PlanReminderPlanner.events(items: items, preferences: enabled, now: day)
        let first = try XCTUnwrap(events.first)
        let request = try PlanReminderNotifications.request(for: first)
        XCTAssertEqual(request.content.categoryIdentifier, PlanReminderNotifications.trackedCategory)
        XCTAssertEqual(PlanReminderNotifications.event(from: request.content.userInfo)?.responseSeries, series)
        var log = ReminderJournal()
        let extra = log.followUps(events: events, items: items, preferences: enabled, now: day, calendar: calendar)
        XCTAssertEqual(extra.map(\.date), events.map { $0.date.addingTimeInterval(600) })
        XCTAssertEqual(Set((extra + events).map(\.id)).count, 4)
        log.reconcile(events + extra, now: day)
        let later = first.date.addingTimeInterval(120)
        let remaining = Array(events.dropFirst())
        XCTAssertEqual(log.followUps(events: remaining, items: items, preferences: enabled, now: later, calendar: calendar), extra)
        for response in [ReminderJournal.Action.acknowledged, .dismissed, .opened, .checked] {
            var copy = log
            copy.record(response, series: series, anchor: first.anchor, time: later)
            let refreshed = copy.followUps(events: remaining, items: items, preferences: enabled, now: later, calendar: calendar)
            XCTAssertEqual(refreshed, Array(extra.dropFirst()))
            copy.reconcile(remaining + refreshed, now: later)
            XCTAssertNil(copy.entries.first(where: { $0.anchor == first.anchor })?.followAt)
            let restored = try JSONDecoder().decode(ReminderJournal.self, from: JSONEncoder().encode(copy))
            XCTAssertEqual(restored, copy)
        }
        let duplicate = card.replacingLocation(id: 91, listTitle: "Copy", creationDate: now)
        XCTAssertNil(duplicate.planReminder?.recurrence?.responseID)
        XCTAssertEqual(card.replacingLocation(id: 92, listTitle: "Moved").planReminder?.recurrence?.responseID, series)
        log.reconcile([], now: day)
        XCTAssertTrue(log.entries.isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testPrivateResponseReport
    /// @brief      Verify report boundaries and honest descriptions of missing responses
    /// @details    Separate check-offs from notification actions and exclude other series
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Report rendering fails
    ///
    func testPrivateResponseReport() throws
    {
        let id = UUID()
        let prior = now.addingTimeInterval(-7200)
        var log = ReminderJournal()
        log.entries.append(.init(series: id, anchor: prior, queued: true))
        log.record(.dismissed, series: UUID(), anchor: prior, time: now)
        log.record(.acknowledged, series: id, anchor: now.addingTimeInterval(-10 * 86400), time: prior)
        log.record(.opened, series: id, anchor: now, time: now, followUp: true)
        log.record(.checked, series: id, anchor: now, time: now)
        log.record(.reopened, series: id, anchor: now, time: now)
        let report = try XCTUnwrap(log.report(series: id, title: "Pet care", days: 7, now: now))
        XCTAssertTrue(report.contains("2 recorded times · 0 marked complete · 1 without a recorded response"))
        XCTAssertTrue(report.contains("Opened (follow-up)"))
        XCTAssertTrue(report.contains("Reopened"))
        XCTAssertTrue(report.contains("No response recorded"))
        XCTAssertTrue(report.contains("Dismissed 0"))
        XCTAssertTrue(report.contains("Acknowledged 0"))
        XCTAssertNil(log.report(series: UUID(), title: "Other", days: 90, now: now))
        log.reconcile([], now: now.addingTimeInterval(91 * 86400))
        XCTAssertTrue(log.entries.isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testResponseStorePreservesUnreadableHistory
    /// @brief      Check the private journal on disk with isolated data
    /// @details    Verify a cold reload and reject changes instead of overwriting corruption
    ///
    /// @return     (Void) Reports assertions to XCTest
    ///
    /// @throws     Temporary file setup or reading fails
    ///
    func testResponseStorePreservesUnreadableHistory() throws
    {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let series = UUID()
        try ReminderHistoryStore.update(in: directory) {
            $0.record(.checked, series: series, anchor: now, time: now)
        }
        let saved = try ReminderHistoryStore.load(in: directory)
        XCTAssertEqual(saved.entries.first?.series, series)
        XCTAssertEqual(saved.entries.first?.responses.first?.action, .checked)
        let file = directory.appending(path: "responses.json")
        let damaged = Data("incomplete".utf8)
        try damaged.write(to: file)
        XCTAssertThrowsError(try ReminderHistoryStore.update(in: directory) { $0.entries = [] })
        XCTAssertEqual(try Data(contentsOf: file), damaged)
    }


    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let owner = UUID(uuidString: "01234567-1234-1234-1234-012345678901")!

    ///
    /// @fcn        PlanReminderTests.item(_:owner:day:)
    /// @brief      Resolve item for PlanReminderTests
    /// @details    Uses `PlanReminderItem` and `PlanningSearchResult`
    ///
    /// @param[in]  card   Card to process
    /// @param[in]  owner  Owner (UUID?)
    /// @param[in]  day    Planning day to use
    ///
    /// @return     (PlanReminderItem) item
    ///
    private func item(_ card: KanbanCard, owner: UUID? = nil, day: Date? = nil) -> PlanReminderItem
    {
        PlanReminderItem(source: PlanningSearchResult(weekKey: nil, collectionID: owner ?? self.owner,
            collectionTitle: "My Plan", listID: 1, listTitle: "Friday", card: card), day: day)
    }


    ///
    /// @fcn        PlanReminderTests.testRemovingStartKeepsFinishAndUnrelatedReminderChoices
    /// @brief      Verify removing start keeps finish and unrelated reminder choices
    /// @details    Checks `legacy`, `events` and `events.first` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testRemovingStartKeepsFinishAndUnrelatedReminderChoices() {
        var card = timedCard()
        card.startDate = nil
        card.startDateKind = .date
        let expected = PlanItemReminder(mode: .alarm, leadMinutes: 5, followUpMinutes: 15)
        var legacy = expected
        legacy.startReminderMinutes = [0, 15]
        legacy.dateOnlyTimeMinutes = 600
        legacy.timeOnlyDay = now
        card.planReminder = legacy
        let events = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        legacy.clearStartTiming()
        XCTAssertEqual(legacy, expected)
        card.planReminder = legacy
        XCTAssertEqual(events, PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now))
        XCTAssertEqual(events.first { $0.phase == .scheduled }?.date, card.dueDate)
        XCTAssertEqual(events.first { $0.phase == .scheduled }?.usesAlarm, true)
    }


    ///
    /// @fcn        PlanReminderTests.timedCard
    /// @brief      Resolve timed card for PlanReminderTests
    /// @details    Uses `now.addingTimeInterval`
    ///
    /// @return     (KanbanCard) timed card
    ///
    private func timedCard() -> KanbanCard
    {
        KanbanCard(id: 7, word: "Take a little walk", listTitle: "Friday", startDate: now.addingTimeInterval(3600),
            dueDate: now.addingTimeInterval(7200), createdAt: now.addingTimeInterval(-86400),
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
    }


    ///
    /// @fcn        PlanReminderTests.enabled
    /// @brief      Resolve enabled for PlanReminderTests
    /// @details    Sets `value` and `value.enabled` before returning
    ///
    /// @return     (PlanReminderPreferences) enabled
    ///
    private var enabled: PlanReminderPreferences
    {
        var value = PlanReminderPreferences(); value.enabled = true; return value
    }

    ///
    /// @fcn        PlanReminderTests.testStartEarlyAndFollowUpWaitForFinish
    /// @brief      Verify start early and follow up wait for finish
    /// @details    Checks `events.map` and `events.last!.body.contains` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testStartEarlyAndFollowUpWaitForFinish()
    {
        var preferences = enabled; preferences.followUpMinutes = 30
        let events = PlanReminderPlanner.events(items: [item(timedCard())], preferences: preferences, now: now)
        XCTAssertEqual(events.map(\.phase), [.upcoming, .scheduled, .followUp])
        XCTAssertEqual(events.map(\.date), [now.addingTimeInterval(3000), now.addingTimeInterval(3600), now.addingTimeInterval(9000)])
        XCTAssertTrue(events.last!.body.contains("Not marked complete"))
    }


    ///
    /// @fcn        PlanReminderTests.testOffCompletedDividerAndDateOnlyNeverSchedule
    /// @brief      Verify off completed divider and date only never schedule
    /// @details    Checks `PlanReminderPlanner.events` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testOffCompletedDividerAndDateOnlyNeverSchedule()
    {
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(timedCard())], preferences: .init(), now: now).isEmpty)
        var card = timedCard(); card.isTitleChecked = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
        card.isTitleChecked = false; card.planReminder = PlanItemReminder(mode: .off)
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
        card.planReminder = nil; card.startDateKind = .date; card.dueDateKind = .date
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
        card.isDivider = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testDueOnlyPastDatesAndExplicitOverrides
    /// @brief      Verify due only past dates and explicit overrides
    /// @details    Checks `events.count`, `events` and `PlanReminderPlanner.events` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testDueOnlyPastDatesAndExplicitOverrides()
    {
        var card = timedCard(); card.startDate = nil
        card.planReminder = PlanItemReminder(mode: .alarm, leadMinutes: 5, followUpMinutes: 15)
        let events = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(events[0].date, now.addingTimeInterval(6900))
        XCTAssertTrue(events[1].usesAlarm)
        XCTAssertFalse(events[0].usesAlarm)
        XCTAssertTrue(events[1].body.contains("due now"))
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled,
            now: now.addingTimeInterval(20000)).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testNotesRespectGlobalInclusionAndIndependentOwners
    /// @brief      Verify notes respect global inclusion and independent owners
    /// @details    Checks `PlanReminderPlanner.events`, `events.count` and `events` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testNotesRespectGlobalInclusionAndIndependentOwners()
    {
        var card = timedCard(); card.presentation = .note
        var preferences = enabled; preferences.includesNotes = false
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: preferences, now: now).isEmpty)
        preferences.includesNotes = true
        let other = UUID()
        let events = PlanReminderPlanner.events(items: [item(card), item(card, owner: other)], preferences: preferences, now: now)
        XCTAssertEqual(events.count, 4)
        XCTAssertEqual(Set(events.map(\.id)).count, 4)
        XCTAssertFalse(events[0].target.matches(item(card, owner: UUID()).source))
        var replacement = card
        replacement = KanbanCard(id: card.id, word: "Different item", listTitle: "Friday", createdAt: now)
        XCTAssertFalse(events[0].target.matches(item(replacement).source))
    }


    ///
    /// @fcn        PlanReminderTests.testScheduleEditsReplaceIdentifiersAndCompletionRemovesDesiredAlerts
    /// @brief      Verify schedule edits replace identifiers and completion removes desired alerts
    /// @details    Checks `PlanReminderPlanner.events` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testScheduleEditsReplaceIdentifiersAndCompletionRemovesDesiredAlerts()
    {
        var card = timedCard()
        let before = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        card.startDate = now.addingTimeInterval(5000)
        let after = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        XCTAssertTrue(Set(before.map(\.id)).isDisjoint(with: Set(after.map(\.id))))
        card.isTitleChecked = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testTimeOnlyRequiresDatedOwnerAndUsesItsCivilDay
    /// @brief      Verify time only requires dated owner and uses its civil day
    /// @details    Checks `PlanReminderPlanner.timedDate`, `calendar.isDate` and
    ///             `calendar.component` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTimeOnlyRequiresDatedOwnerAndUsesItsCivilDay() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let day = try XCTUnwrap(PlanningDate.date("2027-03-14", calendar: calendar))
        let time = try XCTUnwrap(calendar.date(bySettingHour: 9, minute: 30, second: 0, of: now))
        XCTAssertNil(PlanReminderPlanner.timedDate(time, kind: .time, day: nil, calendar: calendar))
        let resolved = try XCTUnwrap(PlanReminderPlanner.timedDate(time, kind: .time, day: day, calendar: calendar))
        XCTAssertTrue(calendar.isDate(resolved, inSameDayAs: day))
        XCTAssertEqual(calendar.component(.hour, from: resolved), 9)
        XCTAssertEqual(calendar.component(.minute, from: resolved), 30)
    }


    ///
    /// @fcn        PlanReminderTests.testReminderRoundTripLegacyAndRelocation
    /// @brief      Verify reminder round trip legacy and relocation
    /// @details    Checks `JSONDecoder`, `restored.planReminder` and `restored.replacingLocation`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testReminderRoundTripLegacyAndRelocation() throws
    {
        var card = timedCard()
        let legacy = try JSONEncoder().encode(card)
        XCTAssertNil(try JSONDecoder().decode(KanbanCard.self, from: legacy).planReminder)
        card.planReminder = PlanItemReminder(mode: .alarm, leadMinutes: 15, followUpMinutes: 30)
        let restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(restored.planReminder, card.planReminder)
        XCTAssertEqual(restored.replacingLocation(id: 800, listTitle: "Another List").planReminder, card.planReminder)
        let suite = "Plenact.ReminderTest." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defer { defaults.removePersistentDomain(forName: suite) }
        var preferences = enabled; preferences.followUpMinutes = 60
        try preferences.save(to: defaults)
        XCTAssertEqual(try PlanReminderPreferences.load(from: defaults), preferences)
        preferences.followUpMinutes = -1
        XCTAssertThrowsError(try preferences.save(to: defaults))
    }


    ///
    /// @fcn        PlanReminderTests.testCorruptReminderTimingsAreRejected
    /// @brief      Verify corrupt reminder timings are rejected
    /// @details    Checks `JSONDecoder` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCorruptReminderTimingsAreRejected() throws
    {
        XCTAssertThrowsError(try JSONDecoder().decode(PlanItemReminder.self,
            from: Data(#"{"mode":"alarm","leadMinutes":-10}"#.utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(PlanReminderPreferences.self,
            from: Data(#"{"enabled":true,"followUpMinutes":999999}"#.utf8)))
    }


    ///
    /// @fcn        PlanReminderTests.testFinishChangeAlsoInvalidatesReminderIdentity
    /// @brief      Verify finish change also invalidates reminder identity
    /// @details    Exercises `PlanReminderPlanner.events` in the test fixture
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testFinishChangeAlsoInvalidatesReminderIdentity()
    {
        var card = timedCard()
        let before = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        card.dueDate = now.addingTimeInterval(10000)
        let after = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        XCTAssertTrue(Set(before.map(\.id)).isDisjoint(with: Set(after.map(\.id))))
    }


    ///
    /// @fcn        PlanReminderTests.testNotificationPayloadKeepsExactOwnerAndUTCTrigger
    /// @brief      Verify notification payload keeps exact owner and UTC trigger
    /// @details    Checks that `trigger.repeats` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNotificationPayloadKeepsExactOwnerAndUTCTrigger() throws
    {
        let event = try XCTUnwrap(PlanReminderPlanner.events(items: [item(timedCard())], preferences: enabled, now: now).last)
        let request = try PlanReminderNotifications.request(for: event)
        XCTAssertEqual(request.content.categoryIdentifier, PlanReminderNotifications.category)
        XCTAssertEqual(PlanReminderNotifications.event(from: request.content.userInfo), event)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.timeZone?.secondsFromGMT(), 0)
        XCTAssertEqual(trigger.dateComponents.date, event.date)
    }


    ///
    /// @fcn        PlanReminderTests.testArchivedOwnersAndListsAreExcluded
    /// @brief      Verify archived owners and lists are excluded
    /// @details    Checks `PlanReminderPlanner.items` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testArchivedOwnersAndListsAreExcluded()
    {
        var week = DatedPlanningWeek.make(for: now, calendar: .current)
        week.collection.lists[0].cards = [timedCard()]
        var document = PlanningCalendarDocument(currentWeekKey: week.startKey, weeks: [week])
        document.upsert(week)
        XCTAssertEqual(PlanReminderPlanner.items(document: document, library: []).count, 1)
        week.collection.lists[0].isArchived = true
        document.upsert(week)
        XCTAssertTrue(PlanReminderPlanner.items(document: document, library: []).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testSettingsAndCardReminderEditorRenderWithoutSaving
    /// @brief      Verify settings and card reminder editor render without saving
    /// @details    Checks `writes` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSettingsAndCardReminderEditorRenderWithoutSaving() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var writes = 0
        var views = [AnyView(PlanReminderSettingsHub()), AnyView(PlanItemReminderEditor(card: timedCard()) { _ in writes += 1; return true })]
        for frequency in [PlanRecurrence.Frequency.times, .interval] {
            var card = timedCard()
            let rule = PlanRecurrence(frequency: frequency, times: [480, 840, 1200], responseID: UUID(),
                                      recordsResponses: true, responseDelay: 10)
            card.planReminder = PlanItemReminder()
            card.planReminder?.recurrence = rule
            views.append(AnyView(PlanItemReminderEditor(card: card) { _ in writes += 1; return true }))
            views.append(AnyView(RecurringReminderProgress(rule: rule) { _ in writes += 1; return true }))
        }
        for (index, view) in views.enumerated()
        {
            window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
            window.rootViewController = UIHostingController(rootView: view)
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(300))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            let attachment = XCTAttachment(image: image); attachment.name = "Plan reminders \(index)"; attachment.lifetime = .keepAlways; add(attachment)
        }
        XCTAssertEqual(writes, 0)
    }
}


extension PlanReminderTests
{
    ///
    /// @fcn        PlanReminderTests.testExpectedWindowReminderCountsBackFromOpening
    /// @brief      Verify expected window reminder counts back from opening
    /// @details    Checks `events.first?.date` and `PlanReminderPlanner.events` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testExpectedWindowReminderCountsBackFromOpening() throws {
        var card = timedCard()
        card.startSchedule.intent.expected = true
        var reminder = PlanItemReminder(mode: .notification)
        reminder.startReminderMinutes = [15]
        card.planReminder = reminder
        let events = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        XCTAssertEqual(events.first?.date, now.addingTimeInterval(2700))
        card.isTitleChecked = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testMultipleStartRemindersHaveDistinctIdentitiesAndReplaceDefaultLead
    /// @brief      Verify multiple start reminders have distinct identities and replace default
    ///             lead
    /// @details    Checks `events.count`, `events.map` and `restored.planReminder` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testMultipleStartRemindersHaveDistinctIdentitiesAndReplaceDefaultLead() throws
    {
        var card = timedCard()
        var reminder = PlanItemReminder(mode: .notification)
        reminder.startReminderMinutes = [0, 7, 30]
        card.planReminder = reminder
        let events = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(Set(events.map(\.id)).count, 3)
        XCTAssertEqual(events.map(\.reminderOffsetMinutes), [30, 7, 0])
        XCTAssertEqual(events.map(\.date), [now.addingTimeInterval(1800), now.addingTimeInterval(3180), now.addingTimeInterval(3600)])
        let restored = try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card))
        XCTAssertEqual(restored.planReminder, reminder)
        XCTAssertEqual(restored.replacingLocation(id: 80, listTitle: "Other").planReminder, reminder)
        card.isTitleChecked = true
        XCTAssertTrue(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).isEmpty)
    }


    ///
    /// @fcn        PlanReminderTests.testDateOnlyStartRequiresExplicitReminderClockAndTimeOnlyResolvesDay
    /// @brief      Verify date only start requires explicit reminder clock and time only resolves
    ///             day
    /// @details    Checks `StartReminderRules.isValid`, `StartReminderRules.anchor` and
    ///             `calendar.component` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDateOnlyStartRequiresExplicitReminderClockAndTimeOnlyResolvesDay() throws
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let day = try XCTUnwrap(PlanningDate.date("2027-03-14", calendar: calendar))
        var reminder = PlanItemReminder(mode: .notification)
        reminder.startReminderMinutes = [0, 60]
        XCTAssertFalse(StartReminderRules.isValid(reminder, kind: .date, owningDay: nil))
        XCTAssertNil(StartReminderRules.anchor(date: day, kind: .date, reminder: reminder, owningDay: nil, calendar: calendar))
        reminder.dateOnlyTimeMinutes = 9 * 60 + 30
        let anchor = try XCTUnwrap(StartReminderRules.anchor(date: day, kind: .date, reminder: reminder, owningDay: nil, calendar: calendar))
        XCTAssertEqual(calendar.component(.hour, from: anchor), 9)
        XCTAssertEqual(calendar.component(.minute, from: anchor), 30)
        XCTAssertTrue(calendar.isDate(anchor, inSameDayAs: day))
        XCTAssertFalse(StartReminderRules.isValid(reminder, kind: .time, owningDay: nil))
        reminder.timeOnlyDay = day
        XCTAssertTrue(StartReminderRules.isValid(reminder, kind: .time, owningDay: nil))
        let time = now.addingTimeInterval(3600)
        let resolved = try XCTUnwrap(StartReminderRules.anchor(date: time, kind: .time, reminder: reminder, owningDay: nil, calendar: calendar))
        XCTAssertTrue(calendar.isDate(resolved, inSameDayAs: day))
        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))
        XCTAssertTrue(calendar.isDate(try XCTUnwrap(StartReminderRules.anchor(date: time, kind: .time, reminder: reminder,
            owningDay: nextDay, calendar: calendar)), inSameDayAs: nextDay), "An owning Day takes precedence after a move")
    }


    ///
    /// @fcn        PlanReminderTests.testCustomStartRemindersRejectCorruptOffsetsAndKeepLegacyBehavior
    /// @brief      Verify custom start reminders reject corrupt offsets and keep legacy behavior
    /// @details    Checks that `legacy.startReminderMinutes` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCustomStartRemindersRejectCorruptOffsetsAndKeepLegacyBehavior() throws
    {
        for json in [#"{"startReminderMinutes":[-1]}"#, #"{"startReminderMinutes":[5,5]}"#, #"{"dateOnlyTimeMinutes":1440}"#]
        { XCTAssertThrowsError(try JSONDecoder().decode(PlanItemReminder.self, from: Data(json.utf8))) }
        let legacy = try JSONDecoder().decode(PlanItemReminder.self, from: Data(#"{"mode":"notification","leadMinutes":15}"#.utf8))
        XCTAssertNil(legacy.startReminderMinutes)
        var card = timedCard(); card.planReminder = legacy
        XCTAssertEqual(PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now).count, 2)
        let reminder = card.planReminder
        QuickCaptureSchedule(start: card.startDate, stop: card.dueDate, includesTime: true, planReminder: reminder)
            .apply(to: &card)
        XCTAssertEqual(card.planReminder, reminder)
    }
}

extension PlanReminderTests
{
    ///
    /// @fcn        PlanReminderTests.testStartReminderChangesMergeIntoFocusAndUndoTogetherWithDate
    /// @brief      Verify start reminder changes merge into focus and undo together with date
    /// @details    Checks `TodayFocusDateUpdate.apply`, `lists` and `undone.startDate` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testStartReminderChangesMergeIntoFocusAndUndoTogetherWithDate() throws
    {
        let original = timedCard()
        var edited = original
        var reminder = PlanItemReminder(mode: .notification)
        reminder.startReminderMinutes = [0, 10, 45]
        edited.planReminder = reminder
        edited.startDate = original.startDate?.addingTimeInterval(60)
        var lists = [KanbanList(id: 1, title: "Friday", cards: [original])]
        XCTAssertTrue(TodayFocusDateUpdate.apply(edited, isStart: true, to: &lists))
        XCTAssertEqual(lists[0].cards[0].planReminder, reminder)
        var dueOnly = edited
        dueOnly.planReminder = nil
        dueOnly.dueDate = original.dueDate?.addingTimeInterval(600)
        XCTAssertTrue(TodayFocusDateUpdate.apply(dueOnly, isStart: false, to: &lists))
        XCTAssertEqual(lists[0].cards[0].planReminder, reminder, "A Finish edit must preserve Start reminder choices")
        let changed = edited.recordingEdits(from: original)
        let record = try XCTUnwrap(changed.revisions.first)
        let undone = try record.undo(on: changed)
        XCTAssertEqual(undone.startDate, original.startDate)
        XCTAssertEqual(undone.planReminder, original.planReminder)
        var capture = QuickCaptureSchedule(start: edited.startDate, stop: nil, includesTime: true, planReminder: reminder)
        XCTAssertTrue(capture.isValid())
        capture.includesTime = false
        XCTAssertFalse(capture.isValid(), "Switching to Date only requires an explicit reminder clock")
    }
}

extension PlanReminderTests
{
    ///
    /// @fcn        PlanReminderTests.testStartReminderScheduleEditorsRenderAllPrecisionsWithoutSaving
    /// @brief      Verify start reminder schedule editors render all precisions without saving
    /// @details    Checks `saves` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testStartReminderScheduleEditorsRenderAllPrecisionsWithoutSaving() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var saves = 0
        for kind in CardDateKind.allCases
        {
            var reminder = PlanItemReminder(mode: .notification)
            reminder.startReminderMinutes = [0, 15, 60]
            reminder.dateOnlyTimeMinutes = 9 * 60
            reminder.timeOnlyDay = now.addingTimeInterval(86400)
            let view = CardDateEditorSheet(title: "Start date", date: now.addingTimeInterval(86400), kind: kind,
                reminder: reminder, onSaveWithReminders: { _, _, _ in saves += 1; return true })
                { _, _ in saves += 1; return true }
            let host = UIHostingController(rootView: view)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image
            { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("plenact-start-reminders-\(kind.rawValue).png")
            try image.pngData()?.write(to: path)
            print("Start reminder preview: \(path.path)")
            XCTAssertEqual(saves, 0, "Opening or rendering reminder controls must not commit the date or choices")
        }
    }
}
