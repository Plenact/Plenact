// --------------------------------------------------------------------------------------------------
// @file ProfilePersonalDirectionTests.swift
// @brief Legacy decoding, authored profile preservation and native optional-field presentation
// --------------------------------------------------------------------------------------------------
@testable import Plenact
import XCTest
import SwiftUI

@MainActor
final class ProfilePersonalDirectionTests: XCTestCase
{
    func testLegacyProfileOmitsOptionalDirectionAndDecodesUnchanged() throws
    {
        let original = LocalProfile(displayName: "Jordan", email: "jordan@example.test", context: "A busy season")
        let data = try JSONEncoder().encode(original)
        let raw = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(raw["personalDirection"])
        XCTAssertEqual(try JSONDecoder().decode(LocalProfile.self, from: data), original)
    }
    func testValuesNormalizeWithoutDroppingCustomInputOrAuthoredMeaning()
    {
        let draft = ProfilePersonalDirection(values: [" Connection ", "connection", "", "Faith"],
            becoming: "  Someone who listens. Even when it is difficult  ", reminder: " One useful step is enough ")
        let result = draft.normalized(adding: "Creativity, connection, Adventure,  ")
        XCTAssertEqual(result.values, ["Connection", "Faith", "Creativity", "Adventure"])
        XCTAssertEqual(result.becoming, "Someone who listens. Even when it is difficult")
        XCTAssertEqual(result.reminder, "One useful step is enough")
        XCTAssertEqual(result.normalized(), result)
    }
    func testProfileSaveReloadAndPreferenceUpdateKeepDirection() throws
    {
        let name = "Plenact.ProfileDirectionTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let direction = ProfilePersonalDirection(values: ["Connection", "Learning"], becoming: "Be present", reminder: "Take one step")
        var profile = LocalProfile(displayName: "Jordan", personalDirection: direction)
        LocalProfileStore.save(profile, to: defaults)
        XCTAssertEqual(LocalProfileStore.load(from: defaults)?.personalDirection, direction)
        profile.preferences.usesLargeControls = true
        LocalProfileStore.save(profile, to: defaults)
        XCTAssertEqual(LocalProfileStore.load(from: defaults), profile)
        XCTAssertEqual(LocalProfileStore.load(from: defaults)?.personalDirection, direction)
        let empty = LocalProfile(displayName: "Jordan", personalDirection: .init(values: [" "], becoming: "  "))
        XCTAssertNil(empty.personalDirection)
    }
    func testPartialDirectionFieldsDecodeWithDefaults() throws
    {
        let data = Data(#"{"reminder":"Keep going"}"#.utf8)
        let result = try JSONDecoder().decode(ProfilePersonalDirection.self, from: data)
        XCTAssertEqual(result.reminder, "Keep going"); XCTAssertTrue(result.values.isEmpty); XCTAssertEqual(result.becoming, "")
    }
    func testOptionalProfileControlsRenderWithoutSaving() async throws
    {
        let before = UserDefaults.standard.data(forKey: LocalProfileStore.storageKey)
        let reflectionsBefore = UserDefaults.standard.data(forKey: PersonalReflectionStore.key)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow); let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let example = ProfilePersonalDirection(values: ["Connection", "Creativity", "Health"],
            becoming: "Someone who listens carefully and follows through", reminder: "One useful step is enough")
        let views = [
            AnyView(NavigationStack { Form {
                ProfilePlanningContextFields(context: .constant("Balancing work, family, and time to study"))
                ProfilePersonalDirectionFields(direction: .constant(example), customValues: .constant(""))
            }.navigationTitle("Account") }),
            AnyView(NavigationStack { ScrollView {
                ProfilePersonalDirectionFields(direction: .constant(example), customValues: .constant(""), initiallyExpanded: true).padding(24)
            }.background(Color(uiColor: .systemGroupedBackground)).navigationTitle("Account") }),
            AnyView(NavigationStack { Form {
                ProfilePlanningContextFields(context: .constant("Balancing work, family, and time to study"), initiallyExpanded: true)
            }.navigationTitle("Account") }),
            AnyView(NavigationStack { Form {
                ProfilePlanningContextFields(context: .constant(""), initiallyExpanded: true)
                ProfilePersonalDirectionFields(direction: .constant(example), customValues: .constant(""))
            }.navigationTitle("Account").environment(\.dynamicTypeSize, .accessibility3) })
        ]
        for (index, view) in views.enumerated()
        {
            window.frame = CGRect(x: 0, y: 0, width: 430, height: index == 0 ? 700 : 1150)
            window.rootViewController = UIHostingController(rootView: view); window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(300))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            let attachment = XCTAttachment(image: image); attachment.name = "Optional profile directions \(index)"; attachment.lifetime = .keepAlways; add(attachment)
        }
        XCTAssertEqual(UserDefaults.standard.data(forKey: LocalProfileStore.storageKey), before)
        XCTAssertEqual(UserDefaults.standard.data(forKey: PersonalReflectionStore.key), reflectionsBefore)
    }
}
