// --------------------------------------------------------------------------------------------------
// @file       TodayPerspective.swift
// @brief      Read-only overview of the represented Day
// @details    Summarizes canonical content and offers navigation to existing planning surfaces
//             without creating new records
//
// --------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Shows the current weekday list's progress and next open cards
///
/// @section    Purpose
///     Summarize the current focus and expose completion and list-navigation actions
///
/// Optional perspective below Today’s action area; all content derives from canonical lists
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
    @State private var landscapeRevealed = false

    private var tomorrowItems: [KanbanCard]     /* Tomorrow items */
    {
        tomorrowList?.cards.filter
        {
            !$0.isSectionDivider && !$0.isTitleChecked
        }
        ?? []
    }


    var body: some View         /* Today Perspective layout */
    {
        VStack(alignment: .leading, spacing: 18)
        {
            VStack(alignment: .leading, spacing: 5)
            {
                Text("A little perspective")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                Text("Pause, notice, and make room for what’s next.")
                .font(.subheadline).foregroundStyle(.secondary)
            }


            if completed.isEmpty
            {
                GeometryReader
                { proxy in
                    TodayPerspectiveLandscape()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .opacity(landscapeRevealed ? 1 : 0)
                    .offset(y: landscapeRevealed ? 0 : proxy.size.height)
                }
                .aspectRatio(2.8, contentMode: .fit)
                .frame(maxWidth: 460, maxHeight: 150)
                // Observe the reserved slot, not the moving artwork. Clip it at the panel edge.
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
            }

            VStack(alignment: .leading, spacing: 10)
            {
                heading("Close the loop", symbol: "arrow.triangle.2.circlepath")
                Text("Plans can change. Give unfinished things a next step when you’re ready.")
                .font(.subheadline).foregroundStyle(.secondary)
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
                    Text("A little room to think ahead. Tomorrow’s Day list isn’t set up yet.")
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                else if tomorrowItems.isEmpty
                {
                    Text(
                        """
                        No unfinished items on tomorrow’s Day list. Leave room, or give something \
                        a place.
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


    /// @brief Welcome a new lower-section visit without replaying during ordinary scrolling.
    /// @details Keep the cooldown across navigation; only an entry updates the visit timestamp.
    private func updateLandscapeVisibility(_ isVisible: Bool)
    {
        guard landscapeVisible != isVisible else { return }
        landscapeVisible = isVisible
        guard isVisible else
        {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { landscapeRevealed = false }
            return
        }

        let now = Date.timeIntervalSinceReferenceDate
        let shouldAnimate = TodayPerspectiveEntrance.shouldAnimate(
            lastVisit: lastVisit, now: now, reduceMotion: reduceMotion)
        lastVisit = now
        withAnimation(shouldAnimate ? .easeInOut(duration: 1.8) : nil)
        {
            landscapeRevealed = true
        }
    }


    ///
    /// @fcn        TodayPerspectiveSection.heading
    /// @brief      Build a consistent perspective-section heading
    /// @details    Combines the authored title and symbol using the shared lower-Today section styling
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


/// @section Purpose
///     Offer a quiet decorative pause when the completed-items panel is absent.
private struct TodayPerspectiveLandscape: View
{
    @Environment(\.colorScheme) private var colorScheme

    /// @fcn TodayPerspectiveLandscape.body
    /// @brief Draw a sunrise and rolling hills without competing with planning controls.
    /// @details Normalized paths scale to the available width; the bounded height leaves tomorrow
    ///          within reach. The parent animates its entrance without adding an accessibility stop.
    /// @return A softly faded landscape in warm gold and muted teal.
    var body: some View
    {
        Canvas { context, size in
            let dark = colorScheme == .dark
            let gold = Color(red: 0.83, green: 0.65, blue: 0.35)
            let teal = Color(red: 0.35, green: 0.55, blue: 0.52)
            let center = CGPoint(x: size.width * 0.61, y: size.height * 0.40)
            let radius = size.height * 0.20
            let glow = CGRect(x: center.x - radius * 2.6, y: center.y - radius * 2.6,
                              width: radius * 5.2, height: radius * 5.2)
            context.fill(Path(ellipseIn: glow), with: .radialGradient(
                Gradient(colors: [gold.opacity(dark ? 0.18 : 0.20), .clear]),
                center: center, startRadius: 0, endRadius: radius * 2.6))
            context.fill(Path(ellipseIn: CGRect(
                x: center.x - radius, y: center.y - radius,
                width: radius * 2, height: radius * 2)),
                with: .color(gold.opacity(dark ? 0.65 : 0.60)))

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
        .aspectRatio(2.8, contentMode: .fit)
        .frame(maxWidth: 460, maxHeight: 150)
        .mask {
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.76),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}


/// @section Purpose
///     Decide whether a lower-Today visit deserves a fresh entrance, without a repeating timer.
struct TodayPerspectiveEntrance
{
    /// @brief Animate the first visit or a return after five minutes away from the previous visit.
    /// @details Clock changes and Reduce Motion show the artwork immediately.
    static func shouldAnimate(lastVisit: Double, now: Double, reduceMotion: Bool) -> Bool
    {
        !reduceMotion && (lastVisit == 0 || now - lastVisit >= 5 * 60)
    }
}
