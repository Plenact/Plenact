// -------------------------------------------------------------------------------------------------
// @file       PersistenceWriteTests.swift
// @brief      Verified preference writes and planning-store rollback regression coverage
// @details    Uses isolated preference suites and injected write failures; never reads user data
//
// -------------------------------------------------------------------------------------------------
@testable import Plenact
import Foundation
import XCTest


///
/// Verified write test defaults
///
/// @section    Purpose
///     Inject synchronization and readback failures without replacing normal preference storage
///
@MainActor
private final class VerifiedWriteTestDefaults: UserDefaults
{
    var acceptsSynchronization = true
    var corruptsNextDataWrite = false

    ///
    /// @fcn        VerifiedWriteTestDefaults.synchronize
    /// @brief      Reject synchronization only while a fixture requests it
    /// @details    Evaluates `acceptsSynchronization && super.synchronize()`
    ///
    /// @return     (Bool) True when synchronization is enabled and the underlying store accepts it
    ///
    override func synchronize() -> Bool
    {
        acceptsSynchronization && super.synchronize()
    }


    ///
    /// @fcn        VerifiedWriteTestDefaults.set(_:forKey:)
    /// @brief      Corrupt one candidate Data write while allowing rollback to use the real store
    /// @details    Uses `super.set`
    ///
    /// @param[in]  value        Candidate property-list value
    /// @param[in]  defaultName  Preference key under test
    ///
    /// @return     (Void) No return value
    ///
    override func set(_ value: Any?, forKey defaultName: String)
    {
        if corruptsNextDataWrite, value is Data
        {
            corruptsNextDataWrite = false
            super.set(Data("mismatched readback".utf8), forKey: defaultName)
        }
        else
        {
            super.set(value, forKey: defaultName)
        }
    }
}


/// @section Purpose
///     Verify rollback and each planning store's unchanged failure contract
extension PlenactBoardDocumentTests
{
    ///
    /// @fcn        PlenactBoardDocumentTests.testVerifiedPreferenceWriteRestoresExactPreviousValue
    /// @brief      A failed synchronization restores arbitrary prior values and removes new keys
    /// @details    Checks `VerifiedPreferenceWrite.save`, `defaults.string` and `defaults.object`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference-suite creation fails
    ///
    @MainActor
    func testVerifiedPreferenceWriteRestoresExactPreviousValue() throws
    {
        let suite = "Plenact.VerifiedWrite." + UUID().uuidString
        let defaults = try XCTUnwrap(VerifiedWriteTestDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let candidate = Data("candidate".utf8)
        defaults.set("retained non-Data value", forKey: "existing")
        defaults.set("unrelated", forKey: "other")
        defaults.acceptsSynchronization = false

        XCTAssertFalse(VerifiedPreferenceWrite.save(candidate, forKey: "existing", to: defaults))
        XCTAssertEqual(defaults.string(forKey: "existing"), "retained non-Data value")
        XCTAssertFalse(VerifiedPreferenceWrite.save(candidate, forKey: "new", to: defaults))
        XCTAssertNil(defaults.object(forKey: "new"))
        XCTAssertEqual(defaults.string(forKey: "other"), "unrelated")
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testVerifiedPreferenceWriteRejectsMismatchedReadbackAndAllowsRetry
    /// @brief      A changed readback cannot report success, and a later valid write succeeds
    /// @details    Checks `VerifiedPreferenceWrite.save`, `defaults.data` and `defaults.object`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference-suite creation fails
    ///
    @MainActor
    func testVerifiedPreferenceWriteRejectsMismatchedReadbackAndAllowsRetry() throws
    {
        let suite = "Plenact.VerifiedReadback." + UUID().uuidString
        let defaults = try XCTUnwrap(VerifiedWriteTestDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = Data("original".utf8)
        let candidate = Data("candidate".utf8)
        defaults.set(original, forKey: "existing")
        defaults.corruptsNextDataWrite = true
        XCTAssertFalse(VerifiedPreferenceWrite.save(candidate, forKey: "existing", to: defaults))
        XCTAssertEqual(defaults.data(forKey: "existing"), original)

        defaults.corruptsNextDataWrite = true
        XCTAssertFalse(VerifiedPreferenceWrite.save(candidate, forKey: "new", to: defaults))
        XCTAssertNil(defaults.object(forKey: "new"))
        XCTAssertTrue(VerifiedPreferenceWrite.save(candidate, forKey: "existing", to: defaults))
        XCTAssertEqual(defaults.data(forKey: "existing"), candidate)
    }


    ///
    /// @fcn        PlenactBoardDocumentTests.testPlanningStoresRetainWriteErrorsAndOriginalDocuments
    /// @brief      All three stores restore failed initial/updated writes and keep their public
    ///             error
    /// @details    Checks `save` and `defaults.data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture construction or accepted baseline persistence fails
    ///
    @MainActor
    func testPlanningStoresRetainWriteErrorsAndOriginalDocuments() throws
    {
        let suite = "Plenact.PlanningWrite." + UUID().uuidString
        let defaults = try XCTUnwrap(VerifiedWriteTestDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        let day = try XCTUnwrap(PlanningDate.date("2026-12-07", calendar: calendar))
        let end = try XCTUnwrap(calendar.date(byAdding: .day, value: 6, to: day))
        var daily = DailyPlan(date: day, calendar: calendar)
        var weekly = WeeklyReviewRecord(date: day, calendar: calendar)
        var periodic = PeriodicReviewRecord(title: "A useful week", start: day,
                                            end: end, calendar: calendar)

        ///
        /// @fcn        PlenactBoardDocumentTests.testPlanningStoresRetainWriteErrorsAndOriginalDocuments.rejected(_:_:)
        /// @brief      Require the unchanged write error and byte-for-byte preservation of the key
        /// @details    Uses `defaults.data`
        ///
        /// @param[in]  key   Store key being saved
        /// @param[in]  save  Store-specific checked operation
        ///
        /// @return     (Void) No return value
        ///
        func rejected(_ key: String, _ save: () throws -> Void)
        {
            let before = defaults.data(forKey: key)
            XCTAssertThrowsError(try save()) { error in
                guard case DailyPlanStore.Failure.write = error else
                {
                    XCTFail("Expected planning write failure, received \(error)")
                    return
                }
            }
            XCTAssertEqual(defaults.data(forKey: key), before)
        }


        defaults.acceptsSynchronization = false
        rejected(DailyPlanStore.key) {
            _ = try DailyPlanStore.save(daily, replacing: nil, to: defaults)
        }
        rejected(WeeklyReviewStore.key) {
            _ = try WeeklyReviewStore.save(weekly, replacing: nil, to: defaults)
        }
        rejected(PeriodicReviewStore.key) {
            _ = try PeriodicReviewStore.save(periodic, replacing: nil, to: defaults)
        }
        defaults.acceptsSynchronization = true
        let savedDaily = try DailyPlanStore.save(daily, replacing: nil, to: defaults)
        let savedWeekly = try WeeklyReviewStore.save(weekly, replacing: nil, to: defaults)
        let savedPeriodic = try PeriodicReviewStore.save(periodic, replacing: nil, to: defaults)
        daily.intention = "A revised intention"
        weekly.highlights = "A revised reflection"
        periodic.title = "A revised period"
        defaults.acceptsSynchronization = false
        rejected(DailyPlanStore.key) {
            _ = try DailyPlanStore.save(daily, replacing: savedDaily, to: defaults)
        }
        rejected(WeeklyReviewStore.key) {
            _ = try WeeklyReviewStore.save(weekly, replacing: savedWeekly, to: defaults)
        }
        rejected(PeriodicReviewStore.key) {
            _ = try PeriodicReviewStore.save(periodic, replacing: savedPeriodic, to: defaults)
        }
    }
}
