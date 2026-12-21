// --------------------------------------------------------------------------------------------------
// @file PlanReminderTests.swift
// @brief Scheduling semantics, identity, migration, notification payloads and native rendering
// --------------------------------------------------------------------------------------------------
@testable import Plenact
import XCTest
import SwiftUI
import UserNotifications

@MainActor
final class PlanReminderTests: XCTestCase
{
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let owner = UUID(uuidString: "01234567-1234-1234-1234-012345678901")!
    private func item(_ card: KanbanCard, owner: UUID? = nil, day: Date? = nil) -> PlanReminderItem
    {
        PlanReminderItem(source: PlanningSearchResult(weekKey: nil, collectionID: owner ?? self.owner,
            collectionTitle: "My Plan", listID: 1, listTitle: "Friday", card: card), day: day)
    }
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

    private func timedCard() -> KanbanCard
    {
        KanbanCard(id: 7, word: "Take a little walk", listTitle: "Friday", startDate: now.addingTimeInterval(3600),
            dueDate: now.addingTimeInterval(7200), createdAt: now.addingTimeInterval(-86400),
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime)
    }
    private var enabled: PlanReminderPreferences
    {
        var value = PlanReminderPreferences(); value.enabled = true; return value
    }
    func testStartEarlyAndFollowUpWaitForFinish()
    {
        var preferences = enabled; preferences.followUpMinutes = 30
        let events = PlanReminderPlanner.events(items: [item(timedCard())], preferences: preferences, now: now)
        XCTAssertEqual(events.map(\.phase), [.upcoming, .scheduled, .followUp])
        XCTAssertEqual(events.map(\.date), [now.addingTimeInterval(3000), now.addingTimeInterval(3600), now.addingTimeInterval(9000)])
        XCTAssertTrue(events.last!.body.contains("Not marked complete"))
    }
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
    func testCorruptReminderTimingsAreRejected() throws
    {
        XCTAssertThrowsError(try JSONDecoder().decode(PlanItemReminder.self,
            from: Data(#"{"mode":"alarm","leadMinutes":-10}"#.utf8)))
        XCTAssertThrowsError(try JSONDecoder().decode(PlanReminderPreferences.self,
            from: Data(#"{"enabled":true,"followUpMinutes":999999}"#.utf8)))
    }
    func testFinishChangeAlsoInvalidatesReminderIdentity()
    {
        var card = timedCard()
        let before = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        card.dueDate = now.addingTimeInterval(10000)
        let after = PlanReminderPlanner.events(items: [item(card)], preferences: enabled, now: now)
        XCTAssertTrue(Set(before.map(\.id)).isDisjoint(with: Set(after.map(\.id))))
    }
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
    func testSettingsAndCardReminderEditorRenderWithoutSaving() async throws
    {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var writes = 0
        let views = [AnyView(PlanReminderSettingsHub()), AnyView(PlanItemReminderEditor(card: timedCard()) { _ in writes += 1; return true })]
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
