import XCTest
import Darwin
@testable import Plenact

enum PerformanceLevel: String {
    case quick, nightly, weekly, endurance, limits
    var sizes: [Int] {
        switch self {
        case .quick: [100]
        case .nightly, .endurance: [100, 1000]
        case .weekly: [100, 1000, 5000, 10000]
        case .limits: [100, 1000, 5000, 10000, 25000, 50000, 100000]
        }
    }
    var cycles: Int {
        switch self {
        case .quick: 1
        case .nightly: 3
        case .weekly, .limits: 5
        case .endurance: 10
        }
    }
    var transitions: Int {
        switch self {
        case .quick: 2
        case .nightly: 10
        case .weekly, .limits: 50
        case .endurance: 500
        }
    }
}

@MainActor
struct PerformanceFixture {
    static var level: PerformanceLevel {
        #if targetEnvironment(simulator)
        return PerformanceLevel(rawValue: ProcessInfo.processInfo.environment["PLENACT_PERF_LEVEL"] ?? "") ?? .quick
        #else
        return .quick
        #endif
    }
    let day = Date(timeIntervalSince1970: 1792411200)
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Chicago")!
        value.firstWeekday = 2
        return value
    }

    func uuid(_ id: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", id))!
    }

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

    func document(_ cards: [KanbanCard]) -> PlanningCalendarDocument {
        var week = DatedPlanningWeek.make(for: day, calendar: calendar)
        week.collection.lists[0].cards = cards
        return PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 2, weeks: [week])
    }

    /// One line per observation, including partial evidence if a later phase fails.
    static func measure<T>(_ name: String, _ count: Int, _ work: () throws -> T) rethrows -> T {
        let memory = resident()
        let cpu = cpuSeconds()
        let start = ProcessInfo.processInfo.systemUptime
        defer {
            let ms = (ProcessInfo.processInfo.systemUptime - start) * 1000
            let cpuMS = (cpuSeconds() - cpu) * 1000
            print("PLPERF \(level.rawValue) \(name) \(count) \(ms) \(cpuMS) \(memory) \(resident())")
        }
        return try work()
    }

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

    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
}
