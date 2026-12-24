// -------------------------------------------------------------------------------------------------
// @file       NavigationShortcuts.swift
// @brief      Shared Back behavior and navigation presentation helpers
// @details    Exposes the configured lower-corner return action and focused navigation styling
//             without owning workspace content
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Hides the automatic trailing indicator on navigation links when supported
///
/// @section    Purpose
///     Keep list rows fully tappable without displaying a redundant disclosure chevron
///
/// @note       Apply this modifier to navigation links whose destination is indicated by the row
///             itself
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
    var leadingLabel = "Back"
    var trailingLabel = "Open On the Table"
    var allowsEdgeSwipes = false
    @AppStorage(PlanPreferencesStore.key) private var preferencesData =                 /* Preferences data         */
        Data()
    @AppStorage(LocalProfileStore.storageKey) private var profileData = Data()          /* Profile data             */
    @Environment(\.workspaceBottomBarHeight) private var toolbarHeight                  /* Toolbar height           */
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var keyboardVisible = false                                          /* Keyboard visible         */

    ///
    /// @fcn        LowerCornerBackShortcut.enabled
    /// @brief      Check the enabled condition for LowerCornerBackShortcut
    /// @details    Uses `PlanPreferencesStore.resolved`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var enabled: Bool           /* Feature availability flag */
    {
        PlanPreferencesStore.resolved(preferencesData: preferencesData, profileData: profileData).enablesLowerCornerBack
    }


    ///
    /// @fcn        LowerCornerBackShortcut.body(content:)
    /// @brief      Install the optional lower-left Back touch region
    /// @details    Shows an eighty-eight-point-wide target only when enabled, a Back action exists,
    ///             and the keyboard is hidden; includes the home-indicator inset on full-screen
    ///             destinations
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


    ///
    /// @fcn        LowerCornerBackShortcut.cornerTargets(height:)
    /// @brief      Position Back and On the Table targets at the lower logical corners for the
    ///             layout direction
    /// @details    Composes `ZStack` for LowerCornerBackShortcut
    ///
    /// @param[in]  height  Height available to the lower-corner targets
    ///
    /// @return     (some View) View containing the requested workspace controls
    ///
    private func cornerTargets(height: CGFloat) -> some View
    {
        ZStack
        {
            if enabled, let action
            {
                backTarget(height: height, action: action, label: leadingLabel, leading: true)
                    .frame(maxWidth: .infinity,
                           alignment: layoutDirection == .leftToRight ? .leading : .trailing)
            }
            if let trailingAction
            {
                backTarget(height: height, action: trailingAction,
                           label: trailingLabel, identifier: "navigation.lowerCornerOnTheTable",
                           leading: false)
                    .frame(maxWidth: .infinity,
                           alignment: layoutDirection == .leftToRight ? .trailing : .leading)
            }
        }
    }


    ///
    /// @fcn        LowerCornerBackShortcut.backTarget(height:action:label:identifier:leading:)
    /// @brief      Build the lower-corner Back touch target
    /// @details    Build the lower-corner Back touch target
    ///
    /// @param[in]  height      Height of the lower-corner touch region
    /// @param[in]  action      Action performed when the target is activated
    /// @param[in]  label       Label (String)
    /// @param[in]  identifier  Identifier (String)
    /// @param[in]  leading     Leading (Bool)
    ///
    /// @return     (some View) view displaying the current content and controls
    ///
    private func backTarget(
        height: CGFloat, action: @escaping () -> Void,
        label: String = "Back", identifier: String = "navigation.lowerCornerBack",
        leading: Bool = true
    ) -> some View
    {
        Color.clear
        .frame(width: 88, height: height)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded
        {
            value in
            let physicalLeft = leading == (layoutDirection == .leftToRight)
            if allowsEdgeSwipes,
               QuickListNavigation.acceptsSwipe(startX: value.startLocation.x,
                   translation: value.translation, fromLeft: physicalLeft)
            { action() }
        })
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


///
/// Quick list navigation
///
/// @section    Purpose
///     Resolve the Day–Table–Queue–Scheduled loop without guessing owner-local List identities
///
enum QuickListNavigation
{
    static let names = ["On the Table", "In the Queue", "Scheduled"]

    ///
    /// @fcn        QuickListNavigation.weekShortcuts(isWeek:isToday:in:)
    /// @brief      Only the highlighted Week column offers these links. Follow Library's empty Brew
    ///             rule
    /// @details    Requires `isWeek && isToday` before continuing
    ///
    /// @param[in]  isWeek   Is week (Bool)
    /// @param[in]  isToday  Is today (Bool)
    /// @param[in]  library  Library ([PersonalCollection])
    ///
    /// @return     ([WorkspaceListDestination]) week shortcuts
    ///
    static func weekShortcuts(isWeek: Bool, isToday: Bool, in library: [PersonalCollection])
        -> [WorkspaceListDestination]
    {
        guard isWeek && isToday else { return [] }
        let brew = BrewSpace.available(in: library)
        let third = brew?.appearsInLibrary == true ? BrewSpace.title : "Scheduled"
        return ["On the Table", "In the Queue", third].compactMap { title in
            let matches = library.filter { $0.kind == .list && $0.isActive && $0.title == title }
            guard matches.count == 1, let owner = matches.first,
                  let list = owner.lists.first(where: { !$0.isArchived }) else { return nil }
            return WorkspaceListDestination(owner: owner, list: list)
        }
    }


    ///
    /// @fcn        QuickListNavigation.index(of:in:)
    /// @brief      Match only an active personal List's actual owner and destination
    /// @details    Uses `library.first`, `owner.lists.contains` and `names.firstIndex`
    ///
    /// @param[in]  reference  Reference (WorkspaceListReference?)
    /// @param[in]  library    Library ([PersonalCollection])
    ///
    /// @return     (Int?) index when available
    ///
    static func index(of reference: WorkspaceListReference?,
        in library: [PersonalCollection]) -> Int?
    {
        guard let reference, let owner = library.first(where: {
            $0.id == reference.ownerID && $0.isActive && $0.kind == .list
        }), owner.lists.contains(where: { $0.id == reference.listID && !$0.isArchived })
        else { return nil }
        // Brew and Scheduled share the same neighbors. Queue still goes straight to Scheduled.
        return names.firstIndex(of: owner.isBrew ? "Scheduled" : owner.title)
    }


    ///
    /// @fcn        QuickListNavigation.brewShortcut(from:in:)
    /// @brief      The Queue toolbar may open Brew even when its empty List is hidden in Library
    /// @details    Uses `BrewSpace.available` and `brew.lists.first`
    ///
    /// @param[in]  reference  Reference (WorkspaceListReference?)
    /// @param[in]  library    Library ([PersonalCollection])
    ///
    /// @return     (WorkspaceListReference?) brew shortcut when available
    ///
    static func brewShortcut(from reference: WorkspaceListReference?,
        in library: [PersonalCollection]) -> WorkspaceListReference?
    {
        guard let index = index(of: reference, in: library), names[index] == "In the Queue",
              let brew = BrewSpace.available(in: library),
              let list = brew.lists.first(where: { !$0.isArchived }) else { return nil }
        return WorkspaceListReference(ownerID: brew.id, listID: list.id)
    }


    ///
    /// @fcn        QuickListNavigation.neighbor(from:isDay:forward:access:now:)
    /// @brief      Resolve a neighbor only when its destination is available and unambiguous
    /// @details    Requires `forward` before continuing
    ///
    /// @param[in]  reference  Reference (WorkspaceListReference?)
    /// @param[in]  isDay      Is day (Bool)
    /// @param[in]  forward    Forward (Bool)
    /// @param[in]  access     Access (PlanningCalendarAccess)
    /// @param[in]  now        Reference time for comparisons
    ///
    /// @return     (WorkspaceListReference?) neighbor when available
    ///
    static func neighbor(from reference: WorkspaceListReference?, isDay: Bool, forward: Bool,
        access: PlanningCalendarAccess, now: Date = .now) -> WorkspaceListReference?
    {
        let target: Int
        if isDay
        {
            guard forward else { return nil }
            target = 0
        }
        else
        {
            guard let index = index(of: reference, in: access.library) else { return nil }
            target = index + (forward ? 1 : -1)
        }
        if !names.indices.contains(target)
        {
            guard let week = access.document.week(for: now),
                  let id = week.dayListIDs[
                    PlanningDate.key(now, calendar: access.document.calendar)],
                  week.collection.lists.contains(where: { $0.id == id && !$0.isArchived })
            else { return nil }
            return WorkspaceListReference(ownerID: week.id, listID: id)
        }
        let owners = access.library.filter {
            $0.isActive && $0.kind == .list && $0.title == names[target]
        }
        guard owners.count == 1, let owner = owners.first,
              let list = owner.lists.first(where: { !$0.isArchived }) else { return nil }
        return WorkspaceListReference(ownerID: owner.id, listID: list.id)
    }


    ///
    /// @fcn        QuickListNavigation.acceptsSwipe(startX:translation:fromLeft:)
    /// @brief      Accept deliberate inward swipes starting at a physical lower edge of an 88pt
    ///             target
    /// @details    Uses `contains` and `abs`
    ///
    /// @param[in]  startX       Start X (CGFloat)
    /// @param[in]  translation  Translation (CGSize)
    /// @param[in]  fromLeft     From left (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func acceptsSwipe(startX: CGFloat, translation: CGSize, fromLeft: Bool) -> Bool
    {
        guard (0...88).contains(startX), abs(translation.width) >= 60,
              abs(translation.width) > abs(translation.height) * 1.5 else { return false }
        return fromLeft ? startX <= 20 && translation.width > 0
            : startX >= 68 && translation.width < 0
    }
}


///
/// Linked list quick navigation
///
/// @section    Purpose
///     Connect the standalone Library List renderer to the same navigation session as Day Lists
///
struct LinkedListQuickNavigation: ViewModifier
{
    let reference: WorkspaceListReference?
    let fallbackBack: (() -> Void)?
    @Environment(\.planningCalendarAccess) private var access
    @State private var destination: WorkspaceListReference?

    ///
    /// @fcn        LinkedListQuickNavigation.neighbor(_:)
    /// @brief      Resolve each lower-corner action without changing content or creating missing
    ///             Lists
    /// @details    Uses `QuickListNavigation.neighbor`
    ///
    /// @param[in]  forward  Forward (Bool)
    ///
    /// @return     (WorkspaceListReference?) neighbor when available
    ///
    private func neighbor(_ forward: Bool) -> WorkspaceListReference?
    {
        guard let access else { return nil }
        return QuickListNavigation.neighbor(from: reference, isDay: false,
            forward: forward, access: access)
    }


    ///
    /// @fcn        LinkedListQuickNavigation.label(_:)
    /// @brief      Name the actual neighboring List for assistive navigation
    /// @details    Uses `access?.library.first`
    ///
    /// @param[in]  forward  Forward (Bool)
    ///
    /// @return     (String) label
    ///
    private func label(_ forward: Bool) -> String
    {
        guard let target = neighbor(forward) else { return "Back" }
        return "Open " + (access?.library.first { $0.id == target.ownerID }?.title
            ?? "today's Day view")
    }


    ///
    /// @fcn        LinkedListQuickNavigation.body(content:)
    /// @brief      Install protected lower-edge controls and a single shared navigation session
    /// @details    Composes `LowerCornerBackShortcut` and `WorkspacePinnedListView` for
    ///             LinkedListQuickNavigation
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) linked list quick navigation content
    ///
    func body(content: Content) -> some View
    {
        let linked = QuickListNavigation.index(of: reference, in: access?.library ?? []) != nil
        content
            .modifier(LowerCornerBackShortcut(
                action: linked ? neighbor(false).map { target in { destination = target } }
                    : fallbackBack,
                trailingAction: neighbor(true).map { target in { destination = target } },
                leadingLabel: label(false), trailingLabel: label(true), allowsEdgeSwipes: linked))
            .fullScreenCover(item: $destination)
            {
                WorkspacePinnedListView(reference: $0, onExit: fallbackBack,
                    returnDestinationTitle: "parent view")
                    .environment(\.workspaceBottomBarHeight, 0)
            }
    }
}
