// -------------------------------------------------------------------------------------------------
// @file       ProfileModels.swift
// @brief      Local identity, compatible preferences, and Today Focus projections
// @details    Defines Codable profile colors, avatar choices, identity, and planning or
//             accessibility preferences. Resolves compatible defaults for older settings and
//             derives filtered Focus entries without copying canonical Day content; identity
//             remains separate from online authentication
//
// -------------------------------------------------------------------------------------------------
import Foundation


// -------------------------------------- MARK: - Avatar Color --------------------------------- //


///
/// Stores an avatar color as sRGB components and supports legacy palette-token decoding
///
/// @section    Purpose
///     Keep profile color data Codable while allowing users to select colors beyond the built-in
///     palette
///
struct ProfileColor: Hashable, Codable
{
    var red:         Double     /* sRGB red component                                    */
    var green:       Double     /* sRGB green component                                  */
    var blue:        Double     /* sRGB blue component                                   */
    var legacyToken: String?    /* Legacy palette token retained for compatible encoding */


    ///
    /// Maps the keyed RGB representation used for custom profile colors
    ///
    /// @section    Purpose
    ///     Restrict component-based color encoding to the persisted RGB fields
    ///
    private enum CodingKeys: String, CodingKey
    {
        case red
        case green
        case blue
    }


    ///
    /// @fcn        ProfileColor.init(red:green:blue:)
    /// @brief      Create a profile color from sRGB components
    /// @details    Stores the component values and marks the color as a custom RGB value
    ///
    /// @param[in]  red    sRGB red component
    /// @param[in]  green  sRGB green component
    /// @param[in]  blue   sRGB blue component
    ///
    /// @return     (ProfileColor) configured RGB color
    ///
    /// @post       The color has no legacy palette token
    ///
    init(red: Double, green: Double, blue: Double)
    {
        self.red = red
        self.green = green
        self.blue = blue
        legacyToken = nil
    }


    ///
    /// @fcn        ProfileColor.init(hue:saturation:brightness:)
    /// @brief      Create an sRGB profile color from HSB components
    /// @details    Clamps saturation and brightness to their supported unit interval before
    ///             converting the color to RGB
    ///
    /// @param[in]  hue         Hue value, wrapped to one full turn
    /// @param[in]  saturation  Saturation value, clamped to 0 through 1
    /// @param[in]  brightness  Brightness value, clamped to 0 through 1
    ///
    /// @return     (ProfileColor) converted RGB color
    ///
    init(hue: Double, saturation: Double, brightness: Double)
    {
        let hue          = (hue - floor(hue)) * 6                               /* Wrapped hue sector                   */
        let saturation   = min(max(saturation, 0), 1)                           /* Clamped saturation                   */
        let brightness   = min(max(brightness, 0), 1)                           /* Clamped brightness                   */
        let chroma       = brightness * saturation                              /* Saturation-scaled color range        */
        let intermediate =                                                      /* Intermediate operation value         */
        chroma * (1 - abs(hue.truncatingRemainder(dividingBy: 2) - 1))          /* Secondary RGB component              */
        let components: (Double, Double, Double)                                /* RGB values for the active hue sector */

        switch Int(floor(hue))
        {
        case 0:

            components = (chroma, intermediate, 0)

        case 1:

            components = (intermediate, chroma, 0)

        case 2:

            components = (0, chroma, intermediate)

        case 3:

            components = (0, intermediate, chroma)

        case 4:

            components = (intermediate, 0, chroma)

        default:

            components = (chroma, 0, intermediate)
        }


        let offset = brightness - chroma        /* RGB adjustment restoring requested brightness */

        self.init(
            red: components.0 + offset,
            green: components.1 + offset,
            blue: components.2 + offset
        )
    }


    static let teal     = Self(red: 0, green: 0.5, blue: 0.5, legacyToken: "teal")              /* Teal palette color       */
    static let blue     = Self(red: 0, green: 0.478, blue: 1, legacyToken: "blue")              /* Blue palette color       */
    static let green    = Self(red: 0, green: 0.65, blue: 0.3, legacyToken: "green")            /* Green palette color      */
    static let orange   = Self(red: 1, green: 0.5, blue: 0, legacyToken: "orange")              /* Orange palette color     */
    static let graphite = Self(red: 0.5, green: 0.5, blue: 0.5, legacyToken: "graphite")        /* Graphite palette color   */
    static let white    = Self(red: 1, green: 1, blue: 1, legacyToken: "white")                 /* White palette color      */
    static let charcoal = Self(                                                                 /* Charcoal operation value */
        red: 0.12, green: 0.15, blue: 0.17, legacyToken: "charcoal")                    /* Charcoal palette color */
    static let lemon = Self(red: 1, green: 0.82, blue: 0.22, legacyToken: "lemon")              /* Lemon palette color      */
    static let sky   = Self(red: 0.27, green: 0.72, blue: 0.94, legacyToken: "sky")             /* Sky palette color        */
    static let coral = Self(red: 0.96, green: 0.37, blue: 0.31, legacyToken: "coral")           /* Coral palette color      */


    ///
    /// @fcn        ProfileColor.init(red:green:blue:legacyToken:)
    /// @brief      Create a profile color associated with a legacy palette token
    /// @details    Stores the RGB components and token so compatible encoding can preserve the
    ///             older string representation
    ///
    /// @param[in]  red          sRGB red component
    /// @param[in]  green        sRGB green component
    /// @param[in]  blue         sRGB blue component
    /// @param[in]  legacyToken  Known palette token for this color
    ///
    /// @return     (ProfileColor) configured palette color
    ///
    private init(red: Double, green: Double, blue: Double, legacyToken: String)
    {
        self.red = red
        self.green = green
        self.blue = blue
        self.legacyToken = legacyToken
    }


    ///
    /// @fcn        ProfileColor.hueSaturationBrightness
    /// @brief      Convert the stored RGB components to HSB values
    /// @details    Derives hue, saturation, and brightness from the maximum and minimum component
    ///             values
    ///
    /// @return     ((hue: Double, saturation: Double, brightness: Double)) hue, saturation, and
    ///             brightness components
    ///
    /// @pre        RGB components contain the color to convert
    /// @post       The stored RGB components remain unchanged
    ///
    var hueSaturationBrightness: (hue: Double, saturation: Double, brightness: Double)          /* Hue saturation brightness                       */
    {                                                                                           /* HSB channels derived from the stored RGB values */
        let maximum = max(red, green, blue)     /* Brightest RGB channel                               */
        let minimum = min(red, green, blue)     /* Darkest RGB channel                                 */
        let delta   = maximum - minimum         /* RGB channel range used to derive hue and saturation */
        let hue: Double                         /* Hue angle selected from the dominant RGB channel    */

        if delta == 0
        {
            hue = 0
        }
        else if maximum == red
        {
            hue = ((green - blue) / delta + (green < blue ? 6 : 0)) / 6
        }
        else if maximum == green
        {
            hue = ((blue - red) / delta + 2) / 6
        }
        else
        {
            hue = ((red - green) / delta + 4) / 6
        }


        return (hue, maximum == 0 ? 0 : delta / maximum, maximum)
    }


    ///
    /// @fcn        ProfileColor.init(from:)
    /// @brief      Decode a profile color from legacy or component-based data
    /// @details    Accepts known legacy palette strings or keyed sRGB component values
    ///
    /// @param[in]  decoder  Source of the encoded color
    ///
    /// @return     (ProfileColor) decoded color
    ///
    /// @throws     DecodingError for an unknown legacy token; keyed-value decoder failures
    ///             propagate
    ///
    init(from decoder: Decoder) throws
    {
        if let container = try? decoder.singleValueContainer(),         /* Legacy single-value decoder     */
        let token = try? container.decode(String.self)
        {                                                       /* Legacy color token              */
            guard let color = Self.legacyColor(token) else
            {                                                   /* Recognized legacy palette color */
                throw DecodingError.dataCorrupted(
                    .init(
                        codingPath: decoder.codingPath,
                        debugDescription: "Unknown legacy profile color: \(token)"
                    ))
            }


            self = color

            return
        }


        let container = try decoder.container(keyedBy: CodingKeys.self)         /* Keyed profile-color decoder */

        self.init(
            red: try container.decode(Double.self, forKey: .red),
            green: try container.decode(Double.self, forKey: .green),
            blue: try container.decode(Double.self, forKey: .blue)
        )
    }


    ///
    /// @fcn        ProfileColor.encode(to:)
    /// @brief      Encode a profile color using its compatible representation
    /// @details    Preserves recognized legacy palette tokens and encodes custom colors by RGB
    ///
    /// @param[in]  encoder  Destination for the encoded color
    ///
    /// @return     (Void) writes the color representation to the encoder
    ///
    /// @throws     Error when the encoder cannot represent the stored color value
    ///
    func encode(to encoder: Encoder) throws
    {
        if let legacyToken
        {                                                       /* Preserved legacy palette token */
            var container = encoder.singleValueContainer()      /* Legacy single-token encoding container */

            try container.encode(legacyToken)
        }
        else
        {
            var container = encoder.container(          /* Keyed decoding container */
                keyedBy: CodingKeys.self)       /* Current keyed profile-color encoding container */

            try container.encode(red, forKey: .red)
            try container.encode(green, forKey: .green)
            try container.encode(blue, forKey: .blue)
        }
    }


    ///
    /// @fcn        ProfileColor.legacyColor(_:)
    /// @brief      Resolve a known legacy palette token
    /// @details    Maps tokens supported by older profile snapshots to their color constants
    ///
    /// @param[in]  token  Previously encoded palette name
    ///
    /// @return     (Self?) matching color, or nil for an unsupported token
    ///
    private static func legacyColor(_ token: String) -> Self?
    {
        switch token
        {
        case "teal":
            teal
        case "blue":
            blue
        case "green":
            green
        case "orange":
            orange
        case "graphite":
            graphite
        case "white":
            white
        case "charcoal":
            charcoal
        case "lemon":
            lemon
        case "sky":
            sky
        case "coral":
            coral
        default:
            nil
        }
    }
}


///
/// Names the profile color model for avatar backgrounds
///
/// @section    Purpose
///     Clarify the role of ProfileColor when used for an avatar's background
///
typealias ProfileAvatarColor = ProfileColor


///
/// Names the profile color model for avatar icon and initials foregrounds
///
/// @section    Purpose
///     Clarify the role of ProfileColor when used for avatar foreground content
///
typealias ProfileAvatarForegroundColor = ProfileColor


// -------------------------------------- MARK: - Avatar Icon ---------------------------------- //


///
/// Identifies a stable built-in icon choice for the local profile avatar
///
/// @section    Purpose
///     Persist icon selections using stable tokens independent of their display symbols
///
enum ProfileAvatarIcon: String, CaseIterable, Codable, Identifiable
{
    case initials
    case person
    case personCircle
    case smilingFace
    case leaf
    case sun
    case moon
    case sparkles
    case bolt
    case heart
    case star
    case cloud

    ///
    /// @fcn        ProfileAvatarIcon.id
    /// @brief      Expose the icon token as its stable identity
    /// @details    Reuses the persisted raw value for identifiable icon choices
    ///
    /// @return     (String) icon identifier
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }                   /* Stable SwiftUI identity from the stored icon token */
}


// -------------------------------------- MARK: - Preferences ---------------------------------- //


///
/// Defines ordering choices for Today Focus entries
///
/// @section    Purpose
///     Selects the derived preview order without reordering canonical Day List content
///
enum TodayFocusOrder: String, Codable, CaseIterable
{
    case dayList, chronological

    ///
    /// @fcn        TodayFocusOrder.title
    /// @brief      Resolve title for TodayFocusOrder
    /// @details    Distinguishes Day list order from chronological order
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        self == .dayList ? "Day list order" : "Chronological"
    }
}


///
/// Carries a derived Today Focus preview entry
///
/// @section    Purpose
///     Pairs a canonical Card with its owning Day section heading without creating another
///     persisted record
///
struct TodayFocusEntry: Identifiable
{
    let card:      KanbanCard           /* Card under consideration */
    let sectionID: Int?                 /* Section ID               */
    let heading:   String?              /* Section heading text     */

    ///
    /// @fcn        TodayFocusEntry.id
    /// @brief      Identify TodayFocusEntry values
    /// @details    Returns `card.id`
    ///
    /// @return     (Int) id
    ///
    var id:        Int          /* Owner-local numeric ID */
    {
        card.id
    }

    ///
    /// @fcn        TodayFocusEntry.previewTime
    /// @brief      Date-only values do not claim a time; a timed start takes precedence over a
    ///             timed due date
    /// @details    Returns `Self.previewTime(for: card)`
    ///
    /// @return     ((date: Date, isStart: Bool)?) preview time when available
    ///
    var previewTime: (date: Date, isStart: Bool)?       /* Preview time */
    {
        Self.previewTime(for: card)
    }

    ///
    /// @fcn        TodayFocusEntry.previewTime(for:)
    /// @brief      Resolve preview time for TodayFocusEntry
    /// @details    Sets `start` and `due` before returning
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     ((date: Date, isStart: Bool)?) preview time when available
    ///
    static func previewTime(for card: KanbanCard) -> (date: Date, isStart: Bool)?
    {
        if let start = card.startDate, card.startDateKind != .date
        {
            return (start, true)
        }

        if let due = card.dueDate, card.dueDateKind != .date
        {
            return (due, false)
        }

        return nil
    }


    ///
    /// @fcn        TodayFocusEntry.previewTimeLabel
    /// @brief      Resolve preview time label for TodayFocusEntry
    /// @details    Uses `previewTime.map`
    ///
    /// @return     (String?) preview time label when available
    ///
    var previewTimeLabel: String?       /* Preview time label */
    {
        previewTime.map
        {
            $0.date.formatted(date: .omitted, time: .shortened)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "").lowercased()
        }
    }


    ///
    /// @fcn        TodayFocusEntry.scheduleLabel
    /// @brief      Schedule label for TodayFocusEntry
    /// @details    Uses `card.expectedWindow`, `window.label` and `card.startSchedule.isSet`
    ///
    /// @return     (String?) schedule label when available
    ///
    var scheduleLabel: String?          /* Schedule label */
    {
        if let window = card.expectedWindow { return "Expected · " + window.label(on: nil) }
        if card.startSchedule.isSet
        {
            return "Start · " + card.startDateLabel
        }

        if card.finishSchedule.isSet
        {
            return "Due · " + card.dueDateLabel
        }

        return nil
    }


    ///
    /// @fcn        TodayFocusEntry.isUpNext(at:calendar:)
    /// @brief      Check whether an entry has an applicable upcoming schedule
    /// @details    Treats time-only endpoints as the reference day's wall-clock times, date-only
    ///             ends as the full calendar day, and applies the current-time eligibility rules
    ///             without mutating the card
    ///
    /// @param[in]  now       Reference time used instead of an implicit clock read
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Bool) true when the entry has an applicable nonelapsed date or time schedule
    ///
    /// @note       Treat time-only schedules as today's wall clock and date-only ends as the full
    ///             day
    ///
    func isUpNext(at now: Date, calendar: Calendar) -> Bool
    {
        if let window = card.expectedWindow {
            return !card.isTitleChecked
                && calendar.compare(window.start, to: now, toGranularity: .day) != .orderedDescending
                && (now < window.finish || calendar.isDate(now, inSameDayAs: window.finish))
        }
        if card.hasWindow(on: now, calendar: calendar) { return true }

        ///
        /// @fcn        TodayFocusEntry.isUpNext.resolved(_:kind:end:)
        /// @brief      Resolve a schedule endpoint for Up Next matching
        /// @details    Anchors time-only values to the reference day and treats a date-only end as
        ///             the following calendar-day boundary; nil endpoints remain nil
        ///
        /// @param[in]  value  Optional schedule value; nil explicitly clears the endpoint
        /// @param[in]  kind   Date, review, or collection kind selecting this operation's behavior
        /// @param[in]  end    Whether this schedule endpoint is the inclusive date-only end of the
        ///                    day
        ///
        /// @return     (Date?) resolved endpoint or next-day date-only end boundary, or nil for an
        ///             absent endpoint
        ///
        func resolved(_ value: Date?, kind: CardDateKind, end: Bool) -> Date?
        {
            guard let value else
            {
                return nil
            }

            if kind == .time
            {
                let parts =                                                             /* Parsed value components */
                    calendar.dateComponents([.hour, .minute, .second], from: value)

                return calendar.date(
                    bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                    second: parts.second ?? 0, of: now)
            }

            if kind == .date
            {
                let start = calendar.startOfDay(for: value)     /* Range start */

                return end ? calendar.date(byAdding: .day, value: 1, to: start) : start
            }

            return value
        }


        let start  =                                                                            /* Range start            */
            resolved(card.startDate, kind: card.startDateKind, end: false)
        let finish =                                                                            /* Finish operation value */
            resolved(card.dueDate, kind: card.dueDateKind, end: true)
        let dayEnd =                                                                            /* Day end                */
            calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now

        if let start, start >= dayEnd
        {
            return false
        }

        if let finish
        {
            // Date-only finish is an exclusive next-midnight boundary
            let remains =                                                       /* Remains operation value */
                card.dueDateKind == .date ? finish > now : finish >= now

            guard remains else
            {
                return false
            }

            return start != nil || finish < dayEnd || (card.dueDateKind == .date && finish == dayEnd)
        }

        guard let start else
        {
            return false
        }

        if card.startDateKind == .date
        {
            return calendar.isDate(start, inSameDayAs: now)
        }

        return start >= now && start < dayEnd
    }


    ///
    /// @fcn        TodayFocusEntry.scheduleDate(on:calendar:)
    /// @brief      Resolve the preferred schedule date used for Focus ordering
    /// @details    Prefers startDate to dueDate, anchors time-only values to the represented day,
    ///             and normalizes date-only precision through the supplied calendar
    ///
    /// @param[in]  day       Calendar day represented by the result
    /// @param[in]  calendar  Calendar supplying local-day, time-zone, and week-boundary rules
    ///
    /// @return     (Date?) anchored schedule date used for ordering, or nil when no applicable
    ///             schedule exists
    ///
    func scheduleDate(on day: Date, calendar: Calendar) -> Date?
    {
        guard let value = card.startDate ?? card.dueDate else
        {
            return nil
        }

        let kind =                                                              /* Content kind discriminator */
            card.startDate == nil ? card.dueDateKind : card.startDateKind

        if kind == .time
        {
            let time =                                                          /* Local schedule time */
                calendar.dateComponents([.hour, .minute, .second], from: value)

            return calendar.date(
                bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                second: time.second ?? 0, of: day)
        }

        return kind.normalized(value, calendar: calendar)
    }
}


///
/// Selects the visual arrangement of importance stars
///
/// @section    Purpose
///     Persists Tucked or Fanned presentation independently of the owner's zero-through-five
///     importance level
///
enum ImportanceStarStyle: String, CaseIterable, Codable, Identifiable
{
    case tucked, fanned

    ///
    /// @fcn        ImportanceStarStyle.id
    /// @brief      Identify ImportanceStarStyle values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        ImportanceStarStyle.title
    /// @brief      Resolve title for ImportanceStarStyle
    /// @details    Names the tucked and fanned star arrangements
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        self == .tucked ? "Tucked" : "Fanned"
    }
}


///
/// Orders timed Day cards in their existing slots without crossing section boundaries
///
/// @section    Purpose
///     Shares a stable time-of-day policy between canonical Day Lists and the Focus projection.
///     Equal times and untimed cards retain their relative order; only active dated Lists change
///
enum DayListTimeOrder
{
    ///
    /// @fcn        DayListTimeOrder.displacesTimedDrop(_:ordered:movedCardID:)
    /// @brief      Identify a timed card whose requested slot is rejected by chronological ordering
    /// @details    Uses `proposed.firstIndex` and `ordered.firstIndex`
    ///
    /// @param[in]  proposed     Requested arrangement after a drop
    /// @param[in]  ordered      Arrangement after the Day time-order policy
    /// @param[in]  movedCardID  Released card identity
    ///
    /// @return     (Bool) true only when a timed card cannot retain its requested position
    ///
    static func displacesTimedDrop(_ proposed: [KanbanCard], ordered: [KanbanCard], movedCardID: Int) -> Bool
    {
        guard let index = proposed.firstIndex(where: { $0.id == movedCardID }),
              !proposed[index].isSectionDivider,
              time(for: proposed[index], on: .now, calendar: .current) != nil,
              let finalIndex = ordered.firstIndex(where: { $0.id == movedCardID }) else { return false }
        return index != finalIndex
    }


    ///
    /// @fcn        DayListTimeOrder.time(for:on:calendar:)
    /// @brief      Resolve a Card's timed start, or timed due value when no timed start exists
    /// @details    Date-only values are untimed. Anchoring clock components to one represented day
    ///             makes time-only and full date/time values comparable within a Day List
    ///
    /// @param[in]  card      Card whose explicit schedule precision determines eligibility
    /// @param[in]  day       Common day used to compare clock times
    /// @param[in]  calendar  Calendar supplying time-zone and daylight-saving rules
    ///
    /// @return     (Date?) anchored time, or nil for an untimed Card
    ///
    static func time(for card: KanbanCard, on day: Date, calendar: Calendar) -> Date?
    {
        guard let time = TodayFocusEntry.previewTime(for: card)?.date else
        {
            return nil
        }

        let components =                                                        /* Parsed value components */
            calendar.dateComponents([.hour, .minute, .second], from: time)

        return calendar.date(bySettingHour: components.hour ?? 0, minute: components.minute ?? 0,
            second: components.second ?? 0, of: day)
    }


    ///
    /// @fcn        DayListTimeOrder.cards(_:calendar:)
    /// @brief      Sort each existing section by time while keeping its divider in place
    /// @details    Stable timed ties preserve manual order. Untimed and date-only Cards retain
    ///             their manually chosen slots; no Card is removed or moved into another section
    ///
    /// @param[in]  cards     Complete canonical List contents, including section dividers
    /// @param[in]  calendar  Calendar used to interpret schedule clock components
    ///
    /// @return     ([KanbanCard]) stably ordered contents retaining all original Card values
    ///
    static func cards(_ cards: [KanbanCard], calendar: Calendar = .current) -> [KanbanCard]
    {
        guard cards.count > 1 else { return cards }
        let day = calendar.startOfDay(for: .now)
        var result = cards
        // Keep full Card values out of the sorting pipeline on the main thread.
        var timed: [(index: Int, time: Date)] = []
        var needsSort = false
        for index in 0...cards.endIndex
        {
            if index < cards.endIndex && !cards[index].isSectionDivider
            {
                if let clock = time(for: cards[index], on: day, calendar: calendar)
                {
                    if let previous = timed.last, previous.time > clock { needsSort = true }
                    timed.append((index, clock))
                }
                continue
            }

            // A divider or the end of the list closes this section.
            if needsSort
            {
                let ordered = timed.sorted {
                    $0.time == $1.time ? $0.index < $1.index : $0.time < $1.time
                }
                for slot in timed.indices
                {
                    result[timed[slot].index] = cards[ordered[slot].index]
                }
            }
            timed.removeAll(keepingCapacity: true)
            needsSort = false
        }
        return result
    }


    ///
    /// @fcn        DayListTimeOrder.lists(_:dayListIDs:calendar:)
    /// @brief      Apply time ordering exclusively to active date-associated Day Lists
    /// @details    Other Lists and archived contents retain their exact order and content
    ///
    /// @param[in]  lists       Complete workspace List snapshot
    /// @param[in]  dayListIDs  Identities mapped to real dates by the planning calendar
    /// @param[in]  calendar    Calendar used to interpret schedule clock components
    ///
    /// @return     ([KanbanList]) snapshot with eligible Day Lists normalized
    ///
    static func lists(_ lists: [KanbanList], dayListIDs: Set<Int>, calendar: Calendar) -> [KanbanList]
    {
        lists.map
        {
        list in
            guard dayListIDs.contains(list.id), !list.isArchived else
            {
                return list
            }

            let ordered = cards(list.cards, calendar: calendar)         /* Values in display order */

            guard ordered != list.cards else
            {
                return list
            }

            var updated = list          /* Edited value to publish */

            updated.cards = ordered

            return updated
        }
    }
}


///
/// Retains local planning and display preferences
///
/// @section    Purpose
///     Decodes compatible defaults for older profiles and keeps creation, focus, importance
///     styling, and corner-navigation choices separate from Card content
///
struct LocalProfilePreferences: Hashable, Codable
{
    var showsChecklistCompletedCount: Bool? = nil
    var defaultListID:                Int?                      /* Preferred Today list                                             */
    var usesReducedContent:           Bool                      /* Hide supporting copy                                             */
    var scrollsOverflowingTitles:     Bool                      /* Scrolls overflowing titles                                       */
    var importanceStarStyle:          ImportanceStarStyle       /* Importance star style                                            */
    var enablesLowerCornerBack:       Bool                      /* Enables lower corner back                                        */
    var usesLargeControls:            Bool                      /* Use taller key actions                                           */
    var randomizesNewCardHeaders:     Bool                      /* Randomizes new card headers                                      */
    var randomizesNewCardBackgrounds: Bool                      /* Randomizes new card backgrounds                                  */
    var showsDueDatesOnNewCards:      Bool                      /* Due Dates On New Cards visibility                                */
    var preferredMapsApp:             PreferredMapsApp          /* Preferred maps app                                               */
    var keepsDayListsInTimeOrder:     Bool                      /* Chronological Day List ordering                                  */
    var todayFocusOrder:              TodayFocusOrder           /* Today focus order                                                */
    var todayFocusGroupsBySection:    Bool                      /* Today focus groups by section                                    */
    var todayFocusIncludesUpNext:     Bool                      /* Today focus includes up next                                     */
    var todayFocusIncludesImportant:  Bool                      /* Today focus includes important                                   */
    var todayFocusIncludesBookmarked: Bool                      /* Today focus includes bookmarked                                  */
    var todayFocusHidesCompleted:     Bool                      /* Today focus hides completed                                      */
    var todayFocusItemCount:          Int                       /* Visible row capacity: zero expands all matches; otherwise 1...12 */
    var showsNavigationLabels:        Bool                      /* Show labels beneath navigation icons                             */


    ///
    /// Maps local planning and presentation preference keys
    ///
    /// @section    Purpose
    ///     Keep the Codable preference field names explicit
    ///
    private enum CodingKeys: String, CodingKey
    {
        case showsChecklistCompletedCount
        case defaultListID
        case usesReducedContent
        case scrollsOverflowingTitles
        case importanceStarStyle
        case enablesLowerCornerBack
        case usesLargeControls
        case randomizesNewCardHeaders, randomizesNewCardBackgrounds
        case showsDueDatesOnNewCards
        case preferredMapsApp
        case keepsDayListsInTimeOrder
        case todayFocusOrder, todayFocusGroupsBySection, todayFocusHidesCompleted
        case todayFocusIncludesImportant, todayFocusIncludesBookmarked, todayFocusIncludesUpNext
        case todayFocusItemCount
        case showsNavigationLabels
    }


    ///
    /// @fcn        LocalProfilePreferences.init(defaultListID:usesReducedContent:usesLargeControls:showsNavigationLabels:showsDueDatesOnNewCards:todayFocusItemCount:randomizesNewCardHeaders:randomizesNewCardBackgrounds:todayFocusOrder:todayFocusGroupsBySection:todayFocusHidesCompleted:todayFocusIncludesImportant:todayFocusIncludesBookmarked:todayFocusIncludesUpNext:scrollsOverflowingTitles:enablesLowerCornerBack:importanceStarStyle:keepsDayListsInTimeOrder:preferredMapsApp:showsChecklistCompletedCount:)
    /// @brief      Initialize local planning and presentation preferences
    /// @details    Defaults preserve the current Today experience until the user chooses otherwise
    ///
    /// @param[in]  defaultListID                 Optional preferred Board list for Today
    /// @param[in]  usesReducedContent            Whether supporting Today copy is hidden
    /// @param[in]  usesLargeControls             Whether primary Today controls use additional
    ///                                           height
    /// @param[in]  showsNavigationLabels         Whether primary navigation icons include text
    ///                                           labels
    /// @param[in]  showsDueDatesOnNewCards       Whether newly created Cards initially show
    ///                                           due-date badges
    /// @param[in]  todayFocusItemCount           Requested maximum number of entries in Today's
    ///                                           Focus preview
    /// @param[in]  randomizesNewCardHeaders      Whether new Cards receive a saved random header
    ///                                           color
    /// @param[in]  randomizesNewCardBackgrounds  Whether new Cards receive a saved random
    ///                                           background color
    /// @param[in]  todayFocusOrder               Selected ordering policy when automatic Day
    ///                                           ordering is disabled
    /// @param[in]  todayFocusGroupsBySection     Whether Focus entries retain their Day section
    ///                                           headings
    /// @param[in]  todayFocusHidesCompleted      Whether completed Cards are omitted from Today
    ///                                           Focus
    /// @param[in]  todayFocusIncludesImportant   Whether important Cards participate in the Focus
    ///                                           selection
    /// @param[in]  todayFocusIncludesBookmarked  Whether bookmarked Cards participate in the Focus
    ///                                           selection
    /// @param[in]  todayFocusIncludesUpNext      Whether upcoming Cards participate in the Focus
    ///                                           selection
    /// @param[in]  scrollsOverflowingTitles      Whether overflowing title and preview reading
    ///                                           behavior is enabled
    /// @param[in]  enablesLowerCornerBack        Whether the invisible lower-left Back shortcut is
    ///                                           enabled
    /// @param[in]  importanceStarStyle           Personal Tucked or Fanned importance presentation
    /// @param[in]  keepsDayListsInTimeOrder      Keep Day Lists and Focus timed-first; enabled by
    ///                                           default
    /// @param[in]  preferredMapsApp              Provider used when opening Card locations
    /// @param[in]  showsChecklistCompletedCount  Shows checklist completed count (Bool?)
    ///
    /// @return     (LocalProfilePreferences) configured personalization values
    ///
    /// @post       Stored values match the provided preference selections
    ///
    init(
        defaultListID:                Int?                = nil,
        usesReducedContent:           Bool                = false,
        usesLargeControls:            Bool                = false,
        showsNavigationLabels:        Bool                = true,
        showsDueDatesOnNewCards:      Bool                = true,
        todayFocusItemCount:          Int                 = 4,
        randomizesNewCardHeaders:     Bool                = false,
        randomizesNewCardBackgrounds: Bool                = false,
        todayFocusOrder:              TodayFocusOrder     = .dayList,
        todayFocusGroupsBySection:    Bool                = false,
        todayFocusHidesCompleted:     Bool                = true,
        todayFocusIncludesImportant:  Bool                = false,
        todayFocusIncludesBookmarked: Bool                = false,
        todayFocusIncludesUpNext:     Bool                = false,
        scrollsOverflowingTitles:     Bool                = true,
        enablesLowerCornerBack:       Bool                = true,
        importanceStarStyle:          ImportanceStarStyle = .tucked,
        keepsDayListsInTimeOrder:     Bool                = true,
        preferredMapsApp:             PreferredMapsApp    = .apple,
        showsChecklistCompletedCount: Bool? = nil
    )
    {
        self.showsChecklistCompletedCount = showsChecklistCompletedCount
        self.scrollsOverflowingTitles = scrollsOverflowingTitles
        self.enablesLowerCornerBack = enablesLowerCornerBack
        self.importanceStarStyle = importanceStarStyle
        self.todayFocusIncludesUpNext = todayFocusIncludesUpNext
        self.todayFocusIncludesImportant = todayFocusIncludesImportant
        self.todayFocusIncludesBookmarked = todayFocusIncludesBookmarked
        self.preferredMapsApp = preferredMapsApp
        self.keepsDayListsInTimeOrder = keepsDayListsInTimeOrder
        self.todayFocusOrder = todayFocusOrder
        self.todayFocusGroupsBySection = todayFocusGroupsBySection
        self.todayFocusHidesCompleted = todayFocusHidesCompleted
        self.defaultListID = defaultListID
        self.usesReducedContent = usesReducedContent
        self.usesLargeControls = usesLargeControls
        self.showsNavigationLabels = showsNavigationLabels
        self.showsDueDatesOnNewCards = showsDueDatesOnNewCards
        self.randomizesNewCardHeaders = randomizesNewCardHeaders
        self.randomizesNewCardBackgrounds = randomizesNewCardBackgrounds
        self.todayFocusItemCount = (0 ... 12).contains(todayFocusItemCount) ? todayFocusItemCount : 4
    }


    ///
    /// @fcn        LocalProfilePreferences.todayFocusEntries(in:on:calendar:importantCardIDs:bookmarkedCardIDs:)
    /// @brief      Select and order the complete set of matching Focus entries
    /// @details    Applies completion visibility and OR-combined filters while preserving section
    ///             context; the display row limit does not truncate this result set
    ///
    /// @param[in]  cards              Canonical card values in their current order
    /// @param[in]  day                Calendar day represented by the result
    /// @param[in]  calendar           Calendar supplying local-day, time-zone, and week-boundary
    ///                                rules
    /// @param[in]  importantCardIDs   Important-card identities within the represented owner
    /// @param[in]  bookmarkedCardIDs  Bookmarked-card identities within the represented owner
    ///
    /// @return     ([TodayFocusEntry]) all matching Focus entries with section context and the
    ///             configured ordering
    ///
    /// @note       Derive Focus without mutating Day order or interpreting the meaning of headings.
    ///             Section boundaries are captured before filtering; viewport capacity never
    ///             removes matches
    ///
    func todayFocusEntries(
        in cards:          [KanbanCard],
        on day:            Date     = .now,
        calendar:          Calendar = .current,
        importantCardIDs:  Set<Int> = [],
        bookmarkedCardIDs: Set<Int> = []
    ) -> [TodayFocusEntry]
    {
        var entries: [TodayFocusEntry] = []     /* Entries being processed */

        var sectionID: Int?     /* Section ID           */
        var heading: String?    /* Section heading text */

        let orderedCards = keepsDayListsInTimeOrder                     /* Follow the canonical Day arrangement */
            ? DayListTimeOrder.cards(cards, calendar: calendar) : cards

        for card in orderedCards
        {
            if card.isSectionDivider
            {
                if card.isSectionHeader
                {
                    sectionID = card.id
                    heading = card.visibleSectionHeading
                }
            }
            else if !card.isOutsideActivePlan
            && (!card.flexibleTimings.contains { $0.kind == .window } || card.hasWindow(on: day, calendar: calendar)
                || card.startDate != nil || card.dueDate != nil)
            && (!todayFocusHidesCompleted || !card.isTitleChecked)
            && ((!todayFocusIncludesImportant && !todayFocusIncludesBookmarked && !todayFocusIncludesUpNext)
                || (todayFocusIncludesUpNext
                    && TodayFocusEntry(card: card, sectionID: sectionID, heading: heading).isUpNext(
                        at: day, calendar: calendar))
                || (todayFocusIncludesImportant && importantCardIDs.contains(card.id))
                || (todayFocusIncludesBookmarked && bookmarkedCardIDs.contains(card.id)))
            {
                entries.append(TodayFocusEntry(card: card, sectionID: sectionID, heading: heading))
            }
        }

        if !keepsDayListsInTimeOrder && todayFocusOrder == .chronological
        {
            // Stable ties and undated items retain the user's original sequence
            let sectionOrder = Dictionary(      /* Section order */
                uniqueKeysWithValues:
                cards.enumerated().filter
                {
                    $0.element.isSectionHeader
                } .map
                {
                    ($0.element.id, $0.offset + 1)
                })

            entries = entries.enumerated().sorted
            {
                lhs, rhs in
                if todayFocusGroupsBySection
                {
                    let l = lhs.element.sectionID.flatMap       /* Mapped l values */
                    {
                        sectionOrder[$0]
                    }
                    ?? 0
                    let r = rhs.element.sectionID.flatMap       /* Mapped r values */
                    {
                        sectionOrder[$0]
                    }
                    ?? 0

                    if l != r
                    {
                        return l < r
                    }
                }

                let l = keepsDayListsInTimeOrder                                                /* L operation value */
                    ? DayListTimeOrder.time(for: lhs.element.card, on: day, calendar: calendar)
                    : lhs.element.scheduleDate(on: day, calendar: calendar)
                let r = keepsDayListsInTimeOrder                                                /* R operation value */
                    ? DayListTimeOrder.time(for: rhs.element.card, on: day, calendar: calendar)
                    : rhs.element.scheduleDate(on: day, calendar: calendar)

                switch (l, r)
                {
                case let (l?, r?) where l != r:
                    return l < r
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                default:
                    return lhs.offset < rhs.offset
                }
            } .map(\.element)
        }

        return entries
    }


    ///
    /// @fcn        LocalProfilePreferences.todayFocusItems(in:)
    /// @brief      Project Focus entries into their card values
    /// @details    Uses the shared Focus selection path for callers that do not need section
    ///             metadata
    ///
    /// @param[in]  cards  Canonical card values in their current order
    ///
    /// @return     ([KanbanCard]) cards selected by the shared Focus-entry projection
    ///
    func todayFocusItems(in cards: [KanbanCard]) -> [KanbanCard]
    {
        todayFocusEntries(in: cards).map(\.card)
    }


    ///
    /// @fcn        LocalProfilePreferences.init(from:)
    /// @brief      Decode profile preferences with defaults for newer fields
    /// @details    Preserves compatibility with saved preference snapshots that omit optional
    ///             values introduced by later app versions
    ///
    /// @param[in]  decoder  Source of the encoded preference values
    ///
    /// @return     (LocalProfilePreferences) decoded settings
    ///
    /// @throws     DecodingError when a present value cannot be decoded
    ///
    /// @post       Missing supported preference keys receive their declared defaults
    ///
    init(from decoder: Decoder) throws
    {
        let container = try decoder.container(keyedBy: CodingKeys.self)         /* Saved preference fields */

        self.init(
            defaultListID: try container.decodeIfPresent(Int.self, forKey: .defaultListID),
            usesReducedContent: try container.decodeIfPresent(Bool.self, forKey: .usesReducedContent) ?? false,
            usesLargeControls: try container.decodeIfPresent(Bool.self, forKey: .usesLargeControls) ?? false,
            showsNavigationLabels: try container.decodeIfPresent(Bool.self, forKey: .showsNavigationLabels) ?? true,
            showsDueDatesOnNewCards: try container.decodeIfPresent(Bool.self, forKey: .showsDueDatesOnNewCards) ?? true,
            todayFocusItemCount: try container.decodeIfPresent(Int.self, forKey: .todayFocusItemCount) ?? 4,
            randomizesNewCardHeaders: try container.decodeIfPresent(Bool.self, forKey: .randomizesNewCardHeaders)
            ?? false,
            randomizesNewCardBackgrounds: try container.decodeIfPresent(
                Bool.self, forKey: .randomizesNewCardBackgrounds) ?? false,
            todayFocusOrder: try container.decodeIfPresent(TodayFocusOrder.self, forKey: .todayFocusOrder) ?? .dayList,
            todayFocusGroupsBySection: try container.decodeIfPresent(Bool.self, forKey: .todayFocusGroupsBySection)
            ?? false,
            todayFocusHidesCompleted: try container.decodeIfPresent(Bool.self, forKey: .todayFocusHidesCompleted)
            ?? true,
            todayFocusIncludesImportant: try container.decodeIfPresent(Bool.self, forKey: .todayFocusIncludesImportant)
            ?? false,
            todayFocusIncludesBookmarked: try container.decodeIfPresent(
                Bool.self, forKey: .todayFocusIncludesBookmarked) ?? false,
            todayFocusIncludesUpNext: try container.decodeIfPresent(Bool.self, forKey: .todayFocusIncludesUpNext)
            ?? false,
            scrollsOverflowingTitles: try container.decodeIfPresent(Bool.self, forKey: .scrollsOverflowingTitles)
            ?? true,
            enablesLowerCornerBack: try container.decodeIfPresent(Bool.self, forKey: .enablesLowerCornerBack) ?? true,
            importanceStarStyle: try container.decodeIfPresent(ImportanceStarStyle.self, forKey: .importanceStarStyle)
            ?? .tucked,
            keepsDayListsInTimeOrder: try container.decodeIfPresent(Bool.self, forKey: .keepsDayListsInTimeOrder)
            ?? true,
            preferredMapsApp: try container.decodeIfPresent(PreferredMapsApp.self, forKey: .preferredMapsApp) ?? .apple,
            showsChecklistCompletedCount: try container.decodeIfPresent(Bool.self, forKey: .showsChecklistCompletedCount)
        )
    }
}


// -------------------------------------- MARK: - Local Profile -------------------------------- //


///
/// Represents one local-only Plenact identity on the current installation
///
/// @section    Purpose
///     Provide avatar, profile information, and personalization without credentials, accounts,
///     network access, or ownership changes to existing Board data
///
struct LocalProfile: Identifiable, Hashable, Codable
{
    let id:                    UUID                             /* Stable local profile ID                         */
    let createdAt:             Date                             /* Profile creation date                           */
    var displayName:           String                           /* User-facing name                                */
    var personalDirection: ProfilePersonalDirection? = nil
    var savedPlaces: [SavedPlace]? = nil
    var email:                 String                           /* Optional local email                            */
    var context:               String                           /* Optional planning role                          */
    var avatarColor:           ProfileColor                     /* Avatar background color                         */
    var avatarIcon:            ProfileAvatarIcon                /* Avatar icon token                               */
    var avatarForegroundColor: ProfileColor                     /* Icon and initials color                         */
    var avatarPhotoFileName:   String?                          /* Filename for the separately stored avatar photo */
    var preferences:           LocalProfilePreferences          /* Local personalization                           */


    ///
    /// Maps the local profile properties used in saved snapshots
    ///
    /// @section    Purpose
    ///     Keep the Codable profile field names explicit
    ///
    private enum CodingKeys: String, CodingKey
    {
        case personalDirection
        case savedPlaces
        case id
        case createdAt
        case displayName
        case email
        case context
        case avatarColor
        case avatarIcon
        case avatarForegroundColor
        case avatarPhotoFileName
        case preferences
    }


    ///
    /// @fcn        LocalProfile.init(from:)
    /// @brief      Decode a local profile snapshot
    /// @details    Restores stable identity and local fields while applying defaults for avatar
    ///             properties absent from older profile data
    ///
    /// @param[in]  decoder  Source of the encoded profile
    ///
    /// @return     (LocalProfile) decoded local profile
    ///
    /// @throws     DecodingError when required profile values cannot be decoded
    ///
    /// @post       Missing optional avatar values receive the current profile defaults
    ///
    init(from decoder: Decoder) throws
    {
        let container = try decoder.container(keyedBy: CodingKeys.self)         /* Keyed local-profile decoder */

        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            createdAt: try container.decode(Date.self, forKey: .createdAt),
            displayName: try container.decode(String.self, forKey: .displayName),
            email: try container.decode(String.self, forKey: .email),
            context: try container.decode(String.self, forKey: .context),
            avatarColor: try container.decode(ProfileColor.self, forKey: .avatarColor),
            avatarIcon: try container.decodeIfPresent(ProfileAvatarIcon.self, forKey: .avatarIcon) ?? .initials,
            avatarForegroundColor: try container.decodeIfPresent(ProfileColor.self, forKey: .avatarForegroundColor)
            ?? .white,
            avatarPhotoFileName: try container.decodeIfPresent(String.self, forKey: .avatarPhotoFileName),
            preferences: try container.decode(LocalProfilePreferences.self, forKey: .preferences),
            personalDirection: try container.decodeIfPresent(ProfilePersonalDirection.self, forKey: .personalDirection),
            savedPlaces: try container.decodeIfPresent([SavedPlace].self, forKey: .savedPlaces)
        )
    }


    ///
    /// @fcn        LocalProfile.initials
    /// @brief      Build compact avatar initials from the display name
    /// @details    Uses at most the first two non-empty name components and falls back to P
    ///
    /// @return     (String) one or two uppercase avatar characters
    ///
    /// @pre        displayName contains the name text to summarize
    /// @post       Profile data remains unchanged
    ///
    var initials: String                                                        /* Local profile initials */
    {                                                                           /* Avatar text            */
        let components = displayName.split(whereSeparator: \.isWhitespace)      /* Name components */
        let characters = components.prefix(2).compactMap(\.first)               /* Initial letters */
        let initials   = String(characters).uppercased()                        /* Avatar initials */

        return initials.isEmpty ? "P" : initials
    }


    ///
    /// @fcn        LocalProfile.init(id:createdAt:displayName:email:context:avatarColor:avatarIcon:avatarForegroundColor:avatarPhotoFileName:preferences:personalDirection:savedPlaces:)
    /// @brief      Initialize a local Plenact profile
    /// @details    Stores user-entered identity and settings without authentication secrets
    ///
    /// @param[in]  id                     Stable local profile identifier
    /// @param[in]  createdAt              Profile creation timestamp
    /// @param[in]  displayName            User-facing display name
    /// @param[in]  email                  Optional locally stored email text
    /// @param[in]  context                Optional role or planning context
    /// @param[in]  avatarColor            Selected avatar background color
    /// @param[in]  avatarIcon             Selected avatar icon token
    /// @param[in]  avatarForegroundColor  Selected initials and icon foreground token
    /// @param[in]  avatarPhotoFileName    Filename of the separately stored avatar photo
    /// @param[in]  preferences            Local planning and presentation settings
    /// @param[in]  personalDirection      Personal direction (ProfilePersonalDirection?)
    /// @param[in]  savedPlaces            Saved places ([SavedPlace]?)
    ///
    /// @return     (LocalProfile) configured local identity
    ///
    /// @post       Stored values match the supplied profile fields
    ///
    init(
        id:                    UUID                    = UUID(),
        createdAt:             Date                    = .now,
        displayName:           String                  = "",
        email:                 String                  = "",
        context:               String                  = "",
        avatarColor:           ProfileColor            = .teal,
        avatarIcon:            ProfileAvatarIcon       = .initials,
        avatarForegroundColor: ProfileColor            = .white,
        avatarPhotoFileName:   String?                 = nil,
        preferences:           LocalProfilePreferences = LocalProfilePreferences(),
        personalDirection:     ProfilePersonalDirection? = nil,
        savedPlaces:           [SavedPlace]? = nil
    )
    {
        let direction = personalDirection?.normalized()
        self.personalDirection = direction?.isEmpty == false ? direction : nil
        self.savedPlaces = savedPlaces?.isEmpty == false ? savedPlaces : nil
        self.id = id
        self.createdAt = createdAt
        self.displayName = displayName
        self.email = email
        self.context = context
        self.avatarColor = avatarColor
        self.avatarIcon = avatarIcon
        self.avatarForegroundColor = avatarForegroundColor
        self.avatarPhotoFileName = avatarPhotoFileName
        self.preferences = preferences
    }
}


///
/// Day drop reschedule
///
/// @section    Purpose
///     Retain an uncommitted timed drop and build a conflict-checked rescheduling snapshot
///
struct DayDropReschedule: Identifiable
{
    let id = UUID()
    let ownerID: UUID
    let listID: Int
    let day: Date
    let original: KanbanCard
    let sourceIDs: [Int]
    let canonicalSourceIDs: [Int]
    let proposedIDs: [Int]
    let calendar: Calendar
    let suggestedTime: Date?
    var removingTimes = false
    var originListID: Int?

    // Stage a cross-list drop against a copy, never moving the live item before approval.

    ///
    /// @fcn        DayDropReschedule.stagingMove(in:)
    /// @brief      Resolve staging move for DayDropReschedule
    /// @details    Uses `week.collection.lists.contains` and `BoardCardMovement.move`
    ///
    /// @param[in]  week  Week (DatedPlanningWeek)
    ///
    /// @return     (DatedPlanningWeek?) staging move when available
    ///
    func stagingMove(in week: DatedPlanningWeek) -> DatedPlanningWeek?
    {
        guard let originListID else { return week }
        var staged = week
        guard week.id == ownerID,
              week.collection.lists.contains(where: { $0.id == originListID && $0.cards.contains { $0.id == original.id } }),
              (try? BoardCardMovement.move(original.id, to: listID, in: &staged.collection.lists)) == true
        else { return nil }
        return staged
    }


    let initialStart: Date
    let initialFinish: Date

    ///
    /// @fcn        DayDropReschedule.init(source:proposed:movedCardID:ownerID:listID:day:calendar:)
    /// @brief      Capture only an unlocked timed drop displaced by the enabled chronological
    ///             policy
    /// @details    Sets `ownerID`, `listID`, `day` and `original` during construction
    ///
    /// @param[in]  source       Source ([KanbanCard])
    /// @param[in]  proposed     Proposed ([KanbanCard])
    /// @param[in]  movedCardID  Moved card ID (Int)
    /// @param[in]  ownerID      Owner ID (UUID)
    /// @param[in]  listID       List ID (Int)
    /// @param[in]  day          Planning day to use
    /// @param[in]  calendar     Calendar used for local date calculations
    ///
    /// @return     (DayDropReschedule?) A pending draft, or nil for an ordinary, locked, untimed,
    ///             or invalid drop
    ///
    init?(source: [KanbanCard], proposed: [KanbanCard], movedCardID: Int,
          ownerID: UUID, listID: Int, day: Date, calendar: Calendar)
    {
        let ordered = DayListTimeOrder.cards(proposed, calendar: calendar)
        guard Set(source.map(\.id)).count == source.count,
              Set(source.map(\.id)) == Set(proposed.map(\.id)), source.count == proposed.count,
              let card = source.first(where: { $0.id == movedCardID }),
              !card.isEditingLocked, !card.isSectionDivider,
              DayListTimeOrder.displacesTimedDrop(
                proposed, ordered: ordered, movedCardID: movedCardID)
        else { return nil }
        self.ownerID = ownerID
        self.listID = listID
        self.day = calendar.startOfDay(for: day)
        self.original = card
        self.sourceIDs = source.map(\.id)
        self.canonicalSourceIDs = DayListTimeOrder.cards(source, calendar: calendar).map(\.id)
        self.proposedIDs = proposed.map(\.id)
        self.calendar = calendar
        let suggestion = Self.suggestion(in: proposed, movedCardID: movedCardID,
                                         day: day, calendar: calendar)
        suggestedTime = suggestion
        let clock = DayListTimeOrder.time(for: card, on: day, calendar: calendar) ?? day
        let start = suggestion ?? clock
        if card.startDate != nil, card.startDateKind.includesTime
        {
            initialStart = start
            if let duration = Self.duration(of: card, day: day, calendar: calendar)
            {
                initialFinish = start.addingTimeInterval(duration)
            }
            else { initialFinish = start.addingTimeInterval(3600) }
        }
        else
        {
            initialFinish = suggestion ?? clock
            initialStart = initialFinish.addingTimeInterval(-3600)
        }
    }


    ///
    /// @fcn        DayDropReschedule.matches(representedDay:listID:)
    /// @brief      Compare Day identity using the planning calendar, not redraw-dependent
    ///             timestamps
    /// @details    Uses `calendar.isDate`
    ///
    /// @param[in]  representedDay  Date supplied by the current Day presentation
    /// @param[in]  listID          Owner-local List identity currently displayed
    ///
    /// @return     (Bool) True for the same local day and List, even when their clock components
    ///             differ
    ///
    func matches(representedDay: Date?, listID: Int) -> Bool
    {
        guard let representedDay, listID == self.listID else { return false }
        return calendar.isDate(representedDay, inSameDayAs: day)
    }


    ///
    /// @fcn        DayDropReschedule.duration(of:day:calendar:)
    /// @brief      Compare mixed time-only endpoints on a shared day before preserving elapsed
    ///             duration
    /// @details    Uses `to.timeIntervalSince`
    ///
    /// @param[in]  card      Card to process
    /// @param[in]  day       Planning day to use
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (TimeInterval?) Positive timed duration, or nil when a full valid timed pair is
    ///             unavailable
    ///
    private static func duration(
        of card: KanbanCard, day: Date, calendar: Calendar
    ) -> TimeInterval?
    {
        guard let start = card.startDate, let finish = card.dueDate,
              card.startDateKind.includesTime, card.dueDateKind.includesTime else { return nil }
        let commonDay = card.startDateKind.includesDate ? start
            : (card.dueDateKind.includesDate ? finish : day)
        let from = card.startDateKind == .time
            ? anchor(start, on: commonDay, calendar: calendar) : start
        let to = card.dueDateKind == .time
            ? anchor(finish, on: commonDay, calendar: calendar) : finish
        guard let from, let to, to > from else { return nil }
        return to.timeIntervalSince(from)
    }


    ///
    /// @fcn        DayDropReschedule.anchor(_:on:calendar:)
    /// @brief      Put a time-only endpoint on the shared civil day without retaining its storage
    ///             date
    /// @details    Uses `calendar.dateComponents` and `calendar.date`
    ///
    /// @param[in]  value     Input value
    /// @param[in]  day       Planning day to use
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Date?) Anchored clock value, or nil if the calendar cannot construct it
    ///
    private static func anchor(_ value: Date, on day: Date, calendar: Calendar) -> Date?
    {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: value)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                             second: parts.second ?? 0, of: day)
    }


    ///
    /// @fcn        DayDropReschedule.suggestion(in:movedCardID:day:calendar:)
    /// @brief      Suggest a five-minute time between neighboring timed items within the target
    ///             section
    /// @details    Uses `proposed.firstIndex`, `proposed.dropFirst` and `calendar.startOfDay`
    ///
    /// @param[in]  proposed     Proposed ([KanbanCard])
    /// @param[in]  movedCardID  Moved card ID (Int)
    /// @param[in]  day          Planning day to use
    /// @param[in]  calendar     Calendar used for local date calculations
    ///
    /// @return     (Date?) A same-day suggestion, or nil when the neighboring clocks do not permit
    ///             one
    ///
    private static func suggestion(in proposed: [KanbanCard], movedCardID: Int,
                                   day: Date, calendar: Calendar) -> Date?
    {
        guard let index = proposed.firstIndex(where: { $0.id == movedCardID }) else { return nil }
        let before = proposed[..<index].reversed().prefix { !$0.isSectionDivider }
        let after = proposed.dropFirst(index + 1).prefix { !$0.isSectionDivider }
        let moving = proposed[index]
        let length = duration(of: moving, day: day, calendar: calendar) ?? 0
        let midnight = calendar.startOfDay(for: day)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: midnight) else { return nil }
        let prior = before.compactMap { card -> Date? in
            guard let start = DayListTimeOrder.time(for: card, on: day, calendar: calendar) else { return nil }
            // An expected arrival is a sorting anchor, not a reservation of the full interval.
            if card.expectedWindow != nil { return start }
            return start.addingTimeInterval(max(300, duration(of: card, day: day, calendar: calendar) ?? 0))
        }.max()
        let next = after.compactMap { DayListTimeOrder.time(for: $0, on: day, calendar: calendar) }.min()
        guard prior != nil || next != nil else { return nil }
        let lower = prior ?? midnight
        let upper = (next ?? tomorrow).addingTimeInterval(-max(300, length))
        guard lower <= upper else { return nil }
        let minute = calendar.component(.minute, from: lower)
        guard var slot = calendar.dateInterval(of: .minute, for: lower)?.start else { return nil }
        slot = slot.addingTimeInterval(Double((5 - minute % 5) % 5) * 60)
        if slot < lower { slot = slot.addingTimeInterval(300) }
        // A separate section can still occupy the same clock interval.
        let occupied = proposed.compactMap { card -> DateInterval? in
            guard card.id != movedCardID, !card.isSectionDivider, card.expectedWindow == nil,
                  let clock = DayListTimeOrder.time(for: card, on: day, calendar: calendar) else { return nil }
            return DateInterval(start: clock, duration: max(300, duration(of: card, day: day, calendar: calendar) ?? 0))
        }
        if prior == nil
        {
            slot = slot.addingTimeInterval(floor(upper.timeIntervalSince(slot) / 300) * 300)
        }
        while slot >= lower && slot <= upper
        {
            let end = slot.addingTimeInterval(max(300, length))
            if !occupied.contains(where: { $0.start < end && slot < $0.end }) { return slot }
            slot = slot.addingTimeInterval(prior == nil ? -300 : 300)
        }
        return nil
    }


    ///
    /// @fcn        DayDropReschedule.updatedCard(start:finish:base:)
    /// @brief      Apply selected timed endpoints while retaining untouched date-only metadata
    /// @details    Requires `start == nil, finish == nil` before continuing
    ///
    /// @param[in]  start   Start (Date?)
    /// @param[in]  finish  Finish (Date?)
    /// @param[in]  base    Base (KanbanCard?)
    ///
    /// @return     (KanbanCard?) Updated Card, or nil when both times are removed or endpoint
    ///             ordering is invalid
    ///
    func updatedCard(
        start: Date?, finish: Date?, base: KanbanCard? = nil
    ) -> KanbanCard?
    {
        var card = base ?? original
        if removingTimes
        {
            guard start == nil, finish == nil else { return nil }
            if let value = card.startDate, card.startDateKind.includesTime
            {
                card.startDate = card.startDateKind == .time || originListID != nil
                    ? day : calendar.startOfDay(for: value)
                card.startDateKind = .date
            }
            if let value = card.dueDate, card.dueDateKind.includesTime
            {
                card.dueDate = card.dueDateKind == .time || originListID != nil
                    ? day : calendar.startOfDay(for: value)
                card.dueDateKind = .date
            }
            card.startSchedule.intent.expected = nil
            // Retain offsets for later reuse without reviving a former date-only clock.
            card.planReminder?.dateOnlyTimeMinutes = nil
            return CardScheduleRules.isValid(card, calendar: calendar) ? card : nil
        }
        guard start != nil || finish != nil else { return nil }
        if let start { card.startDate = start; card.startDateKind = .dateAndTime }
        else if card.startDateKind.includesTime { card.startDate = nil }
        if let finish { card.dueDate = finish; card.dueDateKind = .dateAndTime }
        else if card.dueDateKind.includesTime { card.dueDate = nil }
        if card.expectedWindow == nil { card.startSchedule.intent.expected = nil }
        guard CardScheduleRules.isValid(card, calendar: calendar) else { return nil }
        return card
    }


    ///
    /// Failure for DayDropReschedule
    ///
    /// @section    Purpose
    ///     Explain rejected rescheduling without exposing private Card content or storage paths
    ///
    enum Failure: LocalizedError, Equatable
    {
        case owner, destination, order, schedule, invalidTimes, rejectedSave

        ///
        /// @fcn        DayDropReschedule.Failure.errorDescription
        /// @brief      Describe the failure to the user
        /// @details    Maps each case to its error description, including `owner`, `destination`
        ///             and `order`
        ///
        /// @return     (String?) error description when available
        ///
        var errorDescription: String?
        {
            switch self
            {
            case .owner:
                "This Week is no longer available. Cancel and reopen the Day"
            case .destination:
                "This Day List changed or is no longer available. Cancel and try the drop again"
            case .order:
                "Cards in this List changed while rescheduling. Cancel and try the drop again"
            case .schedule:
                "This item's schedule or editing permission changed. Cancel and reopen it"
            case .invalidTimes:
                "Keep at least one time and choose a valid Start and Finish range"
            case .rejectedSave:
                "The Week could not be saved. Your draft is retained; try Reschedule again"
            }
        }
    }

    ///
    /// @fcn        DayDropReschedule.validationFailure(in:start:finish:)
    /// @brief      Validate the live owner, List, and schedule while retaining unrelated metadata
    /// @details    Requires `current.id == ownerID` before continuing
    ///
    /// @param[in]  current  Current (DatedPlanningWeek)
    /// @param[in]  start    Start (Date?)
    /// @param[in]  finish   Finish (Date?)
    ///
    /// @return     (Failure?) Specific rejection reason, or nil when the reschedule can be
    ///             submitted
    ///
    func validationFailure(in current: DatedPlanningWeek, start: Date?, finish: Date?) -> Failure?
    {
        guard current.id == ownerID else { return .owner }
        guard current.dayListIDs[PlanningDate.key(day, calendar: calendar)] == listID,
              let list = current.collection.lists.first(where:
                { $0.id == listID && !$0.isArchived }) else { return .destination }
        return contentFailure(in: list.cards, start: start, finish: finish)
    }


    ///
    /// @fcn        DayDropReschedule.contentFailure(in:start:finish:)
    /// @brief      Check ordering and endpoints while allowing unrelated history and appearance
    ///             edits
    /// @details    Requires `ids == sourceIDs || ids == canonicalSourceIDs` before continuing
    ///
    /// @param[in]  current  Current ([KanbanCard])
    /// @param[in]  start    Start (Date?)
    /// @param[in]  finish   Finish (Date?)
    ///
    /// @return     (Failure?) Conflict reason, or nil when the live Card can receive the new times
    ///             safely
    ///
    private func contentFailure(in current: [KanbanCard], start: Date?, finish: Date?) -> Failure?
    {
        let ids = current.map(\.id)
        guard ids == sourceIDs || ids == canonicalSourceIDs else { return .order }
        guard let card = current.first(where: { $0.id == original.id }),
              card.createdAt == original.createdAt, card.isTitleChecked == original.isTitleChecked, !card.isEditingLocked, !card.isSectionDivider,
              card.startDate == original.startDate, card.startDateKind == original.startDateKind,
              card.dueDate == original.dueDate, card.dueDateKind == original.dueDateKind
        else { return .schedule }
        if let suggestedTime, (start ?? finish) == suggestedTime
        {
            let lookup = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
            let proposed = proposedIDs.compactMap { lookup[$0] }
            guard Self.suggestion(in: proposed, movedCardID: original.id, day: day, calendar: calendar) == suggestedTime
            else { return .order }
        }
        guard updatedCard(start: start, finish: finish, base: card) != nil
        else { return .invalidTimes }
        return nil
    }


    ///
    /// @fcn        DayDropReschedule.saving(in:start:finish:save:)
    /// @brief      Validate the live Week owner and publish a candidate only after its save is
    ///             accepted
    /// @details    Uses `current.collection.lists.firstIndex`
    ///
    /// @param[in]  current  Current (DatedPlanningWeek)
    /// @param[in]  start    Start (Date?)
    /// @param[in]  finish   Finish (Date?)
    /// @param[in]  save     Callback for save
    ///
    /// @return     (DatedPlanningWeek?) Saved Week snapshot, or nil on stale identity, invalid
    ///             endpoints, or rejected save
    ///
    func saving(in current: DatedPlanningWeek, start: Date?, finish: Date?,
                save: (DatedPlanningWeek) -> Bool) -> DatedPlanningWeek?
    {
        guard validationFailure(in: current, start: start, finish: finish) == nil,
              let index = current.collection.lists.firstIndex(where: { $0.id == listID }),
              let updated = applying(to: current.collection.lists[index].cards,
                                     start: start, finish: finish) else { return nil }
        var candidate = current
        candidate.collection.lists[index].cards = updated
        return save(candidate) ? candidate : nil
    }


    ///
    /// @fcn        DayDropReschedule.applying(to:start:finish:)
    /// @brief      Merge the proposed placement with live content, then sort only within each
    ///             section
    /// @details    Uses `current.first`, `current.map` and `proposedIDs.compactMap`
    ///
    /// @param[in]  current  Current ([KanbanCard])
    /// @param[in]  start    Start (Date?)
    /// @param[in]  finish   Finish (Date?)
    ///
    /// @return     ([KanbanCard]?) Updated List contents, or nil if identity, schedule, or List
    ///             order conflicts
    ///
    func applying(to current: [KanbanCard], start: Date?, finish: Date?) -> [KanbanCard]?
    {
        guard contentFailure(in: current, start: start, finish: finish) == nil,
              let live = current.first(where: { $0.id == original.id }),
              let updated = updatedCard(start: start, finish: finish, base: live)
        else { return nil }
        let lookup = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        var result = proposedIDs.compactMap { id in
            id == original.id ? updated.recordingEdits(from: live) : lookup[id]
        }
        result = DayListTimeOrder.cards(result, calendar: calendar)
        DaySections.reveal(original.id, in: &result)
        return result
    }
}
