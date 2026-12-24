// -------------------------------------------------------------------------------------------------
// @file       Fix05ProfileSaveTests.swift
// @brief      Profile save tests
// @details    Checks persistence of the profile photo and week start and handles rejected writes
//
// -------------------------------------------------------------------------------------------------

import XCTest
@testable import Plenact

///
/// Reject profile writes
///
/// @section    Purpose
///     Simulate a failed profile write for the persistence tests
///
private final class RejectProfileWrites: UserDefaults {
    ///
    /// @fcn        RejectProfileWrites.synchronize
    /// @brief      Check the synchronize condition for RejectProfileWrites
    /// @details    Evaluates `false`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    override func synchronize() -> Bool { false }
}


///
/// Fix05 profile save tests
///
/// @section    Purpose
///     Exercise fix05 profile save with
///     `testProfilePhotoAndWeekStartSurviveReloadAndAbandonedDraft` and
///     `testUnencodableProfileDoesNotStartCalendarChange`
///
final class Fix05ProfileSaveTests: XCTestCase {
    ///
    /// @fcn        Fix05ProfileSaveTests.testProfilePhotoAndWeekStartSurviveReloadAndAbandonedDraft
    /// @brief      Verify profile photo and week start survive reload and abandoned draft
    /// @details    Checks that `saved` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testProfilePhotoAndWeekStartSurviveReloadAndAbandonedDraft() throws {
        let domain = UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { store.removePersistentDomain(forName: domain) }
        let bytes = Data([0xff, 0xd8, 0xff, 0xd9])
        let photo = try ProfileAvatarPhotoStore.save(bytes)
        defer { ProfileAvatarPhotoStore.remove(photo) }
        var profile = LocalProfile(displayName: "Example")
        profile.avatarPhotoFileName = photo
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        let day = try XCTUnwrap(PlanningDate.date("2027-01-03", calendar: calendar))
        let week = DatedPlanningWeek.make(for: day, calendar: calendar)
        var document = PlanningCalendarDocument(currentWeekKey: week.startKey, firstWeekday: 1, weeks: [week])
        try PlanningCalendarStore.save(document, to: store)
        let saved = LocalProfileStore.commit(profile, preferences: profile.preferences, to: store) {
            do {
                try document.changeFirstWeekday(to: 2, now: day)
                try PlanningCalendarStore.save(document, to: store)
                return true
            } catch { XCTFail(String(describing: error)); return false }
        }
        XCTAssertTrue(saved)
        var draft = try XCTUnwrap(LocalProfileStore.load(from: store))
        draft.avatarPhotoFileName = nil
        XCTAssertNotEqual(draft, profile)
        let reopened = try XCTUnwrap(UserDefaults(suiteName: domain))
        let loaded = try XCTUnwrap(LocalProfileStore.load(from: reopened))
        XCTAssertEqual(loaded, profile)
        XCTAssertEqual(ProfileAvatarPhotoStore.load(loaded.avatarPhotoFileName), bytes)
        XCTAssertEqual(try PlanningCalendarStore.load(from: reopened), document)
        XCTAssertEqual(document.firstWeekday, 2)
    }


    ///
    /// @fcn        Fix05ProfileSaveTests.testUnencodableProfileDoesNotStartCalendarChange
    /// @brief      Verify unencodable profile does not start calendar change
    /// @details    Checks `LocalProfileStore.commit` and `defaults.object` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUnencodableProfileDoesNotStartCalendarChange() throws {
        let domain = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        var profile = LocalProfile(displayName: "Example")
        profile.avatarColor = ProfileColor(red: .nan, green: 0, blue: 1)
        XCTAssertFalse(LocalProfileStore.commit(profile, preferences: profile.preferences, to: defaults) {
            XCTFail("Calendar should be untouched")
            return true
        })
        XCTAssertNil(defaults.object(forKey: PlanPreferencesStore.key))
        XCTAssertNil(defaults.object(forKey: LocalProfileStore.storageKey))
    }


    ///
    /// @fcn        Fix05ProfileSaveTests.testRejectedWritesAndWeekChangePreservePriorProfile
    /// @brief      Verify rejected writes and week change preserve prior profile
    /// @details    Checks `LocalProfileStore.save`, `LocalProfileStore.commit` and
    ///             `LocalProfileStore.load` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRejectedWritesAndWeekChangePreservePriorProfile() throws {
        let profile = LocalProfile(                                             /* Complete profile fixture */
            id: UUID(uuidString: "EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE")!,
            createdAt: Date(timeIntervalSince1970: 1_790_467_200),
            displayName: "Jamie Rivera",
            email: "jamie@example.com",
            context: "Personal planning",
            avatarColor: ProfileColor(hue: 0.37, saturation: 0.72, brightness: 0.88),
            avatarIcon: .sparkles,
            avatarForegroundColor: ProfileColor(hue: 0.94, saturation: 0.58, brightness: 0.91),
            avatarPhotoFileName: "profile-photo.jpg",
            preferences: LocalProfilePreferences(
                defaultListID: 3,
                usesReducedContent: true,
                usesLargeControls: true,
                showsNavigationLabels: false
            )
        )

        let domain = UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { store.removePersistentDomain(forName: domain) }
        XCTAssertTrue(LocalProfileStore.save(profile, to: store))
        var changed = profile
        changed.avatarPhotoFileName = "replacement.jpg"
        changed.preferences.usesLargeControls.toggle()
        let rejected = try XCTUnwrap(RejectProfileWrites(suiteName: domain))
        XCTAssertFalse(LocalProfileStore.commit(changed, preferences: changed.preferences, to: rejected) {
            XCTFail("Calendar must not change on rejected write")
            return true
        })
        XCTAssertEqual(LocalProfileStore.load(from: rejected), profile)
        XCTAssertFalse(LocalProfileStore.commit(changed, preferences: changed.preferences,
            flags: ["testFlag": true], to: store) { false })
        let reopened = try XCTUnwrap(UserDefaults(suiteName: domain))
        XCTAssertNil(reopened.object(forKey: "testFlag"))
        XCTAssertEqual(LocalProfileStore.load(from: reopened), profile)
        XCTAssertEqual(PlanPreferencesStore.load(from: reopened), profile.preferences)
    }
}


extension Fix05ProfileSaveTests {
    ///
    /// @fcn        Fix05ProfileSaveTests.testRemovalRequiresConfirmationAndResumesAfterInterruption
    /// @brief      Verify removal requires confirmation and resumes after interruption
    /// @details    Checks that `store.removalPending` is false and `store.removalPending` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    @MainActor
    func testRemovalRequiresConfirmationAndResumesAfterInterruption() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let domain = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        let store = FullMonthExampleStore(root: base.appendingPathComponent("Backup"),
            documents: base.appendingPathComponent("Documents"), support: base.appendingPathComponent("Support"),
            domainName: domain)
        defer {
            try? fm.removeItem(at: base)
            defaults.removePersistentDomain(forName: domain)
        }
        let attachment = store.documents.appendingPathComponent("CardAttachments")
        let inbox = base.appendingPathComponent("Inbox")
        let payload = store.support.appendingPathComponent("PlenactPayloads-v1")
        for folder in [attachment, inbox, payload] {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        defaults.set("keep", forKey: "unrelated")
        defaults.set("profile", forKey: LocalProfileStore.storageKey)
        defaults.set("cards", forKey: "Plenact.Board.v1")
        defaults.set("notes", forKey: "Plenact.PersonalCollections.v1")
        LocalProfileStore.remove(from: defaults)
        XCTAssertNil(defaults.object(forKey: LocalProfileStore.storageKey))
        XCTAssertEqual(defaults.string(forKey: "Plenact.Board.v1"), "cards")
        XCTAssertThrowsError(try store.finishRemoval(defaults: defaults, inbox: inbox))
        XCTAssertTrue(fm.fileExists(atPath: attachment.path))
        let personal = store.root.appendingPathComponent("UserData")
        try fm.createDirectory(at: personal, withIntermediateDirectories: true)
        XCTAssertThrowsError(try store.beginRemoval())
        XCTAssertFalse(store.removalPending)
        try fm.removeItem(at: personal)
        defaults.set("profile", forKey: LocalProfileStore.storageKey)
        defaults.set("draft", forKey: "plenact.creationDraft.currentWeek.1")
        try store.beginRemoval()
        try fm.removeItem(at: attachment)
        XCTAssertTrue(store.removalPending)
        try store.finishRemoval(defaults: defaults, inbox: inbox)
        XCTAssertFalse(store.removalPending)
        XCTAssertEqual(defaults.string(forKey: "unrelated"), "keep")
        XCTAssertNil(defaults.object(forKey: LocalProfileStore.storageKey))
        XCTAssertNil(defaults.object(forKey: "plenact.creationDraft.currentWeek.1"))
        XCTAssertNil(defaults.object(forKey: "Plenact.Board.v1"))
        XCTAssertNil(defaults.object(forKey: "Plenact.PersonalCollections.v1"))
        XCTAssertFalse(fm.fileExists(atPath: payload.path))
        XCTAssertFalse(fm.fileExists(atPath: inbox.path))
        XCTAssertTrue(FirstRunSetup.pending(in: defaults)?.freshWorkspace == true)
    }
}
