// -------------------------------------------------------------------------------------------------
// @file       SavedPlacesTests.swift
// @brief      Saved places tests
// @details    Verifies legacy profiles and the identity and order of named addresses
//
// -------------------------------------------------------------------------------------------------

import SwiftUI
import XCTest
@testable import Plenact

///
/// Saved places tests
///
/// @section    Purpose
///     Exercise saved places with `testLegacyProfileOmitsPlacesAndStillDecodes` and
///     `testNamedAddressValidationAndNormalizationKeepIdentity`
///
@MainActor
final class SavedPlacesTests: XCTestCase
{
    private let home = SavedPlace(name: "Home", address: "12 Example Street, Exampleville")
    private let work = SavedPlace(name: "Work", address: "40 Sample Avenue, Exampleville")

    ///
    /// @fcn        SavedPlacesTests.isolated(_:)
    /// @brief      Handle isolated for SavedPlacesTests
    /// @details    Uses `defaults.removePersistentDomain`
    ///
    /// @param[in]  body  Callback for body
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Propagates errors from the throwing calls in isolated
    ///
    private func isolated(_ body: (UserDefaults, String) throws -> Void) throws
    {
        let domain = "Plenact.SavedPlaces.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        try body(defaults, domain)
    }


    ///
    /// @fcn        SavedPlacesTests.testDisplaySettingsUndo
    /// @brief      Restore all six display choices without rolling back other profile edits
    /// @details    Check unchanged saves, subsequent edits, repeated Undo and owner replacement
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated storage or profile reload fails
    ///
    func testDisplaySettingsUndo() throws
    {
        try isolated { defaults, _ in
            var profile = LocalProfile(displayName: "Reader")
            let original = DisplaySettingsSnapshot(defaults: defaults)
            profile.displayName = "Updated name"
            profile.preferences.showsNavigationLabels = false
            XCTAssertTrue(LocalProfileStore.save(profile, to: defaults))
            XCTAssertEqual(original, DisplaySettingsSnapshot(defaults: defaults))

            profile.preferences.usesReducedContent.toggle()
            profile.preferences.usesLargeControls.toggle()
            profile.preferences.scrollsOverflowingTitles.toggle()
            profile.preferences.importanceStarStyle = .fanned
            XCTAssertTrue(LocalProfileStore.commit(profile, preferences: profile.preferences,
                flags: [ComfortMode.key: true], readingChoice: 10, to: defaults))
            let saved = DisplaySettingsSnapshot(defaults: defaults)
            XCTAssertNotEqual(original, saved)
            XCTAssertFalse(original.restore(replacing: saved, profileID: UUID(), defaults: defaults))
            defaults.set(11, forKey: ComfortMode.sizeKey)
            XCTAssertFalse(original.restore(replacing: saved, profileID: profile.id, defaults: defaults))
            XCTAssertEqual(defaults.integer(forKey: ComfortMode.sizeKey), 11)
            defaults.set(10, forKey: ComfortMode.sizeKey)
            profile.preferences.todayFocusItemCount = 7
            XCTAssertTrue(LocalProfileStore.save(profile, to: defaults))
            XCTAssertTrue(original.restore(replacing: saved, profileID: profile.id, defaults: defaults))
            XCTAssertEqual(original, DisplaySettingsSnapshot(defaults: defaults))
            let restored = try XCTUnwrap(LocalProfileStore.load(from: defaults))
            XCTAssertEqual(restored.displayName, "Updated name")
            XCTAssertFalse(restored.preferences.showsNavigationLabels)
            XCTAssertEqual(restored.preferences.todayFocusItemCount, 7)
            XCTAssertEqual(restored.preferences, PlanPreferencesStore.load(from: defaults))
            XCTAssertFalse(original.restore(replacing: saved, profileID: profile.id, defaults: defaults))
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testComfortModeDevelopmentProfile
    /// @brief      Check new profile aliases, explicit choices and profile removal
    /// @details    Exercise the checked save path including rollback in isolated defaults
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference storage is unavailable
    ///
    func testComfortModeDevelopmentProfile() throws
    {
        try isolated { defaults, _ in
            for name in ["Alan", "Alan Kowaleski", "  aLaN   KOWALESKI "] {
                let enabled = ComfortMode.selection(name: name, isNew: true, draft: nil, defaults: defaults)
                #if DEBUG
                XCTAssertTrue(enabled)
                #else
                XCTAssertFalse(enabled)
                #endif
                XCTAssertFalse(ComfortMode.selection(name: name, isNew: true, draft: false, defaults: defaults))
                XCTAssertFalse(ComfortMode.selection(name: name, isNew: false, draft: nil, defaults: defaults))
            }
            for name in ["", "Justin", "Justin Reina", "Alana", "Alan Smith"] {
                XCTAssertFalse(ComfortMode.selection(name: name, isNew: true, draft: nil, defaults: defaults))
            }
            let profile = LocalProfile(displayName: "Alan")
            XCTAssertFalse(LocalProfileStore.commit(profile, preferences: profile.preferences,
                flags: [ComfortMode.key: true], to: defaults, finish: { false }))
            XCTAssertNil(defaults.object(forKey: ComfortMode.key))
            XCTAssertTrue(LocalProfileStore.commit(profile, preferences: profile.preferences,
                flags: [ComfortMode.key: true], to: defaults))
            XCTAssertTrue(ComfortMode.selection(name: "Alan", isNew: false, draft: nil, defaults: defaults))
            LocalProfileStore.remove(from: defaults)
            XCTAssertFalse(defaults.bool(forKey: ComfortMode.key))
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testComfortModeReadingChoices
    /// @brief      Verify manual reading sizes, mode defaults and transactional saves
    /// @details    Check every supported device size and ensure failed edits restore the prior choice
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Isolated preference storage is unavailable
    ///
    func testComfortModeReadingChoices() throws
    {
        XCTAssertEqual(ComfortMode.sizes.count, ComfortMode.names.count)
        for device in DynamicTypeSize.allCases {
            XCTAssertTrue(ComfortMode.sizes.contains(device))
            for enabled in [true, false] {
                XCTAssertEqual(ComfortMode.readingSize(device, enabled: enabled, choice: 1), device)
                for (index, size) in ComfortMode.sizes.enumerated() {
                    XCTAssertEqual(ComfortMode.readingSize(device, enabled: enabled, choice: index + 2),
                                   max(device, size))
                }
                XCTAssertEqual(ComfortMode.readingSize(device, enabled: enabled, choice: 0),
                               enabled ? max(device, .xxLarge) : device)
            }
        }
        try isolated { defaults, _ in
            let profile = LocalProfile(displayName: "Reader")
            XCTAssertTrue(LocalProfileStore.commit(profile, preferences: profile.preferences,
                readingChoice: 8, to: defaults))
            XCTAssertFalse(LocalProfileStore.commit(profile, preferences: profile.preferences,
                flags: [ComfortMode.key: true], readingChoice: 0, to: defaults, finish: { false }))
            XCTAssertEqual(defaults.integer(forKey: ComfortMode.sizeKey), 8)
            XCTAssertFalse(defaults.bool(forKey: ComfortMode.key))
            XCTAssertTrue(LocalProfileStore.commit(profile, preferences: profile.preferences,
                flags: [ComfortMode.key: true], readingChoice: 0, to: defaults))
            XCTAssertEqual(defaults.integer(forKey: ComfortMode.sizeKey), 0)
            LocalProfileStore.remove(from: defaults)
            XCTAssertNil(defaults.object(forKey: ComfortMode.sizeKey))
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testComfortModePreservesLargerText
    /// @brief      Verify every system text size with Comfort Mode on and off
    /// @details    Ensure larger accessibility sizes are preserved
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testComfortModePreservesLargerText()
    {
        for size in DynamicTypeSize.allCases {
            XCTAssertEqual(ComfortMode.readingSize(size, enabled: false), size)
            XCTAssertEqual(ComfortMode.readingSize(size, enabled: true), size < .xxLarge ? .xxLarge : size)
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testLegacyProfileOmitsPlacesAndStillDecodes
    /// @brief      Verify legacy profile omits places and still decodes
    /// @details    Checks `raw`, `JSONDecoder` and `LocalProfile` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testLegacyProfileOmitsPlacesAndStillDecodes() throws
    {
        let profile = LocalProfile(displayName: "Jordan")
        let bytes = try JSONEncoder().encode(profile)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertNil(raw["savedPlaces"])
        XCTAssertNil(try JSONDecoder().decode(LocalProfile.self, from: bytes).savedPlaces)
        XCTAssertNil(LocalProfile(displayName: "Jordan", savedPlaces: []).savedPlaces)
    }


    ///
    /// @fcn        SavedPlacesTests.testNamedAddressValidationAndNormalizationKeepIdentity
    /// @brief      Verify named address validation and normalization keep identity
    /// @details    Checks that `place.isValid` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNamedAddressValidationAndNormalizationKeepIdentity() throws
    {
        let place = SavedPlace(name: " Home ", address: "  12 Café Street\nExampleville & District  ")
        XCTAssertTrue(place.isValid)
        XCTAssertEqual(place.normalized.id, place.id)
        XCTAssertEqual(place.normalized.name, "Home")
        XCTAssertEqual(place.normalized.address, "12 Café Street\nExampleville & District")
        XCTAssertFalse(SavedPlace(name: " ", address: "Somewhere").isValid)
        XCTAssertFalse(SavedPlace(name: "Home", address: "\n ").isValid)
        let url = try XCTUnwrap(PreferredMapsApp.apple.placeURL(for: place.normalized.address))
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertTrue(query.contains { $0.value == place.normalized.address })
    }


    ///
    /// @fcn        SavedPlacesTests.testProfileSaveReloadRetainsOrderEditsAndOtherProfileFields
    /// @brief      Verify profile save reload retains order edits and other profile fields
    /// @details    Checks `LocalProfileStore.load`, `loaded.savedPlaces?.map` and
    ///             `loaded.savedPlaces?.last?.id` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testProfileSaveReloadRetainsOrderEditsAndOtherProfileFields() throws
    {
        try isolated { defaults, _ in
            let direction = ProfilePersonalDirection(values: ["Connection"], becoming: "Be present")
            var profile = LocalProfile(displayName: "Jordan", email: "jordan@example.test", context: "A new season",
                personalDirection: direction, savedPlaces: [home, work])
            LocalProfileStore.save(profile, to: defaults)
            XCTAssertEqual(LocalProfileStore.load(from: defaults), profile)
            profile = try XCTUnwrap(LocalProfileStore.load(from: defaults))
            profile.savedPlaces?.swapAt(0, 1)
            profile.savedPlaces?[1].address = "18 New Example Street"
            profile.preferences.usesLargeControls = true
            LocalProfileStore.save(profile, to: defaults)
            let loaded = try XCTUnwrap(LocalProfileStore.load(from: defaults))
            XCTAssertEqual(loaded.savedPlaces?.map(\.name), ["Work", "Home"])
            XCTAssertEqual(loaded.savedPlaces?.last?.id, home.id)
            XCTAssertEqual(loaded.savedPlaces?.last?.address, "18 New Example Street")
            XCTAssertEqual(loaded.personalDirection, direction)
            XCTAssertEqual(loaded.email, profile.email)
            XCTAssertEqual(loaded.context, profile.context)
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testSelectingPlaceCopiesAddressForCardsAndNotesAndDeduplicatesOptions
    /// @brief      Verify selecting place copies address for cards and notes and deduplicates
    ///             options
    /// @details    Checks `selection.active`, `selection.options` and `item.location` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSelectingPlaceCopiesAddressForCardsAndNotesAndDeduplicatesOptions() throws
    {
        var source = home
        let selection = CardLocationChoices.selecting(source, alternatives: [work.address, " " + home.address + " "])
        XCTAssertEqual(selection.active, home.address)
        XCTAssertEqual(selection.options, [work.address, home.address])
        for presentation in [ItemPresentation.card, .note]
        {
            var item = KanbanCard(id: 1, word: "A useful step", listTitle: "Today", presentation: presentation)
            CardLocationChoices.apply(active: selection.active, alternatives: selection.options, to: &item)
            source.address = "A changed saved address"
            XCTAssertEqual(item.location, home.address)
            XCTAssertEqual(item.locationOptions, [home.address, work.address])
            XCTAssertEqual(item.presentation, presentation)
            XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(item)).location,
                home.address)
            source = home
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testDeletingSavedPlaceDoesNotChangeExistingItemOrWorkspace
    /// @brief      Verify deleting saved place does not change existing item or workspace
    /// @details    Checks `LocalProfileStore.load` and `defaults.data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDeletingSavedPlaceDoesNotChangeExistingItemOrWorkspace() throws
    {
        try isolated { defaults, _ in
            var profile = LocalProfile(displayName: "Jordan", savedPlaces: [home, work])
            let item = KanbanCard(id: 4, word: "Already planned", listTitle: "Today", location: home.address)
            let bytes = try JSONEncoder().encode(item)
            defaults.set(bytes, forKey: "Plenact.SavedPlaceTest.Item")
            profile.savedPlaces?.removeAll { $0.id == home.id }
            LocalProfileStore.save(profile, to: defaults)
            XCTAssertEqual(LocalProfileStore.load(from: defaults)?.savedPlaces, [work])
            XCTAssertEqual(defaults.data(forKey: "Plenact.SavedPlaceTest.Item"), bytes)
            LocalProfileStore.remove(from: defaults)
            XCTAssertEqual(defaults.data(forKey: "Plenact.SavedPlaceTest.Item"), bytes)
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testNativeBackupKeepsNamedAddressesInProfileBytes
    /// @brief      Verify native backup keeps named addresses in profile bytes
    /// @details    Checks `values` and `JSONDecoder` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testNativeBackupKeepsNamedAddressesInProfileBytes() throws
    {
        try isolated { defaults, domain in
            let profile = LocalProfile(displayName: "Jordan", savedPlaces: [home, work])
            LocalProfileStore.save(profile, to: defaults)
            let bytes = try XCTUnwrap(defaults.data(forKey: LocalProfileStore.storageKey))
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let backup = try LegacyWorkspaceExport.capture(defaults: defaults, domain: domain, root: root)
            let data = try XCTUnwrap(backup.files.fileWrappers?["Preferences.plist"]?.regularFileContents)
            let values = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
            XCTAssertEqual(values[LocalProfileStore.storageKey] as? Data, bytes)
            XCTAssertEqual(try JSONDecoder().decode(LocalProfile.self, from: bytes).savedPlaces, [home, work])
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testSavedPlacesAndLocationPickerRenderWithoutSavingOrOpeningMaps
    /// @brief      Verify saved places and location picker render without saving or opening maps
    /// @details    Checks `UserDefaults.standard.data` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSavedPlacesAndLocationPickerRenderWithoutSavingOrOpeningMaps() async throws
    {
        let before = UserDefaults.standard.data(forKey: LocalProfileStore.storageKey)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
        let places = [home, work]
        let views: [(String, AnyView)] = [
            ("Saved-places-account", AnyView(NavigationStack {
                SavedPlacesView(places: .constant(places), maps: .apple, canSave: true,
                    onSave: { XCTFail("Rendering must not save the profile") })
            })),
            ("Saved-places-locations", AnyView(CardLocationOptionsSheet(location: work.address,
                options: [work.address], savedPlaces: places) { _, _ in
                    XCTFail("Rendering must not save an item"); return false
                }))
        ]
        for (name, view) in views
        {
            window.rootViewController = UIHostingController(rootView: view)
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(300))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
            XCTAssertEqual(UserDefaults.standard.data(forKey: LocalProfileStore.storageKey), before)
        }
    }


    #if DEBUG
    ///
    /// @fcn        SavedPlacesTests.developmentDefaults
    /// @brief      Resolve development defaults for SavedPlacesTests
    /// @details    Supplies a versioned example profile and synthetic saved addresses
    ///
    /// @return     (DevelopmentSavedPlaces.Configuration) development defaults
    ///
    private var developmentDefaults: DevelopmentSavedPlaces.Configuration
    {
        .init(version: 1, profileName: "Example User", places: [
            .init(name: "Home", address: "12 Example Street, Exampleville"),
            .init(name: "Work", address: "40 Sample Avenue, Exampleville")
        ])
    }

    ///
    /// @fcn        SavedPlacesTests.testDevelopmentDefaultsOnlySeedNewMatchingProfiles
    /// @brief      Verify development defaults only seed new matching profiles
    /// @details    Checks `seeded.savedPlaces?.map`, `seeded.id` and `seeded.createdAt` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDevelopmentDefaultsOnlySeedNewMatchingProfiles() throws
    {
        let original = LocalProfile(displayName: " example   USER ", email: "example@example.test",
            context: "A new season", personalDirection: .init(values: ["Health"]))
        let seeded = DevelopmentSavedPlaces.applying(developmentDefaults, to: original, isNew: true)
        XCTAssertEqual(seeded.savedPlaces?.map(\.name), ["Home", "Work"])
        XCTAssertEqual(Set(seeded.savedPlaces?.map(\.id) ?? []).count, 2)
        XCTAssertEqual(seeded.id, original.id)
        XCTAssertEqual(seeded.createdAt, original.createdAt)
        XCTAssertEqual(seeded.email, original.email)
        XCTAssertEqual(seeded.context, original.context)
        XCTAssertEqual(seeded.preferences, original.preferences)
        XCTAssertEqual(seeded.personalDirection, original.personalDirection)
        let another = LocalProfile(displayName: "Someone Else")
        XCTAssertEqual(DevelopmentSavedPlaces.applying(developmentDefaults, to: another, isNew: true), another)
    }


    ///
    /// @fcn        SavedPlacesTests.testDevelopmentDefaultsNeverOverwriteEditedOrClearedPlaces
    /// @brief      Verify development defaults never overwrite edited or cleared places
    /// @details    Checks `DevelopmentSavedPlaces.applying` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDevelopmentDefaultsNeverOverwriteEditedOrClearedPlaces() throws
    {
        var profile = LocalProfile(displayName: "Example User")
        XCTAssertEqual(DevelopmentSavedPlaces.applying(developmentDefaults, to: profile, isNew: false), profile)
        profile.savedPlaces = [home]
        XCTAssertEqual(DevelopmentSavedPlaces.applying(developmentDefaults, to: profile, isNew: true), profile)
        profile.savedPlaces = []
        XCTAssertEqual(DevelopmentSavedPlaces.applying(developmentDefaults, to: profile, isNew: false), profile)
    }


    ///
    /// @fcn        SavedPlacesTests.testInvalidDevelopmentDefaultsLeaveProfileUntouched
    /// @brief      Verify invalid development defaults leave profile untouched
    /// @details    Checks `DevelopmentSavedPlaces.applying` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testInvalidDevelopmentDefaultsLeaveProfileUntouched() throws
    {
        let profile = LocalProfile(displayName: "Example User")
        var invalid = developmentDefaults
        invalid.version = 2
        XCTAssertEqual(DevelopmentSavedPlaces.applying(invalid, to: profile, isNew: true), profile)
        invalid = developmentDefaults
        invalid.places[0].address = " "
        XCTAssertEqual(DevelopmentSavedPlaces.applying(invalid, to: profile, isNew: true), profile)
        invalid = developmentDefaults
        invalid.profileName = " "
        XCTAssertEqual(DevelopmentSavedPlaces.applying(invalid, to: profile, isNew: true), profile)
    }


    ///
    /// @fcn        SavedPlacesTests.testOptionalBundledDevelopmentConfigurationAppliesWithoutSaving
    /// @brief      Verify optional bundled development configuration applies without saving
    /// @details    Checks `seeded.savedPlaces?.count`, `card.location` and `verified` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Reports `XCTSkip`
    ///
    func testOptionalBundledDevelopmentConfigurationAppliesWithoutSaving() throws
    {
        guard let url = Bundle.main.url(forResource: "PlenactDevelopmentPlaces", withExtension: "json")
        else { throw XCTSkip("Local development defaults are optional on other checkouts") }
        let before = UserDefaults.standard.data(forKey: LocalProfileStore.storageKey)
        let configuration = try JSONDecoder().decode(DevelopmentSavedPlaces.Configuration.self,
            from: Data(contentsOf: url))
        let profile = LocalProfile(displayName: configuration.profileName)
        let seeded = DevelopmentSavedPlaces.applying(to: profile, isNew: true)
        XCTAssertEqual(seeded.savedPlaces?.count, configuration.places.count)
        if configuration.templatePlaces != nil || configuration.templateAddresses != nil
        {
            let templateBytes = UserDefaults.standard.data(forKey: PlanningRoutineStore.key)
            for name in [configuration.profileName] + (configuration.profileAliases ?? [])
            {
                let matching = DevelopmentSavedPlaces.applying(to: LocalProfile(displayName: name), isNew: true)
                let routine = DevelopmentSavedPlaces.applyingLocations(to: PlanningRoutineLibrary.jmr, profile: matching)
                var verified = 0
                for card in routine.collection.lists.flatMap(\.cards)
                {
                    let label = configuration.templatePlaces?[card.word]
                    let address = label.flatMap { label in matching.savedPlaces?.first { $0.name == label }?.address }
                        ?? configuration.templateAddresses?[card.word]
                    if let address
                    {
                        // Avoid putting private fixture addresses in failure output.
                        XCTAssertTrue(card.location == address)
                        verified += 1
                    }
                }
                XCTAssertGreaterThan(verified, 0)
            }
            XCTAssertEqual(UserDefaults.standard.data(forKey: PlanningRoutineStore.key), templateBytes)
        }
        XCTAssertEqual(UserDefaults.standard.data(forKey: LocalProfileStore.storageKey), before)
    }


    ///
    /// @fcn        SavedPlacesTests.routineDevelopmentDefaults
    /// @brief      Resolve routine development defaults for SavedPlacesTests
    /// @details    Sets `configuration`, `configuration.profileAliases` and
    ///             `configuration.templatePlaces` before returning
    ///
    /// @return     (DevelopmentSavedPlaces.Configuration) routine development defaults
    ///
    private var routineDevelopmentDefaults: DevelopmentSavedPlaces.Configuration
    {
        var configuration = developmentDefaults
        configuration.profileAliases = ["Example"]
        configuration.templatePlaces = ["Wake": "Home", "Sleep": "Home", "Morning Starbucks Pow-wow": "Café", "Gym": "Gym"]
        configuration.templateAddresses = ["Car Wash": "99 Sample Wash Road, Exampleville"]
        return configuration
    }

    ///
    /// @fcn        SavedPlacesTests.routineDevelopmentProfile
    /// @brief      Resolve routine development profile for SavedPlacesTests
    /// @details    Uses `LocalProfile` and `SavedPlace`
    ///
    /// @return     (LocalProfile) routine development profile
    ///
    private var routineDevelopmentProfile: LocalProfile
    {
        LocalProfile(displayName: "Example", savedPlaces: [home,
            SavedPlace(name: "Café", address: "20 Sample Coffee Street, Exampleville"),
            SavedPlace(name: "Gym", address: "30 Sample Fitness Street, Exampleville")])
    }

    ///
    /// @fcn        SavedPlacesTests.testDevelopmentAliasReceivesNewProfileDefaults
    /// @brief      Verify development alias receives new profile defaults
    /// @details    Checks `result.savedPlaces?.map` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDevelopmentAliasReceivesNewProfileDefaults() throws
    {
        let profile = LocalProfile(displayName: " EXAMPLE ")
        let result = DevelopmentSavedPlaces.applying(routineDevelopmentDefaults, to: profile, isNew: true)
        XCTAssertEqual(result.savedPlaces?.map(\.name), ["Home", "Work"])
    }


    ///
    /// @fcn        SavedPlacesTests.testJmrDevelopmentLocationsFillEveryMatchingCardWithoutChangingTemplate
    /// @brief      Verify jmr development locations fill every matching card without changing
    ///             template
    /// @details    Checks that `item.locationOptions` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testJmrDevelopmentLocationsFillEveryMatchingCardWithoutChangingTemplate() throws
    {
        let source = PlanningRoutineLibrary.jmr
        let profile = routineDevelopmentProfile
        let updated = DevelopmentSavedPlaces.applyingLocations(routineDevelopmentDefaults, to: source, profile: profile)
        let expected = ["Wake": home.address, "Sleep": home.address,
            "Morning Starbucks Pow-wow": profile.savedPlaces![1].address,
            "Gym": profile.savedPlaces![2].address, "Car Wash": "99 Sample Wash Road, Exampleville"]
        let originals = Dictionary(uniqueKeysWithValues: source.collection.lists.flatMap(\.cards).map { ($0.id, $0) })
        var counts: [String: Int] = [:]
        for item in updated.collection.lists.flatMap(\.cards)
        {
            if let address = expected[item.word]
            {
                XCTAssertEqual(item.location, address)
                XCTAssertNil(item.locationOptions)
                counts[item.word, default: 0] += 1
            }
            else { XCTAssertEqual(item, originals[item.id]) }
        }
        XCTAssertEqual(counts["Wake"], 7)
        XCTAssertEqual(counts["Sleep"], 7)
        XCTAssertEqual(counts["Morning Starbucks Pow-wow"], 7)
        XCTAssertGreaterThan(counts["Gym"] ?? 0, 0)
        XCTAssertEqual(counts["Car Wash"], 1)
        XCTAssertEqual(source, PlanningRoutineLibrary.jmr)

        let date = try XCTUnwrap(PlanningDate.date("2026-12-14", calendar: source.calendar))
        var existing = DatedPlanningWeek.make(for: date, calendar: source.calendar)
        existing.collection.lists[0].cards = [KanbanCard(id: 9999, word: "Existing Wake", listTitle: "Monday",
            location: "A retained personal address")]
        let applied = try PlanningTemplateApplication.apply(updated, to: existing, date: date,
            calendar: source.calendar, mode: .add)
        XCTAssertTrue(applied.collection.lists.flatMap(\.cards).contains {
            $0.id == 9999 && $0.location == "A retained personal address"
        })
        XCTAssertEqual(existing.collection.lists[0].cards[0].location, "A retained personal address")
    }


    ///
    /// @fcn        SavedPlacesTests.testDevelopmentRoutineLocationsSkipOtherProfilesTemplatesAndAuthoredPlaces
    /// @brief      Verify development routine locations skip other profiles templates and authored
    ///             places
    /// @details    Checks `DevelopmentSavedPlaces.applyingLocations` and `updated.collection.lists`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDevelopmentRoutineLocationsSkipOtherProfilesTemplatesAndAuthoredPlaces() throws
    {
        let source = PlanningRoutineLibrary.jmr
        XCTAssertEqual(DevelopmentSavedPlaces.applyingLocations(routineDevelopmentDefaults, to: source,
            profile: LocalProfile(displayName: "Someone else")), source)
        var copy = source
        copy.id = UUID()
        XCTAssertEqual(DevelopmentSavedPlaces.applyingLocations(routineDevelopmentDefaults, to: copy,
            profile: routineDevelopmentProfile), copy)
        var authored = source
        let first = try XCTUnwrap(authored.collection.lists[0].cards.firstIndex { $0.word == "Wake" })
        authored.collection.lists[0].cards[first].location = "My authored destination"
        let second = try XCTUnwrap(authored.collection.lists[1].cards.firstIndex { $0.word == "Wake" })
        authored.collection.lists[1].cards[second].isEditingLocked = true
        let updated = DevelopmentSavedPlaces.applyingLocations(routineDevelopmentDefaults, to: authored,
            profile: routineDevelopmentProfile)
        XCTAssertEqual(updated.collection.lists[0].cards[first], authored.collection.lists[0].cards[first])
        XCTAssertEqual(updated.collection.lists[1].cards[second], authored.collection.lists[1].cards[second])
    }
    #endif

}


extension SavedPlacesTests
{
    ///
    /// @fcn        SavedPlacesTests.testDirectPlacesSaveMergesUnrelatedProfileEdits
    /// @brief      Verify direct places save merges unrelated profile edits
    /// @details    Checks `defaults.data`, `saved.displayName` and `saved.savedPlaces` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDirectPlacesSaveMergesUnrelatedProfileEdits() throws
    {
        try isolated { defaults, _ in
            let baseline = LocalProfile(displayName: "Jordan", savedPlaces: [home])
            LocalProfileStore.save(baseline, to: defaults)
            var updated = baseline
            updated.displayName = "Jordan Updated"
            LocalProfileStore.save(updated, to: defaults)
            var preferences = updated.preferences
            preferences.preferredMapsApp = .google
            PlanPreferencesStore.save(preferences, to: defaults)
            let preferenceBytes = defaults.data(forKey: PlanPreferencesStore.key)
            try SavedPlacesProfileUpdate.save([home, work], replacing: baseline, defaults: defaults)
            XCTAssertEqual(defaults.data(forKey: PlanPreferencesStore.key), preferenceBytes)
            let saved = try XCTUnwrap(LocalProfileStore.load(from: defaults))
            XCTAssertEqual(saved.displayName, "Jordan Updated")
            XCTAssertEqual(saved.savedPlaces, [home, work])
            XCTAssertEqual(saved.id, baseline.id)
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testDirectPlacesSaveRejectsChangedPlacesOrRemovedProfile
    /// @brief      Verify direct places save rejects changed places or removed profile
    /// @details    Checks `SavedPlacesProfileUpdate.save`, `defaults.data` and
    ///             `LocalProfileStore.load` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDirectPlacesSaveRejectsChangedPlacesOrRemovedProfile() throws
    {
        try isolated { defaults, _ in
            let baseline = LocalProfile(displayName: "Jordan", savedPlaces: [home])
            var updated = baseline
            updated.savedPlaces = [work]
            LocalProfileStore.save(updated, to: defaults)
            let retained = defaults.data(forKey: LocalProfileStore.storageKey)
            XCTAssertThrowsError(try SavedPlacesProfileUpdate.save([], replacing: baseline, defaults: defaults))
            XCTAssertEqual(defaults.data(forKey: LocalProfileStore.storageKey), retained)
            LocalProfileStore.remove(from: defaults)
            XCTAssertThrowsError(try SavedPlacesProfileUpdate.save([home], replacing: baseline, defaults: defaults))
            XCTAssertNil(LocalProfileStore.load(from: defaults))
        }
    }


    ///
    /// @fcn        SavedPlacesTests.testDirectPlacesCanClearWithoutChangingExistingItemLocation
    /// @brief      Verify direct places can clear without changing existing item location
    /// @details    Checks `LocalProfileStore.load` and `item.location` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testDirectPlacesCanClearWithoutChangingExistingItemLocation() throws
    {
        try isolated { defaults, _ in
            let baseline = LocalProfile(displayName: "Jordan", savedPlaces: [home])
            LocalProfileStore.save(baseline, to: defaults)
            let item = KanbanCard(id: 1, word: "Keep my address", listTitle: "List", location: home.address)
            try SavedPlacesProfileUpdate.save([], replacing: baseline, defaults: defaults)
            XCTAssertNil(LocalProfileStore.load(from: defaults)?.savedPlaces)
            XCTAssertEqual(item.location, home.address)
        }
    }
}
