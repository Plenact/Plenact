// -------------------------------------------------------------------------------------------------
// @file       TodayScrolling.swift
// @brief      Today header fading and deliberate section settling
// @details    Observes native scrolling and applies boundary-aware targets without publishing
//             unnecessary content mutations
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Carries the latest vertical offset reported by Today content
///
/// @section    Purpose
///     Bridge child scroll geometry to the header's fade observer
///
struct TodayScrollOffsetPreferenceKey: PreferenceKey
{
    ///
    /// @section    Purpose
    ///     Carry the latest vertical scroll offset from Today content to its observer
    ///
    /// Latest vertical offset reported by Today scroll content
    static var defaultValue: CGFloat = 0        /* Unmeasured bottom navigation height */


    ///
    /// @fcn        TodayScrollOffsetPreferenceKey.reduce(value:nextValue:)
    /// @brief      Accept the latest reported Today content offset
    /// @details    Replaces the accumulated preference rather than adding nested offsets
    ///
    /// @param[in,out] value      Accumulated vertical offset
    /// @param[in]     nextValue  Provider for the next child preference
    ///
    /// @return     (Void) updates value with the next offset
    ///
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat)
    {
        value = nextValue()
    }
}


///
/// Snaps deliberate scrolling between Today content regions
///
/// @section    Purpose
///     Snaps into the lower region when its reveal boundary is crossed and returns to the top on a
///     deliberate reverse scroll within that region; otherwise preserves normal scrolling
///
struct TodaySectionSnapBehavior: ScrollTargetBehavior
{
    var perspectiveTop:  CGFloat        /* Perspective top           */
    var shortcutsBottom: CGFloat        /* Shortcuts bottom          */
    var enabled:         Bool           /* Feature availability flag */


    ///
    /// @fcn        TodaySectionSnapBehavior.destination(start:proposed:perspectiveTop:shortcutsBottom:viewport:maximum:enabled:)
    /// @brief      Choose an optional Today-section scroll destination
    /// @details    Requires a meaningful swipe into the lower region or back toward the top from
    ///             it. Returns nil when snapping is disabled or normal scrolling should be
    ///             preserved
    ///
    /// @param[in]  start            Starting horizontal position or original vertical scroll offset
    ///                              in points
    /// @param[in]  proposed         Proposed vertical scroll offset at the end of the gesture
    /// @param[in]  perspectiveTop   Vertical content offset where the lower perspective section
    ///                              starts
    /// @param[in]  shortcutsBottom  Vertical content offset below the Today shortcut subtitles
    /// @param[in]  viewport         Viewport extent in points along the relevant scroll axis
    /// @param[in]  maximum          Largest vertical content offset allowed by the scroll bounds
    /// @param[in]  enabled          Whether this optional behavior is enabled
    ///
    /// @return     (CGFloat?) snapped vertical offset, or nil to preserve native scrolling
    ///
    static func destination(
        start:           CGFloat,
        proposed:        CGFloat,
        perspectiveTop:  CGFloat,
        shortcutsBottom: CGFloat,
        viewport:        CGFloat,
        maximum:         CGFloat,
        enabled:         Bool
    ) -> CGFloat?
    {
        guard enabled, perspectiveTop > shortcutsBottom, shortcutsBottom > 0, viewport > 0,
        abs(proposed - start) >= 24
        else
        {
            return nil
        }

        let revealBoundary = max(24, perspectiveTop - viewport * 0.7)           /* Reveal boundary */

        if proposed > start, start < perspectiveTop - 24,
        start <= revealBoundary, proposed >= revealBoundary
        {
            return min(maximum, perspectiveTop)
        }

        // Return from the lower region even when the swipe does not cross the shortcut row.
        // Use the same reveal threshold in both directions, clamped to reachable content
        let returnBoundary = min(revealBoundary, maximum)
        if proposed < start, start >= returnBoundary
        {
            return 0
        }

        return nil
    }


    ///
    /// @fcn        TodaySectionSnapBehavior.updateTarget(_:context:)
    /// @brief      Apply the Today-section snap to a native scroll target
    /// @details    Uses the original and proposed offsets with content bounds, replacing only the
    ///             target's vertical origin when a snap is warranted
    ///
    /// @param[in,out] target   Proposed native scroll target, updated in place when the snapping
    ///                         rules apply
    /// @param[in]     context  Framework-supplied update context and coordinator access
    ///
    /// @return     (Void) no return value
    ///
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext)
    {
        guard
        let y = Self.destination(
            start: context.originalTarget.rect.minY,
            proposed: target.rect.minY, perspectiveTop: perspectiveTop, shortcutsBottom: shortcutsBottom,
            viewport: context.containerSize.height,
            maximum: max(0, context.contentSize.height - context.containerSize.height), enabled: enabled)
        else
        {
            return
        }

        target.rect.origin.y = y
    }
}


///
/// Tracks Today scrolling for header fading
///
/// @section    Purpose
///     Keeps the fade binding synchronized with native scroll geometry, with a coordinate-space
///     fallback on older systems
///
struct TodayScrollFadeTracking: ViewModifier
{
    @Binding var isScrolled: Bool       /* Header fade visibility state */


    ///
    /// @fcn        TodayScrollFadeTracking.body(content:)
    /// @brief      Track whether Today content has moved beneath its header
    /// @details    Uses inset-adjusted native scroll geometry on iOS 18 and later; earlier systems
    ///             use the named coordinate-space offset preference
    ///
    /// @param[in]  content  Scroll content receiving tracking behavior
    ///
    /// @return     (some View) content with scroll-observation modifiers
    ///
    /// @post       Scroll callbacks set isScrolled beyond the two-point threshold
    ///
    func body(content: Content) -> some View
    {
        if #available(iOS 18.0, *)
        {
            content.onScrollGeometryChange(for: Bool.self)
            {
                geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 2
            }
            action:
            {
                _, contentIsScrolled in

                isScrolled = contentIsScrolled
            }
        }
        else
        {
            content
            .coordinateSpace(name: "TodayScroll")
            .onPreferenceChange(TodayScrollOffsetPreferenceKey.self)
            {
                verticalOffset in

                isScrolled = verticalOffset < -2
            }
        }
    }
}


///
/// Today scroll to top request key
///
/// @section    Purpose
///     Deliver repeated Today toolbar taps without rebuilding or discarding the Today workspace
///
struct TodayScrollToTopRequestKey: EnvironmentKey
{
    static let defaultValue = 0
}

/// @section Purpose
///     Expose the repeated Today selection independently of other navigation requests
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.todayScrollToTopRequest
    /// @brief      Resolve today scroll to top request for EnvironmentValues
    /// @details    Uses `TodayScrollToTopRequestKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     (Int) today scroll to top request
    ///
    var todayScrollToTopRequest: Int
    {
        get { self[TodayScrollToTopRequestKey.self] }
        set { self[TodayScrollToTopRequestKey.self] = newValue }
    }
}

///
/// Today scroll to top
///
/// @section    Purpose
///     Return the existing Today scroll view to its beginning when its toolbar tab is tapped again
///
struct TodayScrollToTop: ViewModifier
{
    static let topID = "today.scroll.beginning"
    @Environment(\.todayScrollToTopRequest) private var request
    let animation: Animation?

    ///
    /// @fcn        TodayScrollToTop.body(content:)
    /// @brief      Handle each repeated-tab request through the existing scroll view's native
    ///             reader
    /// @details    Composes `ScrollViewReader` for TodayScrollToTop
    ///
    /// @param[in]  content  Today scroll view containing the beginning anchor
    ///
    /// @return     (some View) Scrollable content with optional smooth return-to-top behavior
    ///
    func body(content: Content) -> some View
    {
        ScrollViewReader
        { proxy in
            content.onChange(of: request)
            { _, _ in
                withAnimation(animation)
                { proxy.scrollTo(Self.topID, anchor: .top) }
            }
        }
    }
}


///
/// Today perspective focus tracking
///
/// @section    Purpose
///     Recognize the reflective space by its actual viewport position, independently of snap
///     offsets
///
struct TodayPerspectiveFocusTracking: ViewModifier
{
    @Binding var isInFocus: Bool

    ///
    /// @fcn        TodayPerspectiveFocusTracking.body(content:)
    /// @brief      Detect the lower heading approaching the top of the visible scroll area
    /// @details    Requires a value from `proxy.bounds(of: .scrollView(axis: .vertical))` before
    ///             continuing
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) today perspective focus tracking content
    ///
    func body(content: Content) -> some View
    {
        content.onGeometryChange(for: Bool.self)
        { proxy in
            guard let viewport = proxy.bounds(of: .scrollView(axis: .vertical))
            else { return false }
            let headingBoundary = max(140, viewport.height / 3)
            return proxy.size.height > 0 && viewport.minY >= -headingBoundary
                && viewport.maxY > 0
        }
        action: { isInFocus = $0 }
    }
}


///
/// Today browse retreat tracking
///
/// @section    Purpose
///     Let the Week browsing action retreat only after lower-Today scrolling settles
///
struct TodayBrowseRetreatTracking: ViewModifier
{
    let isLowerSection: Bool
    @Binding var isHidden: Bool
    @State private var isScrolling = false

    ///
    /// @fcn        TodayBrowseRetreatTracking.body(content:)
    /// @brief      Wait for native settling and the measured lower section, in either callback
    ///             order
    /// @details    Older systems retain the visible navigation action without native phase
    ///             reporting
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) today browse retreat tracking content
    ///
    func body(content: Content) -> some View
    {
        if #available(iOS 18.0, *)
        {
            content
            .onChange(of: isLowerSection, initial: true)
            { _, isLower in
                if !isLower { isHidden = false }
                else if !isScrolling { isHidden = true }
            }
            .onScrollPhaseChange
            { _, phase in
                isScrolling = phase != .idle
                if phase == .idle { isHidden = isLowerSection }
            }
            .onDisappear
            {
                isScrolling = false
                isHidden = false
            }
        }
        else
        {
            content
        }
    }
}
