// -------------------------------------------------------------------------------------------------
// @file       BottomToolbar.swift
// @brief      Device-specific bottom-toolbar geometry and stable background coverage
// @details    Keeps explicit phone and tablet geometry independent of the workspace's stored
//             planning content. Draws the footer surface through an explicit bottom allowance so
//             sheet transitions cannot remove coverage by changing inherited safe-area rules
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Defines device-specific bottom-toolbar geometry
///
/// @section    Purpose
///     Keeps explicit phone and tablet presets available for independent tuning without changing
///     navigation behavior
///
struct BottomToolbarLayout
{
    var height:             CGFloat             /* Measured layout height */
    var safeAreaAllowance:  CGFloat             /* Safe area allowance    */
    var rowSpacing:         CGFloat             /* Row spacing            */
    var horizontalPadding:  CGFloat             /* Horizontal padding     */
    var topPadding:         CGFloat             /* Top padding            */
    var bottomPadding:      CGFloat             /* Bottom padding         */
    var tabsOffset:         CGFloat             /* Tabs offset            */
    var newOffset:          CGFloat             /* New offset             */
    var tabMinimumHeight:   CGFloat             /* Tab minimum height     */
    var tabIconSize:        CGFloat             /* Tab icon size          */
    var newButtonSize:      CGFloat             /* New button size        */
    var newIconSize:        CGFloat             /* New icon size          */
    var tabLabelSpacing:    CGFloat             /* Tab label spacing      */
    var newLabelSpacing:    CGFloat             /* New label spacing      */
    var backgroundTopInset: CGFloat             /* Background top inset   */
    var horizontalLabels:   Bool                /* Horizontal labels      */
    var labelStyle:         Font.TextStyle      /* Label style            */

    // iPhone layouts: edits here do not affect iPad
    static let phoneRegular = Self(     /* Phone regular */
        height: 74, safeAreaAllowance: 34, rowSpacing: 4, horizontalPadding: 12, topPadding: 4, bottomPadding: 4,
        tabsOffset: 25, newOffset: 14, tabMinimumHeight: 54, tabIconSize: 23, newButtonSize: 68, newIconSize: 24,
        tabLabelSpacing: 4, newLabelSpacing: 6, backgroundTopInset: 28, horizontalLabels: false, labelStyle: .caption)
    static let phoneCompact = Self(     /* Phone compact */
        height: 52, safeAreaAllowance: 0, rowSpacing: 4, horizontalPadding: 12, topPadding: 4, bottomPadding: 4,
        tabsOffset: 0, newOffset: 0, tabMinimumHeight: 44, tabIconSize: 23, newButtonSize: 44, newIconSize: 24,
        tabLabelSpacing: 6, newLabelSpacing: 6, backgroundTopInset: 0, horizontalLabels: true, labelStyle: .caption)

    // iPad layouts: independently configurable, including compact-height windows
    static let padRegular = Self(       /* Pad regular */
        height: 84, safeAreaAllowance: 34, rowSpacing: 4, horizontalPadding: 12, topPadding: 4, bottomPadding: 4,
        tabsOffset: 25, newOffset: 14, tabMinimumHeight: 59, tabIconSize: 28, newButtonSize: 78, newIconSize: 29,
        tabLabelSpacing: 4, newLabelSpacing: 6, backgroundTopInset: 20, horizontalLabels: false, labelStyle: .caption)
    static let padCompact = Self(       /* Pad compact */
        height: 86, safeAreaAllowance: 0, rowSpacing: 4, horizontalPadding: 12, topPadding: 4, bottomPadding: 4,
        tabsOffset: 0, newOffset: 0, tabMinimumHeight: 78, tabIconSize: 28, newButtonSize: 78, newIconSize: 29,
        tabLabelSpacing: 6, newLabelSpacing: 6, backgroundTopInset: 0, horizontalLabels: true, labelStyle: .caption)


    ///
    /// @fcn        BottomToolbarLayout.configuration(isTablet:compact:)
    /// @brief      Select the toolbar dimensions for device and size mode
    /// @details    Chooses among the phone and tablet compact or regular layout presets
    ///
    /// @param[in]  isTablet  Whether the current device uses the tablet layout
    /// @param[in]  compact   Whether the compact presentation is selected
    ///
    /// @return     (Self) constructed value
    ///
    static func configuration(isTablet: Bool, compact: Bool) -> Self
    {
        if isTablet
        {
            return compact ? padCompact : padRegular
        }

        return compact ? phoneCompact : phoneRegular
    }


    ///
    /// @fcn        BottomToolbarLayout.reservedHeight(bottomInset:)
    /// @brief      Calculate toolbar space beyond the existing bottom inset
    /// @details    Adds only the remaining nonnegative safe-area allowance to the toolbar's height
    ///
    /// @param[in]  bottomInset  Bottom safe-area inset already provided by the container
    ///
    /// @return     (CGFloat) toolbar height plus any safe-area allowance not already provided
    ///
    func reservedHeight(bottomInset: CGFloat) -> CGFloat
    {
        height + max(0, safeAreaAllowance - bottomInset)
    }
}


///
/// Draws the custom toolbar surface independently of its interactive controls
///
/// @section    Purpose
///     Keep the paper, tint, and upper border together while covering the home-indicator region
///
struct BottomToolbarBackground: View
{
    let topInset:    CGFloat    /* Transparent overlap above the paper surface */
    let bottomInset: CGFloat    /* Explicit coverage below the control frame   */


    ///
    /// @fcn        BottomToolbarBackground.body
    /// @brief      Render the paper-backed toolbar surface
    /// @details    Extends the measured surface by the explicit bottom allowance instead of relying
    ///             on inherited safe-area expansion. Retains the preset top gap, covers missing
    ///             paper with an opaque base, and leaves control layout and hit testing unchanged
    ///
    /// @return     (some View) decorative navigation background
    ///
    var body: some View         /* Bottom Toolbar Background layout */
    {
        GeometryReader
        {
            geometry in

            let surfaceHeight = max(0, geometry.size.height - topInset) + max(0, bottomInset)           /* Paper and tint coverage including the reserved bottom strip */

            ZStack(alignment: .top)
            {
                Color(red: 0.83, green: 0.77, blue: 0.66)
                Image("TodayPaper")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: surfaceHeight)
                    .clipped()
                Color(red: 0.24, green: 0.17, blue: 0.12).opacity(0.54)
                Rectangle()
                    .fill(Color.white.opacity(0.24))
                    .frame(height: 1)
            }
            .frame(width: geometry.size.width, height: surfaceHeight, alignment: .top)
            .offset(y: topInset)
        }
        .ignoresSafeArea(.container, edges: .horizontal)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}


///
/// Window coordinates let the same banner meet the toolbar from a tab or a transfer overlay.
///
/// @section    Purpose
///     Describe how the notification meets the lower toolbar
///
struct ToolbarNoticeEdge: Equatable
{
    let top: CGFloat
    let button: CGRect
    let topInset: CGFloat

    ///
    /// @fcn        ToolbarNoticeEdge.init(frame:layout:)
    /// @brief      Initialize ToolbarNoticeEdge
    /// @details    Sets `topInset`, `top` and `size` before returning
    ///
    /// @param[in]  frame   Frame (CGRect)
    /// @param[in]  layout  Layout (BottomToolbarLayout)
    ///
    /// @return     (ToolbarNoticeEdge) Initialized instance
    ///
    init(frame: CGRect, layout: BottomToolbarLayout)
    {
        topInset = layout.backgroundTopInset
        top = frame.minY + layout.backgroundTopInset
        let size = layout.newButtonSize
        button = layout.backgroundTopInset > layout.newOffset
            ? CGRect(x: frame.midX - size / 2, y: frame.minY + layout.newOffset, width: size, height: size)
            : .zero
    }


    ///
    /// @fcn        ToolbarNoticeEdge.coversButton(_:)
    /// @brief      Check whether ToolbarNoticeEdge covers button
    /// @details    Evaluates `!button.isEmpty && hypot(point.x - button.midX, point.y -
    ///             button.midY) <= button.width / 2`
    ///
    /// @param[in]  point  Point (CGPoint)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func coversButton(_ point: CGPoint) -> Bool
    {
        !button.isEmpty && hypot(point.x - button.midX, point.y - button.midY) <= button.width / 2
    }
}

///
/// Workspace notice dock
///
/// @section    Purpose
///     Position workspace notices relative to the toolbar and central New button
///
@Observable final class WorkspaceNoticeDock
{
    var edge: ToolbarNoticeEdge?
    weak var window: UIWindow?

    ///
    /// @fcn        WorkspaceNoticeDock.covered
    /// @brief      Check the covered condition for WorkspaceNoticeDock
    /// @details    Evaluates `window?.rootViewController?.presentedViewController != nil`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @MainActor var covered: Bool { window?.rootViewController?.presentedViewController != nil }
}


extension EnvironmentValues
{
    @Entry var workspaceNoticeDock: WorkspaceNoticeDock? = nil
}

///
/// Ordinary notices sit behind New. Separate transfer windows also need a circular cutout.
///
/// @section    Purpose
///     Track the notice edge and its visibility in the current window
///
struct WorkspaceNoticePlacement: ViewModifier
{
    @Environment(\.workspaceNoticeDock) private var workspace
    @Environment(\.workspaceBottomBarHeight) private var height
    var overlayDock: WorkspaceNoticeDock? = nil
    var fallback: CGFloat = 0
    @State private var checkedDismissal = false

    ///
    /// @fcn        WorkspaceNoticePlacement.body(content:)
    /// @brief      Apply the workspace notice placement modifier
    /// @details    Composes `GeometryReader` and `Circle` for WorkspaceNoticePlacement
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) workspace notice placement content
    ///
    func body(content: Content) -> some View
    {
        GeometryReader { proxy in
            let bounds = proxy.frame(in: .global)
            let overlayEdge = checkedDismissal || overlayDock?.covered != true ? overlayDock?.edge : nil
            let edge = overlayEdge ?? (height > 0 ? workspace?.edge : nil)
            // Keep the notice above a raised keyboard or a shorter presentation.
            let inset = edge.map { bounds.maxY < $0.top - $0.topInset - 1 ? 0 : bounds.maxY - $0.top } ?? fallback
            let placed = content
                .padding(.bottom, inset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            if let button = overlayEdge?.button, !button.isEmpty {
                placed.overlay {
                    Circle().frame(width: button.width, height: button.height)
                        .position(x: button.midX - bounds.minX, y: button.midY - bounds.minY)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            } else {
                placed
            }
        }
        .task {
            // A move may be announced before its picker starts dismissing.
            guard let overlayDock, overlayDock.covered else { return }
            for _ in 0..<10 {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                if !overlayDock.covered {
                    withAnimation(.easeOut(duration: 0.16)) { checkedDismissal = true }
                    return
                }
            }
        }
    }
}
