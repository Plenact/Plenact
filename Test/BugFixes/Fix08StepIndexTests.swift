// -------------------------------------------------------------------------------------------------
// @file       Fix08StepIndexTests.swift
// @brief      Step index tests
// @details    Tracks source builds during repeated step rendering
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

///
/// Fix08 step index tests
///
/// @section    Purpose
///     Exercise fix08 step index with `testRepeatedStepRendering`
///
final class Fix08StepIndexTests: XCTestCase {
    ///
    /// @fcn        Fix08StepIndexTests.testRepeatedStepRendering
    /// @brief      Verify repeated step rendering
    /// @details    Checks `graph.parents.map`, `graph.excluded.count` and `builds` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    @MainActor
    func testRepeatedStepRendering() {
        let owner = UUID()
        for size in [80, 500, 2000] {
            let sources = (0..<size).map { number in
                let item = KanbanChecklistItem(title: "Step", content: .linkedCard(cardID: number + 1))
                let group = KanbanChecklist(title: "Steps", style: .steps, items: [item])
                let card = KanbanCard(id: number, word: "Test", listTitle: "List", checklists: [group])
                return PlanningSearchResult(weekKey: nil, collectionID: owner, collectionTitle: "Test",
                                             listID: 1, listTitle: "List", card: card)
            }
            let cache = StepWorkspaceCache()
            var builds = 0

            ///
            /// @fcn        Fix08StepIndexTests.testRepeatedStepRendering.load
            /// @brief      Load
            /// @details    Counts source builds before returning the test records
            ///
            /// @return     ([PlanningSearchResult]) load
            ///
            func load() -> [PlanningSearchResult] { builds += 1; return sources }


            let start = ContinuousClock.now
            for _ in 0..<10 {
                let graph = cache.graph(owner: owner, cardID: 1, sources: load(), overrides: [:])
                XCTAssertEqual(graph.parents.map(\.card.id), [0])
                XCTAssertEqual(graph.excluded.count, 2)
            }
            XCTAssertEqual(builds, 1)
            print("Step index x10", size, ContinuousClock.now - start)
        }
    }
}
