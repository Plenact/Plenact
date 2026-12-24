// -------------------------------------------------------------------------------------------------
// @file       WorkspaceHeaders.swift
// @brief      Adaptive workspace headings and manual overflow reading
// @details    Keeps title measurement, control spacing, and visible reading cues consistent while
//             retaining native touch regions
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Renders consistent workspace header icons
///
/// @section    Purpose
///     Shares glyph dimensions and touch areas across primary header controls without owning their
///     navigation actions
///
struct WorkspaceHeaderIcon: View
{
    let systemName: String      /* System name */

    ///
    /// @fcn        WorkspaceHeaderIcon.body
    /// @brief      Build the workspace header icon interface
    /// @details    Composes `Image` and `Rectangle` for WorkspaceHeaderIcon
    ///
    /// @return     (some View) workspace header icon content
    ///
    var body:       some View           /* Workspace Header Icon layout */
    {
        Image(systemName: systemName)
        .font(.system(size: 20, weight: .medium))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}


///
/// Adds accessibility navigation to a Day header
///
/// @section    Purpose
///     Applies button semantics only when an action exists, preserving a passive heading otherwise
///
struct DayHeaderAccessibility: ViewModifier
{
    let label:  String                  /* Resolved display label   */
    let action: (() -> Void)?           /* Requested user operation */


    ///
    /// @fcn        DayHeaderAccessibility.body(content:)
    /// @brief      Expose an actionable day header to accessibility
    /// @details    Adds a button label and action when navigation exists; otherwise returns the
    ///             content without additional traits
    ///
    /// @param[in]  content  View content to decorate with this modifier
    ///
    /// @return     (some View) expose an actionable day header to accessibility
    ///
    @ViewBuilder func body(content: Content) -> some View
    {
        if let action
        {
            content.accessibilityLabel(label).accessibilityAddTraits(.isButton).accessibilityAction
            {
                action()
            }
        }
        else
        {
            content
        }
    }
}


///
/// Provides manual horizontal reading for long headers
///
/// @section    Purpose
///     Uses native scrolling and overflow cues on either edge while preserving touch cancellation,
///     momentum, and the original title value
///
struct SlideableHeaderText: View
{
    let text:             String                        /* Text being processed     */
    var onTap:            (()    -> Void)?  = nil       /* Tap callback             */
    var onOverflowChange: (Bool) -> Void =              /* Overflow change callback */
    {
        _ in
    }

    @AppStorage(PlanPreferencesStore.key) private var preferencesData =         /* Preferences data */
        Data()

    ///
    /// @fcn        SlideableHeaderText.allowsScrolling
    /// @brief      Check whether SlideableHeaderText allows scrolling
    /// @details    Uses `JSONDecoder` and `decode`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var allowsScrolling: Bool           /* Allows scrolling */
    {
        (try? JSONDecoder().decode(LocalProfilePreferences.self, from: preferencesData))?.scrollsOverflowingTitles
        ?? true
    }

    @Environment(\.layoutDirection) private var readingDirection        /* Reading direction */
    @Namespace private var readingSpace                                 /* Reading space     */
    @State private var textFrame:     CGRect  = .zero                   /* Text frame        */
    @State private var ellipsisWidth: CGFloat = 18                      /* Ellipsis width    */
    @State private var textWidth:     CGFloat = 0                       /* Text width        */
    @State private var viewportWidth: CGFloat = 0                       /* Viewport width    */

    ///
    /// @fcn        SlideableHeaderText.overflows
    /// @brief      Check whether SlideableHeaderText overflows
    /// @details    Evaluates `textWidth > viewportWidth + 1`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var overflows:            Bool      /* Overflows state flag */
    {
        textWidth > viewportWidth + 1
    }


    ///
    /// @fcn        SlideableHeaderText.showsLeadingCue
    /// @brief      Check whether SlideableHeaderText shows leading cue
    /// @details    Requires `overflows` before continuing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsLeadingCue: Bool           /* Leading Cue visibility */
    {
        guard overflows else
        {
            return false
        }

        return readingDirection == .rightToLeft ? textFrame.maxX > viewportWidth + 1 : textFrame.minX < -1
    }


    ///
    /// @fcn        SlideableHeaderText.showsTrailingCue
    /// @brief      Check whether SlideableHeaderText shows trailing cue
    /// @details    Requires `overflows` before continuing
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var showsTrailingCue: Bool          /* Trailing Cue visibility */
    {
        guard overflows else
        {
            return false
        }

        return readingDirection == .rightToLeft ? textFrame.minX < -1 : textFrame.maxX > viewportWidth + 1
    }


    ///
    /// @fcn        SlideableHeaderText.scrollingSurface
    /// @brief      Present scrolling surface in SlideableHeaderText
    /// @details    Composes `Text`, `GeometryReader` and `ScrollView` for SlideableHeaderText
    ///
    /// @return     (some View) scrolling surface view
    ///
    private var scrollingSurface: some View     /* Scrolling surface */
    {
        Text(text.isEmpty ? " " : text)
        .lineLimit(1)
        .hidden()
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay
        {
            GeometryReader
            {
                geometry in
                ScrollView(.horizontal)
                {
                    Text(text.isEmpty ? " " : text)
                    .fixedSize(horizontal: true, vertical: false)
                    .onGeometryChange(for: CGRect.self)
                    {
                        $0.frame(in: .named(readingSpace))
                    }
                    action:
                    {
                        textFrame = $0
                        textWidth = $0.width
                    }
                }
                .id(text)
                .coordinateSpace(name: readingSpace)
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .scrollDisabled(!overflows)
                .onGeometryChange(for: CGFloat.self)
                {
                    $0.size.width
                }
                action:
                {
                    viewportWidth = $0
                }
                .mask
                {
                    HStack(spacing: 0)
                    {
                        if showsLeadingCue
                        {
                            Color.clear.frame(width: ellipsisWidth)
                            LinearGradient(
                                colors: [.clear, .black],
                                startPoint: readingDirection == .rightToLeft ? .trailing : .leading,
                                endPoint: readingDirection == .rightToLeft ? .leading : .trailing
                            )
                            .frame(width: 10)
                        }

                        Rectangle()
                        if showsTrailingCue
                        {
                            LinearGradient(
                                colors: [.black, .clear],
                                startPoint: readingDirection == .rightToLeft ? .trailing : .leading,
                                endPoint: readingDirection == .rightToLeft ? .leading : .trailing
                            )
                            .frame(width: 10)
                            Color.clear.frame(width: ellipsisWidth)
                        }
                    }
                }
                .overlay(alignment: .leading)
                {
                    Text("…")
                    .fixedSize()
                    .opacity(showsLeadingCue ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .overlay(alignment: .trailing)
                {
                    Text("…")
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self)
                    {
                        $0.size.width
                    }
                    action:
                    {
                        ellipsisWidth = $0
                    }
                    .opacity(showsTrailingCue ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .onChange(of: overflows, initial: true)
        {
            _, value in
            onOverflowChange(allowsScrolling && value)
        }
    }


    ///
    /// @fcn        SlideableHeaderText.readingSurface
    /// @brief      Present reading surface in SlideableHeaderText
    /// @details    Composes `Text` and `Rectangle` for SlideableHeaderText
    ///
    /// @return     (some View) reading surface view
    ///
    @ViewBuilder private var readingSurface: some View          /* Reading surface */
    {
        if allowsScrolling
        {
            scrollingSurface
        }
        else
        {
            Text(text.isEmpty ? " " : text)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityLabel(text)
        }
    }


    ///
    /// @fcn        SlideableHeaderText.body
    /// @brief      Build the slideable header text interface
    /// @details    Composes `Group` for SlideableHeaderText
    ///
    /// @return     (some View) slideable header text content
    ///
    var body: some View         /* Slideable Header Text layout */
    {
        Group
        {
            if let onTap
            {
                readingSurface
                .onTapGesture(perform: onTap)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(
                    allowsScrolling && overflows
                    ? "Slide horizontally to read. Tap to open or edit" : "Tap to open or edit"
                )
                .accessibilityAction
                {
                    onTap()
                }
            }
            else
            {
                readingSurface
                .accessibilityHint(allowsScrolling && overflows ?
                    "Slide horizontally to read the full text" :
                    ""
                )
            }
        }
        .onChange(of: allowsScrolling, initial: true)
        {
            _, value in
            onOverflowChange(value && overflows)
        }
    }
}


///
/// Marks a title subview for workspace header layout
///
/// @section    Purpose
///     Uses an explicit layout value so adaptive spacing can distinguish intrinsic title width from
///     neighboring controls
///
struct WorkspaceHeaderTitleKey: LayoutValueKey
{
    static let defaultValue = false     /* Fallback environment value */
}


///
/// Resolves stable spacing for workspace headers
///
/// @section    Purpose
///     Bases compact-gap decisions on intrinsic text width rather than a previously clipped
///     measurement
///
enum WorkspaceHeaderSpacing
{
    ///
    /// @fcn        WorkspaceHeaderSpacing.gap(availableWidth:titleIdealWidth:controlsWidth:gapCount:regularSpacing:)
    /// @brief      Choose compact spacing only when header text would clip
    /// @details    Subtracts control widths and regular gaps, then returns zero if the ideal title
    ///             exceeds the remaining space by more than one point
    ///
    /// @param[in]  availableWidth   Total width available to the header in points
    /// @param[in]  titleIdealWidth  Intrinsic width required by the title and subtitle
    /// @param[in]  controlsWidth    Combined intrinsic width of the header controls
    /// @param[in]  gapCount         Number of spaces between adjacent header children
    /// @param[in]  regularSpacing   Normal intercontrol spacing in points
    ///
    /// @return     (CGFloat) regular spacing when text fits, otherwise zero
    ///
    static func gap(
        availableWidth:  CGFloat,
        titleIdealWidth: CGFloat,
        controlsWidth:   CGFloat,
        gapCount:        Int,
        regularSpacing:  CGFloat
    ) -> CGFloat
    {
        let titleSpace =                                                                        /* Title space */
            max(0, availableWidth - controlsWidth - CGFloat(max(0, gapCount)) * regularSpacing)

        return titleIdealWidth > titleSpace + 1 ? 0 : regularSpacing
    }
}


///
/// Lays out headers with adaptive gaps
///
/// @section    Purpose
///     Tightens spacing only between controls and preserves native control dimensions and their
///     interactive regions
///
struct AdaptiveWorkspaceHeaderLayout: Layout
{
    var regularSpacing:  CGFloat                                /* Regular spacing  */
    var layoutDirection: LayoutDirection = .leftToRight         /* Layout direction */


    ///
    /// @fcn        AdaptiveWorkspaceHeaderLayout.arrangement(width:subviews:)
    /// @brief      Measure a header with adaptive control spacing
    /// @details    Reserves intrinsic control sizes, detects the marked title child, and gives that
    ///             child the remaining width after the chosen gaps
    ///
    /// @param[in]  width     Available horizontal extent in points
    /// @param[in]  subviews  Layout children to measure or position
    ///
    /// @return     ((sizes: [CGSize], gap: CGFloat, width: CGFloat)) child sizes, selected gap, and
    ///             total width used by measurement and placement
    ///
    private func arrangement(width: CGFloat?, subviews: Subviews) -> (sizes: [CGSize], gap: CGFloat, width: CGFloat)
    {
        let ideal = subviews.map        /* Preferred layout size */
        {
            $0.sizeThatFits(.unspecified)
        }

        guard let title = subviews.indices.first(where:
            {
                subviews[$0] [WorkspaceHeaderTitleKey.self]
            }) else
        {
            let total = ideal.reduce(0)         /* Total matching entries */
            {
                $0 + $1.width
            }
            + CGFloat(max(0, subviews.count - 1)) * regularSpacing

            return (ideal, regularSpacing, width ?? total)
        }

        let controlsWidth = ideal.enumerated().filter           /* Controls width */
        {
            $0.offset != title
        } .reduce(0)
        {
            $0 + $1.element.width
        }

        let gapCount  = max(0, subviews.count - 1)                                              /* Gap count                     */
        let available =                                                                         /* Available operation inputs    */
            width ?? (controlsWidth + ideal[title].width + CGFloat(gapCount) * regularSpacing)
        let gap       = WorkspaceHeaderSpacing.gap(                                             /* Spacing between visible items */
            availableWidth: available, titleIdealWidth: ideal[title].width,
            controlsWidth: controlsWidth, gapCount: gapCount, regularSpacing: regularSpacing)
        let titleWidth =                                                                        /* Title width                   */
            max(0, available - controlsWidth - CGFloat(gapCount) * gap)
        var sizes      = ideal                                                                  /* Measured layout dimensions    */
        let titleSize  =                                                                        /* Title size                    */
            subviews[title].sizeThatFits(ProposedViewSize(width: titleWidth, height: nil))

        sizes[title] = CGSize(width: titleWidth, height: titleSize.height)

        return (sizes, gap, available)
    }


    ///
    /// @fcn        AdaptiveWorkspaceHeaderLayout.sizeThatFits(proposal:subviews:cache:)
    /// @brief      Measure the adaptive header's required size
    /// @details    Uses the proposed width and the tallest arranged child without modifying the
    ///             layout cache
    ///
    /// @param[in]     proposal  Parent layout proposal, including an optional available width
    /// @param[in]     subviews  Layout children to measure or position
    /// @param[in,out] cache     Framework layout cache; this implementation does not retain
    ///                          measurements in it
    ///
    /// @return     (CGSize) arranged header width and maximum child height
    ///
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize
    {
        let layout =                                                    /* Resolved layout configuration */
            arrangement(width: proposal.width, subviews: subviews)

        return CGSize(width: layout.width, height: layout.sizes.map(\.height).max() ?? 0)
    }


    ///
    /// @fcn        AdaptiveWorkspaceHeaderLayout.placeSubviews(in:proposal:subviews:cache:)
    /// @brief      Position header children in the current reading direction
    /// @details    Uses the shared measurement result and reverses horizontal placement for
    ///             right-to-left layouts while centering children vertically
    ///
    /// @param[in]     bounds    Assigned layout rectangle in which children should be placed
    /// @param[in]     proposal  Parent layout proposal, including an optional available width
    /// @param[in]     subviews  Layout children to measure or position
    /// @param[in,out] cache     Framework layout cache; this implementation does not retain
    ///                          measurements in it
    ///
    /// @return     (Void) no return value
    ///
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    {
        let layout          =                                           /* Resolved layout configuration */
            arrangement(width: bounds.width, subviews: subviews)
        var offset: CGFloat = 0                                         /* Current position offset       */

        for index in subviews.indices
        {
            let size = layout.sizes[index]      /* Content or layout size       */
            let x    =                          /* Horizontal layout coordinate */
            layoutDirection == .rightToLeft
            ? bounds.maxX - offset - size.width / 2
            : bounds.minX + offset + size.width / 2

            subviews[index].place(
                at: CGPoint(x: x, y: bounds.midY), anchor: .center,
                proposal: ProposedViewSize(width: size.width, height: size.height))

            offset += size.width + layout.gap
        }
    }
}


///
/// Creation title autofocus
///
/// @section    Purpose
///     Requests the title keyboard once, after a creation form has entered its presentation.
///     Changing destinations or returning from a picker must not repeatedly steal writing focus
///
struct CreationTitleAutofocus: ViewModifier
{
    @FocusState.Binding var focused: Bool
    var enabled = true
    @State private var requested = false

    ///
    /// @fcn        CreationTitleAutofocus.body(content:)
    /// @brief      Focus a creation title once after a short delay, canceling the request if its
    ///             task ends
    /// @details    Requires `enabled, !requested` before continuing
    ///
    /// @param[in]  content  View receiving delayed creation-title focus
    ///
    /// @return     (some View) Content with a one-shot delayed title-focus request
    ///
    func body(content: Content) -> some View
    {
        content.task(id: enabled)
        {
            guard enabled, !requested else { return }
            do
            {
                try await Task.sleep(for: .milliseconds(250))
            }
            catch { return }
            guard !Task.isCancelled else { return }
            requested = true
            focused = true
        }
    }
}

// MARK: - Completed item visibility

///
/// Workspace completion filter
///
/// @section    Purpose
///     Apply the user's completed-item visibility choice
///
struct WorkspaceCompletionFilter
{
    let hidden: Bool
    let toggle: () -> Void
}

extension EnvironmentValues
{
    @Entry var workspaceCompletionFilter: WorkspaceCompletionFilter? = nil
}

///
/// Resolve an optional per-view choice against the global default without editing the workspace.
///
/// @section    Purpose
///     Distinguish the workspaces affected by a visibility choice
///
struct CompletionFilterScope<Content: View>: View
{
    @AppStorage(CompletedCardDisplay.hideCardsKey) private var defaultHidden = false
    @AppStorage private var localHidden: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var notice: String?
    @State private var noticeID = UUID()
    private let lists: () -> [KanbanList]
    private let content: (Bool) -> Content
    private let key: String

    ///
    /// @fcn        CompletionFilterScope.init(key:lists:content:)
    /// @brief      Initialize CompletionFilterScope
    /// @details    Sets `key`, `lists` and `content` during construction
    ///
    /// @param[in]  key      Lookup key
    /// @param[in]  lists    Callback for lists
    /// @param[in]  content  Callback for content
    ///
    /// @return     (CompletionFilterScope) Initialized instance
    ///
    init(key: String, lists: @escaping () -> [KanbanList], @ViewBuilder content: @escaping (Bool) -> Content)
    {
        self.key = key
        _localHidden = AppStorage(key)
        self.lists = lists
        self.content = content
    }


    ///
    /// @fcn        CompletionFilterScope.hidden
    /// @brief      Check the hidden condition for CompletionFilterScope
    /// @details    Evaluates `localHidden ?? defaultHidden`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private var hidden: Bool { localHidden ?? defaultHidden }

    ///
    /// @fcn        CompletionFilterScope.toggle
    /// @brief      Toggle for CompletionFilterScope
    /// @details    Uses `list.cards.lazy.filter` and `UIAccessibility.post`
    ///
    /// @return     (Void) No return value
    ///
    private func toggle()
    {
        let next = !hidden
        let count = lists().reduce(0) { sum, list in
            sum + list.cards.lazy.filter(CompletedCardDisplay.isCompletedItem).count
        }
        let message = count == 0
            ? (next ? "Completed items will be hidden" : "Completed items will be shown")
            : "\(count) completed \(count == 1 ? "item" : "items") \(next ? "hidden" : "shown")"
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22))
        {
            localHidden = next
            notice = message
            noticeID = UUID()
        }
        UIAccessibility.post(notification: .announcement, argument: message)
    }


    ///
    /// @fcn        CompletionFilterScope.body
    /// @brief      Build the completion filter scope interface
    /// @details    Composes `WorkspaceCompletionFilter`, `Text` and `Capsule` for
    ///             CompletionFilterScope
    ///
    /// @return     (some View) completion filter scope content
    ///
    var body: some View
    {
        content(hidden)
            .environment(\.workspaceCompletionFilter, WorkspaceCompletionFilter(hidden: hidden, toggle: toggle))
            .overlay(alignment: .top)
            {
                if let notice
                {
                    Text(notice).font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.horizontal).padding(.top, 66)
                        .allowsHitTesting(false).accessibilityHidden(true)
                        .transition(.opacity)
                        .task(id: noticeID)
                        {
                            do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { self.notice = nil }
                        }
                }
            }
            .onChange(of: key) { notice = nil }
    }
}

///
/// Completion filter button
///
/// @section    Purpose
///     Toggle the visibility of completed items
///
struct CompletionFilterButton: View
{
    var inMenu = false
    @Environment(\.workspaceCompletionFilter) private var filter

    ///
    /// @fcn        CompletionFilterButton.body
    /// @brief      Build the completion filter button interface
    /// @details    Composes `Button` and `WorkspaceHeaderIcon` for CompletionFilterButton
    ///
    /// @return     (some View) completion filter button content
    ///
    var body: some View
    {
        if let filter
        {
            let title = filter.hidden ? "Show completed items" : "Hide completed items"
            if inMenu
            {
                Button(title, systemImage: filter.hidden ? "eye" : "eye.slash", action: filter.toggle)
                    .accessibilityIdentifier("workspace.completed.toggle")
            }
            else
            {
                Button(action: filter.toggle)
                {
                    WorkspaceHeaderIcon(systemName: filter.hidden ? "eye.slash" : "eye")
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityIdentifier("workspace.completed.toggle")
            }
        }
    }
}

///
/// Completed list message
///
/// @section    Purpose
///     Explain the state of a list with completed content
///
struct CompletedListMessage: View
{
    @Environment(\.workspaceCompletionFilter) private var filter

    ///
    /// @fcn        CompletedListMessage.body
    /// @brief      Build the completed list message interface
    /// @details    Includes “You’ve made room.”, “Everything here is complete.” and “Show completed
    ///             items” in the rendered content
    ///
    /// @return     (some View) completed list message content
    ///
    var body: some View
    {
        if let filter, filter.hidden
        {
            VStack(spacing: 6)
            {
                Image(systemName: "sunrise.fill").font(.title).foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("You’ve made room.").font(.system(.headline, design: .serif))
                Text("Everything here is complete.").font(.subheadline).foregroundStyle(.secondary)
                Button("Show completed items", action: filter.toggle)
                    .font(.subheadline.weight(.medium)).buttonStyle(.borderless)
                    .frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }
}
