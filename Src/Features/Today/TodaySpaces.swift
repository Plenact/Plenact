// --------------------------------------------------------------------------------------------------
// @file       TodaySpaces.swift
// @brief      Connected preparation, daily action, and reflection spaces
// @details    Keeps each screen mounted and gives horizontal navigation deliberate side gestures
//             so content editing, vertical scrolling, and Card gestures retain their existing roles
// --------------------------------------------------------------------------------------------------
import SwiftUI

/// @section Purpose
///     Name the three freely accessible spaces surrounding the existing Today experience
enum TodaySpace: Int, CaseIterable, Identifiable
{
    case pre, today, post

    var id: Int { rawValue }
    var title: String
    {
        switch self
        {
        case .pre: "Pre · Shape your day"
        case .today: "Today"
        case .post: "Post · Check in & reflect"
        }
    }
    var symbol: String
    {
        switch self
        {
        case .pre: "sunrise"
        case .today: "sun.max"
        case .post: "moon.stars"
        }
    }

    /// @brief Let the starting side choose Pre/Post, accepting inward or outward horizontal motion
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

enum TodayReturnDelay: Int, CaseIterable
{
    case off = 0, four = 4, six = 6, eight = 8, ten = 10
    static let key = "Plenact.Today.ReturnDelay"
    static let initial = Self.six
}

/// Only a fresh, untouched visit from Today can return automatically.
struct TodayIdleReturn
{
    private(set) var visit: UUID?
    private(set) var glowing = false
    private(set) var returnedFrom: TodaySpace?

    mutating func enter(from old: TodaySpace, to next: TodaySpace, allowed: Bool)
    {
        cancel()
        guard next != .today else { return }
        let reopened = next == returnedFrom
        returnedFrom = nil
        if old == .today && allowed && !reopened { visit = UUID() }
    }

    mutating func cancel()
    {
        visit = nil
        glowing = false
    }

    mutating func brighten(_ id: UUID)
    {
        if visit == id { glowing = true }
    }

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
    @Entry var todayReturnGlow = false
    @Entry var perspectiveSunTarget: PerspectiveSunTarget?
}

/// @section Purpose
///     Make preparation and reflection discoverable without requiring a hidden swipe gesture
struct TodaySpaceNavigation: View
{
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.todayReturnGlow) private var returnGlow
    @Binding var selection: TodaySpace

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

/// @section Purpose
///     Retain all three screens and their scroll positions while one shared Plan owns editing state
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

    private var mayReturn: Bool
    {
        workspaceIsActive && scenePhase == .active && !keyboardVisible && !planBusy
            && !reduceMotion && !voiceOver && delay != .off
    }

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

    private func cancelReturn()
    {
        guard idle.visit != nil else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { idle.cancel() }
    }

    /// @brief Keep Today stationary beneath the side panels while retaining each screen's state
    private func page(_ content: AnyView, space: TodaySpace, width: CGFloat) -> some View
    {
        content
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .offset(x: space == .today || reduceMotion || selection == space
            ? 0 : (space == .pre ? -width : width))
        .opacity(reduceMotion && space != .today && selection != space ? 0 : 1)
        .zIndex(space == .today ? 0 : 1)
        .allowsHitTesting(selection == space)
        .accessibilityHidden(selection != space)
    }
}


/// @section Purpose
///     Route the toolbar's preparation shortcut into the existing shared Today session
struct TodayPreparationRequestKey: EnvironmentKey
{
    static let defaultValue = 0
}

extension EnvironmentValues
{
    var todayPreparationRequest: Int
    {
        get { self[TodayPreparationRequestKey.self] }
        set { self[TodayPreparationRequestKey.self] = newValue }
    }
}


/// @section Purpose
///     Observe native touch delivery without relying on a parent SwiftUI drag finishing first
struct TodaySpaceSwipeBridge: UIViewRepresentable
{
    @Binding var selection: TodaySpace
    let isActive: Bool
    let keyboardVisible: Bool
    var sunTarget: PerspectiveSunTarget? = nil
    var onTouch: () -> Void = {}

    /// @brief Keep one coordinator and recognizer for this mounted workspace
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    /// @brief Mount a noninteractive marker covering only this workspace's viewport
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

    /// @brief Refresh routing and keyboard state without publishing state during layout
    func updateUIView(_ view: Marker, context: Context)
    {
        context.coordinator.parent = self
        context.coordinator.attach(to: view)
    }

    /// @brief Remove the window recognizer when the workspace is dismantled
    static func dismantleUIView(_ view: Marker, coordinator: Coordinator)
    {
        view.onWindowChange = nil
        coordinator.detach()
    }

    /// @section Purpose
    ///     Follow window attachment and detachment as Today is mounted or replaced
    final class Marker: UIView
    {
        var onWindowChange: ((Marker) -> Void)?

        /// @brief Notify the coordinator when native gesture registration can change
        override func didMoveToWindow()
        {
            super.didMoveToWindow()
            onWindowChange?(self)
        }
    }

    /// @section Purpose
    ///     Route horizontal native pans only within the visible Today viewport and active tab
    final class Coordinator: NSObject, UIGestureRecognizerDelegate
    {
        var parent: TodaySpaceSwipeBridge
        weak var marker: Marker?
        private(set) var pan: UIPanGestureRecognizer?
        private var start: CGPoint = .zero

        /// @brief Retain current bindings without capturing an obsolete page selection
        init(parent: TodaySpaceSwipeBridge) { self.parent = parent }

        /// @brief Register once on the owning window so nested SwiftUI scroll gestures coexist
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

        /// @brief Unregister without replacing any native scroll or row-action delegates
        func detach()
        {
            if let pan { pan.view?.removeGestureRecognizer(pan) }
            pan = nil
        }

        /// @brief Reject other tabs, presented sheets, keyboard editing, and unrelated windows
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

        /// @brief Decide direction early while retaining the full distance check at release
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

        /// @brief Observe alongside scrolling and existing content gestures rather than canceling them
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool
        {
            true
        }

        /// @brief Use touch positions because a pan's terminal translation may already be reset
        func complete(at location: CGPoint)
        {
            guard parent.isActive, !parent.keyboardVisible, let marker else { return }
            let delta = CGSize(width: location.x - start.x, height: location.y - start.y)
            guard let destination = TodaySpace.destination(
                from: parent.selection, startX: start.x, width: marker.bounds.width,
                translation: delta, keyboardVisible: parent.keyboardVisible) else { return }
            parent.selection = destination
        }

        /// @brief Route once at release, preserving the full start-to-finish touch displacement
        @objc func handlePan(_ pan: UIPanGestureRecognizer)
        {
            guard pan.state == .ended, let marker else { return }
            complete(at: pan.location(in: marker))
        }

        /// @brief Keep gestures behind modal editors inactive throughout their presentation
        private func hasPresentation(_ controller: UIViewController?) -> Bool
        {
            guard let controller else { return false }
            if let presented = controller.presentedViewController, !presented.isBeingDismissed
            { return true }
            return controller.children.contains { hasPresentation($0) }
        }
    }
}

/// @section Purpose
///     Prevent a retained Today page from handling gestures while another main tab is selected
struct TodayWorkspaceActiveKey: EnvironmentKey
{
    static let defaultValue = true
}

extension EnvironmentValues
{
    var todayWorkspaceIsActive: Bool
    {
        get { self[TodayWorkspaceActiveKey.self] }
        set { self[TodayWorkspaceActiveKey.self] = newValue }
    }
}
