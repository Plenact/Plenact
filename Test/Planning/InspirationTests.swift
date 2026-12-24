// -------------------------------------------------------------------------------------------------
// @file       InspirationTests.swift
// @brief      Inspiration tests
// @details    Checks inspiration history, editing and persistence across reopening
//
// -------------------------------------------------------------------------------------------------

@testable import Plenact
import XCTest
import SwiftUI
import UserNotifications

///
/// Inspiration tests
///
/// @section    Purpose
///     Exercise inspiration with `testCarryEditReflectAndReopen` and
///     `testUntrustedPathsInvalidLinksAndStaleWritesAreRejected`
///
@MainActor
final class InspirationTests: XCTestCase {
    ///
    /// @fcn        InspirationTests.file
    /// @brief      Resolve file for InspirationTests
    /// @details    Uses `FileManager.default.temporaryDirectory.appending`
    ///
    /// @return     (URL) file
    ///
    private var file: URL { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".json") }

    ///
    /// @fcn        InspirationTests.testCarryEditReflectAndReopen
    /// @brief      Verify carry edit reflect and reopen
    /// @details    Checks that `store.loaded` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testCarryEditReflectAndReopen() throws {
        let url = file
        defer { try? FileManager.default.removeItem(at: url) }
        let store = InspirationStore(file: url)
        store.load()
        XCTAssertTrue(store.loaded)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let a = Inspiration(title: "At the lake", words: "Stay a little longer.", favorite: true)
        let b = Inspiration(title: "On the trail")
        let now = Date()
        let key = PlanningDate.key(now)
        try store.change { lib in
            lib.put(a)
            lib.put(b)
            lib.carry(a.id, on: key)
            lib.carry(a.id, on: key)
        }
        XCTAssertEqual(store.library.moments.count, 1)
        for place in [InspirationRhythm.Place.today, .post] {
            XCTAssertEqual(store.library.display(in: place, at: now, calendar: .current), a)
        }
        var edited = a
        edited.words = "Let the light come in."
        try store.change {
            $0.put(edited)
            $0.moments[0].reflection = "I stayed until sunset."
        }
        let reopened = InspirationStore(file: url)
        reopened.load()
        XCTAssertEqual(reopened.library.items, [b, edited])
        XCTAssertEqual(reopened.library.carried(on: key), edited)
        XCTAssertNil(reopened.library.carried(on: "2001-01-01"))
        XCTAssertEqual(reopened.library.moments.first?.words, a.words)
        XCTAssertEqual(reopened.library.moments.first?.reflection, "I stayed until sunset.")
        try reopened.change { $0.carry(b.id, on: key) }
        XCTAssertEqual(reopened.library.carried(on: key), b)
        XCTAssertEqual(reopened.library.moments.count, 2)
        try reopened.change { $0.remove(a.id) }
        XCTAssertEqual(reopened.library.moments.map(\.item), [b.id])
    }


    ///
    /// @fcn        InspirationTests.testUntrustedPathsInvalidLinksAndStaleWritesAreRejected
    /// @brief      Verify untrusted paths invalid links and stale writes are rejected
    /// @details    Checks that `bad.loadError` is present
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testUntrustedPathsInvalidLinksAndStaleWritesAreRejected() throws {
        XCTAssertNil(InspirationFiles.url("../profile.jpg"))
        XCTAssertNil(InspirationFiles.url(UUID().uuidString + "./x"))
        XCTAssertNotNil(InspirationFiles.url(UUID().uuidString + ".mov"))
        XCTAssertFalse(Inspiration(title: "  ").valid)
        XCTAssertFalse(Inspiration(title: "Link", link: "file:///test").valid)
        XCTAssertTrue(Inspiration(title: "Link", link: "https://example.org").valid)
        let url = file
        defer { try? FileManager.default.removeItem(at: url) }
        let one = InspirationStore(file: url)
        let two = InspirationStore(file: url)
        one.load()
        two.load()
        let value = Inspiration(title: "Original")
        try one.change { $0.put(value) }
        XCTAssertThrowsError(try two.change { $0.put(Inspiration(title: "Stale")) })
        XCTAssertThrowsError(try one.change { $0.items.append(value) })
        let damaged = Data("broken".utf8)
        try damaged.write(to: url)
        let bad = InspirationStore(file: url)
        bad.load()
        XCTAssertNotNil(bad.loadError)
        XCTAssertThrowsError(try bad.change { $0.put(value) })
        XCTAssertEqual(try Data(contentsOf: url), damaged)
    }


    ///
    /// @fcn        InspirationTests.testRediscoveryIsOptionalRotatesAndKeepsNotificationsPrivate
    /// @brief      Verify rediscovery is optional rotates and keeps notifications private
    /// @details    Checks that `lib.request` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRediscoveryIsOptionalRotatesAndKeepsNotificationsPrivate() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: now))
        let a = Inspiration(title: "Personal writing", words: "Private text")
        let b = Inspiration(title: "Favorite", favorite: true)
        var lib = InspirationLibrary(items: [a, b])
        XCTAssertNil(lib.invitation(at: now, calendar: calendar))
        XCTAssertNil(lib.request)
        lib.rhythm.frequency = .daily
        XCTAssertNotEqual(lib.invitation(at: now, calendar: calendar), lib.invitation(at: tomorrow, calendar: calendar))
        XCTAssertNil(lib.request)
        lib.rhythm.favoritesOnly = true
        lib.rhythm.place = .post
        XCTAssertEqual(lib.display(in: .post, at: now, calendar: calendar), b)
        XCTAssertNil(lib.display(in: .today, at: now, calendar: calendar))
        lib.carry(a.id, on: PlanningDate.key(now, calendar: calendar))
        XCTAssertEqual(lib.display(in: .post, at: now, calendar: calendar), a)
        lib.rhythm.frequency = .weekly
        lib.rhythm.weekday = calendar.component(.weekday, from: now)
        XCTAssertNil(lib.invitation(at: tomorrow, calendar: calendar))
        lib.rhythm.notify = true
        let request = try XCTUnwrap(lib.request)
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.weekday, lib.rhythm.weekday)
        XCTAssertEqual(trigger.dateComponents.hour, 8)
        XCTAssertTrue(trigger.repeats)
        XCTAssertTrue(request.content.userInfo.isEmpty)
        XCTAssertFalse((request.content.title + request.content.body).contains(b.title))
        lib.remove(b.id)
        XCTAssertNil(lib.request)
    }


    ///
    /// @fcn        InspirationTests.testBothEntrancesRenderWithoutWritingToTheCollection
    /// @brief      Verify both entrances render without writing to the collection
    /// @details    Checks `store.library` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testBothEntrancesRenderWithoutWritingToTheCollection() async throws {
        let url = file
        defer { try? FileManager.default.removeItem(at: url) }
        let store = InspirationStore(file: url)
        store.load()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let today = Date.now
        for filled in [false, true] {
            if filled {
                let item = Inspiration(title: "Psalm 46:10", words: "“Be still, and know that I am God.”",
                    reason: "Before the day gets busy.", category: "Faith", favorite: true)
                try store.change {
                    $0.put(item)
                    $0.put(Inspiration(title: "A quiet walk", category: "Memories"))
                    $0.carry(item.id, on: PlanningDate.key(today))
                }
            }
            let before = store.library
            for entry in InspirationEntry.allCases {
                let host = UIHostingController(rootView: InspirationHome(entry: entry, date: today,
                    calendar: .current, store: store))
                window.rootViewController = host
                window.makeKeyAndVisible()
                try await Task.sleep(for: .milliseconds(300))
                host.view.layoutIfNeeded()
                let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image {
                    _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
                }
                let result = XCTAttachment(image: image)
                result.name = "Inspiration \(entry) \(filled)"
                result.lifetime = .keepAlways
                add(result)
                XCTAssertEqual(store.library, before)
            }
        }
    }
}
