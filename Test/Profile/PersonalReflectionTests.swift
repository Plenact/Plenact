// -------------------------------------------------------------------------------------------------
// @file       PersonalReflectionTests.swift
// @brief      Weekly cadence, local history, optimistic edits and no-write presentation checks
// @details    Checks weekly prompts, postponement and history retention
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import XCTest
import SwiftUI

///
/// Personal reflection tests
///
/// @section    Purpose
///     Exercise personal reflection with `testReadOnlyDefaultsAndStableWeeklyQuestion` and
///     `testNotNowRestsOnlyForTheLocalDayAndOffRetainsHistory`
///
@MainActor
final class PersonalReflectionTests: XCTestCase
{
    ///
    /// @fcn        PersonalReflectionTests.calendar
    /// @brief      Resolve calendar for PersonalReflectionTests
    /// @details    Sets `c`, `c.timeZone` and `c.firstWeekday` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    private var calendar: Calendar
    {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Chicago")!; c.firstWeekday = 2
        return c
    }

    ///
    /// @fcn        PersonalReflectionTests.date(_:hour:)
    /// @brief      Resolve date for PersonalReflectionTests
    /// @details    Returns `calendar.date(from: DateComponents(year: 2026, month: 12, day: day,
    ///             hour: hour))!`
    ///
    /// @param[in]  day   Planning day to use
    /// @param[in]  hour  Hour (Int)
    ///
    /// @return     (Date) date
    ///
    private func date(_ day: Int, hour: Int = 12) -> Date
    { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }


    ///
    /// @fcn        PersonalReflectionTests.suite
    /// @brief      Resolve suite for PersonalReflectionTests
    /// @details    Uses `UserDefaults` and `UUID`
    ///
    /// @return     (UserDefaults) suite
    ///
    private func suite() -> UserDefaults
    { UserDefaults(suiteName: "Plenact.ReflectionTests." + UUID().uuidString)! }


    ///
    /// @fcn        PersonalReflectionTests.entry
    /// @brief      Resolve entry for PersonalReflectionTests
    /// @details    Sets `q` before returning
    ///
    /// @return     (PersonalReflectionEntry) entry
    ///
    private func entry() -> PersonalReflectionEntry
    {
        let q = PersonalReflectionQuestion.all[0]
        return .init(id: UUID(), questionID: q.id, question: q.text, topic: q.topic,
            createdAt: date(11), updatedAt: date(11), response: "  Listen without rushing  ")
    }


    ///
    /// @fcn        PersonalReflectionTests.testReadOnlyDefaultsAndStableWeeklyQuestion
    /// @brief      Verify read only defaults and stable weekly question
    /// @details    Checks that `doc.invitationsEnabled` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testReadOnlyDefaultsAndStableWeeklyQuestion() throws
    {
        let defaults = suite()
        let doc = try PersonalReflectionStore.load(from: defaults)
        XCTAssertTrue(doc.invitationsEnabled)
        XCTAssertNil(defaults.object(forKey: PersonalReflectionStore.key))
        XCTAssertEqual(PersonalReflectionStore.question(in: doc, at: date(7), calendar: calendar),
                       PersonalReflectionStore.question(in: doc, at: date(13), calendar: calendar))
        XCTAssertNotEqual(PersonalReflectionStore.question(in: doc, at: date(13), calendar: calendar),
                          PersonalReflectionStore.question(in: doc, at: date(14), calendar: calendar))
    }


    ///
    /// @fcn        PersonalReflectionTests.testNotNowRestsOnlyForTheLocalDayAndOffRetainsHistory
    /// @brief      Verify not now rests only for the local day and off retains history
    /// @details    Checks `PersonalReflectionStore.shouldInvite` and `doc.entries.count` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNotNowRestsOnlyForTheLocalDayAndOffRetainsHistory() throws
    {
        var doc = PersonalReflectionDocument()
        doc.entries = [entry()]
        doc.dismissedDay = PersonalReflectionStore.dayKey(date(11), calendar: calendar)
        XCTAssertFalse(PersonalReflectionStore.shouldInvite(doc, at: date(11, hour: 23), calendar: calendar))
        XCTAssertTrue(PersonalReflectionStore.shouldInvite(doc, at: date(12, hour: 0), calendar: calendar))
        doc.invitationsEnabled = false
        XCTAssertFalse(PersonalReflectionStore.shouldInvite(doc, at: date(14), calendar: calendar))
        XCTAssertEqual(doc.entries.count, 1)
    }


    ///
    /// @fcn        PersonalReflectionTests.testAnswerRestsUntilNextWeekWithoutBacklog
    /// @brief      Verify answer rests until next week without backlog
    /// @details    Checks that `doc.entries.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testAnswerRestsUntilNextWeekWithoutBacklog()
    {
        var doc = PersonalReflectionDocument()
        doc.lastAnsweredWeek = PersonalReflectionStore.weekKey(date(11), calendar: calendar)
        XCTAssertFalse(PersonalReflectionStore.shouldInvite(doc, at: date(13), calendar: calendar))
        XCTAssertTrue(PersonalReflectionStore.shouldInvite(doc, at: date(14), calendar: calendar))
        XCTAssertTrue(PersonalReflectionStore.shouldInvite(doc, at: date(28), calendar: calendar))
        XCTAssertTrue(doc.entries.isEmpty)
    }


    ///
    /// @fcn        PersonalReflectionTests.testAnotherQuestionPersistsUntilWeekRollsOver
    /// @brief      Verify another question persists until week rolls over
    /// @details    Checks `PersonalReflectionStore.question` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testAnotherQuestionPersistsUntilWeekRollsOver() throws
    {
        let defaults = suite(); let original = try PersonalReflectionStore.load(from: defaults)
        var doc = original
        let first = PersonalReflectionStore.question(in: doc, at: date(11), calendar: calendar)
        PersonalReflectionStore.chooseAnother(&doc, at: date(11), calendar: calendar)
        try PersonalReflectionStore.save(doc, replacing: original, to: defaults)
        let loaded = try PersonalReflectionStore.load(from: defaults)
        XCTAssertNotEqual(PersonalReflectionStore.question(in: loaded, at: date(11), calendar: calendar), first)
        XCTAssertEqual(PersonalReflectionStore.question(in: loaded, at: date(14), calendar: calendar),
                       PersonalReflectionStore.question(in: .init(), at: date(14), calendar: calendar))
    }


    ///
    /// @fcn        PersonalReflectionTests.testSaveEditFeedbackAndDeleteRetainOriginalQuestionAndDate
    /// @brief      Verify save edit feedback and delete retain original question and date
    /// @details    Checks that `after.entries.isEmpty` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSaveEditFeedbackAndDeleteRetainOriginalQuestionAndDate() throws
    {
        let defaults = suite(); let proposed = entry()
        let saved = try PersonalReflectionStore.saveEntry(proposed, replacing: nil, at: date(11), to: defaults)
        XCTAssertEqual(saved.response, "Listen without rushing")
        var edited = saved; edited.response = "Ask, then listen"; edited.feedback = .helpful
        let updated = try PersonalReflectionStore.saveEntry(edited, replacing: saved, at: date(12), to: defaults)
        let doc = try PersonalReflectionStore.load(from: defaults)
        XCTAssertEqual(doc.entries, [updated]); XCTAssertEqual(updated.question, proposed.question)
        XCTAssertEqual(updated.createdAt, proposed.createdAt); XCTAssertEqual(updated.feedback, .helpful)
        try PersonalReflectionStore.deleteEntry(updated, from: defaults)
        let after = try PersonalReflectionStore.load(from: defaults)
        XCTAssertTrue(after.entries.isEmpty); XCTAssertEqual(after.lastAnsweredWeek, doc.lastAnsweredWeek)
    }


    ///
    /// @fcn        PersonalReflectionTests.testStaleEditsDeletionAndSettingsCannotOverwriteSavedWords
    /// @brief      Verify stale edits deletion and settings cannot overwrite saved words
    /// @details    Checks `PersonalReflectionStore.saveEntry`,
    ///             `PersonalReflectionStore.deleteEntry` and `PersonalReflectionStore.save` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testStaleEditsDeletionAndSettingsCannotOverwriteSavedWords() throws
    {
        let defaults = suite(); let old = try PersonalReflectionStore.load(from: defaults)
        let saved = try PersonalReflectionStore.saveEntry(entry(), replacing: nil, to: defaults)
        var changed = saved; changed.response = "A changed thought"
        _ = try PersonalReflectionStore.saveEntry(changed, replacing: saved, to: defaults)
        XCTAssertThrowsError(try PersonalReflectionStore.saveEntry(saved, replacing: saved, to: defaults))
        XCTAssertThrowsError(try PersonalReflectionStore.deleteEntry(saved, from: defaults))
        var stale = old; stale.invitationsEnabled = false
        XCTAssertThrowsError(try PersonalReflectionStore.save(stale, replacing: old, to: defaults))
    }


    ///
    /// @fcn        PersonalReflectionTests.testCorruptAndFutureStoresAreRetainedAndBlankResponsesRejected
    /// @brief      Verify corrupt and future stores are retained and blank responses rejected
    /// @details    Checks `PersonalReflectionStore.load`, `defaults.data` and
    ///             `PersonalReflectionStore.saveEntry` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCorruptAndFutureStoresAreRetainedAndBlankResponsesRejected() throws
    {
        let defaults = suite(); let bad = Data("not JSON".utf8)
        defaults.set(bad, forKey: PersonalReflectionStore.key)
        XCTAssertThrowsError(try PersonalReflectionStore.load(from: defaults))
        XCTAssertEqual(defaults.data(forKey: PersonalReflectionStore.key), bad)
        defaults.removeObject(forKey: PersonalReflectionStore.key)
        var future = PersonalReflectionDocument(); future.version = 9
        defaults.set(try JSONEncoder().encode(future), forKey: PersonalReflectionStore.key)
        XCTAssertThrowsError(try PersonalReflectionStore.load(from: defaults))
        defaults.removeObject(forKey: PersonalReflectionStore.key)
        var blank = entry(); blank.response = " \n "
        XCTAssertThrowsError(try PersonalReflectionStore.saveEntry(blank, replacing: nil, to: defaults))
        XCTAssertNil(defaults.object(forKey: PersonalReflectionStore.key))
    }


    ///
    /// @fcn        PersonalReflectionTests.testQuestionCollectionHasStableDistinctIDsAndNativeScreensRenderWithoutWriting
    /// @brief      Verify question collection has stable distinct I ds and native screens render
    ///             without writing
    /// @details    Checks `UserDefaults.standard.data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testQuestionCollectionHasStableDistinctIDsAndNativeScreensRenderWithoutWriting() async throws
    {
        XCTAssertEqual(Set(PersonalReflectionQuestion.all.map(\.id)).count, 12)
        let before = UserDefaults.standard.object(forKey: PersonalReflectionStore.key) as? Data
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        for (index, view) in [AnyView(PersonalReflectionPanel()), AnyView(PersonalReflectionEditor(question: PersonalReflectionQuestion.all[0])), AnyView(PersonalReflectionHistory()), AnyView(PersonalReflectionSettings())].enumerated()
        {
            window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
            window.rootViewController = UIHostingController(rootView: view); window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            let attachment = XCTAttachment(image: image); attachment.name = "Personal reflection \(index)"; attachment.lifetime = .keepAlways; add(attachment)
        }
        XCTAssertEqual(UserDefaults.standard.data(forKey: PersonalReflectionStore.key), before)
    }
}
