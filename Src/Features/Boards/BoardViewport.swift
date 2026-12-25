// -------------------------------------------------------------------------------------------------
// @file       BoardViewport.swift
// @brief      Board sizing, zoom, and retained scroll position
// @details    Keeps per-owner viewport preferences separate from content and bridges native scroll
//             observation and restoration
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Resolves zoom geometry for panoramic Board presentation
///
/// @section    Purpose
///     Supplies bounded zoom presets and related layout calculations separately from Card metadata
///     visibility settings
///
enum BoardPanoramicZoom
{
    static let initial: CGFloat = 0.62          /* Initial operation state */


    ///
    /// @fcn        BoardPanoramicZoom.preset(panoramic:)
    /// @brief      Choose the initial zoom for the selected board mode
    /// @details    Panoramic mode uses the overview scale; standard mode starts at a scale of one
    ///
    /// @param[in]  panoramic  Whether the board is using its panoramic overview
    ///
    /// @return     (CGFloat) panoramic initial scale or one for standard mode
    ///
    static func preset(panoramic: Bool) -> CGFloat
    {
        panoramic ? initial : 1
    }


    static let minimum: CGFloat = 0.25          /* Lower supported bound */
    static let maximum: CGFloat = 1.25          /* Upper supported bound */


    ///
    /// @fcn        BoardPanoramicZoom.clamped(_:)
    /// @brief      Constrain a board zoom scale to supported bounds
    /// @details    Nonfinite input falls back to the initial scale; finite input is limited to the
    ///             minimum and maximum
    ///
    /// @param[in]  scale  Proposed board magnification factor
    ///
    /// @return     (CGFloat) finite scale constrained to the supported minimum and maximum
    ///
    static func clamped(_ scale: CGFloat) -> CGFloat
    {
        guard scale.isFinite else
        {
            return initial
        }

        return min(maximum, max(minimum, scale))
    }


    ///
    /// @fcn        BoardPanoramicZoom.scale(start:magnification:)
    /// @brief      Apply a pinch magnification to the starting zoom
    /// @details    Invalid or nonpositive magnification preserves the clamped starting scale
    ///             instead of propagating an invalid value
    ///
    /// @param[in]  start          Starting horizontal position or original vertical scroll offset
    ///                            in points
    /// @param[in]  magnification  Relative pinch multiplier applied to the starting scale
    ///
    /// @return     (CGFloat) clamped starting scale multiplied by a valid pinch magnification
    ///
    static func scale(start: CGFloat, magnification: CGFloat) -> CGFloat
    {
        guard magnification.isFinite, magnification > 0 else
        {
            return clamped(start)
        }

        return clamped(start * magnification)
    }
}


///
/// Resolves proportional Board sizing on tablets
///
/// @section    Purpose
///     Scales the complete standard List, including its typography and Cards, to retain the
///     intended phone-like proportions
///
enum BoardTabletSizing
{
    ///
    /// @fcn        BoardTabletSizing.scale(viewportWidth:columnWidth:isTablet:enabled:)
    /// @brief      Calculate the optional tablet enlargement factor
    /// @details    Requires an enabled tablet layout and valid column width; otherwise returns one.
    ///             The enlarged baseline includes a ten percent reduction
    ///
    /// @param[in]  viewportWidth  Available board viewport width in points
    /// @param[in]  columnWidth    Unscaled list-column width in points
    /// @param[in]  isTablet       Whether the current device uses the tablet layout
    /// @param[in]  enabled        Whether this optional behavior is enabled
    ///
    /// @return     (CGFloat) tablet enlargement factor of at least one, or one when enlargement is
    ///             unavailable
    ///
    static func scale(viewportWidth: CGFloat, columnWidth: CGFloat, isTablet: Bool, enabled: Bool) -> CGFloat
    {
        guard isTablet, enabled, viewportWidth.isFinite, columnWidth.isFinite, columnWidth > 0 else
        {
            return 1
        }

        // Ease back ten percent from the near-full-width tablet baseline
        return max(1, 0.9 * (viewportWidth - 30) / (columnWidth + 34))
    }
}


///
/// Retains presentation-only viewport positions
///
/// @section    Purpose
///     Keeps owner-specific horizontal and vertical scroll values out of the user's
///     planning-content snapshots
///
struct BoardViewportState: Codable, Equatable
{
    var scale: Double                   = 1             /* Current layout scale          */
    var panoramic                       = false         /* Board overview mode           */
    var gallery                         = false         /* Gallery presentation state    */
    var presentation:  String?          = nil           /* Current presentation style    */
    var visibleListID: Int?             = nil           /* Visible list ID               */
    var offsets:       [String: Double] = [:]           /* Owner-scoped scroll positions */
}


///
/// Retains per-owner Board viewport preferences
///
/// @section    Purpose
///     Tracks horizontal and vertical positions separately from planning content and debounces
///     writes to the supplied preferences store
///
@MainActor
final class BoardViewportMemory
{
    static let prefix = "Plenact.BoardViewport.v1."     /* Viewport persistence key prefix */
    let key:                 String                     /* Lookup or persistence key       */
    private let defaults:    UserDefaults               /* Preference storage domain       */
    var state:               BoardViewportState         /* Current operation state         */
    var lastReportedVisibleListID: Int?
    var isBoardScrolling = false
    fileprivate var pendingWeekPosition: (origin: Int?, target: Int)?


    ///
    /// @fcn        BoardViewportMemory.weekPosition(_:)
    /// @brief      Keep transient Week centers out of the active list state
    /// @details    Let SwiftUI read its latest target while a finger or momentum moves the board.
    ///             An explicit navigation request takes precedence over a pending center.
    ///
    /// @param[in]  active  List selected by the board
    ///
    /// @return     (Binding<Int?>) Scroll position for standard Week paging
    ///
    func weekPosition(_ active: Binding<Int?>) -> Binding<Int?> {
        Binding(get: {
            if let pending = self.pendingWeekPosition, pending.origin == active.wrappedValue {
                return pending.target
            }
            return active.wrappedValue
        }, set: { value, transaction in
            if self.isBoardScrolling || self.horizontalScrollView?.isDragging == true
                || self.horizontalScrollView?.isDecelerating == true {
                if let value {
                    self.pendingWeekPosition = (self.pendingWeekPosition?.origin ?? active.wrappedValue, value)
                }
                return
            }
            self.pendingWeekPosition = nil
            active.transaction(transaction).wrappedValue = value
        })
    }


    ///
    /// @fcn        BoardViewportMemory.settleWeekPosition(_:validIDs:)
    /// @brief      Publish only the final Week list once movement stops
    /// @details    Discard canceled swipes, removed targets and superseded navigation
    ///
    /// @param[in]  active    Current board selection
    /// @param[in]  validIDs  Lists still available in the current presentation
    ///
    /// @return     (Void) Updates the selection only if it changed
    ///
    func settleWeekPosition(_ active: Binding<Int?>, validIDs: [Int]) {
        defer { pendingWeekPosition = nil }
        guard let pending = pendingWeekPosition, pending.origin == active.wrappedValue,
              pending.target != active.wrappedValue, validIDs.contains(pending.target) else { return }
        active.wrappedValue = pending.target
    }


    weak var horizontalScrollView: UIScrollView?
    var lastViewportActivity: TimeInterval = 0
    var horizontalRestoreAllowed = true                 /* Horizontal restore allowed      */

    private var pendingSave: DispatchWorkItem?          /* Pending save                    */


    ///
    /// @fcn        BoardViewportMemory.init(owner:defaults:)
    /// @brief      Restore viewport memory for a particular owner
    /// @details    Decodes saved state or uses defaults, clamps the zoom scale, and discards
    ///             negative or nonfinite offsets
    ///
    /// @param[in]  owner     Owner identity used to qualify numeric item references
    /// @param[in]  defaults  Preferences store used for this operation
    ///
    /// @return     (BoardViewportMemory) initialized instance
    ///
    init(owner: String, defaults: UserDefaults = .standard)
    {
        key = Self.prefix + owner
        self.defaults = defaults
        state =
        defaults.data(forKey: key).flatMap
        {
            try? JSONDecoder().decode(BoardViewportState.self, from: $0)
        }

        ?? BoardViewportState()
        state.scale = state.scale.isFinite ? Double(BoardPanoramicZoom.clamped(CGFloat(state.scale))) : 1
        state.offsets = state.offsets.filter
        {
            $0.value.isFinite && $0.value >= 0
        }
    }


    ///
    /// @fcn        BoardViewportMemory.resetScrollOffsets
    /// @brief      Reset browsing offsets while retaining the user's zoom and presentation choices
    /// @details    Uses `state.offsets.mapValues`
    ///
    /// @return     (Void) Void; only this owner's existing device-local viewport record is updated
    ///
    func resetScrollOffsets()
    {
        state.offsets = state.offsets.mapValues { _ in 0 }
        horizontalRestoreAllowed = true

        flush()
    }


    ///
    /// @fcn        BoardViewportMemory.record(_:for:)
    /// @brief      Record a normalized scroll offset
    /// @details    Rejects nonfinite input, clamps negative offsets to zero, and schedules a
    ///             debounced save
    ///
    /// @param[in]  offset  Relative section or photo movement, or normalized scroll displacement
    /// @param[in]  key     Storage key or stable lookup key used by this operation
    ///
    /// @return     (Void) no return value
    ///
    func record(_ offset: Double, for key: String)
    {
        guard offset.isFinite else
        {
            return
        }

        if key == "horizontal", state.offsets[key] != max(0, offset) {
            lastViewportActivity = CACurrentMediaTime()
        }
        state.offsets[key] = max(0, offset)

        scheduleSave()
    }


    ///
    /// @fcn        BoardViewportMemory.scheduleSave
    /// @brief      Debounce persistence of viewport changes
    /// @details    Cancels the previous work item and schedules a weakly captured flush on the main
    ///             queue after 0.35 seconds
    ///
    /// @return     (Void) no return value
    ///
    func scheduleSave()
    {
        pendingSave?.cancel()

        let work = DispatchWorkItem     /* Work operation value */
        {
            [weak self] in
            self?.flush()
        }

        pendingSave = work

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }


    ///
    /// @fcn        BoardViewportMemory.flush
    /// @brief      Persist changed viewport state immediately
    /// @details    Cancels pending work, encodes the state, and avoids rewriting identical stored
    ///             data
    ///
    /// @return     (Void) no return value
    ///
    func flush()
    {
        pendingSave?.cancel();

        pendingSave = nil

        guard let data = try? JSONEncoder().encode(state), defaults.data(forKey: key) != data else
        {
            return
        }

        defaults.set(data, forKey: key)
    }
}


///
/// Defines optional Board viewport memory in the environment
///
/// @section    Purpose
///     Defaults to no memory so standalone views do not save positions into an unrelated owner's
///     preference key
///
struct BoardViewportMemoryKey: EnvironmentKey
{
    static let defaultValue: BoardViewportMemory? = nil         /* Fallback environment value */
}


///
/// Exposes owner-specific viewport memory to descendants
///
/// @section    Purpose
///     Lets native scroll probes restore and retain position without passing storage ownership
///     through every view initializer
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.boardViewportMemory
    /// @brief      Resolve board viewport memory for EnvironmentValues
    /// @details    Uses `BoardViewportMemoryKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (BoardViewportMemory?) board viewport memory when available
    ///
    var boardViewportMemory: BoardViewportMemory?       /* Board viewport memory */
    {
        get
        {
            self[BoardViewportMemoryKey.self]
        }

        set
        {
            self[BoardViewportMemoryKey.self] = newValue
        }
    }
}


///
/// Bridges native scroll position to Board viewport memory
///
/// @section    Purpose
///     Discovers the relevant scroll view and delegates observation and restoration to a retained
///     coordinator
///
struct BoardViewportScrollProbe: UIViewRepresentable
{
    let memory: BoardViewportMemory?                                    /* Owner-scoped viewport state */
    let key:    String                                                  /* Lookup or persistence key   */
    var showsBottomBoundary = false
    var horizontal = false                                              /* Horizontal scrolling axis   */
    var weekGlide = false
    var initialScroll: InitialScroll? = nil
    var returnToTopDistance: CGFloat = 0
    var onReturnToTop: ((Bool) -> Void)? = nil
    var onScrollMotion: ((Bool) -> Void)? = nil
    var shortcutPull: WeekShortcutPull? = nil

    ///
    /// Initial scroll for BoardViewportScrollProbe
    ///
    /// @section    Purpose
    ///     Retain the initial List target, travel distance, animation duration, and top requirement
    ///
    struct InitialScroll
    {
        let id: Int
        let distance: CGFloat
        let duration: TimeInterval
        let requiresTop: Bool
    }

    @Environment(\.appReturnResetRequest) private var resetRequest      /* Reset request               */


    ///
    /// Notifies the viewport probe after native attachment
    ///
    /// @section    Purpose
    ///     Invokes its attachment callback only once a window exists so scroll-ancestor discovery
    ///     has a mounted hierarchy
    ///
    final class Marker: UIView
    {
        var attached: (() -> Void)?     /* Attached callback */


        ///
        /// @fcn        BoardViewportScrollProbe.Marker.didMoveToWindow
        /// @brief      Notify the probe when its marker becomes attached
        /// @details    Calls the superclass implementation and invokes the attachment callback only
        ///             when a window exists
        ///
        /// @return     (Void) no return value
        ///
        override func didMoveToWindow()
        {
            super.didMoveToWindow();
            if window != nil
            {
                attached?()
            }
        }
    }


    ///
    /// @fcn        BoardViewportScrollProbe.makeCoordinator
    /// @brief      Create the native bridge coordinator
    /// @details    Creates the coordinator retained by SwiftUI for BoardViewportScrollProbe so its
    ///             delegate or observation state can span view updates
    ///
    /// @return     (Coordinator) retained native bridge coordinator
    ///
    func makeCoordinator() -> Coordinator
    {
        Coordinator()
    }


    ///
    /// @fcn        BoardViewportScrollProbe.makeUIView(context:)
    /// @brief      Create a noninteractive marker for native scroll discovery
    /// @details    Configures the coordinator and uses weak references in the marker's window
    ///             attachment callback
    ///
    /// @param[in]  context  Framework-supplied update context and coordinator access
    ///
    /// @return     (Marker) noninteractive marker that triggers native scroll-view discovery after
    ///             attachment
    ///
    func makeUIView(context: Context) -> Marker
    {
        let view = Marker();    /* View being rendered */

        view.isUserInteractionEnabled = false

        context.coordinator.configure(memory: memory, key: key, horizontal: horizontal, resetRequest: resetRequest, initialScroll: initialScroll, returnToTopDistance: returnToTopDistance,
                                      onReturnToTop: onReturnToTop, onScrollMotion: onScrollMotion,
                                      showsBottomBoundary: showsBottomBoundary)
        context.coordinator.weekGlide = weekGlide
        context.coordinator.shortcutPull = shortcutPull

        view.attached =
        {
            [weak view, weak coordinator = context.coordinator] in
            if let view
            {
                coordinator?.findScroll(from: view)
            }
        }

        return view
    }


    ///
    /// @fcn        BoardViewportScrollProbe.updateUIView(_:context:)
    /// @brief      Refresh the viewport probe's owner and scroll axis
    /// @details    Reconfigures the coordinator and attempts native scroll discovery once the
    ///             marker is attached to a window
    ///
    /// @param[in]  view     Native view inspected or synchronized by the operation
    /// @param[in]  context  Framework-supplied update context and coordinator access
    ///
    /// @return     (Void) no return value
    ///
    func updateUIView(_ view: Marker, context: Context)
    {
        context.coordinator.configure(memory: memory, key: key, horizontal: horizontal, resetRequest: resetRequest, initialScroll: initialScroll, returnToTopDistance: returnToTopDistance,
                                      onReturnToTop: onReturnToTop, onScrollMotion: onScrollMotion,
                                      showsBottomBoundary: showsBottomBoundary)
        context.coordinator.weekGlide = weekGlide
        context.coordinator.shortcutPull = shortcutPull
        if view.window != nil
        {
            context.coordinator.findScroll(from: view)
        }
    }


    ///
    /// @fcn        BoardViewportScrollProbe.dismantleUIView(_:coordinator:)
    /// @brief      Finish observing a departing native scroll view
    /// @details    Captures the final offset, invalidates observation, and flushes viewport memory
    ///             through the coordinator
    ///
    /// @param[in]  view         Native view inspected or synchronized by the operation
    /// @param[in]  coordinator  Coordinator retaining the native bridge's observation or delegate
    ///                          state
    ///
    /// @return     (Void) no return value
    ///
    static func dismantleUIView(_ view: Marker, coordinator: Coordinator)
    {
        coordinator.finish()
    }


    ///
    /// Observes and restores one native Board scroll view
    ///
    /// @section    Purpose
    ///     Retains the viewport key and restoration target, observes offsets, and bounds discovery
    ///     retries without publishing per-frame SwiftUI state
    ///
    @MainActor
    final class Coordinator
    {
        private var key        = ""             /* Lookup or persistence key */
        private var horizontal = false          /* Horizontal scrolling axis */

        // Keep the native fast glide observed on device-sized Week layouts.
        static let weekRate = UIScrollView.DecelerationRate.fast
        private var priorRate: UIScrollView.DecelerationRate?

        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.weekGlide
        /// @brief      Track whether the current Week uses standard paging
        /// @details    Synchronize the attached scroll view when the board switches presentation
        ///
        /// @return     (Void) Updates the native rate when the paging mode changes
        ///
        var weekGlide = false {
            didSet {
                guard let scroll else { return }
                applyGlide(to: scroll, enabled: weekGlide && horizontal)
                guard horizontal && weekGlide else { return }
                // SwiftUI can reset the rate when installing its alignment behavior later in this pass.
                DispatchQueue.main.async { [weak self, weak scroll] in
                    guard let self, let scroll, self.scroll === scroll, self.horizontal, self.weekGlide else { return }
                    self.applyGlide(to: scroll, enabled: true)
                }
            }
        }

        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.applyGlide(to:enabled:)
        /// @brief      Tune horizontal Week momentum without taking over the pan recognizer
        /// @details    Restore the original rate on zoom or removal if the probe still owns it
        ///
        /// @param[in]  scroll    Attached native scroll view
        /// @param[in]  enabled   Whether standard Week paging is active
        ///
        /// @return     (Void) Updates only the native deceleration rate
        ///
        private func applyGlide(to scroll: UIScrollView, enabled: Bool) {
            if enabled {
                guard scroll.decelerationRate != Self.weekRate else { return }
                priorRate = scroll.decelerationRate
                scroll.decelerationRate = Self.weekRate
            } else if let priorRate {
                if scroll.decelerationRate == Self.weekRate { scroll.decelerationRate = priorRate }
                self.priorRate = nil
            }
        }


        private var showsBottomBoundary = false
        private let bottomBoundary = CAShapeLayer()

        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.shortcutPull
        /// @brief      Resolve shortcut pull for Coordinator
        /// @details    Requires `oldValue !== shortcutPull` before continuing
        ///
        /// @return     (WeekShortcutPull?) shortcut pull when available
        ///
        var shortcutPull: WeekShortcutPull? {
            didSet {
                guard oldValue !== shortcutPull else { return }
                oldValue?.detach()
                if let scroll { shortcutPull?.attach(to: scroll) }
            }
        }
        private var memory: BoardViewportMemory?        /* Owner-scoped viewport state  */
        private weak var scroll: UIScrollView?          /* Native scroll view           */
        private var restored     = false                /* Recovered state under review */
        private var attempts     = 0                    /* Restore or retry count       */
        private var finding      = false                /* Finding state flag           */
        private var resetRequest = 0                    /* Reset request                */

        private var initialScroll: InitialScroll?
        private var appliedScrollID: Int?
        private var onScrollMotion: ((Bool) -> Void)?
        private var scrollMotionTask: Task<Void, Never>?
        private var onReturnToTop: ((Bool) -> Void)?
        private var returnToTopDistance: CGFloat = 0
        private var hasScrolledAway = false
        private var returnedToTop = false
        private var returnToTopTask: Task<Void, Never>?
        private var initialScrollTask: Task<Void, Never>?
        private var observation: NSKeyValueObservation?         /* Active change observation    */
        private var desired: Double?                            /* Requested scroll destination */


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.configure(memory:key:horizontal:resetRequest:initialScroll:returnToTopDistance:onReturnToTop:onScrollMotion:showsBottomBoundary:)
        /// @brief      Switch the probe to a new viewport memory key
        /// @details    Finishes the previous observation before resetting the desired offset,
        ///             restoration flag, and discovery attempts
        ///
        /// @param[in]  memory               Optional owner-scoped viewport state and persistence
        ///                                  object
        /// @param[in]  key                  Storage key or stable lookup key used by this operation
        /// @param[in]  horizontal           Whether the probe observes the horizontal rather than
        ///                                  vertical axis
        /// @param[in]  resetRequest         Reset request (Int)
        /// @param[in]  initialScroll        Initial scroll (InitialScroll?)
        /// @param[in]  returnToTopDistance  Return to top distance (CGFloat)
        /// @param[in]  onReturnToTop        Callback for on return to top
        /// @param[in]  onScrollMotion       Callback for on scroll motion
        /// @param[in]  showsBottomBoundary  Shows bottom boundary (Bool)
        ///
        /// @return     (Void) no return value
        ///
        func configure(memory: BoardViewportMemory?, key: String, horizontal: Bool, resetRequest: Int = 0,
                       initialScroll: InitialScroll? = nil, returnToTopDistance: CGFloat = 0,
                       onReturnToTop: ((Bool) -> Void)? = nil, onScrollMotion: ((Bool) -> Void)? = nil,
                       showsBottomBoundary: Bool = false)
        {
            self.showsBottomBoundary = showsBottomBoundary
            if !showsBottomBoundary { bottomBoundary.removeFromSuperlayer() }
            self.onScrollMotion = onScrollMotion
            self.initialScroll = initialScroll
            self.onReturnToTop = onReturnToTop
            self.returnToTopDistance = returnToTopDistance
            if self.memory === memory, self.key == key, self.horizontal == horizontal
            {
                if self.resetRequest != resetRequest
                {
                    self.resetRequest = resetRequest
                    desired = 0
                    restored = false

                    memory?.record(0, for: key)
                    restore()
                }
                applyInitialScroll()
                return
            }

            finish()
            appliedScrollID = nil
            hasScrolledAway = false
            returnedToTop = false

            self.memory = memory;
            self.key = key;
            self.horizontal = horizontal
            self.resetRequest = resetRequest
            desired = memory?.state.offsets[key]
            restored = false;
            attempts = 0
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.matches(_:)
        /// @brief      Check whether a native scroll view serves the requested axis
        /// @details    Horizontal probes require horizontal scrolling; vertical probes also
        ///             recognize table and collection views
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (Bool) true if the native scroll view is suitable for the probe's requested
        ///             axis
        ///
        private func matches(_ view: UIScrollView) -> Bool
        {
            if horizontal
            {
                return view.alwaysBounceHorizontal || view.contentSize.width > view.bounds.width + 1
            }

            return view is UICollectionView || view is UITableView || view.alwaysBounceVertical
            || view.contentSize.height > view.bounds.height + 1
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.descendant(in:)
        /// @brief      Find the first suitable scroll view below a container
        /// @details    Searches descendants recursively and returns nil when no matching native
        ///             scroller is present
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (UIScrollView?) first matching descendant scroller, or nil when none exists
        ///
        private func descendant(in view: UIView) -> UIScrollView?
        {
            for child in view.subviews
            {
                if let scroll = child as? UIScrollView
                {
                    if matches(scroll)
                    {
                        return scroll
                    }
                }
                else if let found = descendant(in: child)
                {
                    return found
                }
            }

            return nil
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.findScroll(from:)
        /// @brief      Locate the native scroller associated with the marker
        /// @details    Defers hierarchy inspection to the main queue, bounds discovery retries, and
        ///             refreshes inner-list swipe priority for an attached scroller
        ///
        /// @param[in]  marker  Attached marker used to locate the enclosing native scroll view
        ///
        /// @return     (Void) no return value
        ///
        func findScroll(from marker: UIView)
        {
            if let scroll
            {
                // SwiftUI may install row actions after the first empty List layout
                if !horizontal
                {
                    BoardListSwipePriority.install(for: scroll)
                }

                return
            }

            guard memory != nil || initialScroll != nil || onReturnToTop != nil || showsBottomBoundary || shortcutPull != nil, !finding, attempts < 16 else
            {
                return
            }

            finding = true

            DispatchQueue.main.async
            {
                [weak self, weak marker] in
                guard let self else
                {
                    return
                }

                self.finding = false

                guard let marker, marker.window != nil else
                {
                    return
                }

                self.attempts += 1

                var parent = marker.superview           /* Latest representable bindings */

                for _ in 0 ..< 10
                {
                    guard let view = parent else
                    {
                        break
                    }

                    if let native = view as? UIScrollView
                    {
                        if self.matches(native)
                        {
                            self.attach(native);
                            return
                        }

                        break           // Never pick a different column beyond the enclosing Board scroll
                    }

                    if let native = self.descendant(in: view)
                    {
                        self.attach(native);
                        return
                    }

                    parent = view.superview
                }

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05)
                {
                    [weak self, weak marker] in
                    if let marker
                    {
                        self?.findScroll(from: marker)
                    }
                }
            }
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.attach(_:)
        /// @brief      Observe a discovered native scroll view
        /// @details    Retains its content-offset observation and schedules restoration after the
        ///             current layout pass
        ///
        /// @param[in]  scroll  Native scroll view to observe or restore
        ///
        /// @return     (Void) no return value
        ///
        private func attach(_ scroll: UIScrollView)
        {
            self.scroll = scroll
            applyGlide(to: scroll, enabled: weekGlide && horizontal)
            if horizontal { memory?.horizontalScrollView = scroll }
            shortcutPull?.attach(to: scroll)
            observation = scroll.observe(\.contentOffset, options: [.new])
            {
                [weak self] _, _ in
                MainActor.assumeIsolated
                {
                    self?.capture()
                    self?.observeReturnToTop()
                    self?.observeScrollMotion()
                    self?.updateBottomBoundary()
                }
            }

            DispatchQueue.main.async
            {
                [weak self] in
                if let self, let scroll = self.scroll, self.horizontal && self.weekGlide {
                    self.applyGlide(to: scroll, enabled: true)
                }
                self?.restore()
                self?.applyInitialScroll()
            }
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.updateBottomBoundary
        /// @brief      Draw only within UIKit's existing offset observation; no SwiftUI
        ///             scroll-state feedback
        /// @details    Uses `ListBottomBoundaryGeometry.resolve`, `CATransaction.begin` and
        ///             `CATransaction.setDisableActions`
        ///
        /// @return     (Void) No return value
        ///
        private func updateBottomBoundary()
        {
            guard showsBottomBoundary, !horizontal, let scroll else { return }
            let cue = ListBottomBoundaryGeometry.resolve(contentHeight: scroll.contentSize.height,
                viewportHeight: scroll.bounds.height, offset: scroll.contentOffset.y,
                topInset: scroll.adjustedContentInset.top, bottomInset: scroll.adjustedContentInset.bottom)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bottomBoundary.name = "plenact.listBottomBoundary"
            bottomBoundary.opacity = scroll.isDragging || scroll.isDecelerating ? Float(cue.opacity) : 0
            if bottomBoundary.superlayer == nil { scroll.layer.addSublayer(bottomBoundary) }
            bottomBoundary.frame = CGRect(x: scroll.contentOffset.x + 8, y: cue.bottom - 18,
                width: max(0, scroll.bounds.width - 16), height: 18)
            let width = bottomBoundary.bounds.width
            let radius = min(14, width / 2)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: 0))
            path.addQuadCurve(to: CGPoint(x: radius, y: 16), controlPoint: CGPoint(x: 0, y: 16))
            path.addLine(to: CGPoint(x: width - radius, y: 16))
            path.addQuadCurve(to: CGPoint(x: width, y: 0), controlPoint: CGPoint(x: width, y: 16))
            bottomBoundary.path = path.cgPath
            bottomBoundary.fillColor = UIColor.clear.cgColor
            bottomBoundary.strokeColor = UIColor.secondaryLabel.resolvedColor(with: scroll.traitCollection)
                .withAlphaComponent(0.55).cgColor
            bottomBoundary.lineWidth = 1.5
            CATransaction.commit()
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.observeScrollMotion
        /// @brief      Observe one dragging or deceleration session and report its settled end
        ///             without per-frame tasks
        /// @details    Uses `Task.sleep` and `scroll.isDecelerating`
        ///
        /// @return     (Void) No return value
        ///
        private func observeScrollMotion()
        {
            guard onScrollMotion != nil, scrollMotionTask == nil, let scroll,
                  scroll.isDragging || scroll.isDecelerating else { return }
            if horizontal && weekGlide && scroll.isDragging { applyGlide(to: scroll, enabled: true) }
            #if DEBUG
            let start = CACurrentMediaTime()
            let measuringWeek = horizontal && weekGlide && scroll.isDragging
            #endif
            // One observer per motion session, rather than canceling/recreating one every frame
            scrollMotionTask = Task { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.onScrollMotion?(true)
                do
                {
                    try await Task.sleep(for: .milliseconds(150))
                    while let scroll = self.scroll,
                          scroll.isTracking || scroll.isDragging || scroll.isDecelerating
                    {
                        try await Task.sleep(for: .milliseconds(16))
                    }
                }
                catch { return }
                guard !Task.isCancelled else { return }
                #if DEBUG
                if measuringWeek, self.weekGlide, let last = self.memory?.lastViewportActivity, last > start {
                    print("Week swipe (first to last offset change): \(Int(((last - start) * 1000).rounded())) ms")
                }
                #endif
                self.scrollMotionTask = nil
                self.onScrollMotion?(false)
            }
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.observeReturnToTop
        /// @brief      Report a settled return to the top after scrolling past the summary
        /// @details    Report a return only after the list settles at the top following a scroll
        ///             away Waits for dragging and deceleration to finish before reporting a return
        ///             to the top
        ///
        /// @return     (Void) no return value
        ///
        private func observeReturnToTop()
        {
            guard restored, onReturnToTop != nil, let scroll else { return }

            let offset = scroll.contentOffset.y + scroll.adjustedContentInset.top
            if offset > 1
            {
                if returnToTopDistance > 0, offset >= returnToTopDistance - 1
                {
                    hasScrolledAway = true
                }
                returnToTopTask?.cancel()
                returnToTopTask = nil
                if returnedToTop
                {
                    returnedToTop = false
                    Task { [weak self] in self?.onReturnToTop?(false) }
                }
            }
            else if hasScrolledAway, returnToTopTask == nil
            {
                returnToTopTask = Task { [weak self, weak scroll] in
                    guard let scroll else { return }
                    while scroll.window != nil, scroll.isTracking || scroll.isDragging || scroll.isDecelerating
                    {
                        do { try await Task.sleep(for: .milliseconds(50)) }
                        catch { return }
                    }
                    guard !Task.isCancelled, let self else { return }
                    self.returnToTopTask = nil
                    guard scroll.window != nil,
                          abs(scroll.contentOffset.y + scroll.adjustedContentInset.top) <= 1 else { return }
                    self.hasScrolledAway = false
                    self.returnedToTop = true
                    self.onReturnToTop?(true)
                }
            }
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.applyInitialScroll
        /// @brief      Scroll the summary and Card rows together to the requested offset
        /// @details    Scroll the native rows together so the user can pull back to the original
        ///             top Adds range for short Lists and animates native offsets until completion
        ///             or user interruption
        ///
        /// @return     (Void) no return value
        ///
        private func applyInitialScroll()
        {
            guard restored, let initialScroll, appliedScrollID != initialScroll.id, initialScroll.distance > 0,
                  let scroll else { return }

            appliedScrollID = initialScroll.id
            initialScrollTask?.cancel()
            initialScrollTask = Task { [weak scroll] in
                guard !Task.isCancelled, let scroll, scroll.window != nil else { return }

                scroll.layoutIfNeeded()
                let start = scroll.contentOffset
                let top = -scroll.adjustedContentInset.top
                let end = top + initialScroll.distance
                guard start.y < end, !scroll.isTracking, !scroll.isDecelerating,
                      !initialScroll.requiresTop || abs(start.y - top) < 1 else { return }

                // Short days need enough range to scroll the complete overview above the header.
                // The Day footer independently clamps its resting position to the viewport
                let bottom = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
                if bottom < end
                {
                    scroll.contentInset.bottom += end - bottom
                }

                guard initialScroll.duration > 0 else
                {
                    scroll.setContentOffset(CGPoint(x: start.x, y: end), animated: false)
                    return
                }

                // Update the native offset each frame so List can lay out entering rows as they scroll in
                let started = CACurrentMediaTime()
                while !Task.isCancelled, scroll.window != nil, !scroll.isTracking, !scroll.isDecelerating
                {
                    let progress = min(1, (CACurrentMediaTime() - started) / initialScroll.duration)
                    let eased = progress * progress * (3 - 2 * progress)
                    let offset = start.y + (end - start.y) * eased
                    scroll.setContentOffset(CGPoint(x: start.x, y: offset), animated: false)
                    if progress == 1 { return }

                    try? await Task.sleep(for: .milliseconds(16))
                }
            }
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.restore
        /// @brief      Restore the saved offset within the laid-out content bounds
        /// @details    Accounts for adjusted insets and the selected axis, respects disabled
        ///             horizontal restoration and active dragging, then enables offset capture
        ///
        /// @return     (Void) no return value
        ///
        private func restore()
        {
            guard let scroll else
            {
                return
            }

            scroll.layoutIfNeeded()
            if !horizontal
            {
                BoardListSwipePriority.install(for: scroll)
            }

            if let desired = memory?.state.offsets[key] ?? desired, !(horizontal && memory?.horizontalRestoreAllowed == false), !scroll.isDragging
            {
                let inset    =                                                                          /* Viewport content inset   */
                    horizontal ? scroll.adjustedContentInset.left : scroll.adjustedContentInset.top
                let endInset =                                                                          /* End inset                */
                    horizontal ? scroll.adjustedContentInset.right : scroll.adjustedContentInset.bottom
                let content  =                                                                          /* Content being processed  */
                    horizontal ? scroll.contentSize.width : scroll.contentSize.height
                let length   =                                                                          /* Measured content length  */
                    horizontal ? scroll.bounds.width : scroll.bounds.height
                let value    =                                                                          /* Value being processed    */
                    min(CGFloat(desired), max(0, content - length + inset + endInset)) - inset
                var point    = scroll.contentOffset                                                     /* Converted input position */

                if horizontal
                {
                    point.x = value
                }
                else
                {
                    point.y = value
                }

                scroll.setContentOffset(point, animated: false)
            }

            restored = true
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.capture
        /// @brief      Capture the current inset-normalized scroll position
        /// @details    Records offsets only after restoration and while both the native scroll view
        ///             and viewport memory remain available
        ///
        /// @return     (Void) no return value
        ///
        private func capture()
        {
            guard restored, let scroll, let memory else
            {
                return
            }

            let offset =        /* Current position offset */
            horizontal
            ? scroll.contentOffset.x + scroll.adjustedContentInset.left
            : scroll.contentOffset.y + scroll.adjustedContentInset.top

            memory.record(Double(offset), for: key)
        }


        ///
        /// @fcn        BoardViewportScrollProbe.Coordinator.finish
        /// @brief      Release scroll observation and save the last viewport
        /// @details    Captures before invalidating observation, clears the native scroller
        ///             reference, and flushes memory
        ///
        /// @return     (Void) no return value
        ///
        func finish()
        {
            scrollMotionTask?.cancel()
            scrollMotionTask = nil
            if let scroll { applyGlide(to: scroll, enabled: false) }
            if horizontal, memory?.horizontalScrollView === scroll {
                memory?.horizontalScrollView = nil
                memory?.isBoardScrolling = false
                memory?.pendingWeekPosition = nil
            }
            initialScrollTask?.cancel()
            initialScrollTask = nil
            returnToTopTask?.cancel()
            returnToTopTask = nil
            capture();
            shortcutPull?.detach()
            bottomBoundary.removeFromSuperlayer()
            observation?.invalidate();

            observation = nil;
            scroll = nil

            memory?.flush()
        }
    }
}


///
/// Caches current drag hit-test geometry
///
/// @section    Purpose
///     Retains fresh Board measurements without forcing a SwiftUI Board redraw for every passive
///     scroll update
///
final class BoardDragGeometryCache
{
    var centers:  [Int: CGFloat] = [:]          /* List centers in the viewport     */
    var cards:    [Int: CGRect]  = [:]          /* Card records under consideration */
    var lists:    [Int: CGRect]  = [:]          /* Ordered List records             */
    var viewport: CGRect         = .zero        /* Visible scrolling region         */
}


///
/// Displays a temporary Board zoom hint
///
/// @section    Purpose
///     Shows the current percentage as noninteractive decoration and respects Reduce Motion when
///     removing the hint
///
struct BoardZoomHint: View
{
    let percentage: Int                                                         /* Percentage operation value */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference  */
    @State private var visible = true                                           /* Current visibility state   */

    ///
    /// @fcn        BoardZoomHint.body
    /// @brief      Build the board zoom hint interface
    /// @details    Composes `Text` and `Capsule` for BoardZoomHint
    ///
    /// @return     (some View) board zoom hint content
    ///
    var body: some View         /* Board Zoom Hint layout */
    {
        Text("Pinch to zoom · \(percentage)%")
        .font(.caption.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false).accessibilityHidden(true)
        .task
        {
            visible = true

            do
            {
                try await Task.sleep(for: .seconds(3))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7))
                {
                    visible = false
                }
            }
            catch
            {           /* Leaving the board cancels the hint timer  */
            }
        }
    }
}


///
/// Retains in-progress Board pinch state
///
/// @section    Purpose
///     Separates transient magnification and gesture activity from the committed zoom preference
///
struct BoardPinchState
{
    var magnification: CGFloat = 1              /* Current pinch scale    */
    var active                 = false          /* Active operation state */
}


///
/// Adapts Board scroll snapping to the zoom presentation
///
/// @section    Purpose
///     Uses view-aligned column snapping in standard mode and leaves panoramic scroll targets free
///
struct BoardZoomScrollBehavior: ScrollTargetBehavior
{
    let panoramic: Bool         /* Board overview mode */
    var allowsMultiListSwipe = false


    ///
    /// @fcn        BoardZoomScrollBehavior.updateTarget(_:context:)
    /// @brief      Apply column snapping only in standard board mode
    /// @details    Allow momentum to cross multiple Week lists before aligning the destination.
    ///             Keep automatic limits on other boards and free movement when zoomed out.
    ///
    /// @param[in,out] target   Proposed native scroll target, updated in place when the snapping
    ///                         rules apply
    /// @param[in]     context  Framework-supplied update context and coordinator access
    ///
    /// @return     (Void) no return value
    ///
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext)
    {
        guard !panoramic else { return }
        ViewAlignedScrollTargetBehavior(limitBehavior: allowsMultiListSwipe ? .never : .automatic)
            .updateTarget(&target, context: context)
    }
}


///
/// Native end-of-list cue geometry, including safe-area/content margins and short-list exclusion.
///
/// @section    Purpose
///     Determine when scrolling reaches the end of a list
///
enum ListBottomBoundaryGeometry
{
    ///
    /// @fcn        ListBottomBoundaryGeometry.resolve(contentHeight:viewportHeight:offset:topInset:bottomInset:)
    /// @brief      Calculate the lower edge of the list
    /// @details    Sets `minimum`, `maximum` and `overflows` before returning
    ///
    /// @param[in]  contentHeight   Content height (CGFloat)
    /// @param[in]  viewportHeight  Viewport height (CGFloat)
    /// @param[in]  offset          Offset (CGFloat)
    /// @param[in]  topInset        Top inset (CGFloat)
    /// @param[in]  bottomInset     Bottom inset (CGFloat)
    ///
    /// @return     ((bottom: CGFloat, opacity: CGFloat)) resolve
    ///
    static func resolve(contentHeight: CGFloat, viewportHeight: CGFloat, offset: CGFloat,
                        topInset: CGFloat, bottomInset: CGFloat) -> (bottom: CGFloat, opacity: CGFloat)
    {
        let minimum = -topInset
        let maximum = max(minimum, contentHeight - viewportHeight + bottomInset)
        let overflows = contentHeight + topInset + bottomInset > viewportHeight + 1
        let pull = max(0, offset - maximum)
        return (maximum + viewportHeight, overflows ? min(1, max(0, (pull - 12) / 28)) : 0)
    }
}

///
/// Dated lists count calendar days. Extra lists count visible columns to Today.
///
/// @section    Purpose
///     Locate Today relative to the currently visible Week list
///
struct WeekReturnTarget: Equatable {
    private let distance: Int

    ///
    /// @fcn        WeekReturnTarget.forward
    /// @brief      Check the forward condition for WeekReturnTarget
    /// @details    Evaluates `distance > 0`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var forward: Bool { distance > 0 }

    ///
    /// @fcn        WeekReturnTarget.count
    /// @brief      Resolve count for WeekReturnTarget
    /// @details    Returns `min(3, abs(distance))`
    ///
    /// @return     (Int) count
    ///
    var count: Int { min(3, abs(distance)) }

    ///
    /// @fcn        WeekReturnTarget.opacity(at:elapsed:reduceMotion:)
    /// @brief      Adjacent chevrons crossfade over a 1.5-second pass, then rest for 2.5 seconds
    /// @details    Sets `phase`, `rank` and `position` before returning
    ///
    /// @param[in]  index         Position in the collection
    /// @param[in]  elapsed       Elapsed (TimeInterval)
    /// @param[in]  reduceMotion  Reduce motion (Bool)
    ///
    /// @return     (Double) opacity
    ///
    func opacity(at index: Int, elapsed: TimeInterval, reduceMotion: Bool) -> Double {
        if reduceMotion { return 0.8 }
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: 4.0)
        let rank = forward ? index : count - 1 - index
        let position = phase / 1.5 * Double(count + 1)
        let offset = min(1, abs(position - Double(rank + 1)))
        return 0.45 + 0.55 * (1 + cos(.pi * offset)) / 2
    }


    ///
    /// @fcn        WeekReturnTarget.init(day:today:calendar:)
    /// @brief      Initialize WeekReturnTarget
    /// @details    Sets `distance` during construction
    ///
    /// @param[in]  day       Planning day to use
    /// @param[in]  today     Today (Date)
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (WeekReturnTarget?) Initialized instance or nil if initialization fails
    ///
    init?(day: Date?, today: Date, calendar: Calendar) {
        guard let day, let distance = calendar.dateComponents([.day],
            from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: today)).day,
            distance != 0 else { return nil }
        self.distance = distance
    }


    ///
    /// @fcn        WeekReturnTarget.init(extraListID:visibleIDs:todayID:weekStart:today:calendar:)
    /// @brief      Initialize WeekReturnTarget
    /// @details    Requires a value from `visibleIDs.firstIndex(of: extraListID)` before continuing
    ///
    /// @param[in]  extraListID  Extra list ID (Int)
    /// @param[in]  visibleIDs   Visible I ds ([Int])
    /// @param[in]  todayID      Today ID (Int?)
    /// @param[in]  weekStart    Week start (Date?)
    /// @param[in]  today        Today (Date)
    /// @param[in]  calendar     Calendar used for local date calculations
    ///
    /// @return     (WeekReturnTarget?) Initialized instance or nil if initialization fails
    ///
    init?(extraListID: Int, visibleIDs: [Int], todayID: Int?, weekStart: Date?, today: Date, calendar: Calendar) {
        guard let index = visibleIDs.firstIndex(of: extraListID) else { return nil }
        if let todayID, let home = visibleIDs.firstIndex(of: todayID) {
            guard home != index else { return nil }
            distance = home - index
        } else {
            // A different Week has no local Today column. Use its direction and maximum cue.
            guard let weekStart, let current = calendar.dateInterval(of: .weekOfYear, for: today)?.start,
                  !calendar.isDate(weekStart, inSameDayAs: current) else { return nil }
            distance = weekStart < current ? 3 : -3
        }
    }
}

///
/// Week return layout
///
/// @section    Purpose
///     Translate the direction and distance to Today into chevron placement
///
enum WeekReturnLayout {
    ///
    /// @fcn        WeekReturnLayout.futureDayPadding(viewportBottom:edge:)
    /// @brief      Keep the rounded end of a future day above the toolbar and New button
    /// @details    Count only the overlap and missing clearance in screen points before zoom.
    ///             Compact toolbars have no raised button.
    ///
    /// @param[in]  viewportBottom  Bottom of the Week viewport in global coordinates
    /// @param[in]  edge            Visible toolbar geometry, if present
    ///
    /// @return     (CGFloat) Space to subtract from the maximum panel height
    ///
    static func futureDayPadding(viewportBottom: CGFloat, edge: ToolbarNoticeEdge?) -> CGFloat {
        guard let edge else { return 0 }
        let top = edge.button.isEmpty ? edge.top : min(edge.top, edge.button.minY)
        return bottomPadding(viewportBottom: viewportBottom, toolbarTop: top)
    }


    // The viewport may already end above the toolbar in a sheet or with a keyboard.

    ///
    /// @fcn        WeekReturnLayout.bottomPadding(viewportBottom:toolbarTop:)
    /// @brief      Resolve bottom padding for WeekReturnLayout
    /// @details    Uses `max`
    ///
    /// @param[in]  viewportBottom  Viewport bottom (CGFloat)
    /// @param[in]  toolbarTop      Toolbar top (CGFloat?)
    ///
    /// @return     (CGFloat) bottom padding
    ///
    static func bottomPadding(viewportBottom: CGFloat, toolbarTop: CGFloat?) -> CGFloat {
        guard let toolbarTop else { return 0 }
        return max(0, viewportBottom - toolbarTop + 12)
    }
}

///
/// Week return button
///
/// @section    Purpose
///     Return to today's list from another position in the Week browser
///
struct WeekReturnButton: View {
    let target: WeekReturnTarget
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date.now

    ///
    /// @fcn        WeekReturnButton.body
    /// @brief      Build the week return button interface
    /// @details    Anchor the chevrons to the outer edge within a 44-point tap target
    ///
    /// @return     (some View) week return button content
    ///
    var body: some View {
        Button(action: action) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active)) { time in
                HStack(spacing: -2) {
                    ForEach(0..<target.count, id: \.self) { index in
                        Image(systemName: target.forward ? "chevron.forward" : "chevron.backward")
                            .opacity(target.opacity(at: index, elapsed: time.date.timeIntervalSince(start),
                                                    reduceMotion: reduceMotion))
                    }
                }
            }
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Color(red: 1, green: 0.83, blue: 0.55))
            .shadow(color: .black.opacity(0.85), radius: 1.5, y: 1)
            .padding(.horizontal, 6)
            .frame(width: 44, height: 44, alignment: target.forward ? .trailing : .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Return to today")
        .accessibilityHint("Centers today’s list in Week")
        .accessibilityIdentifier("week.returnToToday")
        .onChange(of: target) { _, _ in start = .now }
    }
}


///
/// Board column stack
///
/// @section    Purpose
///     Keep a standard seven-day Week mounted across page boundaries while virtualizing larger boards
///
struct BoardColumnStack<Content: View>: View {
    let keepMounted: Bool
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    ///
    /// @fcn        BoardColumnStack.body
    /// @brief      Select the layout for a bounded Week or a larger workspace
    /// @details    Both paths preserve the same page spacing and target identities
    ///
    /// @return     (some View) Horizontal columns
    ///
    var body: some View {
        if keepMounted {
            HStack(alignment: .top, spacing: spacing, content: content).scrollTargetLayout()
        } else {
            LazyHStack(alignment: .top, spacing: spacing, content: content).scrollTargetLayout()
        }
    }
}


///
/// Week column slot
///
/// @section    Purpose
///     Reserve fixed page geometry while preparing offscreen days in distance order
///
struct WeekColumnSlot<Content: View>: View {
    let distance: Int
    let memory: BoardViewportMemory
    let viewportWidth: CGFloat
    @ViewBuilder let content: () -> Content
    @State private var ready = false

    ///
    /// @fcn        WeekColumnSlot.body
    /// @brief      Mount the current page and neighbors before preparing distant days
    /// @details    Give visible pages priority and space out offscreen work after scrolling settles
    ///
    /// @return     (some View) A stable scroll target with deferred offscreen content
    ///
    var body: some View {
        if ready || abs(distance) <= 1 {
            content().onAppear { if !ready { ready = true } }
        } else {
            Color.clear
                .onGeometryChange(for: Bool.self) { proxy in
                    let frame = proxy.frame(in: .named("WeekListsViewport"))
                    return frame.width > 0 && viewportWidth > 0 && frame.maxX > -frame.width / 2
                        && frame.minX < viewportWidth + frame.width / 2
                } action: { nearby in
                    if nearby { ready = true }
                }
                .task(id: distance) {
                    let order = (abs(distance) - 2) * 2 + (distance < 0 ? 1 : 0)
                    do {
                        try await Task.sleep(for: .milliseconds(120 + order * 55))
                        while memory.isBoardScrolling || memory.horizontalScrollView?.isTracking == true
                            || memory.horizontalScrollView?.isDecelerating == true
                            || CACurrentMediaTime() - memory.lastViewportActivity < 0.09 {
                            try await Task.sleep(for: .milliseconds(80))
                        }
                        try Task.checkCancellation()
                        memory.lastViewportActivity = CACurrentMediaTime()
                        ready = true
                    } catch { return }
                }
        }
    }
}
