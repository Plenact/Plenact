// -------------------------------------------------------------------------------------------------
// @file       ListGuidance.swift
// @brief      Temporary read-only built-in List guidance
// @details    Presents measured session-only guide content, header toggling, and coordinated
//             capture-row placement outside retained Card records. Header retraction slides and
//             collapses the guide together using the same timing as its entrance
//
// -------------------------------------------------------------------------------------------------
import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import UniformTypeIdentifiers


///
/// Presents temporary guidance during a built-in List visit
///
/// @section    Purpose
///     Measures and slides a read-only guide outside persisted Cards, supports header toggling, and
///     coordinates capture-row placement for the session
///
struct SessionListGuidance: View
{
    let list:     KanbanList            /* List under consideration    */
    let labels:   LabelLibrary          /* Available label definitions */
    var onReveal: () -> Void =          /* Reveal callback             */
    {
    }

    var toggleRequest:        Int            = 0        /* Toggle request               */
    var onPresentationChange: (Bool) -> Void =          /* Presentation change callback */
    {
        _ in
    }

    var onVisibilityChange: (Bool) -> Void = { _ in }     /* Actual guide visibility, including retraction */

    let interactionRequest: Int
    let idleRetreatDelay: Duration
    @State private var idleRetreatAllowed = false
    @State private var hasInteracted = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var reportedInitialPresentation = false                      /* Reported initial presentation */
    @State private var automaticRevealAttempted    = false                      /* Automatic reveal attempted    */
    @State private var handledToggleRequest        = 0                          /* Handled toggle request        */
    @State private var automaticallyShowsGuide: Bool                                      /* Show guide on entry               */
    @State private var isVisible            = false                             /* Visible state                 */
    @State private var hasPreparedLayout    = false                             /* Prepared Layout availability  */
    @State private var guideHeight: CGFloat = 220                               /* Guide height                  */
    @State private var showsReadingView     = false                             /* Reading View visibility       */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference     */


    ///
    /// @fcn        SessionListGuidance.init(list:labels:onReveal:toggleRequest:onPresentationChange:onVisibilityChange:interactionRequest:idleRetreatDelay:)
    /// @brief      Capture eligibility at the start of this List visit
    /// @details    State retains the entry snapshot across content edits and child presentations
    ///
    /// @param[in]  list                  List opened by the user
    /// @param[in]  labels                Shared labels used by the reading view
    /// @param[in]  onReveal              Layout notification when guidance becomes visible
    /// @param[in]  toggleRequest         Header tap sequence; changes toggle guidance independently
    ///                                   of entry emptiness
    /// @param[in]  onPresentationChange  Reveals capture with the initial guide; capture stays
    ///                                   available on retraction
    /// @param[in]  onVisibilityChange    Callback for on visibility change
    /// @param[in]  interactionRequest    Interaction request (Int)
    /// @param[in]  idleRetreatDelay      Idle retreat delay (Duration)
    ///
    /// @return     (SessionListGuidance) transient visit-scoped guidance
    ///
    init(
        list:                 KanbanList,
        labels:               LabelLibrary,
        onReveal:             @escaping () -> Void =
        {
        },
        toggleRequest:        Int = 0,
        onPresentationChange: @escaping (Bool) -> Void =
        {
            _ in
        },
        onVisibilityChange: @escaping (Bool) -> Void = { _ in },
        interactionRequest: Int = 0,
        idleRetreatDelay: Duration = .seconds(8)
    )
    {
        self.interactionRequest = interactionRequest
        self.idleRetreatDelay = idleRetreatDelay
        self.list = list
        self.labels = labels
        self.onReveal = onReveal
        self.toggleRequest = toggleRequest
        self.onPresentationChange = onPresentationChange
        self.onVisibilityChange = onVisibilityChange
        _automaticallyShowsGuide = State(initialValue: (list.cards.isEmpty || list.title == BrewSpace.title) && DefaultListTutorial.guidance(for: list.title) != nil)
    }


    ///
    /// @fcn        SessionListGuidance.cancelIdleRetreat
    /// @brief      Cancel idle retreat
    /// @details    Sets `hasInteracted` and `idleRetreatAllowed` before returning
    ///
    /// @return     (Void) No return value
    ///
    private func cancelIdleRetreat()
    {
        hasInteracted = true
        idleRetreatAllowed = false
    }


    ///
    /// @fcn        SessionListGuidance.dismissGuidance
    /// @brief      Retract the guide and its reserved space together while keeping capture
    ///             available
    /// @details    Requires `isVisible` before continuing
    ///
    /// @return     (Void) No return value
    ///
    private func dismissGuidance()
    {
        guard isVisible else { return }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 1.9))
        {
            isVisible = false
            onVisibilityChange(false)
            hasPreparedLayout = false
        }
    }


    ///
    /// @fcn        SessionListGuidance.body
    /// @brief      Build the session list guidance interface
    /// @details    Includes “Read guide”, “Dismiss information” and “About this List” in the
    ///             rendered content
    ///
    /// @return     (some View) session list guidance content
    ///
    var body: some View         /* Session List Guidance layout */
    {
        VStack(spacing: 0)
        {
            if let guide = DefaultListTutorial.guidance(for: list.title)
            {
                Button
                {
                    cancelIdleRetreat()
                    showsReadingView = true
                }
                label:
                {
                    VStack(alignment: .leading, spacing: 10)
                    {
                        Label(list.title == BrewSpace.title ? BrewSpace.title : "About this List",
                              systemImage: list.title == BrewSpace.title ? "cup.and.saucer.fill" : "info.circle")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(list.title == BrewSpace.title ? BrewSpace.caramel.color : Color.secondary)
                        Text(guide.word).font(.headline).foregroundStyle(.primary)
                        Text(guide.descriptionOverride ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(
                            3)
                        Label("Read guide", systemImage: "arrow.up.right").font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background {
                        RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground))
                        if list.title == BrewSpace.title
                        {
                            RoundedRectangle(cornerRadius: 14).fill(Color.orange.opacity(0.10))
                            RoundedRectangle(cornerRadius: 14).strokeBorder(BrewSpace.caramel.color.opacity(0.28))
                        }
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 16)
                        .onChanged { _ in cancelIdleRetreat() }
                        .onEnded { value in
                            guard value.translation.height < -40,
                                  abs(value.translation.height) > abs(value.translation.width) * 1.25
                            else { return }
                            dismissGuidance()
                        }
                )
                .accessibilityAction(named: Text("Dismiss information"), dismissGuidance)
                .accessibilityHint("Read the guide, or swipe up to dismiss this information")
                .accessibilityIdentifier("list.sessionGuidance")
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self)
                {
                    geometry in
                    geometry.size.height
                }
                action:
                {
                    height in
                    if height > 0
                    {
                        guideHeight = height
                    }
                }
                .offset(y: reduceMotion ? 0 : (isVisible ? 0 : -guideHeight))
                .opacity(isVisible ? 1 : 0)
                .animation(.easeInOut(duration: reduceMotion ? 0.2 : 1.9), value: isVisible)
                .allowsHitTesting(isVisible)
                .accessibilityHidden(!isVisible)
            }
        }
        .frame(height: hasPreparedLayout ? guideHeight : 0, alignment: .top)
        .clipped()
        .onAppear
        {
            guard !reportedInitialPresentation else
            {
                return
            }

            reportedInitialPresentation = true

            onPresentationChange(!automaticallyShowsGuide)
            onVisibilityChange(isVisible)
        }
        .task(id: toggleRequest)
        {
            guard DefaultListTutorial.guidance(for: list.title) != nil else
            {
                return
            }

            if toggleRequest > 0
            {
                guard handledToggleRequest != toggleRequest else
                {
                    return
                }

                handledToggleRequest = toggleRequest
            }

            if toggleRequest == 0
            {
                guard automaticallyShowsGuide, !automaticRevealAttempted else
                {
                    return
                }

                automaticRevealAttempted = true

                do
                {
                    try await Task.sleep(for: .milliseconds(300))
                }
                catch
                {
                    return
                }
            }
            else if isVisible
            {
                dismissGuidance()

                return
            }

            guard !Task.isCancelled else
            {
                return
            }

            // Initial entry and header toggles expand the row and slide its content in one
            // transaction, so the list/capture below follows the same entrance curve
            withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 1.9))
            {
                idleRetreatAllowed = toggleRequest == 0 && !hasInteracted
                hasPreparedLayout = true
                isVisible = true
                onVisibilityChange(true)
                onReveal()
                onPresentationChange(true)
            }
        }
        .onChange(of: interactionRequest) { _, _ in cancelIdleRetreat() }
        .onChange(of: list.cards.count) { _, _ in cancelIdleRetreat() }
        .task(id: isVisible && idleRetreatAllowed && !showsReadingView && !voiceOverEnabled && scenePhase == .active)
        {
            guard isVisible, idleRetreatAllowed, !showsReadingView, !voiceOverEnabled, scenePhase == .active else { return }
            do
            {
                // Start the reading pause only after the entrance has finished.
                try await Task.sleep(for: .seconds(reduceMotion ? 0.2 : 1.9))
                try await Task.sleep(for: idleRetreatDelay)
                try Task.checkCancellation()
            }
            catch { return }
            guard isVisible, idleRetreatAllowed, !showsReadingView, !voiceOverEnabled, scenePhase == .active else { return }
            dismissGuidance()
        }
        .sheet(isPresented: $showsReadingView)
        {
            if let guide = DefaultListTutorial.guidance(for: list.title)
            {
                NavigationStack
                {
                    ReadOnlyCardContent(card: guide, labels: labels, onOpenAttachment:
                        {
                            _ in
                        }, showsUnlockHint: false, showsReadOnlyBadge: false)
                    .navigationTitle("About this List")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar
                    {
                        ToolbarItem(placement: .confirmationAction)
                        {
                            Button("Done")
                            {
                                showsReadingView = false
                            }
                        }
                    }
                }
            }
        }
    }
}


///
/// Session list guidance fade
///
/// @section    Purpose
///     Blends the toolbar fade into a tapered glow as the built-in guide appears. Animating the
///     masks themselves keeps both edges soft throughout the card's slide
///
struct SessionListGuidanceFade: View, Animatable
{
    var tint: Color
    var progress: CGFloat

    ///
    /// @fcn        SessionListGuidanceFade.animatableData
    /// @brief      Resolve animatable data for SessionListGuidanceFade
    /// @details    Sets `progress` before returning
    ///
    /// @return     (CGFloat) animatable data
    ///
    var animatableData: CGFloat
    {
        get { progress }
        set { progress = newValue }
    }

    ///
    /// @fcn        SessionListGuidanceFade.body
    /// @brief      Build the session list guidance fade interface
    /// @details    Composes `Rectangle`, `Color` and `LinearGradient` for SessionListGuidanceFade
    ///
    /// @return     (some View) session list guidance fade content
    ///
    var body: some View
    {
        let reveal = min(max(progress, 0), 1)

        Rectangle()
            .fill(Color(.systemGray3).opacity(0.65))
            .overlay(tint.opacity(0.20))
            .mask
            {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(1 - Double(reveal)), location: 0),
                        .init(color: .black, location: 0.28 * reveal),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom)
            }
            .mask
            {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(1 - Double(reveal)), location: 0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .black.opacity(1 - Double(reveal)), location: 1)
                    ],
                    startPoint: .leading, endPoint: .trailing)
            }
            .frame(height: 12 + 8 * reveal)
            .padding(.horizontal, 12 * reveal)
            .opacity(1 - 0.45 * Double(reveal))
            .offset(y: 4)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
