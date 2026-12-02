// --------------------------------------------------------------------------------------------------
// @file       NavigationShortcuts.swift
// @brief      Shared Back behavior and navigation presentation helpers
// @details    Exposes the configured lower-corner return action and focused navigation styling
//             without owning workspace content
//
// --------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Hides the automatic trailing indicator on navigation links when supported
///
/// @section    Purpose
///     Keep list rows fully tappable without displaying a redundant disclosure chevron
///
/// @details    Uses SwiftUI's navigation indicator visibility API on iOS 18 and later, while
///             preserving content on earlier versions
///
/// @note       Apply this modifier to navigation links whose destination is indicated by the row itself
///
struct HideNavigationLinkIndicator: ViewModifier
{
    ///
    /// @fcn        HideNavigationLinkIndicator.body(content:)
    /// @brief      Configure navigation indicator visibility for the modified content
    /// @details    Hides navigation link indicators on iOS 18 and later; earlier iOS versions
    ///             receive the content unchanged
    ///
    /// @param[in]  content  View content to which this modifier is applied
    ///
    /// @return     (some View) modified content with the navigation indicator hidden when supported
    ///
    /// @pre        SwiftUI invokes this function when the modifier is applied to a view
    /// @post       The original content is preserved, with supported navigation indicators hidden
    ///
    @ViewBuilder
    func body(content: Content) -> some View
    {
        if #available(iOS 18.0, *)
        {
            content.navigationLinkIndicatorVisibility(.hidden)
        }
        else
        {
            content
        }
    }
}


///
/// Adds the configurable lower-left Back shortcut
///
/// @section    Purpose
///     Uses the same return action as the visible Back control, defaults to enabled, and reserves
///     space around existing content and toolbars
///
struct LowerCornerBackShortcut: ViewModifier
{
    let action: (() -> Void)?                                                           /* Requested user operation */
    var reservesSpace = true
    var trailingAction: (() -> Void)? = nil
    @AppStorage(PlanPreferencesStore.key) private var preferencesData =                 /* Preferences data         */
        Data()
    @AppStorage(LocalProfileStore.storageKey) private var profileData = Data()          /* Profile data             */
    @Environment(\.workspaceBottomBarHeight) private var toolbarHeight                  /* Toolbar height           */
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var keyboardVisible = false                                          /* Keyboard visible         */

    private var enabled: Bool           /* Feature availability flag */
    {
        PlanPreferencesStore.resolved(preferencesData: preferencesData, profileData: profileData).enablesLowerCornerBack
    }


    ///
    /// @fcn        LowerCornerBackShortcut.body
    /// @brief      Install the optional lower-left Back touch region
    /// @details    Shows an eighty-eight-point-wide target only when enabled, a Back action exists, and the keyboard
    ///             is hidden; includes the home-indicator inset on full-screen destinations
    ///
    /// @param[in]  content  View content to decorate with this modifier
    ///
    /// @return     (some View) install the optional lower-left back touch region
    ///
    func body(content: Content) -> some View
    {
        Group
        {
            if reservesSpace
            {
                content.safeAreaInset(edge: .bottom, spacing: 0)
                {
                    if !keyboardVisible, (enabled && action != nil) || trailingAction != nil
                    {
                        GeometryReader
                        {
                            geometry in
                            let bottomExtension = toolbarHeight > 0 ? 0 : geometry.safeAreaInsets.bottom
                            cornerTargets(height: 44 + bottomExtension)
                        }
                        .frame(height: 44)
                        .padding(.bottom, max(0, toolbarHeight))
                    }
                }
            }
            else
            {
                content.overlay(alignment: layoutDirection == .leftToRight ? .bottomLeading : .bottomTrailing)
                {
                    if !keyboardVisible, (enabled && action != nil) || trailingAction != nil
                    {
                        cornerTargets(height: 44)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification))
        {
            _ in

            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification))
        {
            _ in

            keyboardVisible = false
        }
    }

    /// @fcn        LowerCornerBackShortcut.cornerTargets
    /// @brief      Position Back and On the Table targets at the lower logical corners for the
    ///             layout direction.
    ///
    /// @param[in] height Height available to the lower-corner targets.
    ///
    /// @return     (some View) View containing the requested workspace controls.
    private func cornerTargets(height: CGFloat) -> some View
    {
        ZStack
        {
            if enabled, let action
            {
                backTarget(height: height, action: action)
                    .frame(maxWidth: .infinity,
                           alignment: layoutDirection == .leftToRight ? .leading : .trailing)
            }
            if let trailingAction
            {
                backTarget(height: height, action: trailingAction,
                           label: "Open On the Table", identifier: "navigation.lowerCornerOnTheTable")
                    .frame(maxWidth: .infinity,
                           alignment: layoutDirection == .leftToRight ? .trailing : .leading)
            }
        }
    }

    /// @fcn        LowerCornerBackShortcut.backTarget(height:action:)
    /// @brief      Build the lower-corner Back touch target
    /// @details    Build the lower-corner Back touch target
    ///
    /// @param[in]  height  Height of the lower-corner touch region
    /// @param[in]  action  Action performed when the target is activated
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    private func backTarget(
        height: CGFloat, action: @escaping () -> Void,
        label: String = "Back", identifier: String = "navigation.lowerCornerBack"
    ) -> some View
    {
        Color.clear
        .frame(width: 88, height: height)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction
        {
            action()
        }
        .accessibilityIdentifier(identifier)
    }
}
