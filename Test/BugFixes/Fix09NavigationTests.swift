// -------------------------------------------------------------------------------------------------
// @file       Fix09NavigationTests.swift
// @brief      Navigation tests
// @details    Checks that dismissing one request leaves unrelated navigation requests intact
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

///
/// Fix09 navigation tests
///
/// @section    Purpose
///     Exercise fix09 navigation with
///     `testIndependentRequestsSurviveAndDismissalCancelsOnlyItsOwnRequest`
///
@MainActor
final class Fix09NavigationTests: XCTestCase {
    ///
    /// @fcn        Fix09NavigationTests.testIndependentRequestsSurviveAndDismissalCancelsOnlyItsOwnRequest
    /// @brief      Verify independent requests survive and dismissal cancels only its own request
    /// @details    Checks `opened.sorted` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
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
