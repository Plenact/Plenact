import XCTest
@testable import Plenact

@MainActor
final class Fix09NavigationTests: XCTestCase {
    func testIndependentRequestsSurviveAndDismissalCancelsOnlyItsOwnRequest() async throws {
        let first = ListSwipeNavigation(), second = ListSwipeNavigation(), dismissed = ListSwipeNavigation()
        var opened: [String] = []
        first.perform { opened.append("old") }
        second.perform { opened.append("second") }
        first.perform { opened.append("first") }
        dismissed.perform { opened.append("dismissed") }
        dismissed.cancel()
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(opened.sorted(), ["first", "second"])
    }
}
