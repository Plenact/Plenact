// -------------------------------------------------------------------------------------------------
// @file       PerformanceFixture.swift
// @brief      Synthetic planning workloads
// @details    Configures test scale and builds repeatable collections of Cards
//
// -------------------------------------------------------------------------------------------------

import XCTest
import Darwin
import os
@testable import Plenact

///
/// Performance level
///
/// @section    Purpose
///     Select the scale and duration of the synthetic workload
///
enum PerformanceLevel: String {
    case quick, nightly, weekly, endurance, limits

    ///
    /// @fcn        PerformanceLevel.sizes
    /// @brief      Resolve sizes for PerformanceLevel
    /// @details    Maps each case to its sizes, including `quick`, `nightly` and `weekly`
    ///
    /// @return     ([Int]) sizes
    ///
    var sizes: [Int] {
        switch self {
        case .quick: [100]
        case .nightly, .endurance: [100, 1000]
        case .weekly: [100, 1000, 5000, 10000]
        case .limits: [100, 1000, 5000, 10000, 25000, 50000, 100000]
        }
    }

    ///
    /// @fcn        PerformanceLevel.cycles
    /// @brief      Resolve cycles for PerformanceLevel
    /// @details    Maps each case to its cycles, including `quick`, `nightly` and `weekly`
    ///
    /// @return     (Int) cycles
    ///
    var cycles: Int {
        switch self {
        case .quick: 1
        case .nightly: 3
        case .weekly, .limits: 5
        case .endurance: 10
        }
    }

    ///
    /// @fcn        PerformanceLevel.transitions
    /// @brief      Resolve transitions for PerformanceLevel
    /// @details    Maps each case to its transitions, including `quick`, `nightly` and `weekly`
    ///
    /// @return     (Int) transitions
    ///
    var transitions: Int {
        switch self {
        case .quick: 2
        case .nightly: 10
        case .weekly, .limits: 50
        case .endurance: 500
        }
    }
}

///
/// Performance fixture
///
/// @section    Purpose
///     Supply repeatable sample items for performance and integrity checks
///
@MainActor
struct PerformanceFixture {
    ///
    /// @fcn        PerformanceFixture.level
    /// @brief      Resolve level for PerformanceFixture
    /// @details    Uses `targetEnvironment` and `PerformanceLevel`
    ///
    /// @return     (PerformanceLevel) level
    ///
    static var level: PerformanceLevel {
        #if targetEnvironment(simulator)
        return PerformanceLevel(rawValue: ProcessInfo.processInfo.environment["PLENACT_PERF_LEVEL"] ?? "") ?? .quick
        #else
        return .quick
        #endif
    }
    let day = Date(timeIntervalSince1970: 1792411200)

    ///
    /// @fcn        PerformanceFixture.calendar
    /// @brief      Resolve calendar for PerformanceFixture
    /// @details    Sets `value`, `value.timeZone` and `value.firstWeekday` before returning
    ///
    /// @return     (Calendar) calendar
    ///
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Chicago")!
        value.firstWeekday = 2
        return value
    }

    ///
    /// @fcn        PerformanceFixture.uuid(_:)
    /// @brief      Resolve uuid for PerformanceFixture
    /// @details    Uses `UUID` and `String`
    ///
    /// @param[in]  id  Identifier of the target
    ///
    /// @return     (UUID) uuid
    ///
    func uuid(_ id: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", id))!
    }


    ///
    /// @fcn        PerformanceFixture.cards(_:)
    /// @brief      Resolve cards for PerformanceFixture
    /// @details    Uses `id.isMultiple`, `day.addingTimeInterval` and `start.addingTimeInterval`
    ///
    /// @param[in]  count  Count (Int)
    ///
    /// @return     ([KanbanCard]) cards
    ///
    func cards(_ count: Int) -> [KanbanCard] {
        (1...count).map { id in
            var card = KanbanCard(id: id, word: id == count ? "FindMe 🌱" : "Task \(id)",
                listTitle: "Monday", checklists: [], descriptionOverride: "Review café notes",
                presentation: id.isMultiple(of: 3) ? .note : .card, createdAt: day)
            if id % 10 == 1 && id < count {
                let step = KanbanChecklistItem(id: uuid(id), title: "Next", content: .linkedCard(cardID: id + 1))
                card.checklists = [KanbanChecklist(id: uuid(id + count), title: "Steps", style: .steps, items: [step])]
            }
            if id.isMultiple(of: 10) {
                let start = day.addingTimeInterval(Double(3600 + id % 60 * 60))
                var reminder = PlanItemReminder(mode: .notification)
                reminder.startReminderMinutes = [0, 15]
                var schedule = QuickCaptureSchedule(start: start, stop: start.addingTimeInterval(7200),
                    includesTime: true, planReminder: reminder)
                schedule.startIntent.expected = true
                schedule.apply(to: &card, calendar: calendar)
            } else if id % 10 == 4 {
                card.isTitleChecked = true
                card.completionEvents = [ItemCompletionEvent(id: uuid(id + 2 * count), completedAt: day)]
            }
            return card
        }
    }


    ///
    /// @fcn        PerformanceFixture.document(_:)
    /// @brief      Resolve document for PerformanceFixture
    /// @details    Uses `DatedPlanningWeek.make`
    ///
    /// @param[in]  cards  Cards ([KanbanCard])
    ///
    /// @return     (PlanningCalendarDocument) document
    ///
    func document(_ cards: [KanbanCard]) -> PlanningCalendarDocument {
        var week = DatedPlanningWeek.make(for: day, calendar: calendar)
        week.collection.lists[0].cards = cards
        return PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
    }


    ///
    /// @fcn        PerformanceFixture.measure(_:_:_:)
    /// @brief      One line per observation, including partial evidence if a later phase fails
    /// @details    Sets `memory`, `cpu` and `start` before returning
    ///
    /// @param[in]  name   Name to use
    /// @param[in]  count  Count (Int)
    /// @param[in]  work   Callback for work
    ///
    /// @return     (T) measure
    ///
    /// @throws     Propagates errors from the throwing calls in measure
    ///
    static func measure<T>(_ name: String, _ count: Int, _ work: () throws -> T) rethrows -> T {
        checkpoint(name, count, "before")
        let memory = resident()
        let cpu = cpuSeconds()
        let start = ProcessInfo.processInfo.systemUptime
        defer {
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
            let cpuMS = (cpuSeconds() - cpu) * 1000
            checkpoint(name, count, "after")
            print("PLPERF \(level.rawValue) \(name) \(count) \(ms) \(cpuMS) \(memory) \(resident())")
        }
        return try work()
    }


    ///
    /// @fcn        PerformanceFixture.checkpoint(_:_:_:)
    /// @brief      Sample task footprint and device memory headroom outside timed operations
    /// @details    A simulator has no comparable iOS process allowance
    ///
    /// @param[in]  name    Synthetic workload
    /// @param[in]  count   Workload size
    /// @param[in]  phase   Sampling boundary
    ///
    /// @return     (Void) Writes a resource observation to the test log
    ///
    static func checkpoint(_ name: String, _ count: Int, _ phase: String) {
        var info = task_vm_info_data_t()
        var words = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(words)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &words)
            }
        }
        XCTAssertEqual(result, KERN_SUCCESS)
        XCTAssertGreaterThan(info.phys_footprint, 0)
        #if targetEnvironment(simulator)
        let available = -1
        #else
        let available = os_proc_available_memory()
        #endif
        print("PLRESOURCE \(name) \(count) \(phase) \(info.phys_footprint) \(available)")
    }


    ///
    /// @fcn        PerformanceFixture.resident
    /// @brief      Resolve resident for PerformanceFixture
    /// @details    Uses `MemoryLayout.size`
    ///
    /// @return     (UInt64) resident
    ///
    static func resident() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : 0
    }


    ///
    /// @fcn        PerformanceFixture.cpuSeconds
    /// @brief      Resolve cpu seconds for PerformanceFixture
    /// @details    Sets `usage` before returning
    ///
    /// @return     (Double) cpu seconds
    ///
    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
}
