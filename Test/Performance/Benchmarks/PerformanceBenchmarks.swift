// -------------------------------------------------------------------------------------------------
// @file       PerformanceBenchmarks.swift
// @brief      Planning workspace benchmarks
// @details    Measures operations at different workspace sizes using synthetic data
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

///
/// Performance benchmarks tests
///
/// @section    Purpose
///     Exercise performance benchmarks with `testWorkspaceScaling`
///
@MainActor
final class PerformanceBenchmarksTests: XCTestCase {
    ///
    /// @fcn        PerformanceBenchmarksTests.testWorkspaceScaling
    /// @brief      Verify workspace scaling
    /// @details    Checks `matches.compactMap`, `events.count` and `rescheduled.count` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testWorkspaceScaling() throws {
        let days = min(3650, PerformanceFixture.level.sizes.last ?? 100)
        try autoreleasepool {
            let fixture = PerformanceFixture()
            var book = StrikeBook()
            for offset in 0..<days {
                let date = try XCTUnwrap(fixture.calendar.date(byAdding: .day, value: -offset, to: fixture.day))
                book.days[PlanningDate.key(date, calendar: fixture.calendar)] = (1...8).map {
                    StrikeObjective(title: "Objective \($0)", importance: 2, outcome: .completed)
                }
            }
            XCTAssertEqual(book.days.count, days)
            let encoded = try PerformanceFixture.measure("strikeEncode", days) { try JSONEncoder().encode(book) }
            print("PLBYTES strikeDays \(days) \(encoded.count)")
            let restored = try PerformanceFixture.measure("strikeDecode", days) {
                try JSONDecoder().decode(StrikeBook.self, from: encoded)
            }
            XCTAssertTrue(restored == book, "Strike history changed")
        }
        let attributes = try FileManager.default.attributesOfFileSystem(forPath: NSTemporaryDirectory())
        let free = try XCTUnwrap(attributes[.systemFreeSize] as? NSNumber)
        print("PLFREE \(free.uint64Value)")
        for count in PerformanceFixture.level.sizes {
            try autoreleasepool {
                print("PLBEGIN scale \(count)")
                let fixture = PerformanceFixture()
                let rows = PerformanceFixture.measure("generate", count) { fixture.cards(count) }
                let document = fixture.document(rows)
                let lists = document.weeks[0].collection.lists
                let matches = PerformanceFixture.measure("search", count) {
                    TodaySearchIndex.results(query: "FindMe", scope: .all, lists: lists, library: .starter)
                }
                XCTAssertEqual(matches.compactMap(\.cardID), [count])
                let ordered = PerformanceFixture.measure("sort", count) {
                    DayListTimeOrder.cards(rows, calendar: fixture.calendar)
                }
                XCTAssertEqual(Set(ordered.map(\.id)), Set(1...count))
                var preferences = PlanReminderPreferences()
                preferences.enabled = true
                preferences.includesNotes = true
                let events = PerformanceFixture.measure("reminders", count) {
                    PlanReminderPlanner.events(items: PlanReminderPlanner.items(document: document, library: []),
                        preferences: preferences, now: fixture.day, calendar: fixture.calendar)
                }
                XCTAssertEqual(events.count, count / 5)
                XCTAssertEqual(Set(events.map(\.id)).count, events.count)
                var shifted = rows
                PerformanceFixture.measure("reschedule", count) {
                    for i in stride(from: 9, to: count, by: 10) {
                        shifted[i].startDate = shifted[i].startDate?.addingTimeInterval(300)
                        shifted[i].dueDate = shifted[i].dueDate?.addingTimeInterval(300)
                    }
                }
                let rescheduled = PlanReminderPlanner.events(
                    items: PlanReminderPlanner.items(document: fixture.document(shifted), library: []),
                    preferences: preferences, now: fixture.day, calendar: fixture.calendar)
                XCTAssertEqual(rescheduled.count, events.count)
                XCTAssertTrue(zip(events, rescheduled).allSatisfy { $1.date.timeIntervalSince($0.date) == 300 })
                let data = try PerformanceFixture.measure("encode", count) { try JSONEncoder().encode(document) }
                print("PLBYTES calendar \(count) \(data.count)")
                let restored = try PerformanceFixture.measure("decode", count) {
                    try JSONDecoder().decode(PlanningCalendarDocument.self, from: data)
                }
                XCTAssertTrue(restored == document, "Workspace changed at \(count) rows")
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: folder) }
                let file = folder.appendingPathComponent("calendar.json")
                try PerformanceFixture.measure("atomicWrite", count) { try data.write(to: file, options: .atomic) }
                let read = try PerformanceFixture.measure("read", count) { try Data(contentsOf: file) }
                XCTAssertTrue(read == data)
                print("PLDONE scale \(count)")
            }
        }
    }
}
