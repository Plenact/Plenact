// -------------------------------------------------------------------------------------------------
// @file       TodaySpaces.swift
// @brief      Connected preparation, daily action, and reflection spaces
// @details    Keeps each screen mounted and gives horizontal navigation deliberate side gestures so
//             content editing, vertical scrolling, and Card gestures retain their existing roles
//
// -------------------------------------------------------------------------------------------------
import SwiftUI

///
/// Today space
///
/// @section    Purpose
///     Name the three freely accessible spaces surrounding the existing Today experience
///
enum TodaySpace: Int, CaseIterable, Identifiable
{
    case pre, today, post

    ///
    /// @fcn        TodaySpace.id
    /// @brief      Identify TodaySpace values
    /// @details    Returns `rawValue`
    ///
    /// @return     (Int) id
    ///
    var id: Int { rawValue }

    ///
    /// @fcn        TodaySpace.title
    /// @brief      Resolve title for TodaySpace
    /// @details    Maps each case to its title, including `pre`, `today` and `post`
    ///
    /// @return     (String) title
    ///
    var title: String
    {
        switch self
        {
        case .pre: "Pre · Shape your day"
        case .today: "Today"
        case .post: "Post · Check in & reflect"
        }
    }

    ///
    /// @fcn        TodaySpace.symbol
    /// @brief      Resolve symbol for TodaySpace
    /// @details    Maps each case to its symbol, including `pre`, `today` and `post`
    ///
    /// @return     (String) symbol
    ///
    var symbol: String
    {
        switch self
        {
        case .pre: "sunrise"
        case .today: "sun.max"
        case .post: "moon.stars"
        }
    }

    ///
    /// @fcn        TodaySpace.destination(from:startX:width:translation:keyboardVisible:)
    /// @brief      Let the starting side choose Pre/Post, accepting inward or outward horizontal
    ///             motion
    /// @details    Uses `abs` and `Self`
    ///
    /// @param[in]  space            Space (Self)
    /// @param[in]  startX           Start X (CGFloat)
    /// @param[in]  width            Width (CGFloat)
    /// @param[in]  translation      Translation (CGSize)
    /// @param[in]  keyboardVisible  Keyboard visible (Bool)
    ///
    /// @return     (Self?) destination when available
    ///
    static func destination(
        from space: Self, startX: CGFloat, width: CGFloat,
        translation: CGSize, keyboardVisible: Bool
    ) -> Self?
    {
        guard !keyboardVisible, width > 0, abs(translation.width) >= 44,
              abs(translation.width) > abs(translation.height) * 1.5 else { return nil }
        if space == .today
        {
            if startX <= width * 0.45 { return .pre }
            if startX >= width * 0.55 { return .post }
            return nil
        }
        if startX <= 24, translation.width > 0 { return Self(rawValue: space.rawValue - 1) }
        if startX >= width - 24, translation.width < 0
        { return Self(rawValue: space.rawValue + 1) }
        return nil
    }
}

///
/// Today return delay
///
/// @section    Purpose
///     Represent the selectable delay for returning to Today
///
enum TodayReturnDelay: Int, CaseIterable
{
    case off = 0, four = 4, six = 6, eight = 8, ten = 10
    static let key = "Plenact.Today.ReturnDelay"
    static let initial = Self.six
}

///
/// Only a fresh, untouched visit from Today can return automatically.
///
/// @section    Purpose
///     Coordinate the idle timer and cancellation when the user interacts
///
struct TodayIdleReturn
{
    private(set) var visit: UUID?
    private(set) var glowing = false
    private(set) var returnedFrom: TodaySpace?

    ///
    /// @fcn        TodayIdleReturn.enter(from:to:allowed:)
    /// @brief      Handle enter for TodayIdleReturn
    /// @details    Requires `next != .today` before continuing
    ///
    /// @param[in]  old      Old (TodaySpace)
    /// @param[in]  next     Next (TodaySpace)
    /// @param[in]  allowed  Allowed (Bool)
    ///
    /// @return     (Void) No return value
    ///
    mutating func enter(from old: TodaySpace, to next: TodaySpace, allowed: Bool)
    {
        cancel()
        guard next != .today else { return }
        let reopened = next == returnedFrom
        returnedFrom = nil
        if old == .today && allowed && !reopened { visit = UUID() }
    }


    ///
    /// @fcn        TodayIdleReturn.cancel
    /// @brief      Cancel the pending return to Today
    /// @details    Sets `visit` and `glowing` before returning
    ///
    /// @return     (Void) No return value
    ///
    mutating func cancel()
    {
        visit = nil
        glowing = false
    }


    ///
    /// @fcn        TodayIdleReturn.brighten(_:)
    /// @brief      Handle brighten for TodayIdleReturn
    /// @details    Sets `glowing` before returning
    ///
    /// @param[in]  id  Identifier of the target
    ///
    /// @return     (Void) No return value
    ///
    mutating func brighten(_ id: UUID)
    {
        if visit == id { glowing = true }
    }


    ///
    /// @fcn        TodayIdleReturn.finish(_:from:)
    /// @brief      Complete the pending return to Today
    /// @details    Requires `visit == id, glowing, space != .today` before continuing
    ///
    /// @param[in]  id     Identifier of the target
    /// @param[in]  space  Space (TodaySpace)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    mutating func finish(_ id: UUID, from space: TodaySpace) -> Bool
    {
        guard visit == id, glowing, space != .today else { return false }
        cancel()
        returnedFrom = space
        return true
    }
}

extension EnvironmentValues
{
    @Entry var todayToolbarRequest = 0
    @Entry var todayReturnGlow = false
    @Entry var perspectiveSunTarget: PerspectiveSunTarget?
}

///
/// Today space navigation
///
/// @section    Purpose
///     Make preparation and reflection discoverable without requiring a hidden swipe gesture
///
struct TodaySpaceNavigation: View
{
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.todayReturnGlow) private var returnGlow
    @Binding var selection: TodaySpace

    ///
    /// @fcn        TodaySpaceNavigation.body
    /// @brief      Build the today space navigation interface
    /// @details    Composes `HStack`, `ForEach` and `Button` for TodaySpaceNavigation
    ///
    /// @return     (some View) today space navigation content
    ///
    var body: some View
    {
        HStack(spacing: 8)
        {
            ForEach(TodaySpace.allCases)
            { space in
                let glowing = returnGlow && space == .today
                Button
                {
                    guard space != selection else { return }
                    selection = space
                } label:
                {
                    Group
                    {
                        if textSize.isAccessibilitySize
                        {
                            VStack(spacing: 4)
                            {
                                Image(systemName: space.symbol)
                                Text(space == .pre ? "Pre" : space == .post ? "Post" : "Today")
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .padding(.vertical, 6)
                        }
                        else
                        {
                            Label(space == .pre ? "Pre" : space == .post ? "Post" : "Today",
                                  systemImage: space.symbol)
                        }
                    }
                    .font(.caption.weight(selection == space ? .semibold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(glowing ? Color.orange.opacity(0.17) :
                                selection == space ? PlanningFormPalette.accent(for: colorScheme).opacity(0.12) : .clear,
                                in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .foregroundStyle(selection == space || glowing ? PlanningFormPalette.accent(for: colorScheme) : Color.secondary)
                .accessibilityLabel(space.title)
                .accessibilityAddTraits(selection == space ? .isSelected : [])
                .accessibilityIdentifier("today.space.\(space.rawValue)")
            }
        }
    }
}

///
/// Today spaces view
///
/// @section    Purpose
///     Retain all three screens and their scroll positions while one shared Plan owns editing state
///
struct TodaySpacesView: View
{
    @Binding var selection: TodaySpace
    let pre: AnyView
    let center: AnyView
    let post: AnyView
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.todayScrollToTopRequest) private var topRequest
    @Environment(\.todayPreparationRequest) private var preparationRequest
    @Environment(\.todayWorkspaceIsActive) private var workspaceIsActive
    @State private var keyboardVisible = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage(TodayReturnDelay.key) private var delay = TodayReturnDelay.initial
    @State private var idle = TodayIdleReturn()
    @State private var sunTarget = PerspectiveSunTarget()
    @State private var openingShortcut = false
    var planBusy = false

    ///
    /// @fcn        TodaySpacesView.mayReturn
    /// @brief      Check whether TodaySpacesView may return
    /// @details    Requires an active workspace and scene with no keyboard or busy planning flow
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var mayReturn: Bool
    {
        workspaceIsActive && scenePhase == .active && !keyboardVisible && !planBusy
            && !reduceMotion && !voiceOver && delay != .off
    }

    ///
    /// @fcn        TodaySpacesView.body
    /// @brief      Build the today spaces view interface
    /// @details    Composes `GeometryReader`, `ZStack` and `Rectangle` for TodaySpacesView
    ///
    /// @return     (some View) today spaces view content
    ///
    var body: some View
    {
        GeometryReader
        { geometry in
            ZStack
            {
                page(center, space: .today, width: geometry.size.width)
                page(pre, space: .pre, width: geometry.size.width)
                page(post, space: .post, width: geometry.size.width)
            }
            .contentShape(Rectangle())
            // Let the original Today header background extend behind the status bar.
            // The window already bounds horizontal pages; vertical clipping cut off its paper
            .environment(\.perspectiveSunTarget, sunTarget)
            .environment(\.todayReturnGlow, idle.glowing)
            .animation(reduceMotion ? nil : .easeInOut(
                duration: selection == .today && idle.returnedFrom != nil ? 1.2 : 0.32), value: selection)
            .background(TodaySpaceSwipeBridge(
                selection: $selection, isActive: workspaceIsActive,
                keyboardVisible: keyboardVisible, sunTarget: sunTarget, onTouch: cancelReturn))
        }
        .task(id: idle.visit)
        {
            guard let id = idle.visit, mayReturn else { return }
            do
            {
                try await Task.sleep(for: .seconds(delay.rawValue - 1))
                guard !Task.isCancelled, idle.visit == id, mayReturn else { return }
                withAnimation(.easeInOut(duration: 0.85)) { idle.brighten(id) }
                try await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, mayReturn, idle.finish(id, from: selection) else { return }
                selection = .today
            }
            catch { return }
        }
        .onDisappear { idle.cancel() }
        .onChange(of: mayReturn) { _, allowed in if !allowed { idle.cancel() } }
        .onChange(of: delay) { _, _ in idle.cancel() }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardWillShowNotification))
        { _ in keyboardVisible = true; idle.cancel() }
        .onReceive(NotificationCenter.default.publisher(
            for: UIResponder.keyboardWillHideNotification))
        { _ in keyboardVisible = false }
        .onChange(of: selection)
        { old, next in
            idle.enter(from: old, to: next, allowed: mayReturn && !openingShortcut)
            openingShortcut = false
            NotificationCenter.default.post(name: .listSwipeActionsShouldReset, object: nil)
            if keyboardVisible
            {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
        }
        .onChange(of: topRequest) { _, _ in selection = .today }
        .onChange(of: preparationRequest, initial: true)
        { _, request in
            guard request > 0 else { return }
            idle.cancel()
            openingShortcut = selection != .pre
            selection = .pre
        }
    }

    ///
    /// @fcn        TodaySpacesView.cancelReturn
    /// @brief      Cancel return for TodaySpacesView
    /// @details    Requires `idle.visit != nil` before continuing
    ///
    /// @return     (Void) No return value
    ///
    private func cancelReturn()
    {
        guard idle.visit != nil else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { idle.cancel() }
    }


    ///
    /// @fcn        TodaySpacesView.page(_:space:width:)
    /// @brief      Keep Today stationary beneath the side panels while retaining each screen's
    ///             state
    /// @details    Uses `frame`, `offset` and `opacity`
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    /// @param[in]  space    Space (TodaySpace)
    /// @param[in]  width    Width (CGFloat)
    ///
    /// @return     (some View) page view
    ///
    private func page(_ content: AnyView, space: TodaySpace, width: CGFloat) -> some View
    {
        content
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .offset(x: space == .today || reduceMotion || selection == space
            ? 0 : (space == .pre ? -width : width))
        .opacity(reduceMotion && space != .today && selection != space ? 0 : 1)
        .zIndex(space == .today ? 0 : 1)
        .allowsHitTesting(selection == space)
        .accessibilityHidden(selection != space)
    }
}


///
/// Today preparation request key
///
/// @section    Purpose
///     Route the toolbar's preparation shortcut into the existing shared Today session
///
struct TodayPreparationRequestKey: EnvironmentKey
{
    static let defaultValue = 0
}

extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.todayPreparationRequest
    /// @brief      Resolve today preparation request for EnvironmentValues
    /// @details    Uses `TodayPreparationRequestKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (Int) today preparation request
    ///
    var todayPreparationRequest: Int
    {
        get { self[TodayPreparationRequestKey.self] }
        set { self[TodayPreparationRequestKey.self] = newValue }
    }
}


///
/// Today space swipe bridge
///
/// @section    Purpose
///     Observe native touch delivery without relying on a parent SwiftUI drag finishing first
///
struct TodaySpaceSwipeBridge: UIViewRepresentable
{
    @Binding var selection: TodaySpace
    let isActive: Bool
    let keyboardVisible: Bool
    var sunTarget: PerspectiveSunTarget? = nil
    var onTouch: () -> Void = {}

    ///
    /// @fcn        TodaySpaceSwipeBridge.makeCoordinator
    /// @brief      Keep one coordinator and recognizer for this mounted workspace
    /// @details    Returns `Coordinator(parent: self)`
    ///
    /// @return     (Coordinator) make coordinator
    ///
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }


    ///
    /// @fcn        TodaySpaceSwipeBridge.makeUIView(context:)
    /// @brief      Mount a noninteractive marker covering only this workspace's viewport
    /// @details    Uses `coordinator?.attach`
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Marker) make UI view
    ///
    func makeUIView(context: Context) -> Marker
    {
        let view = Marker()
        view.isUserInteractionEnabled = false
        view.accessibilityIdentifier = "today.space.swipe.marker"
        view.onWindowChange = { [weak coordinator = context.coordinator] marker in
            coordinator?.attach(to: marker)
        }
        return view
    }


    ///
    /// @fcn        TodaySpaceSwipeBridge.updateUIView(_:context:)
    /// @brief      Refresh routing and keyboard state without publishing state during layout
    /// @details    Uses `context.coordinator.attach`
    ///
    /// @param[in]  view     View (Marker)
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ view: Marker, context: Context)
    {
        context.coordinator.parent = self
        context.coordinator.attach(to: view)
    }


    ///
    /// @fcn        TodaySpaceSwipeBridge.dismantleUIView(_:coordinator:)
    /// @brief      Remove the window recognizer when the workspace is dismantled
    /// @details    Uses `coordinator.detach`
    ///
    /// @param[in]  view         View (Marker)
    /// @param[in]  coordinator  Coordinator (Coordinator)
    ///
    /// @return     (Void) No return value
    ///
    static func dismantleUIView(_ view: Marker, coordinator: Coordinator)
    {
        view.onWindowChange = nil
        coordinator.detach()
    }


    ///
    /// Marker for TodaySpaceSwipeBridge
    ///
    /// @section    Purpose
    ///     Follow window attachment and detachment as Today is mounted or replaced
    ///
    final class Marker: UIView
    {
        var onWindowChange: ((Marker) -> Void)?

        ///
        /// @fcn        TodaySpaceSwipeBridge.Marker.didMoveToWindow
        /// @brief      Notify the coordinator when native gesture registration can change
        /// @details    Uses `super.didMoveToWindow() onWindowChange?(self)`
        ///
        /// @return     (Void) No return value
        ///
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            onWindowChange?(self)
        }
    }


    ///
    /// Coordinator for TodaySpaceSwipeBridge
    ///
    /// @section    Purpose
    ///     Route horizontal native pans only within the visible Today viewport and active tab
    ///
    final class Coordinator: NSObject, UIGestureRecognizerDelegate
    {
        var parent: TodaySpaceSwipeBridge
        weak var marker: Marker?
        private(set) var pan: UIPanGestureRecognizer?
        private var start: CGPoint = .zero

        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.init(parent:)
        /// @brief      Retain current bindings without capturing an obsolete page selection
        /// @details    Sets `parent` during construction
        ///
        /// @param[in]  parent  Parent (TodaySpaceSwipeBridge)
        ///
        /// @return     (Coordinator) Initialized instance
        ///
        init(parent: TodaySpaceSwipeBridge) { self.parent = parent }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.attach(to:)
        /// @brief      Register once on the owning window so nested SwiftUI scroll gestures coexist
        /// @details    Uses `window.addGestureRecognizer`
        ///
        /// @param[in]  marker  Marker (Marker)
        ///
        /// @return     (Void) No return value
        ///
        func attach(to marker: Marker)
        {
            self.marker = marker
            guard let window = marker.window else { detach(); return }
            guard pan?.view !== window else { return }
            detach()
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            recognizer.delegate = self
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.maximumNumberOfTouches = 1
            window.addGestureRecognizer(recognizer)
            pan = recognizer
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.detach
        /// @brief      Unregister without replacing any native scroll or row-action delegates
        /// @details    Uses `pan.view?.removeGestureRecognizer`
        ///
        /// @return     (Void) No return value
        ///
        func detach()
        {
            if let pan { pan.view?.removeGestureRecognizer(pan) }
            pan = nil
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.gestureRecognizer(_:shouldReceive:)
        /// @brief      Reject other tabs, presented sheets, keyboard editing, and unrelated windows
        /// @details    Uses `parent.onTouch` and `touch.location`
        ///
        /// @param[in]  gestureRecognizer  Gesture recognizer (UIGestureRecognizer)
        /// @param[in]  touch              Touch (UITouch)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldReceive touch: UITouch) -> Bool
        {
            guard parent.isActive, !parent.keyboardVisible,
                  let marker, let window = marker.window,
                  !hasPresentation(window.rootViewController),
                  marker.bounds.width > 0, marker.bounds.height > 0 else { return false }
            // Cancel even for controls and vertical scrolls that never start a pan.
            parent.onTouch()
            // Rows own swipe actions, and input controls own editing. Observe open view space
            var touched = touch.view
            while let view = touched, view !== window
            {
                if view is UIControl || view is UITextView
                    || view is UICollectionViewCell || view is UITableViewCell { return false }
                touched = view.superview
            }
            var ancestor: UIView? = marker
            while let view = ancestor
            {
                if view.isHidden || view.alpha <= 0.01
                {
                    return false
                }
                ancestor = view.superview
            }
            return acceptsStart(at: touch.location(in: marker))
        }


        // Decide once at touch-down. The sun may move away before the pan ends.

        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.acceptsStart(at:)
        /// @brief      Check whether Coordinator accepts start
        /// @details    Uses `marker.bounds.contains` and `parent.sunTarget?.contains`
        ///
        /// @param[in]  point  Point (CGPoint)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func acceptsStart(at point: CGPoint) -> Bool
        {
            guard let marker, marker.bounds.contains(point) else { return false }
            if parent.selection == .today, parent.sunTarget?.contains(point, in: marker) == true
            {
                return false
            }
            start = point
            return true
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.gestureRecognizerShouldBegin(_:)
        /// @brief      Decide direction early while retaining the full distance check at release
        /// @details    Requires `abs(delta.x) > abs(delta.y) * 1.5` before continuing
        ///
        /// @param[in]  gestureRecognizer  Gesture recognizer (UIGestureRecognizer)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool
        {
            guard parent.isActive, !parent.keyboardVisible,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let marker else { return false }
            let point = pan.location(in: marker)
            let delta = CGPoint(x: point.x - start.x, y: point.y - start.y)
            guard abs(delta.x) > abs(delta.y) * 1.5 else { return false }
            let direction = CGSize(width: delta.x < 0 ? -44 : 44, height: 0)
            return TodaySpace.destination(
                from: parent.selection, startX: start.x, width: marker.bounds.width,
                translation: direction, keyboardVisible: parent.keyboardVisible) != nil
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.gestureRecognizer(_:shouldRecognizeSimultaneouslyWith:)
        /// @brief      Observe alongside scrolling and existing content gestures rather than
        ///             canceling them
        /// @details    Evaluates `true`
        ///
        /// @param[in]  gestureRecognizer       Gesture recognizer (UIGestureRecognizer)
        /// @param[in]  otherGestureRecognizer  Other gesture recognizer (UIGestureRecognizer)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool
        {
            true
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.complete(at:)
        /// @brief      Use touch positions because a pan's terminal translation may already be
        ///             reset
        /// @details    Uses `TodaySpace.destination`
        ///
        /// @param[in]  location  Location (CGPoint)
        ///
        /// @return     (Void) No return value
        ///
        func complete(at location: CGPoint)
        {
            guard parent.isActive, !parent.keyboardVisible, let marker else { return }
            let delta = CGSize(width: location.x - start.x, height: location.y - start.y)
            guard let destination = TodaySpace.destination(
                from: parent.selection, startX: start.x, width: marker.bounds.width,
                translation: delta, keyboardVisible: parent.keyboardVisible) else { return }
            parent.selection = destination
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.handlePan(_:)
        /// @brief      Route once at release, preserving the full start-to-finish touch
        ///             displacement
        /// @details    Uses `pan.location`
        ///
        /// @param[in]  pan  Pan (UIPanGestureRecognizer)
        ///
        /// @return     (Void) No return value
        ///
        @objc func handlePan(_ pan: UIPanGestureRecognizer)
        {
            guard pan.state == .ended, let marker else { return }
            complete(at: pan.location(in: marker))
        }


        ///
        /// @fcn        TodaySpaceSwipeBridge.Coordinator.hasPresentation(_:)
        /// @brief      Keep gestures behind modal editors inactive throughout their presentation
        /// @details    Uses `presented.isBeingDismissed` and `controller.children.contains`
        ///
        /// @param[in]  controller  Controller (UIViewController?)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        private func hasPresentation(_ controller: UIViewController?) -> Bool
        {
            guard let controller else { return false }
            if let presented = controller.presentedViewController, !presented.isBeingDismissed
            { return true }
            return controller.children.contains { hasPresentation($0) }
        }
    }
}

///
/// Today workspace active key
///
/// @section    Purpose
///     Prevent a retained Today page from handling gestures while another main tab is selected
///
struct TodayWorkspaceActiveKey: EnvironmentKey
{
    static let defaultValue = true
}

extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.todayWorkspaceIsActive
    /// @brief      Check whether the today workspace is active
    /// @details    Uses `TodayWorkspaceActiveKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var todayWorkspaceIsActive: Bool
    {
        get { self[TodayWorkspaceActiveKey.self] }
        set { self[TodayWorkspaceActiveKey.self] = newValue }
    }
}
