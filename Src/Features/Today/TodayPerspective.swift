// -------------------------------------------------------------------------------------------------
// @file       TodayPerspective.swift
// @brief      Read-only overview of the represented Day
// @details    Summarizes canonical content and offers navigation to existing planning surfaces
//             without creating new records
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Shows the current weekday list's progress and next open cards
///
/// @section    Purpose
///     Summarize the current focus and expose completion and list-navigation actions Optional
///     perspective below Today’s action area; all content derives from canonical lists
///
struct TodayPerspectiveSection: View
{
    let completed:    [KanbanCard]                      /* Completion state  */
    let tomorrowList: KanbanList?                       /* Tomorrow list     */
    let onReview:     (ReviewRhythmRoute) -> Void       /* Review callback   */
    let onSettings:   ()                  -> Void       /* Settings callback */
    let onReflect:    ()                  -> Void       /* Reflect callback  */
    let onPrepare:    ()                  -> Void       /* Prepare callback  */

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @SceneStorage("today.perspective.lastVisit") private var lastVisit: Double = 0
    @State private var landscapeVisible = false
    @State private var landscapeRevealed = true

    ///
    /// @fcn        TodayPerspectiveSection.tomorrowItems
    /// @brief      Resolve tomorrow items for TodayPerspectiveSection
    /// @details    Uses `tomorrowList?.cards.filter`
    ///
    /// @return     ([KanbanCard]) tomorrow items
    ///
    private var tomorrowItems: [KanbanCard]     /* Tomorrow items */
    {
        tomorrowList?.cards.filter
        {
            !$0.isSectionDivider && !$0.isTitleChecked && !$0.closedWithoutCompletion
        }
        ?? []
    }


    ///
    /// @fcn        TodayPerspectiveSection.body
    /// @brief      Build the today perspective section interface
    /// @details    Includes “A little perspective”, “Pause, notice, and make room for what’s next”
    ///             and “Reflect on today” in the rendered content
    ///
    /// @return     (some View) today perspective section content
    ///
    var body: some View         /* Today Perspective layout */
    {
        VStack(alignment: .leading, spacing: 18)
        {
            VStack(alignment: .leading, spacing: 5)
            {
                Text("A little perspective")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                Text("Pause, notice, and make room for what’s next")
                .font(.subheadline).foregroundStyle(.secondary)
            }


            GeometryReader
            { proxy in
                TodayPerspectiveLandscape(size: proxy.size, revealed: landscapeRevealed, visible: landscapeVisible)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .aspectRatio(2.8, contentMode: .fit)
            .frame(maxWidth: 460, maxHeight: 150)
            // Observe the reserved slot, not the moving artwork. Clip it at the panel edge
            .clipped()
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Bool.self)
            { proxy in
                guard let viewport = proxy.bounds(of: .scrollView(axis: .vertical))
                else { return false }
                let slot = CGRect(origin: .zero, size: proxy.size)
                let visible = viewport.intersection(slot)
                return !visible.isNull && visible.width > 0
                    && visible.height > 0
            }
            action: { isVisible in
                updateLandscapeVisibility(isVisible)
            }
            .onDisappear { updateLandscapeVisibility(false) }
            .task(id: landscapeVisible)
            {
                guard landscapeVisible else { return }
                let now = Date.timeIntervalSinceReferenceDate
                let animate = TodayPerspectiveEntrance.shouldAnimate(lastVisit: lastVisit, now: now, reduceMotion: reduceMotion)
                lastVisit = now
                guard animate else { landscapeRevealed = true; return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { landscapeRevealed = false }
                await Task.yield()
                guard !Task.isCancelled, landscapeVisible else { landscapeRevealed = true; return }
                withAnimation(.easeInOut(duration: 1.8)) { landscapeRevealed = true }
            }


            TodayInspiration()
            PersonalReflectionPanel()
                .task { InspirationStore.shared.load() }

            VStack(alignment: .leading, spacing: 10)
            {
                ReviewRhythmPanel(onOpen: onReview, onSettings: onSettings)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TodayPanelSurface(backgroundOpacity: 0.6))

            if !completed.isEmpty
            {
                VStack(alignment: .leading, spacing: 10)
                {
                    heading("Worth noticing", symbol: "leaf")
                    Text(
                        """
                        \(completed.count) \(completed.count == 1 ? "item is" : "items are") \
                        complete on today’s list.
                        """
                    )
                    .font(.subheadline).foregroundStyle(.secondary)
                    ForEach(completed.prefix(2))
                    {
                        card in
                        Label(card.word, systemImage: "checkmark")
                        .font(.subheadline).lineLimit(2)
                    }

                    Button("Reflect on today", action: onReflect)
                    .font(.subheadline.weight(.medium)).foregroundStyle(.tint).frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(TodayPanelSurface(backgroundOpacity: 0.6))
            }


            VStack(alignment: .leading, spacing: 10)
            {
                heading("A glance at tomorrow", symbol: "sunrise")
                if tomorrowList == nil
                {
                    Text("A little room to think ahead. Tomorrow’s Day list isn’t set up yet")
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                else if tomorrowItems.isEmpty
                {
                    Text(
                        """
                        No unfinished items on tomorrow’s Day list. Leave room, or give something \
                        a place
                        """
                    )
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                else
                {
                    Text(
                        """
                        \(tomorrowItems.count) \(
                            tomorrowItems.count == 1 ? "item has" : "items have"
                        ) a place on tomorrow’s Day list.
                        """
                    )
                    .font(.subheadline).foregroundStyle(.secondary)
                    ForEach(tomorrowItems.prefix(2))
                    {
                        card in
                        Text(card.word).completedItemTitle(card.isTitleChecked, font: .subheadline, color: .primary).lineLimit(2)
                    }

                    if tomorrowItems.count > 2
                    {
                        Text("And \(tomorrowItems.count - 2) more")
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Button("Consider tomorrow’s plan", action: onPrepare)
                .font(.subheadline.weight(.medium)).foregroundStyle(.tint).frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(TodayPanelSurface(backgroundOpacity: 0.6))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.perspective")
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { landscapeRevealed = true }
        }
    }


    ///
    /// @fcn        TodayPerspectiveSection.updateLandscapeVisibility(_:)
    /// @brief      Welcome a new lower-section visit without replaying during ordinary scrolling
    /// @details    Keep the cooldown across navigation; only an entry updates the visit timestamp
    ///
    /// @param[in]  isVisible  Is visible (Bool)
    ///
    /// @return     (Void) No return value
    ///
    private func updateLandscapeVisibility(_ isVisible: Bool)
    {
        landscapeVisible = isVisible
        // Geometry controls only the optional sunrise, never whether the artwork is drawn.
        if !isVisible
        {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { landscapeRevealed = true }
        }
    }


    ///
    /// @fcn        TodayPerspectiveSection.heading(_:symbol:)
    /// @brief      Build a consistent perspective-section heading
    /// @details    Combines the authored title and symbol using the shared lower-Today section
    ///             styling
    ///
    /// @param[in]  title   Display title or proposed title text
    /// @param[in]  symbol  SF Symbol name used by the control
    ///
    /// @return     (some View) a consistent perspective-section heading
    ///
    private func heading(_ title: String, symbol: String) -> some View
    {
        Label(title, systemImage: symbol).font(.headline)
        .accessibilityAddTraits(.isHeader)
    }
}


///
/// The drawing and touch surface share the same point coordinates and horizon.
///
/// @section    Purpose
///     Compute the sun's path relative to the available drawing area
///
struct PerspectiveSky
{
    let size: CGSize

    ///
    /// @fcn        PerspectiveSky.radius
    /// @brief      Resolve radius for PerspectiveSky
    /// @details    Returns `size.height * 0.20`
    ///
    /// @return     (CGFloat) radius
    ///
    var radius: CGFloat { size.height * 0.20 }

    ///
    /// @fcn        PerspectiveSky.home
    /// @brief      Resolve home for PerspectiveSky
    /// @details    Returns `CGPoint(x: size.width * 0.61, y: size.height * 0.40)`
    ///
    /// @return     (CGPoint) home
    ///
    var home: CGPoint { CGPoint(x: size.width * 0.61, y: size.height * 0.40) }

    ///
    /// @fcn        PerspectiveSky.start
    /// @brief      Locate the starting point relative to the sun’s home position
    /// @details    Returns `CGPoint(x: home.x - size.height * 0.65, y: home.y + size.height *
    ///             0.65)`
    ///
    /// @return     (CGPoint) start
    ///
    var start: CGPoint { CGPoint(x: home.x - size.height * 0.65, y: home.y + size.height * 0.65) }

    ///
    /// @fcn        PerspectiveSky.targetDiameter
    /// @brief      Resolve target diameter for PerspectiveSky
    /// @details    Returns `max(44, radius * 2.3)`
    ///
    /// @return     (CGFloat) target diameter
    ///
    var targetDiameter: CGFloat { max(44, radius * 2.3) }

    ///
    /// @fcn        PerspectiveSky.hills
    /// @brief      Resolve hills for PerspectiveSky
    /// @details    Uses `distant.move`, `distant.addCurve` and `distant.addLine`
    ///
    /// @return     (Path) hills
    ///
    var hills: Path
    {
        var distant = Path()
        distant.move(to: CGPoint(x: 0, y: size.height * 0.82))
        distant.addCurve(to: CGPoint(x: size.width * 0.52, y: size.height * 0.69),
            control1: CGPoint(x: size.width * 0.23, y: size.height * 0.28),
            control2: CGPoint(x: size.width * 0.29, y: size.height * 0.38))
        distant.addCurve(to: CGPoint(x: size.width, y: size.height * 0.57),
            control1: CGPoint(x: size.width * 0.72, y: size.height * 0.94),
            control2: CGPoint(x: size.width * 0.83, y: size.height * 0.41))
        distant.addLine(to: CGPoint(x: size.width, y: size.height))
        distant.addLine(to: CGPoint(x: 0, y: size.height))
        distant.closeSubpath()
        return distant
    }

    ///
    /// @fcn        PerspectiveSky.constrained(_:)
    /// @brief      Let the sun nestle into each hill, keeping its center above the skyline
    /// @details    Requires `obscured(high)` before continuing
    ///
    /// @param[in]  point  Point (CGPoint)
    ///
    /// @return     (CGPoint) constrained
    ///
    func constrained(_ point: CGPoint) -> CGPoint
    {
        let edge = min(size.width / 2, radius * 1.15)
        let x = min(size.width - edge, max(edge, point.x))
        let path = hills
        var low = radius * 1.12
        var high = min(size.height * 0.68, max(low, point.y))

        ///
        /// @fcn        PerspectiveSky.constrained.obscured(_:)
        /// @brief      Check the obscured condition for constrained
        /// @details    Evaluates `path.contains(CGPoint(x: x, y: y + radius * 0.15))`
        ///
        /// @param[in]  y  Y (CGFloat)
        ///
        /// @return     (Bool) Whether the condition holds
        ///
        func obscured(_ y: CGFloat) -> Bool { path.contains(CGPoint(x: x, y: y + radius * 0.15)) }


        guard obscured(high) else { return CGPoint(x: x, y: high) }
        for _ in 0..<9
        {
            let middle = (low + high) / 2
            if obscured(middle) { high = middle }
            else { low = middle }
        }
        return CGPoint(x: x, y: low)
    }


    ///
    /// @fcn        PerspectiveSky.landing(from:velocity:reduceMotion:)
    /// @brief      Resolve landing for PerspectiveSky
    /// @details    Requires `!reduceMotion` before continuing
    ///
    /// @param[in]  point         Point (CGPoint)
    /// @param[in]  velocity      Velocity (CGSize)
    /// @param[in]  reduceMotion  Reduce motion (Bool)
    ///
    /// @return     (CGPoint) landing
    ///
    func landing(from point: CGPoint, velocity: CGSize, reduceMotion: Bool) -> CGPoint
    {
        guard !reduceMotion else { return point }
        let speed = hypot(velocity.width, velocity.height)
        let coast = min(0.085, radius * 1.6 / max(1, speed))
        return constrained(CGPoint(x: point.x + velocity.width * coast, y: point.y + velocity.height * coast))
    }
}

///
/// Today perspective landscape
///
/// @section    Purpose
///     Coordinate the animated landscape and manual movement of the sun
///
private struct TodayPerspectiveLandscape: View
{
    let size: CGSize
    let revealed: Bool
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var origin: CGPoint?
    @State private var placement: CGPoint?
    @State private var resting = false

    ///
    /// @fcn        TodayPerspectiveLandscape.body
    /// @brief      Build the today perspective landscape interface
    /// @details    Composes `PerspectiveSky`, `PerspectiveSunArtwork` and `CGPoint` for
    ///             TodayPerspectiveLandscape
    ///
    /// @return     (some View) today perspective landscape content
    ///
    var body: some View
    {
        let sky = PerspectiveSky(size: size)
        PerspectiveSunArtwork(sky: sky, center: placement ?? (revealed || reduceMotion ? sky.home : sky.start),
            lift: origin == nil ? 0 : 1, changed: { center, translation in
                if origin == nil
                {
                    resting = false
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { origin = center }
                }
                let anchor = origin ?? center
                placement = sky.constrained(CGPoint(x: anchor.x + translation.width, y: anchor.y + translation.height))
            }, released: { velocity in
                guard origin != nil, let placement else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.32))
                {
                    origin = nil
                    self.placement = sky.landing(from: placement, velocity: velocity, reduceMotion: reduceMotion)
                }
                resting = true
            })
        .sensoryFeedback(.impact(weight: .light, intensity: 0.55), trigger: origin != nil) { _, held in held }
        .task(id: resting)
        {
            guard resting else { return }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard !Task.isCancelled, resting, origin == nil else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 2.2)) { reset() }
        }
        .onChange(of: visible) { _, showing in if !showing { reset() } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { reset() } }
        .onChange(of: size) { _, _ in reset() }
        .onChange(of: reduceMotion) { _, _ in reset() }
        .onDisappear { reset() }
    }

    ///
    /// @fcn        TodayPerspectiveLandscape.reset
    /// @brief      Restore the landscape's initial state
    /// @details    Sets `resting`, `origin` and `placement` before returning
    ///
    /// @return     (Void) No return value
    ///
    private func reset()
    {
        resting = false
        origin = nil
        placement = nil
    }
}

///
/// Share the moving hit area with this workspace without publishing per-frame geometry.
///
/// @section    Purpose
///     Define where a drag can take control of the sun
///
@MainActor
final class PerspectiveSunTarget
{
    weak var view: UIView?

    ///
    /// @fcn        PerspectiveSunTarget.contains(_:in:)
    /// @brief      Check whether PerspectiveSunTarget contains
    /// @details    Uses `view.convert`
    ///
    /// @param[in]  point      Point (CGPoint)
    /// @param[in]  workspace  Workspace (UIView)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func contains(_ point: CGPoint, in workspace: UIView) -> Bool
    {
        guard let view, view.window === workspace.window else { return false }
        let local = view.convert(point, from: workspace)
        return hypot(local.x - view.bounds.midX, local.y - view.bounds.midY) <= view.bounds.width / 2
    }
}


///
/// Perspective sun marker
///
/// @section    Purpose
///     Bridge the native control and its updates to SwiftUI
///
private struct PerspectiveSunMarker: UIViewRepresentable
{
    let target: PerspectiveSunTarget

    ///
    /// @fcn        PerspectiveSunMarker.makeUIView(context:)
    /// @brief      Make the native view for PerspectiveSunMarker
    /// @details    Sets `view` and `view.isUserInteractionEnabled` before returning
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (UIView) make UI view
    ///
    func makeUIView(context: Context) -> UIView
    {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }


    ///
    /// @fcn        PerspectiveSunMarker.updateUIView(_:context:)
    /// @brief      Update the native view for PerspectiveSunMarker
    /// @details    Sets `target.view` before returning
    ///
    /// @param[in]  view     View (UIView)
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ view: UIView, context: Context) { target.view = view }
}

///
/// Interpolate the hit area with the drawing so a returning sun can be caught again.
///
/// @section    Purpose
///     Draw the sun independently of gesture handling
///
struct PerspectiveSunArtwork: View, Animatable
{
    let sky: PerspectiveSky
    var center: CGPoint
    var lift: CGFloat
    let changed: (CGPoint, CGSize) -> Void
    let released: (CGSize) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.perspectiveSunTarget) private var sunTarget
    @GestureState private var touching = false

    ///
    /// @fcn        PerspectiveSunArtwork.animatableData
    /// @brief      Resolve animatable data for PerspectiveSunArtwork
    /// @details    Sets `center.animatableData` and `lift` before returning
    ///
    /// @return     (AnimatablePair<CGPoint.AnimatableData, CGFloat>) animatable data
    ///
    var animatableData: AnimatablePair<CGPoint.AnimatableData, CGFloat>
    {
        get { AnimatablePair(center.animatableData, lift) }
        set { center.animatableData = newValue.first; lift = newValue.second }
    }

    ///
    /// @fcn        PerspectiveSunArtwork.body
    /// @brief      Build the perspective sun artwork interface
    /// @details    Composes `Canvas`, `Color` and `Path` for PerspectiveSunArtwork
    ///
    /// @return     (some View) perspective sun artwork content
    ///
    var body: some View
    {
        let distant = sky.hills
        let interactive = !distant.contains(center) && center.y < sky.size.height
        Canvas { context, size in
            let dark = colorScheme == .dark
            let gold = Color(red: 0.83, green: 0.65, blue: 0.35)
            let teal = Color(red: 0.35, green: 0.55, blue: 0.52)

            context.drawLayer { skyContext in
                // Keep the rising sun behind the hillside even though the hills are translucent
                var skyMask = Path(CGRect(origin: .zero, size: size))
                skyMask.addPath(distant)
                skyContext.clip(to: skyMask, style: FillStyle(eoFill: true))
                let radius = sky.radius * (reduceMotion ? 1 : 1 + lift * 0.09)
                let glowRadius = radius * (1.8 + lift * 0.45)
                let glow = CGRect(x: center.x - glowRadius, y: center.y - glowRadius,
                                  width: glowRadius * 2, height: glowRadius * 2)
                skyContext.fill(Path(ellipseIn: glow), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: gold.opacity((dark ? 0.30 : 0.34) + 0.16 * lift), location: 0),
                        .init(color: gold.opacity(dark ? 0.18 : 0.22), location: 0.34),
                        .init(color: gold.opacity(0.07), location: 0.65),
                        .init(color: .clear, location: 1)
                    ]),
                    center: center, startRadius: 0, endRadius: glowRadius))
                let sunRadius = radius * 1.12
                let sunColor = gold.opacity((dark ? 0.825 : 0.80) + 0.15 * lift)
                skyContext.fill(Path(ellipseIn: CGRect(
                    x: center.x - sunRadius, y: center.y - sunRadius,
                    width: sunRadius * 2, height: sunRadius * 2)),
                    with: .radialGradient(Gradient(stops: [
                        .init(color: sunColor, location: 0),
                        .init(color: sunColor, location: 0.78),
                        .init(color: gold.opacity(0.35), location: 0.92),
                        .init(color: .clear, location: 1)
                    ]), center: center, startRadius: 0, endRadius: sunRadius))

            }
            context.fill(distant, with: .color(teal.opacity(dark ? 0.28 : 0.19)))

            var near = Path()
            near.move(to: CGPoint(x: 0, y: size.height * 0.81))
            near.addCurve(to: CGPoint(x: size.width * 0.49, y: size.height * 0.79),
                control1: CGPoint(x: size.width * 0.19, y: size.height * 1.03),
                control2: CGPoint(x: size.width * 0.30, y: size.height * 0.62))
            near.addCurve(to: CGPoint(x: size.width, y: size.height * 0.85),
                control1: CGPoint(x: size.width * 0.73, y: size.height * 1.00),
                control2: CGPoint(x: size.width * 0.85, y: size.height * 0.66))
            near.addLine(to: CGPoint(x: size.width, y: size.height))
            near.addLine(to: CGPoint(x: 0, y: size.height))
            near.closeSubpath()
            context.fill(near, with: .color(teal.opacity(dark ? 0.38 : 0.29)))
        }
        .frame(width: sky.size.width, height: sky.size.height)
        .mask {
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.76),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .overlay(alignment: .topLeading) {
            Color.clear
                .frame(width: sky.targetDiameter, height: sky.targetDiameter)
                .background {
                    if interactive, let sunTarget { PerspectiveSunMarker(target: sunTarget) }
                }
                .contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($touching) { _, active, _ in active = true }
                    .onChanged { changed(center, $0.translation) }
                    .onEnded { released($0.velocity) })
                .position(center)
                .allowsHitTesting(interactive)
        }
        .onChange(of: touching) { _, active in
            // A cancelled gesture resets GestureState without sending onEnded.
            if !active { released(.zero) }
        }
        .accessibilityHidden(true)
    }
}


///
/// Today perspective entrance
///
/// @section    Purpose
///     Decide whether a lower-Today visit deserves a fresh entrance, without a repeating timer
///
struct TodayPerspectiveEntrance
{
    ///
    /// @fcn        TodayPerspectiveEntrance.shouldAnimate(lastVisit:now:reduceMotion:)
    /// @brief      Animate the first visit or a return after five minutes away from the previous
    ///             visit
    /// @details    Clock changes and Reduce Motion show the artwork immediately
    ///
    /// @param[in]  lastVisit     Last visit (Double)
    /// @param[in]  now           Reference time for comparisons
    /// @param[in]  reduceMotion  Reduce motion (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func shouldAnimate(lastVisit: Double, now: Double, reduceMotion: Bool) -> Bool
    {
        !reduceMotion && (lastVisit == 0 || now - lastVisit >= 5 * 60)
    }
}
