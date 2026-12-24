// -------------------------------------------------------------------------------------------------
// @file       PlanSettingsTests.swift
// @brief      Modular settings layout and shared-draft editing regression coverage
// @details    Uses synthetic bindings and automated-Simulator windows. Rendering never saves or
//             requests notification permission; attachments contain synthetic settings only
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import XCTest
@testable import Plenact


///
/// Verifies readable module heights and draft continuity across settings destinations
///
/// @section    Purpose
///     Catch oversized preference pages and controls that accidentally write while browsing
///
@MainActor
final class PlanSettingsTests: XCTestCase
{
    ///
    /// @fcn        PlanSettingsTests.testSettingsGroupsKeepEveryDestinationAccessibleExactlyOnce
    /// @brief      Verify settings groups keep every destination accessible exactly once
    /// @details    Checks `pages.count` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    func testSettingsGroupsKeepEveryDestinationAccessibleExactlyOnce()
    {
        let pages = PlanSettingsGroup.allCases.flatMap(\.pages)
        XCTAssertEqual(Set(pages), Set(PlanSettingsPage.allCases.filter { $0 != .focusFilters }))
        XCTAssertEqual(pages.count, Set(pages).count)
    }


    ///
    /// @fcn        PlanSettingsTests.testDefaultCardLayoutSeedsNewCardsAndResetsForFutureCards
    /// @brief      Verify default card layout seeds new cards and resets for future cards
    /// @details    Verify a saved layout seeds new Cards and respects explicit layouts and other
    ///             item types Verify a saved layout seeds new Cards and respects explicit layouts
    ///             and other item types
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func testDefaultCardLayoutSeedsNewCardsAndResetsForFutureCards() throws
    {
        let suite    = "Plenact.NewCardLayout.Tests." + UUID().uuidString       /* Isolated settings */
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))            /* Test storage      */
        let layout   = CardSectionLayout(order: [.checklists, .details], hidden: [.activity, .media])
        let settings = LocalProfilePreferences()

        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertNil(NewCardLayoutStore.load(from: defaults))
        XCTAssertTrue(NewCardLayoutStore.save(layout, to: defaults))
        XCTAssertEqual(NewCardLayoutStore.load(from: defaults), layout)

        var card    = KanbanCard(id: 1, word: "New Card", listTitle: "Synthetic List")
        var note    = KanbanCard(id: 2, word: "New Note", listTitle: "Synthetic List", presentation: .note,
            appearance: ItemAppearance(studioSurface: StudioSurface(material: .plain)))
        var divider = KanbanCard(id: 3, word: "Section", listTitle: "Synthetic List", isDivider: true)
        var custom  = KanbanCard(id: 4, word: "Template Card", listTitle: "Synthetic List",
            sectionLayout: CardSectionLayout(hidden: [.details]))
        let authored = custom.sectionLayout                             /* Explicit Card override */

        NewCardAppearanceDefaults.apply(to: &card, preferences: settings, defaults: defaults)
        NewCardAppearanceDefaults.apply(to: &note, preferences: settings, defaults: defaults)
        NewCardAppearanceDefaults.apply(to: &divider, preferences: settings, defaults: defaults)
        NewCardAppearanceDefaults.apply(to: &custom, preferences: settings, defaults: defaults)

        XCTAssertEqual(card.sectionLayout, layout)
        XCTAssertNil(note.sectionLayout)
        XCTAssertNil(divider.sectionLayout)
        XCTAssertEqual(custom.sectionLayout, authored)
        XCTAssertEqual(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(card)).sectionLayout, layout)

        XCTAssertTrue(NewCardLayoutStore.save(CardSectionLayout(), to: defaults))
        XCTAssertNil(NewCardLayoutStore.load(from: defaults))
        var next = KanbanCard(id: 5, word: "After reset", listTitle: "Synthetic List")

        NewCardAppearanceDefaults.apply(to: &next, preferences: settings, defaults: defaults)
        XCTAssertNil(next.sectionLayout)
        XCTAssertEqual(card.sectionLayout, layout)
    }


    ///
    /// Draft for PlanSettingsTests
    ///
    /// @section    Purpose
    ///     Share synthetic planning preferences, weekday selection, and save counts across test
    ///     pages
    ///
    private final class Draft: ObservableObject
    {
        @Published var confirmsListMoves = true
        @Published var preferences = LocalProfilePreferences()          /* Planning and display choices */
        @Published var weekday     = 2                                  /* Calendar weekday number      */
        var saves                  = 0                                  /* Number of requested saves    */
    }


    ///
    /// Page for PlanSettingsTests
    ///
    /// @section    Purpose
    ///     Binds the same synthetic draft into each focused page
    ///
    private struct Page: View
    {
        @ObservedObject var draft: Draft        /* Local editing draft          */
        let page: PlanSettingsPage              /* Current settings destination */

        ///
        /// @fcn        PlanSettingsTests.Page.body
        /// @brief      Build the page interface
        /// @details    Composes `NavigationStack`, `PlanSettingsModulePage` and `KanbanList` for
        ///             Page
        ///
        /// @return     (some View) page content
        ///
        var body: some View     /* Page layout */
        {
            NavigationStack
            {
                PlanSettingsModulePage(page: page, preferences: $draft.preferences,
                    firstWeekday: $draft.weekday, moveConfirmation: $draft.confirmsListMoves, lists: [KanbanList(id: 1, title: "Synthetic List", cards: [])],
                    onSave: {
                        draft.saves += 1
                    }, onStudio: {}, onTemplates: {}, onShortcuts: {})
            }
        }
    }


    ///
    /// @fcn        PlanSettingsTests.descendants(_:of:)
    /// @brief      Collect native controls or scrollers beneath a rendered SwiftUI page
    /// @details    Uses `view.subviews.flatMap`
    ///
    /// @param[in]  view  Root to inspect
    /// @param[in]  type  Native view type to collect
    ///
    /// @return     ([T]) Matching views including the root
    ///
    private func descendants<T: UIView>(_ view: UIView, of type: T.Type) -> [T]
    {
        ((view as? T).map { [$0] } ?? [])
            + view.subviews.flatMap { descendants($0, of: type) }
    }


    ///
    /// @fcn        PlanSettingsTests.testFocusedPagesFitPhoneWithoutSaving
    /// @brief      Keep normal-size preference modules within one-and-a-half screens
    /// @details    Checks `fullHeight`, `draft.preferences` and `draft.weekday` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window or rendering failures
    ///
    func testFocusedPagesFitPhoneWithoutSaving() async throws
    {
        let scene    =                                                  /* Owning window scene     */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)        /* Prior key window        */
        let window   = UIWindow(windowScene: scene)                     /* Synthetic scene window  */
        let draft    = Draft()                                          /* Local editing draft     */
        let original = PlanPreferencesStore.load()                      /* Baseline before changes */

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }

        for page in PlanSettingsPage.allCases where page != .review
        {
            let host =                                                          /* Synthetic SwiftUI host */
                UIHostingController(rootView: Page(draft: draft, page: page)
                .environment(\.dynamicTypeSize, .large))

            window.rootViewController = host

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(200))
            host.view.layoutIfNeeded()

            let scroll =                                                                        /* Native scroll view */
                try XCTUnwrap(descendants(host.view, of: UIScrollView.self)
                .filter { $0.bounds.height > 100 }.max { $0.bounds.height < $1.bounds.height })
            let fullHeight =                                                                    /* Full height        */
                scroll.contentSize.height + scroll.adjustedContentInset.top
                + scroll.adjustedContentInset.bottom

            print("SETTINGS_PAGE_HEIGHT", page.rawValue, fullHeight, "viewport", scroll.bounds.height)
            XCTAssertLessThanOrEqual(fullHeight, scroll.bounds.height * 1.5 + 2, page.title)

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)        /* Synthetic test evidence */

            attachment.name = "PlanSettings-" + page.rawValue
            attachment.lifetime = .keepAlways

            add(attachment)
        }

        XCTAssertEqual(draft.preferences, LocalProfilePreferences())
        XCTAssertEqual(draft.weekday, 2)
        XCTAssertEqual(draft.saves, 0)
        XCTAssertEqual(PlanPreferencesStore.load(), original)
    }


    ///
    /// @fcn        PlanSettingsTests.testDirectoriesAndReminderEditorFitPhone
    /// @brief      Keep the main menu, Studio directory and review editor compact without saving
    /// @details    Checks `fullHeight` and `PlanPreferencesStore.load` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window or rendering failures
    ///
    func testDirectoriesAndReminderEditorFitPhone() async throws
    {
        let scene                      =                                        /* Owning window scene          */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous                   =                                        /* Prior key window             */
            scene.windows.first(where: \.isKeyWindow)
        let window                     = UIWindow(windowScene: scene)           /* Synthetic scene window       */
        let original                   = PlanPreferencesStore.load()            /* Baseline before changes      */
        let views: [(String, AnyView)] = [                                      /* Rendered or configured views */
            ("menu", AnyView(PlanSettingsView(lists: [], onSaveProfile: { _ in XCTFail(
                "Rendering must not save"
            ) }))),
            ("studio", AnyView(NavigationStack { StudioSettingsView() })),
            ("review", AnyView(ReviewRhythmSettingsView()))
        ]

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)

        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }

        for (name, view) in views
        {
            let host =                                                                          /* Synthetic SwiftUI host */
                UIHostingController(rootView: view.environment(\.dynamicTypeSize, .large))

            window.rootViewController = host

            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(250))
            host.view.layoutIfNeeded()

            let scroll =                                                                        /* Native scroll view */
                try XCTUnwrap(descendants(host.view, of: UIScrollView.self)
                .filter { $0.bounds.height > 100 }.max { $0.bounds.height < $1.bounds.height })
            let fullHeight =                                                                    /* Full height        */
                scroll.contentSize.height + scroll.adjustedContentInset.top
                + scroll.adjustedContentInset.bottom

            print("SETTINGS_PAGE_HEIGHT", name, fullHeight, "viewport", scroll.bounds.height)
            XCTAssertLessThanOrEqual(fullHeight, scroll.bounds.height * 1.5 + 2, name)

            let image =                                                 /* Image used by this operation */
                UIGraphicsImageRenderer(bounds: host.view.bounds).image
            {
                _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)        /* Synthetic test evidence */

            attachment.name = "PlanSettings-" + name
            attachment.lifetime = .keepAlways

            add(attachment)
        }

        XCTAssertEqual(PlanPreferencesStore.load(), original)
    }


    ///
    /// @fcn        PlanSettingsTests.testEditingAndSwitchingModulesRetainsUnsavedDraft
    /// @brief      A native toggle changes only the shared draft and survives visiting another
    ///             module
    /// @details    Checks `draft.preferences`, `draft.confirmsListMoves` and `draft.saves` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Window, control or rendering failures
    ///
    func testEditingAndSwitchingModulesRetainsUnsavedDraft() async throws
    {
        let scene    =                                                                  /* Owning window scene     */
            try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)                        /* Prior key window        */
        let window   = UIWindow(windowScene: scene)                                     /* Synthetic scene window  */
        let draft    = Draft()                                                          /* Local editing draft     */
        let original = PlanPreferencesStore.load()                                      /* Baseline before changes */
        let host     =                                                                  /* Synthetic SwiftUI host  */
            UIHostingController(rootView: Page(draft: draft, page: .navigation))

        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host

        window.makeKeyAndVisible()
        defer
        {
            window.isHidden = true
            window.rootViewController = nil

            previous?.makeKeyAndVisible()
        }
        try await Task.sleep(for: .milliseconds(250))
        host.view.layoutIfNeeded()

        let control =                                                           /* Native input control       */
            try XCTUnwrap(descendants(host.view, of: UISwitch.self).first)
        let before  = draft.preferences                                         /* State before the operation */

        let originalMoveChoice = draft.confirmsListMoves
        control.setOn(!control.isOn, animated: false)
        control.sendActions(for: .valueChanged)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(draft.preferences != before || draft.confirmsListMoves != originalMoveChoice)
        let editedMoveChoice = draft.confirmsListMoves

        let edited = draft.preferences          /* Snapshot after requested edits */

        host.rootView = Page(draft: draft, page: .maps)

        try await Task.sleep(for: .milliseconds(150))

        host.rootView = Page(draft: draft, page: .navigation)

        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(draft.preferences, edited)
        XCTAssertEqual(draft.confirmsListMoves, editedMoveChoice)
        XCTAssertEqual(draft.saves, 0)
        XCTAssertEqual(PlanPreferencesStore.load(), original)
    }
}


/// @section Purpose
///     Verify first-run state is resumable, optional, and never a destructive data reset
extension PlanSettingsTests
{
    ///
    /// @fcn        PlanSettingsTests.testFirstRunEligibilityResumeAndCompletionPreserveWorkspace
    /// @brief      Distinguish a fresh install from existing data and retain explicitly unfinished
    ///             setup
    /// @details    Checks that `fresh.freshWorkspace` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic suite creation or setup encoding fails
    ///
    func testFirstRunEligibilityResumeAndCompletionPreserveWorkspace() throws
    {
        let suite = "Plenact.FirstRun.Tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let fresh = try XCTUnwrap(FirstRunSetup.pending(in: defaults))
        XCTAssertTrue(fresh.freshWorkspace)
        XCTAssertNil(defaults.object(forKey: FirstRunSetup.key), "Detection is read-only")
        try FirstRunSetup.save(fresh, to: defaults)
        defaults.set(Data("[]".utf8), forKey: "Plenact.Board.v1")
        var resumed = try XCTUnwrap(FirstRunSetup.pending(in: defaults))
        resumed.step = .preferences
        try FirstRunSetup.save(resumed, to: defaults)
        XCTAssertEqual(FirstRunSetup.pending(in: defaults)?.step, .preferences)
        try FirstRunSetup.finish(resumed, in: defaults)
        XCTAssertNil(FirstRunSetup.pending(in: defaults))
        XCTAssertEqual(defaults.data(forKey: "Plenact.Board.v1"), Data("[]".utf8))
        defaults.removeObject(forKey: FirstRunSetup.key)
        XCTAssertNil(FirstRunSetup.pending(in: defaults), "Existing users are not reset or interrupted")
        try FirstRunSetup.save(FirstRunSetup.Progress(freshWorkspace: false), to: defaults)
        XCTAssertNotNil(FirstRunSetup.pending(in: defaults), "Personalization can be reopened explicitly")
    }


    ///
    /// @fcn        PlanSettingsTests.testFreshWeekIsNeutralAndJmrRequiresExplicitSelection
    /// @brief      Keep fresh Weeks empty while retaining Jmr and every other existing template
    /// @details    Checks that `library.defaultWeekID` is nil and `empty.hasContent` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic defaults, routine validation, or template application fails
    ///
    func testFreshWeekIsNeutralAndJmrRequiresExplicitSelection() throws
    {
        let suite = "Plenact.FirstRun.Neutral." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let library = try PlanningRoutineStore.load(from: defaults)
        XCTAssertNil(library.defaultWeekID)
        XCTAssertTrue(library.templates.contains { $0.id == PlanningRoutineLibrary.jmrID })
        let empty = try PlanningRoutineStore.newWeek(for: .now, calendar: .current, defaults: defaults)
        XCTAssertFalse(empty.hasContent)
        XCTAssertFalse(try PlanningRoutineStore.newWeek(for: .now.addingTimeInterval(7 * 86400),
            calendar: .current, defaults: defaults).hasContent)
        var progress = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        progress.appliedTemplateID = PlanningRoutineLibrary.jmrID
        progress.appliedTemplateName = "Jmr"
        progress.appliedWeekTemplate = true
        progress.useAsDefault = true
        try FirstRunSetup.save(progress, to: defaults)
        try FirstRunSetup.finish(progress, in: defaults)
        XCTAssertNil(FirstRunSetup.pending(in: defaults))
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults).defaultWeekID,
                       PlanningRoutineLibrary.jmrID)
        XCTAssertTrue(try PlanningRoutineStore.newWeek(for: .now, calendar: .current,
            defaults: defaults).hasContent)
        XCTAssertNil(defaults.object(forKey: LocalProfileStore.storageKey),
            "Selecting a template does not create a local profile or online account")
    }


    ///
    /// @fcn        PlanSettingsTests.testFirstRunFailedDefaultChoiceDoesNotCompleteOrRewriteTemplates
    /// @brief      Reject an unavailable selected routine while retaining progress and saved
    ///             template bytes
    /// @details    Checks `FirstRunSetup.finish`, `FirstRunSetup.pending` and `defaults.data`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Fixture suite or template encoding fails
    ///
    func testFirstRunFailedDefaultChoiceDoesNotCompleteOrRewriteTemplates() throws
    {
        let suite = "Plenact.FirstRun.Failure." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let baseline = try PlanningRoutineStore.load(from: defaults)
        try PlanningRoutineStore.save(baseline, baseline: baseline, to: defaults)
        let bytes = defaults.data(forKey: PlanningRoutineStore.key)
        var progress = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        progress.appliedTemplateID = UUID()
        progress.appliedWeekTemplate = true
        progress.useAsDefault = true
        try FirstRunSetup.save(progress, to: defaults)
        XCTAssertThrowsError(try FirstRunSetup.finish(progress, in: defaults))
        XCTAssertEqual(FirstRunSetup.pending(in: defaults), progress)
        XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), bytes)
    }


    ///
    /// @fcn        PlanSettingsTests.testFirstRunScreensRenderWithoutWriting
    /// @brief      Render each setup stage on a phone using an isolated template library and no
    ///             save actions
    /// @details    Checks that `host.view.bounds.isEmpty` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Scene, hosting, or fixture setup fails
    ///
    func testFirstRunScreensRenderWithoutWriting() async throws
    {
        let suite = "Plenact.FirstRun.Render." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first { $0.isKeyWindow }
        let animationsWereEnabled = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        defer { UIView.setAnimationsEnabled(animationsWereEnabled) }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        var applied = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        applied.appliedTemplateName = "My week"
        var saved = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        saved.savedTemplateName = "My routine"
        let steps = [FirstRunSetup.Step.welcome, .profile, .preferences, .startingPoint].map {
            FirstRunSetup.Progress(step: $0, freshWorkspace: true)
        }
        let fixtures = (steps + [applied, saved]).map { ($0, DynamicTypeSize.large) }
            + [(applied, .accessibility3)]
        for (index, fixture) in fixtures.enumerated()
        {
            let (progress, typeSize) = fixture
            let view = FirstRunSetupView(
                progress: progress, profile: nil,
                lists: [], onProgress: { _ in XCTFail("Rendering must not advance setup"); return false },
                onSaveProfile: { _ in XCTFail("Rendering must not save a profile") },
                onPreferences: { _, _ in XCTFail("Rendering must not save preferences"); return false },
                onFinish: { XCTFail("Rendering must not finish setup"); return false }, defaults: defaults)
            window.rootViewController = nil
            let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, typeSize))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(850))
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            XCTAssertFalse(host.view.bounds.isEmpty)
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image {
                host.view.layer.render(in: $0.cgContext)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "First run - \(index) - \(progress.step)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertNil(defaults.object(forKey: FirstRunSetup.key))
        XCTAssertNil(defaults.object(forKey: PlanningRoutineStore.key))
        XCTAssertNil(defaults.object(forKey: LocalProfileStore.storageKey))
    }
}


/// @section Purpose
///     Check personal routine drafts, isolated publication, and saved-template conflict protection
extension PlanSettingsTests
{
    ///
    /// @fcn        PlanSettingsTests.testGuidedRoutineDraftPublicationAndConflict
    /// @brief      Retain a draft, publish idempotently, and reject overwriting another template
    ///             edit
    /// @details    Checks `template.kind`, `template.itemCount` and `GuidedRoutineDraft.canPublish`
    ///             against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic defaults, draft creation, or checked publication fails
    ///
    func testGuidedRoutineDraftPublicationAndConflict() throws
    {
        let suite = "Plenact.Routine.Draft." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let original = try PlanningRoutineStore.load(from: defaults)
        let liveBytes = Data("untouched live plans".utf8)
        defaults.set(liveBytes, forKey: PlanningCalendarStore.key)
        var draft = GuidedRoutineDraft()
        draft.kind = .day
        draft.name = "My quiet morning"
        try draft.begin(on: .now, calendar: .current)
        var template = try XCTUnwrap(draft.template)
        XCTAssertEqual(template.kind, .day)
        XCTAssertEqual(template.itemCount, 0)
        XCTAssertFalse(GuidedRoutineDraft.canPublish(template))
        template.collection.lists[0].cards.append(
            KanbanCard(id: 1, word: "Make room to think",
                       listTitle: template.collection.lists[0].title))
        draft.template = template
        var progress = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        progress.routineDraft = draft
        try FirstRunSetup.save(progress, to: defaults)
        XCTAssertEqual(FirstRunSetup.pending(in: defaults)?.routineDraft, draft)
        XCTAssertNil(defaults.object(forKey: PlanningRoutineStore.key))
        try draft.publish(to: defaults)
        try draft.publish(to: defaults)
        let saved = try PlanningRoutineStore.load(from: defaults)
        XCTAssertEqual(saved.templates.count, original.templates.count + 1)
        XCTAssertEqual(Array(saved.templates.dropLast()), original.templates)
        XCTAssertEqual(saved.defaultWeekID, original.defaultWeekID)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), liveBytes)
        var changed = saved
        let index = try XCTUnwrap(changed.templates.firstIndex { $0.id == template.id })
        changed.templates[index].name = "Edited elsewhere"
        let changedSaved = try PlanningRoutineStore.save(changed, baseline: saved, to: defaults)
        draft.template?.name = "My next version"
        XCTAssertThrowsError(try draft.publish(to: defaults))
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults), changedSaved)
        XCTAssertEqual(draft.template?.name, "My next version")
    }


    ///
    /// @fcn        PlanSettingsTests.testGuidedWeekAnchorsAndSavedOnlyDefault
    /// @brief      Map each weekday correctly and permit an explicitly saved Week as the future
    ///             default
    /// @details    Checks `template.calendar.component`, `PlanningRoutineStore.load` and
    ///             `defaults.object` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic defaults, capture, or checked template storage fails
    ///
    func testGuidedWeekAnchorsAndSavedOnlyDefault() throws
    {
        let suite = "Plenact.Routine.Week." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var draft = GuidedRoutineDraft()
        draft.kind = .week
        draft.name = "A week that works for me"
        try draft.begin(on: .now, calendar: .current)
        var template = try XCTUnwrap(draft.template)
        for (weekday, listID) in template.weekdays
        {
            let anchor = GuidedRoutineDraft.anchor(for: listID, in: template)
            XCTAssertEqual(template.calendar.component(.weekday, from: anchor), weekday)
        }
        template.collection.lists[0].cards.append(
            KanbanCard(id: 1, word: "A small beginning",
                       listTitle: template.collection.lists[0].title))
        draft.template = template
        try draft.publish(to: defaults)
        var progress = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        progress.savedTemplateID = template.id
        progress.useAsDefault = true
        try FirstRunSetup.finish(progress, in: defaults)
        XCTAssertEqual(try PlanningRoutineStore.load(from: defaults).defaultWeekID, template.id)
        XCTAssertNil(defaults.object(forKey: PlanningCalendarStore.key))
        XCTAssertTrue(try PlanningRoutineStore.newWeek(for: .now, calendar: .current,
            defaults: defaults).hasContent)
    }


    ///
    /// @fcn        PlanSettingsTests.testGuidedRoutineScreensRenderWithoutPublishing
    /// @brief      Render the creator and its shared editor without writing templates or live plans
    /// @details    Checks `defaults.object` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Hosting scene or empty routine capture fails
    ///
    func testGuidedRoutineScreensRenderWithoutPublishing() async throws
    {
        let suite = "Plenact.Routine.Render." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        let animations = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        defer
        {
            UIView.setAnimationsEnabled(animations)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKeyAndVisible()
        }
        var draft = GuidedRoutineDraft()
        draft.name = "My workday"
        try draft.begin(on: .now, calendar: .current)
        var template = try XCTUnwrap(draft.template)
        template.collection.lists[0].cards.append(
            KanbanCard(id: 1, word: "A small beginning",
                       listTitle: template.collection.lists[0].title))
        draft.template = template
        draft.stage = .review
        let review = draft
        draft.publishedTemplate = template
        draft.stage = .saved
        let examples = PlanningRoutineLibrary.seeded.templates
        var views: [(String, AnyView)] = [("Empty dashboard", AnyView(YourRoutineView(defaults: defaults)))]
        let demo = try XCTUnwrap(UserDefaults(suiteName: suite + ".demo"))
        defer { demo.removePersistentDomain(forName: suite + ".demo") }
        let baseline = try PlanningRoutineStore.load(from: demo)
        var selected = baseline
        selected.defaultWeekID = PlanningRoutineLibrary.jmrID
        _ = try PlanningRoutineStore.save(selected, baseline: baseline, to: demo)
        views.append(("Dashboard", AnyView(YourRoutineView(defaults: demo))))
        for (name, value) in [("Beginning", GuidedRoutineDraft()), ("Review", review), ("Saved", draft)]
        {
            views.append((name, AnyView(GuidedRoutineCreationView(initial: value,
                calendar: .current, examples: examples,
                onDraft: { _ in true }, onSaved: { _ in true },
                onApply: { _ in XCTFail("Rendering must not apply") }, onDiscard: { false },
                defaults: defaults))))
        }
        for page in 0...3
        {
            var guided = GuidedRoutineDraft.shapedWeek(calendar: .current)
            guided.shape?.page = page
            guided.shape?.focus.title = "Write a chapter"
            views.append(("Shape \(page)", AnyView(GuidedRoutineCreationView(initial: guided,
                calendar: .current, examples: examples,
                onDraft: { _ in true }, onSaved: { _ in XCTFail("Unexpected publication"); return false },
                onApply: { _ in XCTFail("Rendering must not apply") }, onDiscard: { false },
                defaults: defaults))))
        }
        views.append(("Editor", AnyView(PlanningTemplateEditor(template: template,
            isGuided: true, examples: examples, onSave: { _ in false }))))
        for (name, view) in views
        {
            window.rootViewController = nil
            let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, .large))
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .milliseconds(350))
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image {
                host.view.layer.render(in: $0.cgContext)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Own routine - \(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertNil(defaults.object(forKey: PlanningRoutineStore.key))
        XCTAssertNil(defaults.object(forKey: PlanningCalendarStore.key))
    }

}


/// @section Purpose
///     Keep Skip setup independent of template application and workspace reset operations
extension PlanSettingsTests
{
    ///
    /// @fcn        PlanSettingsTests.testSkippingSetupPreservesPlansAndAbsentProfile
    /// @brief      Skip even a pending default choice without changing templates, plans, or user
    ///             details
    /// @details    Checks `FirstRunSetup.pending`, `defaults.data` and `defaults.object` against
    ///             the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Synthetic preferences or setup encoding fails
    ///
    func testSkippingSetupPreservesPlansAndAbsentProfile() throws
    {
        let suite = "Plenact.FirstRun.Skip." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let library = try PlanningRoutineStore.load(from: defaults)
        try PlanningRoutineStore.save(library, baseline: library, to: defaults)
        let templates = defaults.data(forKey: PlanningRoutineStore.key)
        for plans in [Data("empty Week".utf8), Data("Week containing user content".utf8)]
        {
            defaults.set(plans, forKey: PlanningCalendarStore.key)
            var progress = FirstRunSetup.Progress(freshWorkspace: false)
            progress.defaultTemplateID = PlanningRoutineLibrary.jmrID
            progress.useAsDefault = true
            try FirstRunSetup.save(progress, to: defaults)
            try FirstRunSetup.skip(progress, in: defaults)
            XCTAssertNil(FirstRunSetup.pending(in: defaults))
            XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), plans)
            XCTAssertEqual(defaults.data(forKey: PlanningRoutineStore.key), templates)
            XCTAssertNil(defaults.object(forKey: LocalProfileStore.storageKey))
        }
    }
}


extension PlanSettingsTests
{
    ///
    /// @fcn        PlanSettingsTests.testSetupFutureWeeksDefaultOnAndRetainsExplicitOffWhenResumed
    /// @brief      Verify setup future weeks default on and retains explicit off when resumed
    /// @details    Checks that `progress.useAsDefault` is true
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testSetupFutureWeeksDefaultOnAndRetainsExplicitOffWhenResumed() throws
    {
        let suite = "Plenact.Setup.DefaultWeek.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var progress = FirstRunSetup.Progress(freshWorkspace: true)
        XCTAssertTrue(progress.useAsDefault)
        progress.useAsDefault = false
        try FirstRunSetup.save(progress, to: defaults)
        XCTAssertFalse(try XCTUnwrap(FirstRunSetup.pending(in: defaults)).useAsDefault)
    }


    ///
    /// @fcn        PlanSettingsTests.testTurningFutureWeeksOffClearsPriorDefaultWithoutChangingCurrentPlans
    /// @brief      Verify turning future weeks off clears prior default without changing current
    ///             plans
    /// @details    Checks `PlanningRoutineStore.load`, `defaults.data` and
    ///             `PlanningRoutineStore.newWeek` against the expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testTurningFutureWeeksOffClearsPriorDefaultWithoutChangingCurrentPlans() throws
    {
        let suite = "Plenact.Setup.BlankWeeks.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let baseline = try PlanningRoutineStore.load(from: defaults)
        var library = baseline
        library.defaultWeekID = PlanningRoutineLibrary.jmrID
        try PlanningRoutineStore.save(library, baseline: baseline, to: defaults)
        let current = Data("Retained current plans".utf8)
        defaults.set(current, forKey: PlanningCalendarStore.key)
        var progress = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: false)
        progress.appliedTemplateID = PlanningRoutineLibrary.jmrID
        progress.appliedWeekTemplate = true
        progress.useAsDefault = false
        try FirstRunSetup.finish(progress, in: defaults)
        XCTAssertNil(try PlanningRoutineStore.load(from: defaults).defaultWeekID)
        XCTAssertEqual(defaults.data(forKey: PlanningCalendarStore.key), current)
        XCTAssertFalse(try PlanningRoutineStore.newWeek(for: .now.addingTimeInterval(7 * 86400),
            calendar: .current, defaults: defaults).hasContent)
    }
}

extension PlanSettingsTests
{
    ///
    /// @fcn        PlanSettingsTests.testOutgoingRoutinePreviewSurvivesUseThisDraft
    /// @brief      Verify outgoing routine preview survives use this draft
    /// @details    Checks that `source.shape.routineQuestions` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testOutgoingRoutinePreviewSurvivesUseThisDraft() throws
    {
        var draft = GuidedRoutineDraft.shapedWeek(calendar: .current)
        draft.shape?.page = 3
        draft.shape?.focus.title = "Write"
        let source = Binding(get: { draft }, set: { draft = $0 })
        let preview = try XCTUnwrap(source.shape.routineQuestions)
        let title = preview.focus.title
        title.wrappedValue = "Read"
        XCTAssertEqual(draft.shape?.focus.title, "Read")

        let outgoing = try XCTUnwrap(source.shape.routineQuestions)
        var review = draft
        review.template = try XCTUnwrap(draft.shape).makeTemplate(name: draft.name, date: .now,
            calendar: .current, root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        review.shape = nil
        review.stage = .review
        source.wrappedValue = review

        XCTAssertNil(source.shape.routineQuestions)
        XCTAssertEqual(outgoing.focus.title.wrappedValue, "Read")
        XCTAssertEqual(preview.page.wrappedValue, 3)
        title.wrappedValue = "Late edit"
        outgoing.page.wrappedValue = 2
        XCTAssertEqual(draft, review)
    }


    ///
    /// @fcn        PlanSettingsTests.testShapeWeekResumesBeforePublishingAndMapsLocalTimes
    /// @brief      Verify shape week resumes before publishing and maps local times
    /// @details    Checks that `draft.template` is nil and `monday.cards.last?.startDate` is nil
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testShapeWeekResumesBeforePublishingAndMapsLocalTimes() throws
    {
        let suite = "Plenact.Shape." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
        calendar.firstWeekday = 2
        let date = try XCTUnwrap(PlanningDate.date("2026-12-16", calendar: calendar))
        var draft = GuidedRoutineDraft.shapedWeek(calendar: calendar)
        var shape = try XCTUnwrap(draft.shape)
        shape.page = 2
        shape.wake = .init(title: "Wake", days: Set(1...7), minutes: 420)
        shape.commitments = [.init(title: "School pickup", days: [2], minutes: 945)]
        shape.focus = .init(title: " Write ", days: [2], minutes: 615)
        shape.habit = .init(title: "Walk", days: [2])
        shape.goal.title = "Finish a chapter"
        draft.shape = shape
        var progress = FirstRunSetup.Progress(step: .startingPoint, freshWorkspace: true)
        progress.routineDraft = draft
        try FirstRunSetup.save(progress, to: defaults)
        XCTAssertEqual(FirstRunSetup.pending(in: defaults)?.routineDraft, draft)
        XCTAssertNil(draft.template)
        XCTAssertEqual(RoutineShape.weekdays(calendar), [2, 3, 4, 5, 6, 7, 1])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let template = try shape.makeTemplate(name: draft.name, date: date, calendar: calendar, root: root)
        let cards = template.collection.lists.flatMap(\.cards)
        XCTAssertEqual(cards.count, 11)
        XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
        let monday = try XCTUnwrap(template.collection.lists.first { $0.id == template.weekdays[2] })
        XCTAssertEqual(monday.cards.map(\.word), ["Wake", "Write", "School pickup", "Walk"])
        XCTAssertNil(monday.cards.last?.startDate)
        let start = try XCTUnwrap(monday.cards[1].startDate)
        XCTAssertEqual(calendar.component(.weekday, from: start), 2)
        XCTAssertEqual(calendar.component(.hour, from: start), 10)
        XCTAssertEqual(calendar.component(.minute, from: start), 15)
        XCTAssertEqual(shape.goal.days, [1])
        XCTAssertFalse(try PlanningRoutineStore.load(from: defaults).templates.contains { $0.id == template.id })
        draft.shape = nil
        draft.template = template
        draft.stage = .review
        try draft.publish(to: defaults)
        XCTAssertTrue(try PlanningRoutineStore.load(from: defaults).templates.contains { $0.id == template.id })
        XCTAssertNil(defaults.object(forKey: PlanningCalendarStore.key))
    }


    ///
    /// @fcn        PlanSettingsTests.testShapeWeekRequiresValidActivitiesAndSupportsOlderDrafts
    /// @brief      Verify shape week requires valid activities and supports older drafts
    /// @details    Checks that `shape.problem` is present
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testShapeWeekRequiresValidActivitiesAndSupportsOlderDrafts() throws
    {
        let legacy = Data(#"{"name":"Personal","stage":"beginning","kind":"Week"}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(GuidedRoutineDraft.self, from: legacy).shape)
        var shape = RoutineShape(calendar: .current)
        XCTAssertNotNil(shape.problem)
        shape.rest = .init(title: "Recharge", days: [])
        XCTAssertNotNil(shape.problem)
        shape.rest.days = [7]
        shape.rest.minutes = 1440
        XCTAssertNotNil(shape.problem)
        shape.rest.minutes = nil
        XCTAssertNil(shape.problem)
        XCTAssertEqual(shape.count, 1)
        XCTAssertTrue(shape.items(on: 1).isEmpty)
    }
}


extension PlanSettingsTests {
    ///
    /// @fcn        PlanSettingsTests.continuityFixture
    /// @brief      Resolve continuity fixture for PlanSettingsTests
    /// @details    Uses `PlanningDate.date`, `DatedPlanningWeek.make` and
    ///             `week.collection.lists.firstIndex`
    ///
    /// @return     ((PlanningRoutineLibrary, PlanningCalendarDocument)) continuity fixture
    ///
    /// @throws     Propagates errors from the throwing calls in continuityFixture
    ///
    private func continuityFixture() throws -> (PlanningRoutineLibrary, PlanningCalendarDocument) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let date = try XCTUnwrap(PlanningDate.date("2026-01-05", calendar: calendar))
        var week = DatedPlanningWeek.make(for: date, calendar: calendar)
        let monday = try XCTUnwrap(week.collection.lists.firstIndex { $0.id == week.dayListIDs["2026-01-05"] })
        let start = try XCTUnwrap(calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date))
        week.collection.lists[monday].cards = [KanbanCard(id: 42, word: "Walk", listTitle: "Monday",
            startDate: start, dueDate: start.addingTimeInterval(1800), checklists: [],
            startDateKind: .dateAndTime, dueDateKind: .dateAndTime)]
        let source = try PlanningRoutineTemplate.capture(name: "Fresh air", week: week, calendar: calendar)
        var library = PlanningRoutineLibrary(templates: [source], defaultWeekID: source.id)
        library = library.recordingChanges(from: .seeded, at: date)
        let weeks = try (0..<3).map { offset -> DatedPlanningWeek in
            let day = try XCTUnwrap(calendar.date(byAdding: .day, value: 7 * offset, to: date))
            return try PlanningTemplateApplication.apply(source, to: .make(for: day, calendar: calendar),
                date: day, calendar: calendar, mode: .add, revisionID: library.history(for: source.id).first?.id,
                now: calendar.startOfDay(for: date))
        }
        return (library, PlanningCalendarDocument(currentWeekKey: weeks[2].startKey, firstWeekday: 2, weeks: weeks))
    }


    ///
    /// @fcn        PlanSettingsTests.testRoutineProvenanceSurvivesMovesAndCodingButCopiesAreIndependent
    /// @brief      Verify routine provenance survives moves and coding but copies are independent
    /// @details    Checks that `item.isInactive` is false
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRoutineProvenanceSurvivesMovesAndCodingButCopiesAreIndependent() throws {
        let (library, document) = try continuityFixture()
        let week = document.weeks[0]
        let item = try XCTUnwrap(week.collection.lists.flatMap(\.cards).first)
        let origin = try XCTUnwrap(item.routineOrigin)
        XCTAssertFalse(item.isInactive)
        XCTAssertEqual(origin.activityID, 42)
        XCTAssertEqual(origin.revisionID, library.revisions?.first?.id)
        XCTAssertEqual(origin.start, item.startSchedule)
        XCTAssertEqual(origin.day, "2026-01-05")
        let moved = item.replacingLocation(id: 501, listTitle: "Tuesday")
        XCTAssertEqual(moved.routineOrigin, origin)
        XCTAssertNil(item.replacingLocation(id: 502, listTitle: "Tuesday", creationDate: .now).routineOrigin)
        let captured = try PlanningRoutineTemplate.capture(name: "Copy", week: week, calendar: document.calendar)
        XCTAssertNil(captured.collection.lists.flatMap(\.cards).first?.routineOrigin)
        let data = try JSONEncoder().encode(document)
        XCTAssertEqual(try JSONDecoder().decode(PlanningCalendarDocument.self, from: data), document)
        let old = KanbanCard(id: 1, word: "Walk", listTitle: "Monday")
        XCTAssertNil(try JSONDecoder().decode(KanbanCard.self, from: JSONEncoder().encode(old)).routineOrigin)
    }


    ///
    /// @fcn        PlanSettingsTests.testRoutineReflectionRequiresDistinctWeeksAndNeverRewritesLivePlans
    /// @brief      Verify routine reflection requires distinct weeks and never rewrites live plans
    /// @details    Checks `report`, `result.adjusted` and `preview.weekdays` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRoutineReflectionRequiresDistinctWeeksAndNeverRewritesLivePlans() throws {
        var (library, document) = try continuityFixture()
        let calendar = document.calendar
        let now = try XCTUnwrap(PlanningDate.date("2026-01-25", calendar: calendar))

        ///
        /// @fcn        PlanSettingsTests.testRoutineReflectionRequiresDistinctWeeksAndNeverRewritesLivePlans.report
        /// @brief      Resolve report
        /// @details    Uses `RoutineLookBack.read`
        ///
        /// @return     (RoutineLookBack) report
        ///
        func report() -> RoutineLookBack {
            RoutineLookBack.read(document, week: document.currentWeekKey, library: library, calendar: calendar, now: now)
        }


        XCTAssertNil(report().suggestion)
        for i in document.weeks.indices {
            var week = document.weeks[i]
            let source = try XCTUnwrap(week.collection.lists.firstIndex { !$0.cards.isEmpty })
            let next = try XCTUnwrap(PlanningDate.days(in: week.startKey, calendar: calendar).dropFirst().first)
            let target = try XCTUnwrap(week.collection.lists.firstIndex {
                $0.id == week.dayListIDs[PlanningDate.key(next, calendar: calendar)]
            })
            let card = week.collection.lists[source].cards.removeFirst()
            week.collection.lists[target].cards.append(card.replacingLocation(id: 500, listTitle: "Tuesday"))
            document.weeks[i] = week
            if i < 2 { XCTAssertNil(report().suggestion) }
        }
        let before = document
        let result = report()
        XCTAssertEqual(result.adjusted, 1)
        let suggestion = try XCTUnwrap(result.suggestion)
        let template = library.templates[0]
        let preview = try XCTUnwrap(suggestion.preview(in: template))
        XCTAssertEqual(preview.weekdays[3], suggestion.destinationID)
        XCTAssertEqual(preview.collection.lists.flatMap(\.cards).first?.id, 42)
        XCTAssertEqual(document, before)
        XCTAssertNotEqual(template, preview)
        library.templates[0] = preview
        XCTAssertNil(report().suggestion)
        XCTAssertNil(suggestion.preview(in: preview))
    }


    ///
    /// @fcn        PlanSettingsTests.testRoutineTimePatternSkipsDuplicatesAndPreservesDuration
    /// @brief      Verify routine time pattern skips duplicates and preserves duration
    /// @details    Checks `suggestion.minutes`, `updated.dueDate` and `result` against the expected
    ///             outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRoutineTimePatternSkipsDuplicatesAndPreservesDuration() throws {
        var (library, document) = try continuityFixture()
        let now = try XCTUnwrap(PlanningDate.date("2026-01-25", calendar: document.calendar))

        ///
        /// @fcn        PlanSettingsTests.testRoutineTimePatternSkipsDuplicatesAndPreservesDuration.result
        /// @brief      Resolve result
        /// @details    Uses `RoutineLookBack.read`
        ///
        /// @return     (RoutineSuggestion?) result when available
        ///
        func result() -> RoutineSuggestion? {
            RoutineLookBack.read(document, week: document.currentWeekKey, library: library,
                                 calendar: document.calendar, now: now).suggestion
        }


        for i in document.weeks.indices {
            let day = try XCTUnwrap(document.weeks[i].collection.lists.firstIndex { !$0.cards.isEmpty })
            var card = document.weeks[i].collection.lists[day].cards[0]
            card.startDate = card.startDate?.addingTimeInterval(600)
            document.weeks[i].collection.lists[day].cards[0] = card
        }
        let suggestion = try XCTUnwrap(result())
        XCTAssertEqual(suggestion.minutes, 550)
        let preview = try XCTUnwrap(suggestion.preview(in: library.templates[0]))
        let updated = try XCTUnwrap(preview.collection.lists.flatMap(\.cards).first)
        XCTAssertEqual(updated.dueDate, suggestion.activity.dueDate?.addingTimeInterval(600))
        let day = try XCTUnwrap(document.weeks[0].collection.lists.firstIndex { !$0.cards.isEmpty })
        let copy = document.weeks[0].collection.lists[day].cards[0].replacingLocation(id: 500, listTitle: "Monday")
        document.weeks[0].collection.lists[day].cards.append(copy)
        XCTAssertNil(result())
        document.weeks[0].collection.lists[day].cards.removeLast()
        library.revisions?[0].id = UUID()
        XCTAssertNil(result())
    }
}

extension PlanSettingsTests {
    ///
    /// @fcn        PlanSettingsTests.testRoutineReviewDecisionIsSavedOnlyWithReview
    /// @brief      Verify routine review decision is saved only with review
    /// @details    Checks `JSONDecoder`, `defaults.data` and `saved.routineResponse` against the
    ///             expected outcome
    ///
    /// @return     (Void) Assertion results are reported to XCTest
    ///
    /// @throws     Propagates errors from fixture setup or the operation under test
    ///
    func testRoutineReviewDecisionIsSavedOnlyWithReview() throws {
        let key = "Plenact.RoutineResponseTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        var review = WeeklyReviewRecord(date: .now, calendar: .current)
        let old = try JSONEncoder().encode(review)
        XCTAssertNil(try JSONDecoder().decode(WeeklyReviewRecord.self, from: old).routineResponse)
        review.routineResponse = RoutineResponse(templateID: UUID(), activityID: 42, choice: .later)
        XCTAssertNil(defaults.data(forKey: WeeklyReviewStore.key))
        let saved = try WeeklyReviewStore.save(review, replacing: nil, to: defaults)
        XCTAssertEqual(saved.routineResponse, review.routineResponse)
        let stored = try WeeklyReviewStore.load(from: defaults)
        XCTAssertEqual(stored.records[review.id]?.routineResponse, review.routineResponse)
        XCTAssertNil(defaults.data(forKey: PlanningRoutineStore.key))
        XCTAssertNil(defaults.data(forKey: PlanningCalendarStore.key))
    }
}
