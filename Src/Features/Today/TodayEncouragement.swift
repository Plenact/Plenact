// -------------------------------------------------------------------------------------------------
// @file       TodayEncouragement.swift
// @brief      Authored daily encouragement and readable motion
// @details    Selects deterministic local-day slogans and coordinates automatic or manual reading
//             with accessibility preferences
//
// -------------------------------------------------------------------------------------------------
import AVFoundation
import PhotosUI
import Speech
import SwiftUI


///
/// Supplies a repeating catalog of original encouragements
///
/// @section    Purpose
///     Selects one slogan by local calendar day on a sixty-day cycle for predictable Today
///     presentation
///
enum TodaySloganCatalog
{
    static let slogans: [String] = [                            /* Available encouragement text */
            "small steps today, bringing your plans to life",
            "a fresh page today, with room for what matters",
            "begin where you are, and grow from here",
            "one kind step forward, one brighter day ahead",
            "breathe in this morning, and begin with hope",
            "your next chapter starts with one small step",
            "make a little space for the life you imagine",
            "let today be a beginning you can believe in",
            "plant a little hope, and give it time to grow",
            "bring a brave heart to a brand new page",
            "a quieter start, a clearer path ahead",
            "choose one good thing, and begin there today",
            "your plans take shape in the steps you take",
            "leave room for wonder in the work of today",
            "let a small beginning open a new possibility",
            "build a day that feels a little more like you",
            "take a deeper breath, then take your next step",
            "give your hopes a little time on the calendar",
            "begin gently today, and let momentum follow",
            "one thoughtful choice can brighten your day",
            "make today a place where your hopes can grow",
            "let yesterday rest, and meet today with care",
            "bring your attention back to what matters now",
            "your future has room for a small step today",
            "find a little courage in the next thing you do",
            "a new morning, a little more room to begin",
            "turn a little intention into something real",
            "let your next step be a promise to yourself",
            "create a little calm, then follow your purpose",
            "give the life you love a little care today",
            "begin again today, with patience on your side",
            "one clear intention, a day of possibilities",
            "leave a little room for joy along the way",
            "your hopes deserve a place in today’s plans",
            "let a gentle reset lead to a meaningful start",
            "build from this moment, one small choice at a time",
            "bring your dreams closer with something small",
            "a little focus today, a little more possibility",
            "choose a steady pace, and make room to grow",
            "this day is yours to shape with care",
            "let the next page hold a little more hope",
            "begin with what matters, and let that guide you",
            "give a small idea the chance to become real",
            "make space for a beginning that feels like you",
            "follow a little hope into your next step",
            "you can begin anew without beginning from nothing",
            "let progress be gentle, and let it be yours",
            "a little care today can change what comes next",
            "bring your best hopes into the everyday",
            "one honest effort, one new reason to believe",
            "let today hold both purpose and breathing room",
            "grow a life you love through the things you choose",
            "a fresh start can be as small as this moment",
            "give yourself room to try a different path",
            "begin with a breath, continue with a little courage",
            "make one small move toward what feels meaningful",
            "let your plans grow with the person you are becoming",
            "there is room in this day for a hopeful beginning",
            "take the next kind step toward a life you love",
            "close today knowing you gave something good a start"
    ]


    ///
    /// @fcn        TodaySloganCatalog.slogan(on:calendar:)
    /// @brief      Choose the stable slogan for a local calendar day
    /// @details    Uses a fixed Gregorian anchor in the requested time zone and a wrapped day
    ///             offset so selection remains stable across relaunches and daylight-saving changes
    ///
    /// @param[in]  date      Represented date for the operation
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (String) catalog slogan selected for the represented local day
    ///
    static func slogan(on date: Date, calendar: Calendar = .current) -> String
    {
        // A fixed Gregorian anchor keeps rotation stable across relaunches, years, and DST
        var local = Calendar(identifier: .gregorian)    /* Local workspace representation */

        local.timeZone = calendar.timeZone

        let anchor =                                                                                    /* Layout anchor position      */
            local.date(from: DateComponents(year: 2026, month: 10, day: 15))!
        let days   =                                                                                    /* Dates in the selected range */
            local.dateComponents([.day], from: anchor, to: local.startOfDay(for: date)).day ?? 0
        let index  = ((days % slogans.count) + slogans.count) % slogans.count                           /* Element position            */

        return slogans[index]
    }
}


///
/// Presents Today's brief encouragement
///
/// @section    Purpose
///     Occupies the existing space above Quick capture and uses shared preview behavior for
///     overflowing writing
///
struct TodaySloganView: View
{
    @State private var showsFullSlogan = false                  /* Full Slogan visibility */
    @Environment(\.colorScheme) private var colorScheme         /* Color scheme           */

    ///
    /// @fcn        TodaySloganView.body
    /// @brief      Build the today slogan view interface
    /// @details    Composes `TimelineView` for TodaySloganView
    ///
    /// @return     (some View) today slogan view content
    ///
    var body: some View         /* Today Slogan layout */
    {
        TimelineView(.everyMinute)
        {
            context in
            sloganContent(TodaySloganCatalog.slogan(on: context.date))
        }
    }


    ///
    /// @fcn        TodaySloganView.sloganContent(_:)
    /// @brief      Build the interactive Today slogan reader
    /// @details    Provides light or dark styling, swipe-reading accessibility guidance, and an
    ///             illustrated reader on tap
    ///
    /// @param[in]  slogan  Authored slogan text to display
    ///
    /// @return     (some View) the interactive today slogan reader
    ///
    private func sloganContent(_ slogan: String) -> some View
    {
        InteractiveSloganPreview(
            text: slogan,
            textColor: (colorScheme == .dark
                ? Color(red: 0.84, green: 0.76, blue: 0.65)
                : Color(red: 0.40, green: 0.31, blue: 0.23)).opacity(0.55),
            onTap:
            {
                showsFullSlogan = true
            }
        )
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .accessibilityLabel("Today's slogan. " + slogan)
        .accessibilityHint("Swipe left or right to read. Tap to show the full message")
        .sheet(isPresented: $showsFullSlogan)
        {
            TodaySloganSheet(slogan: slogan)
        }
    }
}


///
/// Calculates horizontal positions for slogan motion
///
/// @section    Purpose
///     Uses elapsed time and measured extents to support looping movement and smooth continuation
///     after manual dragging
///
enum TodaySloganMotion
{
    ///
    /// @fcn        TodaySloganMotion.position(elapsed:start:viewport:textWidth:)
    /// @brief      Calculate the slogan's looping horizontal position
    /// @details    Moves at 35.1 points per second, wraps after the trailing edge leaves view, and
    ///             restarts fully offscreen manual positions at the right edge
    ///
    /// @param[in]  elapsed    Elapsed time in seconds since the current animation or launch anchor
    /// @param[in]  start      Starting horizontal position or original vertical scroll offset in
    ///                        points
    /// @param[in]  viewport   Viewport extent in points along the relevant scroll axis
    /// @param[in]  textWidth  Measured width of the slogan text in points
    ///
    /// @return     (CGFloat) looped horizontal text origin in points
    ///
    static func position(elapsed: TimeInterval, start: CGFloat, viewport: CGFloat, textWidth: CGFloat) -> CGFloat
    {
        let distance = viewport + textWidth     /* Distance between layout positions */

        guard distance > 0 else
        {
            return 0
        }

        guard elapsed > 0 else
        {
            return start
        }

        // When released completely offscreen, restart at the invisible right edge
        // after the reading pause instead of spending minutes crossing blank space
        let resumeStart =                                               /* Resume start        */
            start > viewport || start < -textWidth ? viewport : start
        let proposed    = resumeStart - elapsed * 35.1                  /* Proposed edit state */

        if proposed >= -textWidth
        {
            return proposed
        }

        return viewport - (-textWidth - proposed).truncatingRemainder(dividingBy: distance)
    }


    ///
    /// @fcn        TodaySloganMotion.draggedPosition(start:translation:viewport:textWidth:)
    /// @brief      Apply unrestricted horizontal slogan dragging
    /// @details    Adds the gesture translation to the captured start; viewport and text width do
    ///             not constrain manual reading movement
    ///
    /// @param[in]  start        Starting horizontal position or original vertical scroll offset in
    ///                          points
    /// @param[in]  translation  Horizontal gesture displacement from its captured start
    /// @param[in]  viewport     Viewport extent in points along the relevant scroll axis
    /// @param[in]  textWidth    Measured width of the slogan text in points
    ///
    /// @return     (CGFloat) starting horizontal position plus gesture translation
    ///
    static func draggedPosition(start: CGFloat, translation: CGFloat, viewport: CGFloat, textWidth: CGFloat) -> CGFloat
    {
        start + translation
    }
}


///
/// Supports automatic and manual slogan reading
///
/// @section    Purpose
///     Uses elapsed-time positions so dragging begins at the visible location and automatic
///     movement resumes after the reading pause
///
struct InteractiveSloganPreview: View
{
    let text:      String                                                       /* Text being processed       */
    let textColor: Color                                                        /* Text color                 */
    let onTap:     () -> Void                                                   /* Tap callback               */
    @Environment(\.accessibilityReduceMotion) private var reduceMotion          /* Reduced-motion preference  */
    @Environment(\.dynamicTypeSize) private var typeSize                        /* Type size                  */
    @State private var textWidth: CGFloat      = 0                              /* Text width                 */
    @State private var visible                 = false                          /* Current visibility state   */
    @State private var anchorDate              = Date()                         /* Anchor date                */
    @State private var anchorOffset:  CGFloat? = nil                            /* Scroll anchor displacement */
    @State private var dragStart:     CGFloat? = nil                            /* Drag start                 */
    @State private var draggedOffset: CGFloat? = nil                            /* Dragged offset             */


    ///
    /// @fcn        InteractiveSloganPreview.position(at:width:)
    /// @brief      Resolve the slogan's manual or automatic position
    /// @details    Prefers an active drag offset and otherwise applies elapsed-time motion from the
    ///             retained anchor with the initial reading pause
    ///
    /// @param[in]  date   Represented date for the operation
    /// @param[in]  width  Available horizontal extent in points
    ///
    /// @return     (CGFloat) active drag offset or the calculated automatic text origin
    ///
    private func position(at date: Date, width: CGFloat) -> CGFloat
    {
        if let draggedOffset
        {
            return draggedOffset
        }

        let start   = anchorOffset ?? width                                                     /* Range start                    */
        let elapsed =                                                                           /* Time since the operation began */
            max(0, date.timeIntervalSince(anchorDate) - (anchorOffset == nil ? 0.4 : 0))

        return TodaySloganMotion.position(elapsed: elapsed, start: start, viewport: width, textWidth: textWidth)
    }


    ///
    /// @fcn        InteractiveSloganPreview.body
    /// @brief      Build the interactive slogan preview interface
    /// @details    Composes `Group`, `Button` and `Text` for InteractiveSloganPreview
    ///
    /// @return     (some View) interactive slogan preview content
    ///
    var body: some View         /* Interactive Slogan Preview layout */
    {
        Group
        {
            if reduceMotion || typeSize.isAccessibilitySize
            {
                Button(action: onTap)
                {
                    Text(text).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            else
            {
                Text(text).lineLimit(1).hidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay
                {
                    GeometryReader
                    {
                        geometry in
                        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !visible || dragStart != nil))
                        {
                        timeline in
                            Text(text).fixedSize(horizontal: true, vertical: false)
                            .background
                            {
                                GeometryReader
                                {
                                    measured in
                                    Color.clear.preference(
                                        key: PreviewTextWidthKey.self, value: measured.size.width)
                                }
                            }
                            .offset(x: position(at: timeline.date, width: geometry.size.width))
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onTap)
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 10)
                            .onChanged
                            {
                                value in
                                guard abs(value.translation.width) > abs(value.translation.height) else
                                {
                                    return
                                }

                                if dragStart == nil
                                {
                                    dragStart = position(at: Date(), width: geometry.size.width)
                                }

                                draggedOffset = TodaySloganMotion.draggedPosition(
                                    start: dragStart ?? 0,
                                    translation: value.translation.width, viewport: geometry.size.width,
                                    textWidth: textWidth)
                            }
                            .onEnded
                            {
                                _ in
                                guard let draggedOffset else
                                {
                                    return
                                }

                                anchorOffset = draggedOffset
                                anchorDate = Date().addingTimeInterval(1)
                                self.draggedOffset = nil
                                dragStart = nil
                            })
                    }
                }
                .clipped()
                .onPreferenceChange(PreviewTextWidthKey.self)
                {
                    textWidth = $0
                }
                .modifier(PreviewVisibility(visible: $visible))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction
                {
                    onTap()
                }
            }
        }
        .font(.system(size: 27, design: .serif).italic())
        .foregroundStyle(textColor)
        .onChange(of: text)
        {
            _, _ in

            anchorDate = Date();
            anchorOffset = nil;
            dragStart = nil;
            draggedOffset = nil
        }
    }
}


///
/// Defines the quiet context and schedule policy for Today's Focus
///
/// @section    Purpose
///     Explains the active selection without presenting a filtered collection as the whole day
///
enum TodayFocusPresentation
{
    ///
    /// @fcn        TodayFocusPresentation.showsSchedule(important:bookmarked:upNext:)
    /// @brief      Show schedules for All items or a selection including Up Next
    /// @details    Important-only and Bookmarked-only combinations keep time and progress hidden
    ///
    /// @param[in]  important   Whether Important participates in the selection
    /// @param[in]  bookmarked  Whether Bookmarked participates in the selection
    /// @param[in]  upNext      Whether Up Next participates in the selection
    ///
    /// @return     (Bool) whether time-aware metadata should be visible
    ///
    static func showsSchedule(important: Bool, bookmarked: Bool, upNext: Bool) -> Bool
    {
        upNext || (!important && !bookmarked)
    }


    ///
    /// @fcn        TodayFocusPresentation.context(important:bookmarked:upNext:chronological:)
    /// @brief      Explain why the visible Focus items were selected
    /// @details    Names the actual union of active filters and always locates the selection within
    ///             today's list
    ///
    /// @param[in]  important      Whether Important participates in the selection
    /// @param[in]  bookmarked     Whether Bookmarked participates in the selection
    /// @param[in]  upNext         Whether Up Next participates in the selection
    /// @param[in]  chronological  Whether an unfiltered list uses time order
    ///
    /// @return     (String) persistent user-facing selection explanation
    ///
    static func context(important: Bool, bookmarked: Bool, upNext: Bool, chronological: Bool) -> String
    {
        let selected =                                                                  /* Current selection */
            [(upNext, "Up Next"), (important, "Important"), (bookmarked, "Bookmarked")]
        .filter
        {
            $0.0
        } .map
        {
            $0.1
        }

        if selected.isEmpty
        {
            return chronological ? "From today’s list · in time order" :
                "From today’s list · in your list order"
        }

        return selected.joined(separator: " or ") + " · from today’s list"
    }
}


///
/// Today slogan artwork
///
/// @section    Purpose
///     Individual visual direction follows the authored catalog order, keeping the daily cycle
///     intact
///
struct TodaySloganArtwork
{
    let symbol: String
    let caption: String
    let hue: Double
    let serif: Bool
    let melody: Bool

    static let symbols = [
        "shoeprints.fill", "book.pages", "leaf.fill", "sun.max.fill", "wind",
        "book.closed.fill", "sparkles", "sunrise.fill", "leaf.circle.fill", "heart.fill",
        "water.waves", "star.fill", "square.stack.3d.up.fill", "sparkles", "door.left.hand.open",
        "house.fill", "wind", "calendar", "tortoise.fill", "sun.max.fill",
        "tree.fill", "moon.stars.fill", "scope", "arrow.up.forward", "mountain.2.fill",
        "sunrise.fill", "lightbulb.fill", "heart.circle.fill", "water.waves", "hands.sparkles.fill",
        "arrow.counterclockwise", "sun.horizon.fill", "sparkles",
        "calendar.badge.plus", "leaf.fill",
        "square.stack.3d.up.fill", "moon.stars.fill", "scope", "tree.fill",
        "paintbrush.pointed.fill",
        "book.pages", "safari.fill", "lightbulb.fill", "door.left.hand.open", "sunrise.fill",
        "tree.fill", "tortoise.fill", "heart.fill", "sun.max.fill", "mountain.2.fill",
        "wind", "leaf.circle.fill", "sun.horizon.fill",
        "point.topleft.down.to.point.bottomright.curvepath",
        "wind", "shoeprints.fill", "tree.fill", "sunrise.fill",
        "heart.circle.fill", "moon.stars.fill"
    ]

    ///
    /// @fcn        TodaySloganArtwork.forSlogan(_:)
    /// @brief      Select artwork, typography, color, and melody eligibility from the slogan's
    ///             catalog position
    /// @details    Uses `TodaySloganCatalog.slogans.firstIndex`
    ///
    /// @param[in]  slogan  Slogan text from the authored catalog
    ///
    /// @return     (Self) Catalog-directed artwork and optional melody configuration
    ///
    static func forSlogan(_ slogan: String) -> Self
    {
        let index = TodaySloganCatalog.slogans.firstIndex(of: slogan) ?? 0
        let captions = ["A little room to begin", "Something worth growing", "One step is enough",
                        "A moment to breathe", "Carry a little hope", "At your own pace"]
        return Self(
            symbol: symbols[index], caption: captions[index % captions.count],
            hue: [0.10, 0.36, 0.49, 0.61, 0.04, 0.76][index % 6],
            serif: index % 3 != 1, melody: [4, 10, 16, 28, 30, 45, 50, 54, 59].contains(index)
        )
    }
}

///
/// Today slogan sheet
///
/// @section    Purpose
///     Present one slogan with its artwork, typography, accessibility behavior, and optional melody
///
struct TodaySloganSheet: View
{
    let slogan: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("today.slogan.soundEnabled") private var soundEnabled = true
    @StateObject private var melody = TodaySloganMelody()
    @State private var appeared = false

    ///
    /// @fcn        TodaySloganSheet.artwork
    /// @brief      Resolve artwork for TodaySloganSheet
    /// @details    Returns `.forSlogan(slogan)`
    ///
    /// @return     (TodaySloganArtwork) artwork
    ///
    private var artwork: TodaySloganArtwork { .forSlogan(slogan) }

    ///
    /// @fcn        TodaySloganSheet.ink
    /// @brief      Resolve ink for TodaySloganSheet
    /// @details    Returns `Color(hue: artwork.hue, saturation: 0.45, brightness: 0.35)`
    ///
    /// @return     (Color) ink
    ///
    private var ink: Color { Color(hue: artwork.hue, saturation: 0.45, brightness: 0.35) }

    ///
    /// @fcn        TodaySloganSheet.body
    /// @brief      Build the today slogan sheet interface
    /// @details    Includes “A MOMENT FOR YOU” and “Done” in the rendered content
    ///
    /// @return     (some View) today slogan sheet content
    ///
    var body: some View
    {
        NavigationStack
        {
            ScrollView
            {
                VStack(spacing: 30)
                {
                    Text("A MOMENT FOR YOU")
                        .font(.caption.weight(.semibold)).tracking(3)
                    ZStack
                    {
                        Circle().fill(ink.opacity(0.04)).frame(width: 220, height: 220)
                        Circle().stroke(ink.opacity(0.12), lineWidth: 1)
                            .frame(width: 190, height: 190)
                        Ellipse().fill(ink.opacity(0.08))
                            .frame(width: 160, height: 65).rotationEffect(.degrees(-25))
                        Image(systemName: artwork.symbol)
                            .font(.system(size: 76, weight: .ultraLight))
                            .symbolRenderingMode(.hierarchical)
                    }
                    .accessibilityHidden(true)
                    Text(slogan)
                        .font(.system(.largeTitle, design: artwork.serif ? .serif : .rounded))
                        .fontWeight(.medium)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Rectangle().fill(ink.opacity(0.25)).frame(width: 44, height: 1)
                    Text(artwork.caption)
                        .font(.subheadline).italic().multilineTextAlignment(.center)
                    if artwork.melody
                    {
                        Button
                        {
                            soundEnabled.toggle()
                        }
                        label:
                        {
                            Label(soundEnabled ? "Sound on" : "Sound off",
                                  systemImage: soundEnabled ? "speaker.wave.2" : "speaker.slash")
                                .font(.subheadline)
                                .padding(.horizontal, 18).padding(.vertical, 12)
                                .background(ink.opacity(0.06), in: Capsule())
                        }
                        .accessibilityHint("Remember this preference for encouragement melodies")
                    }
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 30).padding(.top, 28).padding(.bottom, 44)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 10)
            }
            .background(
                LinearGradient(colors: [Color(hue: artwork.hue, saturation: 0.09, brightness: 0.99),
                                        Color(hue: artwork.hue, saturation: 0.16,
                                              brightness: 0.94)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            )
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done") { dismiss() }.tint(ink)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear
        {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { appeared = true }
            updateSound()
        }
        .onChange(of: soundEnabled) { _, _ in updateSound() }
        .onChange(of: scenePhase) { _, _ in updateSound() }
        .onDisappear { melody.stop() }
    }

    ///
    /// @fcn        TodaySloganSheet.updateSound
    /// @brief      Play eligible slogan audio only while sound is enabled and the scene is active
    /// @details    Uses `melody.play` and `melody.stop`
    ///
    /// @return     (Void) No return value
    ///
    private func updateSound()
    {
        if artwork.melody && soundEnabled && scenePhase == .active
        {
            melody.play()
        }
        else { melody.stop() }
    }
}

///
/// Today slogan melody
///
/// @section    Purpose
///     A brief original bell phrase, generated locally without downloads or bundled media
///
@MainActor
final class TodaySloganMelody: ObservableObject
{
    private var player: AVAudioPlayer?

    ///
    /// @fcn        TodaySloganMelody.play
    /// @brief      Start the quiet ambient bell phrase without interrupting other audio or the
    ///             silent switch
    /// @details    Requires `player == nil` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func play()
    {
        guard player == nil else { return }
        do
        {
            let session = AVAudioSession.sharedInstance()
            // Ambient respects the silent switch and mixes with the listener's existing audio
            try session.setCategory(.ambient, mode: .default)
            let next = try AVAudioPlayer(data: Self.phrase())
            next.volume = 0.12
            next.prepareToPlay()
            player = next
            next.play()
        }
        catch { player = nil }
    }


    ///
    /// @fcn        TodaySloganMelody.stop
    /// @brief      Stop the slogan melody and release its player
    /// @details    Uses `player?.stop`
    ///
    /// @return     (Void) No return value
    ///
    func stop()
    {
        player?.stop()
        player = nil
    }


    ///
    /// @fcn        TodaySloganMelody.phrase
    /// @brief      Synthesize the original six-second mono bell phrase as PCM WAVE data
    /// @details    Uses `notes.enumerated`, `samples.append` and `data.append`
    ///
    /// @return     (Data) Six-second mono PCM audio encoded as a WAVE file
    ///
    static func phrase() -> Data
    {
        let rate = 22_050
        let count = rate * 6
        let notes: [Double] = [261.63, 329.63, 392.0, 523.25]
        var samples = Data(capacity: count * 2)
        for i in 0..<count
        {
            let time = Double(i) / Double(rate)
            var value = 0.0
            for (n, frequency) in notes.enumerated()
            {
                let t = time - Double(n) * 0.85
                if t >= 0
                {
                    let envelope = min(t / 0.035, 1) * exp(-t * 1.7)
                    value += sin(2 * .pi * frequency * t) * envelope * 0.18
                }
            }
            value *= min((6 - time) / 0.5, 1)
            var sample = Int16(max(-1, min(1, value)) * 32767).littleEndian
            withUnsafeBytes(of: &sample) { samples.append(contentsOf: $0) }
        }
        var data = Data()

        ///
        /// @fcn        TodaySloganMelody.phrase.word(_:bytes:)
        /// @brief      Append a fixed-width little-endian integer to the WAVE header
        /// @details    Uses `data.append`
        ///
        /// @param[in]  value  Unsigned integer to encode into the WAVE header
        /// @param[in]  bytes  Number of little-endian bytes to append
        ///
        /// @return     (Void) No return value
        ///
        func word(_ value: UInt32, bytes: Int)
        {
            for n in 0..<bytes { data.append(UInt8((value >> (n * 8)) & 255)) }
        }


        data.append(contentsOf: "RIFF".utf8)
        word(UInt32(36 + samples.count), bytes: 4)
        data.append(contentsOf: "WAVEfmt ".utf8)
        word(16, bytes: 4); word(1, bytes: 2); word(1, bytes: 2)
        word(UInt32(rate), bytes: 4); word(UInt32(rate * 2), bytes: 4)
        word(2, bytes: 2); word(16, bytes: 2)
        data.append(contentsOf: "data".utf8)
        word(UInt32(samples.count), bytes: 4)
        data.append(samples)
        return data
    }
}
