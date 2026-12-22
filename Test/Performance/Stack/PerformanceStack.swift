import XCTest
@testable import Plenact

/// Check each sample against both the thread allocation and the affected iPhone's budget.
enum StackBudget {
    static func verify(_ bytes: Int, file: StaticString = #filePath, line: UInt = #line) {
        let capacity = min(pthread_get_stacksize_np(pthread_self()), 1008 * 1024)
        XCTAssertGreaterThan(bytes, 0, file: file, line: line)
        XCTAssertLessThanOrEqual(bytes, capacity * 3 / 4, file: file, line: line)
    }
}

@MainActor
final class PerformanceStackTests: XCTestCase {
    func testRoutineAndLinkedSteps() throws {
        let fixture = PerformanceFixture()
        let template = try XCTUnwrap(PlanningRoutineLibrary.seeded.templates.first {
            $0.id == PlanningRoutineLibrary.jmrID
        })
        let empty = DatedPlanningWeek.make(for: fixture.day, calendar: fixture.calendar)
        for _ in 0..<PerformanceFixture.level.cycles {
            let week = try PlanningTemplateApplication.apply(template, to: empty, date: fixture.day,
                calendar: fixture.calendar, mode: .add, now: fixture.day)
            XCTAssertFalse(week.collection.lists.allSatisfy { $0.cards.isEmpty })
        }
        let owner = empty.collection.id
        let length = PerformanceFixture.level == .quick ? 100 : 1000
        var chain = fixture.cards(length)
        for i in chain.indices.dropLast() {
            let step = KanbanChecklistItem(title: "Next", content: .linkedCard(cardID: chain[i+1].id))
            chain[i].checklists = [KanbanChecklist(title: "Steps", style: .steps, items: [step])]
        }
        let sources = chain.map {
            PlanningSearchResult(weekKey: nil, collectionID: owner, collectionTitle: "Synthetic",
                listID: 1, listTitle: "Monday", card: $0)
        }
        let graph = StepWorkspaceCache().graph(owner: owner, cardID: length, sources: sources, overrides: [:])
        XCTAssertEqual(graph.parents.map(\.card.id), [length - 1])
        XCTAssertEqual(graph.excluded.count, length)
    }
}
