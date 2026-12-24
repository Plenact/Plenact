// -------------------------------------------------------------------------------------------------
// @file       RandomizedRelocationTests.swift
// @brief      Randomized relocation tests
// @details    Tracks item ownership across 5,000 moves per seed between Week and Library lists
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

extension ScheduleRelocationTests {
    ///
    /// @fcn        ScheduleRelocationTests.testSeededScheduleRelocations
    /// @brief      Verify seeded schedule relocations
    /// @details    Uses five fixed seeds and checks ownership independently after each move between
    ///             Week and Library lists
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSeededScheduleRelocations() throws {
        let samples = try formats.flatMap { try schedules($0) }.enumerated().map {
            $0.element.replacingLocation(id: 100 + $0.offset, listTitle: "Tuesday")
        }
        for seed: UInt64 in [17, 2026, 4157, 8128, 9901] {
            var state = seed

            ///
            /// @fcn        ScheduleRelocationTests.testSeededScheduleRelocations.pick(_:)
            /// @brief      Resolve pick
            /// @details    Sets `state` before returning
            ///
            /// @param[in]  count  Count (Int)
            ///
            /// @return     (Int) pick
            ///
            func pick(_ count: Int) -> Int {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                return Int((state >> 32) % UInt64(count))
            }


            var week = [KanbanList(id: 10, title: "Tuesday", cards: samples)]
            var saved = Set(samples.filter { $0.id.isMultiple(of: 2) }.map(\.id))
            var library = [PersonalCollection(title: "Reading", kind: .list),
                           PersonalCollection(title: "Projects", kind: .board),
                           DefaultListTutorial.makeStarter(title: BrewSpace.title)]
            for key in ["2026-11-24", "2027-01-05"] {
                library.append(DatedPlanningWeek.make(for: try day(key), calendar: calendar).collection)
            }
            // Index zero is the live Week. Track ownership independently of the returned Card.
            var locations = Array(repeating: 0, count: samples.count)
            for step in 1...5000 {
                let index = pick(samples.count), original = samples[index]
                let from = locations[index]
                let to = (from + 1 + pick(library.count)) % (library.count + 1)
                let source = from == 0 ? nil : library[from - 1].id
                let target = to == 0 ? nil : library[to - 1]
                let lists = target?.lists ?? week
                let list = lists[pick(lists.count)]
                let trace = "seed \(seed), step \(step), item \(original.id), \(from) -> \(to)"
                let current = from == 0 ? week : library[from - 1].lists
                let live = try XCTUnwrap(current.flatMap(\.cards).first { $0.id == original.id }, trace)
                let destination = CardMoveDestination(collectionID: target?.id,
                    listID: list.id, title: list.title, group: "Plans")
                do {
                    try CrossBoardCardMovement.move(live, from: source, to: destination,
                        week: &week, collections: &library, saved: &saved)
                } catch { return XCTFail("\(trace) \(error)") }
                locations[index] = to
                let actual = to == 0 ? week : library[to - 1].lists
                let item = try XCTUnwrap(actual.first { $0.id == list.id }?.cards.first {
                    $0.id == original.id
                }, trace)
                guard item.startSchedule == original.startSchedule, item.finishSchedule == original.finishSchedule,
                      item.planReminder == original.planReminder, item.presentation == original.presentation,
                      item.createdAt == original.createdAt else { return XCTFail(trace) }
                for route in 0...library.count {
                    let ids = (route == 0 ? week : library[route - 1].lists).flatMap(\.cards).map(\.id)
                    let bookmarks = route == 0 ? saved : library[route - 1].savedCardIDs
                    let expected = samples.indices.filter { locations[$0] == route }.map { samples[$0].id }
                    guard ids.sorted() == expected, bookmarks == Set(expected.filter { $0.isMultiple(of: 2) })
                    else { return XCTFail("\(trace), owner \(route)") }
                }
            }
        }
    }
}
