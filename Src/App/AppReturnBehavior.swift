// -------------------------------------------------------------------------------------------------
// @file       AppReturnBehavior.swift
// @brief      Device-local, in-process Home-screen return policy
// @details    Uses monotonic elapsed time, preserves open items/editors, and resets only
//             Library/Activity browsing. No navigation state is added to shared preferences,
//             packages or cloud data. A new process uses the separate daily-opening rule; other
//             launches start on Today. Restoring prior navigation/drafts after termination is a
//             separate feature
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit


///
/// Decides whether a background return should resume or reset a tab's browsing context
///
/// @section    Purpose
///     Keep first activation and transient inactivity separate from a genuine Home-screen absence
///
struct AppReturnSession
{
    static let timeout: Duration = .seconds(300)        /* Foreground return threshold */
    private var departure: ContinuousClock.Instant?     /* Departure operation value   */
    private var protectedAtDeparture = false            /* Protected at departure      */

    ///
    /// @fcn        AppReturnSession.hasBackgroundDeparture
    /// @brief      Check whether AppReturnSession has background departure
    /// @details    Evaluates `departure != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasBackgroundDeparture: Bool    /* Background Departure availability */
    {
        departure != nil
    }

    ///
    /// @fcn        AppReturnSession.hasProtectedDeparture
    /// @brief      Check whether AppReturnSession has protected departure
    /// @details    Evaluates `protectedAtDeparture`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasProtectedDeparture: Bool     /* Protected Departure availability */
    {
        protectedAtDeparture
    }


    ///
    /// @fcn        AppReturnSession.firstListID(in:lists:)
    /// @brief      Prefer the first available dated List in the stored Week, independent of visual
    ///             reordering
    /// @details    Uses `lists.map`, `week?.dayListIDs.sorted` and `dated.first`
    ///
    /// @param[in]  week   Matching retained Week, if available
    /// @param[in]  lists  Active Lists currently displayed by the Board
    ///
    /// @return     (Int?) First dated List, a visible fallback, or nil for an empty Board
    ///
    static func firstListID(in week: DatedPlanningWeek?, lists: [KanbanList]) -> Int?
    {
        let active = Set(lists.map(\.id))                                       /* Active operation state */
        let dated  =                                                            /* Calendar-backed owner  */
            week?.dayListIDs.sorted { $0.key < $1.key }.map(\.value) ?? []

        return dated.first { active.contains($0) } ?? lists.first?.id
    }


    ///
    /// @fcn        AppReturnSession.leftForBackground(at:protected:)
    /// @brief      Record the first background transition without extending an existing absence
    /// @details    Sets `departure` and `protectedAtDeparture` before returning
    ///
    /// @param[in]  instant    Monotonic departure time
    /// @param[in]  protected  Whether an item/editor was open
    ///
    /// @return     (Void) Void; no persisted or shared data changes
    ///
    mutating func leftForBackground(at instant: ContinuousClock.Instant, protected: Bool)
    {
        departure = departure ?? instant
        protectedAtDeparture = protectedAtDeparture || protected
    }


    ///
    /// @fcn        AppReturnSession.becameActive(at:protected:destination:)
    /// @brief      Consume one background interval and resolve its return behavior
    /// @details    Uses `departure.duration`
    ///
    /// @param[in]  instant      Monotonic arrival time, including device sleep
    /// @param[in]  protected    Whether an item/editor is currently open
    /// @param[in]  destination  Active tab; Week and Today retain their browsing context
    ///
    /// @return     (Bool) True only for Library/Activity after five minutes without protected open
    ///             work
    ///
    mutating func becameActive(
        at instant: ContinuousClock.Instant, protected: Bool, destination: AppDestination
    ) -> Bool
    {
        guard let departure else
        {
            return false
        }

        let shouldReset =                                                                               /* Reset decision */
            !protected && !protectedAtDeparture && departure.duration(to: instant) >= Self.timeout
                && (destination == .lists || destination == .saved)

        self.departure = nil
        protectedAtDeparture = false

        return shouldReset
    }
}


///
/// Shares transient return protection and scoped reset requests within the current scene
///
/// @section    Purpose
///     Protect navigated Cards/Notes and inline writing without persisting user content or
///     navigation
///
private struct AppReturnProtectionKey: EnvironmentKey
{
    static let defaultValue: (UUID, Bool) -> Void =     /* Fallback environment callback */
    {
        _, _ in
    }
}


///
/// Carries a scoped, in-memory request to reset a tab's browsing position
///
/// @section    Purpose
///     Avoid reconstructing inactive tabs or adding navigation to the shared data model
///
private struct AppReturnResetKey: EnvironmentKey
{
    static let defaultValue = 0         /* Fallback environment value */
}


///
/// Optional explicit List target for a daily or manual Week opening
///
/// @section    Purpose
///     Distinguish today's List from the Week's first dated List without changing content
///
private struct AppReturnTargetKey: EnvironmentKey
{
    static let defaultValue: Int? = nil         /* Fallback environment value */
}


/// @section Purpose
///     Expose root workspace return actions through the view environment
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.appReturnTargetListID
    /// @brief      Resolve app return target list ID for EnvironmentValues
    /// @details    Uses `AppReturnTargetKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     (Int?) app return target list ID when available
    ///
    var appReturnTargetListID: Int?     /* App return target list ID */
    {
        get
        {
            self[AppReturnTargetKey.self]
        }
        set
        {
            self[AppReturnTargetKey.self] = newValue
        }
    }

    ///
    /// @fcn        EnvironmentValues.appReturnProtection
    /// @brief      Resolve app return protection for EnvironmentValues
    /// @details    Uses `AppReturnProtectionKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     ((UUID, Bool) -> Void) app return protection
    ///
    var appReturnProtection: (UUID, Bool) -> Void       /* App return protection callback */
    {
        get
        {
            self[AppReturnProtectionKey.self]
        }
        set
        {
            self[AppReturnProtectionKey.self] = newValue
        }
    }

    ///
    /// @fcn        EnvironmentValues.appReturnResetRequest
    /// @brief      Resolve app return reset request for EnvironmentValues
    /// @details    Uses `AppReturnResetKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     (Int) app return reset request
    ///
    var appReturnResetRequest: Int      /* App return reset request */
    {
        get
        {
            self[AppReturnResetKey.self]
        }
        set
        {
            self[AppReturnResetKey.self] = newValue
        }
    }
}


///
/// Keeps open content and active inline drafts ahead of the timeout policy
///
/// @section    Purpose
///     Uses a per-view token so closing one editor does not unprotect another visible editor
///
private struct AppReturnProtection: ViewModifier
{
    let active: Bool                                            /* Active operation state   */
    @State private var token = UUID()                           /* Retained operation token */
    @Environment(\.appReturnProtection) private var report      /* Validation findings      */

    ///
    /// @fcn        AppReturnProtection.body(content:)
    /// @brief      Register the visible editor's lifetime and current protection state
    /// @details    Uses `report` and `onChange`
    ///
    /// @param[in]  content  Protected SwiftUI content
    ///
    /// @return     (some View) Content with transient lifecycle reporting
    ///
    func body(content: Content) -> some View
    {
        content
            .onAppear
            {
                report(token, active)
            }
            .onChange(of: active)
            {
                _, value in

                report(token, value)
            }
            .onDisappear
            {
                report(token, false)
            }
    }
}


/// @section Purpose
///     Protect interactive content from automatic workspace return navigation
extension View
{
    ///
    /// @fcn        View.protectsAppReturn(_:)
    /// @brief      Mark interactive content as protection against automatic navigation
    /// @details    Mark an open item or unfinished editor as protected from automatic return resets
    ///             Applies the return-protection modifier with the supplied active state
    ///
    /// @param[in]  active  Active supplied to this operation
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    func protectsAppReturn(_ active: Bool = true) -> some View
    {
        modifier(AppReturnProtection(active: active))
    }
}


///
/// Retains only a weak reference to the scene window for detecting presented sheets
///
/// @section    Purpose
///     Preserve all modal editors without coupling the timeout rule to each feature's sheet state
///
@MainActor
final class AppReturnWindow
{
    weak var window: UIWindow?          /* Scene window for rendering */

    ///
    /// @fcn        AppReturnWindow.hasPresentation
    /// @brief      Check whether AppReturnWindow has presentation
    /// @details    Evaluates `window?.rootViewController?.presentedViewController != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasPresentation: Bool           /* Presentation availability */
    {
        window?.rootViewController?.presentedViewController != nil
    }
}


///
/// Locates the owning scene window without retaining its UIKit hierarchy
///
/// @section    Purpose
///     Let the return policy preserve existing modal editors in the correct window
///
struct AppReturnWindowProbe: UIViewRepresentable
{
    let reference: AppReturnWindow      /* Qualified record reference */

    ///
    /// Reports its actual window after UIKit attaches the probe
    ///
    /// @section    Purpose
    ///     Keep window detection independent of global key-window selection
    ///
    final class Marker: UIView
    {
        var reference: AppReturnWindow?         /* Qualified record reference */

        ///
        /// @fcn        AppReturnWindowProbe.Marker.didMoveToWindow
        /// @brief      Refresh the weak scene-window reference after attachment
        /// @details    Uses `super.didMoveToWindow`
        ///
        /// @return     (Void) Void; does not change presentation or navigation
        ///
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            if let window
            {
                reference?.window = window
            }
        }
    }


    ///
    /// @fcn        AppReturnWindowProbe.makeUIView(context:)
    /// @brief      Create a noninteractive scene-window probe
    /// @details    Sets `view`, `view.isUserInteractionEnabled` and `view.reference` before
    ///             returning
    ///
    /// @param[in]  context  SwiftUI representable lifecycle context
    ///
    /// @return     (Marker) Marker with a weak-window reference holder
    ///
    func makeUIView(context: Context) -> Marker
    {
        let view = Marker()     /* View being rendered */

        view.isUserInteractionEnabled = false
        view.reference = reference

        return view
    }


    ///
    /// @fcn        AppReturnWindowProbe.updateUIView(_:context:)
    /// @brief      Refresh the attached scene reference without retaining the window
    /// @details    Uses `view.window`
    ///
    /// @param[in]  view     Existing noninteractive marker
    /// @param[in]  context  SwiftUI representable lifecycle context
    ///
    /// @return     (Void) Void; no user-data or presentation changes
    ///
    func updateUIView(_ view: Marker, context: Context)
    {
        view.reference = reference

        if let window = view.window
        {
            reference.window = window
        }
    }
}


/// @section Purpose
///     Coordinate return behavior across saved navigation and the visible workspace
extension AppRootView
{
    ///
    /// @fcn        AppRootView.hasProtectedAppReturnContext
    /// @brief      Check whether AppRootView has protected app return context
    /// @details    Evaluates `!appReturnProtectionIDs.isEmpty || appReturnWindow.hasPresentation`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var hasProtectedAppReturnContext: Bool      /* Protected App Return Context */
    {
        !appReturnProtectionIDs.isEmpty || appReturnWindow.hasPresentation
    }


    ///
    /// @fcn        AppRootView.handleAppReturn
    /// @brief      Apply a timeout only after an actual background interval, before refreshing the
    ///             Week
    /// @details    Requires `hasLoadedBoard, !protected` before continuing
    ///
    /// @return     (Void) Void; requests affect view state and existing device-local viewport
    ///             memory only
    ///
    func handleAppReturn()
    {
        let fromBackground = appReturnSession.hasBackgroundDeparture                    /* From background            */
        let protected      =                                                            /* Open-work navigation guard */
            hasProtectedAppReturnContext || appReturnSession.hasProtectedDeparture
        if hasLoadedBoard, openTodayAfterLongAbsence()
        {
            _ = appReturnSession.becameActive(
                at: .now, protected: protected, destination: selectedDestination)
            return
        }
        let reset          =                                                    /* Requested state reset */
            appReturnSession.becameActive(
                at: .now, protected: protected, destination: selectedDestination)

        guard hasLoadedBoard, !protected else
        {
            return
        }
        advancePlanningWeekIfNeeded()
        if fromBackground, openFirstDailyWeek()
        {
            return
        }
        guard reset else
        {
            return
        }
        switch selectedDestination
        {
        case .today, .board:
            // Ordinary foreground returns must not reset the Week's day or either scroll axis
            break

        case .lists:

            libraryReturnResetRequest += 1

        case .saved:

            activityRevisitDestination = nil
            activityReturnResetRequest += 1
        }
    }
}


///
/// Describes the navigation that follows a successful manual Week-template operation
///
/// @section    Purpose
///     Keep explicit creation/replacement separate from ordinary edits, day templates and rollover
///
struct ManualWeekOpening
{
    let week: DatedPlanningWeek         /* Dated Week under consideration */
    let replaced: Bool                  /* State after replacement        */

    ///
    /// @fcn        ManualWeekOpening.title
    /// @brief      Resolve title for ManualWeekOpening
    /// @details    Distinguishes replacing the existing Week from creating a new one
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        replaced ? "Week replaced" : "Week created"
    }

    ///
    /// @fcn        ManualWeekOpening.firstListID
    /// @brief      Resolve first list ID for ManualWeekOpening
    /// @details    Uses `week.collection.lists.first`
    ///
    /// @return     (Int?) first list ID when available
    ///
    var firstListID: Int?       /* Initial List navigation target */
    {
        week.collection.lists.first(where: { !$0.isArchived })?.id
    }


    ///
    /// @fcn        ManualWeekOpening.completion(week:kind:mode:hadBaseline:)
    /// @brief      Produce a completion only for explicit Week creation or replacement
    /// @details    Requires `kind == .week, !hadBaseline || mode == .replace` before continuing
    ///
    /// @param[in]  week         Successfully saved Week
    /// @param[in]  kind         Applied template kind
    /// @param[in]  mode         Application mode
    /// @param[in]  hadBaseline  Whether the Week existed before application
    ///
    /// @return     (Self?) Completion request, or nil for day templates and additive edits to
    ///             existing Weeks
    ///
    static func completion(
        week:        DatedPlanningWeek,
        kind:        PlanningRoutineTemplate.Kind,
        mode:        PlanningTemplateApplication.Mode,
        hadBaseline: Bool) -> Self?
    {
        guard kind == .week, !hadBaseline || mode == .replace else
        {
            return nil
        }

        return Self(week: week, replaced: hadBaseline)
    }


    ///
    /// @fcn        ManualWeekOpening.resetViewport(in:)
    /// @brief      Seed the owner's first List at the top before a destination mounts
    /// @details    Uses `memory.resetScrollOffsets` and `memory.flush`
    ///
    /// @param[in]  defaults  Device-local viewport domain, isolated by tests
    ///
    /// @return     (Void) Void; changes navigation memory only
    ///
    @MainActor
    func resetViewport(in defaults: UserDefaults = .standard)
    {
        let memory =                                                            /* Owner-scoped viewport state */
            BoardViewportMemory(owner: week.id.uuidString, defaults: defaults)

        memory.resetScrollOffsets()

        memory.state.visibleListID = firstListID
        memory.state.gallery = false

        memory.flush()
    }
}


/// @section Purpose
///     Open the centered Week List as a Day when the Week toolbar button is tapped again
extension AppRootView
{
    ///
    /// @fcn        AppRootView.completeManualWeek(_:)
    /// @brief      Open a saved manual Week at its leftmost List and confirm completion
    /// @details    Uses `calendarDocument?.weeks.first`, `dailyOverview.cancel` and
    ///             `dailyOverviewFade.cancel`
    ///
    /// @param[in]  completion  Successful creation/replacement delivered after the preview
    ///                         dismisses
    ///
    /// @return     (Void) Void; preserves the saved Week and bypasses the first-daily-opening timer
    ///
    func completeManualWeek(_ completion: ManualWeekOpening)
    {
        guard let week = calendarDocument?.weeks.first(where: { $0.id == completion.week.id }) else
        {
            return
        }

        let opening =                                                           /* Prepared explicit Week navigation */
            ManualWeekOpening(week: week, replaced: completion.replaced)

        dailyOverview.cancel()
        dailyOverviewFade.cancel()
        opening.resetViewport()

        displayedPlanningListID = opening.firstListID
        displayedPlanningWeek = week.startKey == calendarDocument?.currentWeekKey ? nil : week
        boardTargetCardID = nil
        boardTargetListID = displayedPlanningWeek == nil ? opening.firstListID : nil
        weekReturnTargetListID = opening.firstListID
        weekReturnResetRequest += 1
        weekRootRequest += 1
        selectedDestination = .board
        manualWeekNotice = opening.title
    }
}


///
/// Week open visible day request key
///
/// @section    Purpose
///     Scoped to the Week tab so personal Boards never respond to its toolbar shortcut
///
private struct WeekOpenVisibleDayRequestKey: EnvironmentKey
{
    static let defaultValue = 0
}

/// @section Purpose
///     Pass requests to open the currently visible Week day through the environment
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.weekOpenVisibleDayRequest
    /// @brief      Resolve week open visible day request for EnvironmentValues
    /// @details    Uses `WeekOpenVisibleDayRequestKey` as the environment key for reading and
    ///             writing this value
    ///
    /// @return     (Int) week open visible day request
    ///
    var weekOpenVisibleDayRequest: Int
    {
        get { self[WeekOpenVisibleDayRequestKey.self] }
        set { self[WeekOpenVisibleDayRequestKey.self] = newValue }
    }
}


///
/// Week toolbar list viewed key
///
/// @section    Purpose
///     Report the viewed Week owner and List identity to toolbar creation context
///
private struct WeekToolbarListViewedKey: EnvironmentKey
{
    static let defaultValue: (UUID, Int) -> Void = { _, _ in }
}

/// @section Purpose
///     Report the currently viewed Week List for contextual toolbar creation
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.weekToolbarListViewed
    /// @brief      Resolve week toolbar list viewed for EnvironmentValues
    /// @details    Uses `WeekToolbarListViewedKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     ((UUID, Int) -> Void) week toolbar list viewed
    ///
    var weekToolbarListViewed: (UUID, Int) -> Void
    {
        get { self[WeekToolbarListViewedKey.self] }
        set { self[WeekToolbarListViewedKey.self] = newValue }
    }
}


///
/// Reveal Today gently after a long background absence without animating navigation or saved
/// content
///
/// @section    Purpose
///     Ease the transition back to Today when the app becomes active
///
struct AppReturnTodayFade: View
{
    let reducesMotion: Bool
    let onFinished: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var opacity = 1.0

    ///
    /// @fcn        AppReturnTodayFade.body
    /// @brief      Build the app return today fade interface
    /// @details    Uses `PlanningFormPalette.canvas` and `Task.sleep`
    ///
    /// @return     (some View) app return today fade content
    ///
    var body: some View
    {
        PlanningFormPalette.canvas(for: colorScheme)
            .ignoresSafeArea()
            .opacity(opacity)
            .accessibilityHidden(true)
            .task
            {
                do
                {
                    // Let Today mount beneath the opaque surface before revealing it
                    try await Task.sleep(for: .milliseconds(50))
                    withAnimation(.easeInOut(duration: reducesMotion ? 0.2 : 0.65))
                    {
                        opacity = 0
                    }
                    try await Task.sleep(for: .milliseconds(reducesMotion ? 200 : 650))
                    onFinished()
                }
                catch { }
            }
    }
}
