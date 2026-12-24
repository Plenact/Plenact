// -------------------------------------------------------------------------------------------------
// @file       AppearanceModels.swift
// @brief      Persisted appearance choices and inheritance policy
// @details    Defines Board, List, and item overrides separately from content identity, including
//             creation-only defaults and capture text colors
//
// -------------------------------------------------------------------------------------------------
import Foundation
import UIKit
import ImageIO


///
/// Defines persisted item accent choices
///
/// @section    Purpose
///     Keeps a compact, Codable palette identity that presentation extensions resolve into standard
///     and header colors
///
enum ItemAccent: String, CaseIterable, Codable, Sendable
{
    case teal, blue, purple, rose, orange, green, coral, graphite
}


///
/// Defines persisted muted List surface tints
///
/// @section    Purpose
///     Provides stable cases, identities, and user-facing labels, including the inherited default
///     tint
///
enum KanbanListTint: String, CaseIterable, Identifiable, Codable, Sendable
{
    case neutral, blue, green, orange, red

    ///
    /// @fcn        KanbanListTint.id
    /// @brief      Identify KanbanListTint values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String                              /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        KanbanListTint.title
    /// @brief      Resolve title for KanbanListTint
    /// @details    Shows Default for the neutral tint and capitalizes the remaining color names
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        self == .neutral ? "Default" : rawValue.capitalized
    }
}


///
/// Defines Board-wide Card detail defaults
///
/// @section    Purpose
///     Keeps compact or detailed Board presentation separate from explicit List-level overrides
///
enum BoardCardDetail: String, Codable, CaseIterable, Identifiable, Sendable
{
    case compact, detailed

    ///
    /// @fcn        BoardCardDetail.id
    /// @brief      Identify BoardCardDetail values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String              /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        BoardCardDetail.title
    /// @brief      Resolve title for BoardCardDetail
    /// @details    Returns `rawValue.capitalized`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        rawValue.capitalized
    }
}


///
/// Defines built-in collection background choices
///
/// @section    Purpose
///     Identifies procedural, bundled photographic, custom-photo, and plain backgrounds
///     independently of rendering code
///
enum CollectionBackgroundPreset: String, Codable, CaseIterable, Identifiable, Sendable
{
    case linen, sage, ocean, plum, sandstone, midnight, photo, tabletop, forestPath, sunlitWall, brew, plain

    ///
    /// @fcn        CollectionBackgroundPreset.id
    /// @brief      Identify CollectionBackgroundPreset values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        CollectionBackgroundPreset.title
    /// @brief      Resolve title for CollectionBackgroundPreset
    /// @details    Maps each case to its title, including `linen`, `sage` and `ocean`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        switch self
        {
        case .linen:
                    "Warm linen"
        case .sage:
                    "Garden sage"
        case .ocean:
                    "Ocean blue"
        case .plum:
                    "Evening plum"
        case .sandstone:
                    "Sandstone"
        case .midnight:
                    "Midnight"
        case .photo:
                    "Your photo"
        case .tabletop:
                    "Ready for today"
        case .forestPath:
                    "The path ahead"
        case .brew:
                    "Whenever You’re Ready"
        case .sunlitWall:
                    "Light through the day"
        case .plain:
                    "Plain"
        }
    }
}


///
/// Retains a collection background selection
///
/// @section    Purpose
///     Pairs a preset with an optional photo filename and resolves built-in List defaults without
///     copying attachment data
///
struct CollectionBackground: Hashable, Codable, Sendable
{
    var preset:        CollectionBackgroundPreset       /* Selected appearance preset */
    var photoFileName: String? = nil                    /* Photo file name            */


    ///
    /// @fcn        CollectionBackground.defaultListBackground(for:overriding:)
    /// @brief      Resolve the built-in background for a special list
    /// @details    Uses an explicit override when supplied and otherwise chooses the tutorial
    ///             background associated with the list title
    ///
    /// @param[in]  title       Display title or proposed title text
    /// @param[in]  overriding  Explicit background override to prefer over the built-in choice
    ///
    /// @return     (CollectionBackground?) explicit or recognized built-in background, or nil for
    ///             an ordinary list
    ///
    static func defaultListBackground(for title: String, overriding: CollectionBackground? = nil)
    -> CollectionBackground?
    {
        if let overriding
        {
            return overriding
        }

        switch title
        {
        case "On the Table":
            return CollectionBackground(preset: .tabletop)
        case "In the Queue":
            return CollectionBackground(preset: .forestPath)
        case BrewSpace.title:
            return CollectionBackground(preset: .brew)
        case "Scheduled":
            return CollectionBackground(preset: .sunlitWall)
        default:
            return nil
        }
    }


    ///
    /// @fcn        CollectionBackground.isAllowed(collectionID:datedWeekIDs:isDatedView:)
    /// @brief      Check whether collection-level imagery is available
    /// @details    Separates ordinary personal collections from dated-week and dated-view contexts
    ///             before permitting a collection background
    ///
    /// @param[in]  collectionID  UUID of the collection owning the referenced content
    /// @param[in]  datedWeekIDs  Known calendar-week owner identities
    /// @param[in]  isDatedView   Whether the current interface represents a calendar day or week
    ///
    /// @return     (Bool) true for a known personal owner outside dated-week and dated-view
    ///             contexts
    ///
    static func isAllowed(collectionID: UUID?, datedWeekIDs: Set<UUID>, isDatedView: Bool) -> Bool
    {
        guard let collectionID, !isDatedView else
        {
            return false
        }

        return !datedWeekIDs.contains(collectionID)
    }
}


///
/// Retains Board-wide appearance defaults
///
/// @section    Purpose
///     Stores optional banner, List, Card, background, and text-color overrides; individual Lists
///     and items can retain more specific choices
///
struct BoardAppearance: Hashable, Codable, Sendable
{
    static let weekStorageKey                       =           /* Week storage key                                   */
        "Plenact.WeekAppearance.v1"
    var bannerBackground:     ItemAccent?           = nil       /* Banner background                                  */
    var listBackground:       KanbanListTint?       = nil       /* List background                                    */
    var cardBackground:       KanbanListTint?       = nil       /* Card background                                    */
    var cardDetail:           BoardCardDetail?      = nil       /* Card detail                                        */
    var collectionBackground: CollectionBackground? = nil       /* Collection background                              */
    var cardTitleColor:       ListPreviewTextColor? = nil       /* Card title color                                   */
    var cardTextColor:        ListPreviewTextColor? = nil       /* Card text color                                    */
    var addItemTextColor:     ProfileColor?         = nil       /* Add item text color                                */
    var studioSurface:       StudioSurface?         = nil       /* Studio surface                                     */
    var studioCardSurface:   StudioSurface?         = nil       /* Studio card surface                                */
    var subtitleItalic:      Bool?                  = nil       /* Board default; missing preserves regular subtitles */


    ///
    /// @fcn        BoardAppearance.resolvedSubtitleItalic(card:list:)
    /// @brief      Resolve subtitle styling from the most specific owner override
    /// @details    Explicit false restores regular type even when an ancestor uses italics. Missing
    ///             values inherit Card, List, then Board defaults, ending at regular
    ///
    /// @param[in]  card  Optional Card or Note appearance
    /// @param[in]  list  Optional List appearance
    ///
    /// @return     (Bool) whether the subtitle should use italic type
    ///
    func resolvedSubtitleItalic(card: ItemAppearance? = nil, list: ItemAppearance? = nil) -> Bool
    {
        card?.subtitleItalic ?? list?.subtitleItalic ?? subtitleItalic ?? false
    }


    ///
    /// @fcn        BoardAppearance.resolvedAddItemTextColor(list:title:)
    /// @brief      Resolve the inline Add Card field color for one List
    /// @details    Prefers the List override, then Board override. Existing built-in photo Lists
    ///             default to white without rewriting their stored appearance
    ///
    /// @param[in]  list   Optional List appearance
    /// @param[in]  title  Destination List title used for built-in defaults
    ///
    /// @return     (ProfileColor?) selected color, or nil for the system primary text color
    ///
    func resolvedAddItemTextColor(list: ItemAppearance?, title: String) -> ProfileColor?
    {
        list?.addItemTextColor ?? addItemTextColor
        ?? (["On the Table", "In the Queue", BrewSpace.title, "Scheduled"].contains(title) ? .white : nil)
    }


    ///
    /// @fcn        BoardAppearance.resolvedTitleColor(card:list:)
    /// @brief      Resolve the card preview title color through inheritance
    /// @details    Prefers a card override, then a list override, then the board's configured title
    ///             color
    ///
    /// @param[in]  card  Optional card-level appearance overrides
    /// @param[in]  list  Optional list-level appearance overrides
    ///
    /// @return     (ListPreviewTextColor?) most-specific preview title color override, or nil to
    ///             retain default rendering
    ///
    func resolvedTitleColor(card: ItemAppearance?, list: ItemAppearance?) -> ListPreviewTextColor?
    {
        card?.cardTitleColor ?? list?.cardTitleColor ?? cardTitleColor
    }


    ///
    /// @fcn        BoardAppearance.resolvedTextColor(card:list:)
    /// @brief      Resolve supporting preview text color through inheritance
    /// @details    Prefers the most specific card or list override before falling back to the board
    ///             setting
    ///
    /// @param[in]  card  Optional card-level appearance overrides
    /// @param[in]  list  Optional list-level appearance overrides
    ///
    /// @return     (ListPreviewTextColor?) most-specific supporting text color override, or nil to
    ///             retain default rendering
    ///
    func resolvedTextColor(card: ItemAppearance?, list: ItemAppearance?) -> ListPreviewTextColor?
    {
        card?.cardTextColor ?? list?.cardTextColor ?? cardTextColor
    }


    ///
    /// @fcn        BoardAppearance.resolvedCardDetail(card:list:fallback:)
    /// @brief      Resolve compact or detailed preview presentation
    /// @details    Combines card and list overrides with the board setting and the supplied
    ///             fallback detail mode
    ///
    /// @param[in]  card      Optional card-level appearance overrides
    /// @param[in]  list      Optional list-level appearance overrides
    /// @param[in]  fallback  Presentation to use when no explicit override applies
    ///
    /// @return     (BoardCardDetail) card, list, or board detail override, falling back to the
    ///             caller's existing layout
    ///
    /// @note       Explicit item choices override List, then Board; nil preserves the caller's
    ///             existing layout
    ///
    func resolvedCardDetail(card: ItemAppearance?, list: ItemAppearance?, fallback: BoardCardDetail = .detailed)
    -> BoardCardDetail
    {
        card?.cardDetail ?? list?.cardDetail ?? cardDetail ?? fallback
    }


    ///
    /// @fcn        BoardAppearance.resolved(_:)
    /// @brief      Fill missing item backgrounds from board appearance
    /// @details    Returns an appearance copy with missing banner and list backgrounds inherited
    ///             from the board; explicit values and other item fields are preserved
    ///
    /// @param[in]  appearance  Optional or explicit appearance overrides supplied by the caller
    ///
    /// @return     (ItemAppearance) appearance with missing banner and list backgrounds filled from
    ///             board settings
    ///
    func resolved(_ appearance: ItemAppearance?) -> ItemAppearance
    {
        var result = appearance ?? ItemAppearance()     /* Appearance with inherited defaults */

        result.background = result.background ?? bannerBackground
        result.listBackground = result.listBackground ?? listBackground

        return result
    }


    ///
    /// @fcn        BoardAppearance.inheritingLists(_:)
    /// @brief      Return lists whose surface and text styling inherits from the board
    /// @details    Clears list banner, list background, and preview text-color overrides while
    ///             preserving card-level overrides, list content, and other appearance fields.
    ///             Clears subtitle style overrides as well
    ///
    /// @param[in]  lists  Lists participating in the operation
    ///
    /// @return     ([KanbanList]) lists with surface and preview text-color overrides cleared,
    ///             preserving their order and content
    ///
    static func inheritingLists(_ lists: [KanbanList]) -> [KanbanList]
    {
        lists.map
        {
            list in

            var updated = list          /* Edited value to publish */

            if var appearance = updated.appearance
            {
                appearance.background = nil
                appearance.listBackground = nil
                appearance.cardTitleColor = nil
                appearance.cardTextColor = nil
                appearance.addItemTextColor = nil
                appearance.subtitleItalic = nil
                appearance.studioSurface = nil
                appearance.studioCardSurface = nil
                updated.appearance = appearance.isEmpty ? nil : appearance
            }

            return updated
        }
    }


    ///
    /// @fcn        BoardAppearance.decodeWeek(_:)
    /// @brief      Decode the stored current-week board appearance
    /// @details    Uses the default appearance for empty data and propagates decoding errors for
    ///             malformed nonempty storage
    ///
    /// @param[in]  data  Encoded input or media bytes
    ///
    /// @return     (BoardAppearance) decoded board appearance, or default appearance for empty data
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func decodeWeek(_ data: Data) throws -> BoardAppearance
    {
        data.isEmpty ? BoardAppearance() : try JSONDecoder().decode(BoardAppearance.self, from: data)
    }
}


///
/// Defines adaptive preview text color choices
///
/// @section    Purpose
///     Persists named palette values whose light and dark rendering is resolved by presentation
///     extensions
///
enum ListPreviewTextColor: String, Codable, CaseIterable, Identifiable, Sendable
{
    case graphite, blue, teal, green, plum, rose, amber

    ///
    /// @fcn        ListPreviewTextColor.id
    /// @brief      Identify ListPreviewTextColor values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String                                      /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        ListPreviewTextColor.title
    /// @brief      Resolve title for ListPreviewTextColor
    /// @details    Returns `rawValue.capitalized`
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        rawValue.capitalized
    }
}


///
/// Selects a focused List's presentation mode
///
/// @section    Purpose
///     Switches between Card previews and the denser Note List layout without converting the
///     underlying records
///
enum SingleListViewMode: String, CaseIterable, Codable, Sendable, Identifiable
{
    case cards, noteList

    ///
    /// @fcn        SingleListViewMode.id
    /// @brief      Identify SingleListViewMode values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String              /* Record or view identity */
    {
        rawValue
    }

    ///
    /// @fcn        SingleListViewMode.title
    /// @brief      Resolve title for SingleListViewMode
    /// @details    Distinguishes the Cards presentation from the Note List
    ///
    /// @return     (String) title
    ///
    var title: String           /* User-facing title */
    {
        self == .cards ? "Cards" : "Note List"
    }
}


///
/// Item banner style
///
/// @section    Purpose
///     Select the treatment behind an item title
///
enum ItemBannerStyle: String, CaseIterable, Codable, Sendable
{
    case accentRail, softGradient, roundedTint, coloredTitle

    ///
    /// @fcn        ItemBannerStyle.title
    /// @brief      Resolve title for ItemBannerStyle
    /// @details    Maps each case to its title, including `accentRail`, `softGradient` and
    ///             `roundedTint`
    ///
    /// @return     (String) title
    ///
    var title: String
    {
        switch self
        {
        case .accentRail: "Accent rail"
        case .softGradient: "Soft gradient"
        case .roundedTint: "Rounded tint"
        case .coloredTitle: "Colored title"
        }
    }
}


///
/// Retains per-item and per-List appearance overrides
///
/// @section    Purpose
///     Keeps colors, icon, collapse state, layout, and display preferences optional so absent
///     values continue to inherit defaults
///
struct ItemAppearance: Hashable, Codable, Sendable
{
    var bannerStyle: ItemBannerStyle? = nil

    ///
    /// @fcn        ItemAppearance.activeBannerStyle
    /// @brief      Resolve active banner style for ItemAppearance
    /// @details    Returns `background == nil ? nil : (bannerStyle ?? .accentRail)`
    ///
    /// @return     (ItemBannerStyle?) active banner style when available
    ///
    var activeBannerStyle: ItemBannerStyle? { background == nil ? nil : (bannerStyle ?? .accentRail) }

    var showsChecklistCompletedCount: Bool? = nil
    var customIcon: CustomItemIcon? = nil
    var headerPhoto: CardHeaderPhoto? = nil
    var inactiveStyle: InactiveCardStyle? = nil
    var accent:                        ItemAccent?                      /* Selected accent color                                */
    var icon:                          PersonalCollectionIcon?          /* Selected display icon                                */
    var background:                    ItemAccent?           =          /* Resolved background appearance                       */
        nil
    var listBackground:                KanbanListTint?       = nil      /* List background                                      */
    var cardBackground:                KanbanListTint?       = nil      /* Card background                                      */
    var cardTitleColor:                ListPreviewTextColor? = nil      /* Card title color                                     */
    var cardTextColor:                 ListPreviewTextColor? = nil      /* Card text color                                      */
    var addItemTextColor:              ProfileColor?         = nil      /* Add item text color                                  */
    // Absent overrides preserve the legacy named-divider behavior.
    var sectionColor: ProfileColor? = nil
    var sectionHeader: Bool? = nil
    var showsSectionTitle: Bool? = nil
    var sectionCollapsed:              Bool?                 = nil      /* Section collapsed                                    */
    var hideEmptySubtitle:             Bool?                 = nil      /* Hide empty subtitle                                  */
    var studioSurface:                StudioSurface?         = nil      /* Studio surface                                       */
    var studioCardSurface:            StudioSurface?         = nil      /* Studio card surface                                  */
    var subtitleItalic:               Bool?                  = nil      /* nil inherits; false explicitly requests regular type */
    var cardDetail:                    BoardCardDetail?      = nil      /* Card detail                                          */
    var listViewMode:                  SingleListViewMode?   = nil      /* List view mode                                       */
    var iconColor:                     ProfileColor?         = nil      /* Icon color                                           */
    var showsIconInHeader:             Bool?                 = nil      /* Icon In Header visibility                            */
    var listBackgroundOpacity:         Double?               = nil      /* List background opacity                              */

    ///
    /// @fcn        ItemAppearance.resolvedListBackgroundOpacity
    /// @brief      Resolve resolved list background opacity for ItemAppearance
    /// @details    Sets `value` before returning
    ///
    /// @return     (Double) resolved list background opacity
    ///
    var resolvedListBackgroundOpacity: Double           /* Resolved list background opacity */
    {
        guard let value = listBackgroundOpacity, value.isFinite else
        {
            return 1
        }

        return min(1, max(0, value))
    }


    ///
    /// @fcn        ItemAppearance.hidesSubtitle(_:)
    /// @brief      Decide whether an empty subtitle should be suppressed
    /// @details    Returns true only when hideEmptySubtitle is explicitly enabled and the supplied
    ///             text is blank after trimming whitespace
    ///
    /// @param[in]  text  Attributed or plain text to restore or display
    ///
    /// @return     (Bool) true only for a blank subtitle with hideEmptySubtitle explicitly enabled
    ///
    func hidesSubtitle(_ text: String) -> Bool
    {
        hideEmptySubtitle == true && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }


    ///
    /// @fcn        ItemAppearance.isEmpty
    /// @brief      Check whether ItemAppearance is empty
    /// @details    Checks whether any optional display override has been supplied
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isEmpty: Bool           /* Empty state */
    {
        inactiveStyle == nil && headerPhoto == nil && showsChecklistCompletedCount == nil && customIcon == nil
        && sectionColor == nil && sectionHeader == nil && showsSectionTitle == nil && sectionCollapsed != true && cardBackground == nil && listViewMode == nil && iconColor == nil
        && listBackgroundOpacity == nil && showsIconInHeader == nil && accent == nil && icon == nil
        && background == nil && listBackground == nil && hideEmptySubtitle != true && cardDetail == nil
        && cardTitleColor == nil && cardTextColor == nil && addItemTextColor == nil && subtitleItalic == nil && studioSurface == nil && studioCardSurface == nil
    }
}


///
/// Applies creation-only random Card color preferences
///
/// @section    Purpose
///     Chooses persisted editable appearance fields for new items while leaving existing records
///     and dividers unchanged; Notes receive the shared Studio creation defaults
///
enum NewCardAppearanceDefaults
{
    static let headerPalette:     [ItemAccent]     =            /* Header palette     */
        [.teal, .blue, .purple, .rose, .orange, .green, .coral]
    static let backgroundPalette: [KanbanListTint] =            /* Background palette */
        [.blue, .green, .orange, .red]


    ///
    /// @fcn        NewCardAppearanceDefaults.apply(to:preferences:defaults:origin:)
    /// @brief      Apply configured creation appearance to a new card
    /// @details    Mutates only the new card using the user's creation preferences rather than
    ///             rewriting existing cards
    ///
    /// @param[in,out] card         Card or note being inspected or changed
    /// @param[in]     preferences  User display and creation preferences
    /// @param[in]     defaults     Preference store to read or update
    /// @param[in]     origin       Origin (CardHistoryOrigin)
    ///
    /// @return     (Void) no return value
    ///
    static func apply(
        to card:     inout KanbanCard,
        preferences: LocalProfilePreferences = PlanPreferencesStore.load(),
        defaults:    UserDefaults            = .standard,
        origin:      CardHistoryOrigin       = .createdHere
    )
    {
        if !card.isSectionDivider, card.createdAt != nil, card.creationHistory == nil
        {
            card.recordCreation(origin, author: .local(in: defaults))
        }

        StudioSettings.apply(to: &card)

        guard card.presentation == .card, !card.isSectionDivider else
        {
            return
        }

        if card.sectionLayout == nil
        {
            card.sectionLayout = NewCardLayoutStore.load(from: defaults)
        }

        guard preferences.randomizesNewCardHeaders || preferences.randomizesNewCardBackgrounds else
        {
            return
        }

        var appearance = card.appearance ?? ItemAppearance()    /* Resolved appearance choices */

        if preferences.randomizesNewCardHeaders && appearance.background == nil
        {
            appearance.background = headerPalette.randomElement()
        }

        if preferences.randomizesNewCardBackgrounds && appearance.cardBackground == nil
        {
            appearance.cardBackground = backgroundPalette.randomElement()
        }

        card.appearance = appearance.isEmpty ? nil : appearance
    }
}


///
/// Custom item icon
///
/// @section    Purpose
///     A self-contained image icon retained with each item that uses it
///
struct CustomItemIcon: Codable, Hashable, Identifiable, Sendable
{
    let id: UUID
    let title: String
    let imageData: Data
}

///
/// Custom item icon library
///
/// @section    Purpose
///     Stores reusable image icons and the bundled routine choices
///
enum CustomItemIconLibrary
{
    static let key = "Plenact.CustomItemIcons.v1"

    /// @fcn CustomItemIconLibrary.bundled
    /// @brief Prepare reusable routine icons with stable identities
    /// @return ([CustomItemIcon]) colored image icons for routine activities
    static let bundled: [CustomItemIcon] =
    {
        let entries = [
            ("Wake", "sunrise.fill", UIColor.systemOrange),
            ("Morning Starbucks Pow-wow", "cup.and.saucer.fill", UIColor.systemBrown),
            ("Work", "briefcase.fill", UIColor.systemBlue),
            ("Gym", "dumbbell.fill", UIColor.systemGreen),
            ("Sleep", "moon.stars.fill", UIColor.systemIndigo),
            ("Car Wash", "car.fill", UIColor.systemTeal),
            ("Church", "building.columns.fill", UIColor.systemPurple)
        ]
        return entries.enumerated().compactMap
        {
            index, entry in
            guard let image = UIImage(systemName: entry.1,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 88, weight: .regular))?
                .withTintColor(entry.2, renderingMode: .alwaysOriginal),
                  let data = image.pngData(),
                  let id = UUID(uuidString: String(format: "B28FA7CD-1928-44CA-99E0-CDA2EE8401%02d", index))
            else { return nil }
            return CustomItemIcon(id: id, title: entry.0 == "Morning Starbucks Pow-wow" ? "Pow-wow" : entry.0, imageData: data)
        }
    }()

    ///
    /// @fcn        CustomItemIconLibrary.imported(from:)
    /// @brief      Read the existing personal collection in import order, independent of bundled
    ///             icons
    /// @details    Requires a value from `defaults.data(forKey: key)` before continuing
    ///
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     ([CustomItemIcon]) imported
    ///
    /// @throws     Propagates errors from the throwing calls in imported
    ///
    static func imported(from defaults: UserDefaults = .standard) throws -> [CustomItemIcon]
    {
        guard let data = defaults.data(forKey: key) else { return [] }
        return try JSONDecoder().decode([CustomItemIcon].self, from: data)
    }


    ///
    /// @fcn        CustomItemIconLibrary.renderEmoji(_:)
    /// @brief      Render one validated emoji as a transparent icon using the existing image format
    /// @details    Uses `ItemEmojiReaction.validatedEmoji`, `UIFont.systemFont` and `text.size`
    ///
    /// @param[in]  input  One emoji, including supported joined or skin-tone sequences
    ///
    /// @return     (Data) PNG image bytes suitable for the reusable icon library
    ///
    /// @throws     Input is not one emoji or image encoding fails
    ///
    @MainActor
    static func renderEmoji(_ input: String) throws -> Data
    {
        guard let emoji = ItemEmojiReaction.validatedEmoji(input) else
        { throw CocoaError(.validationMissingMandatoryProperty) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128), format: format)
            .image { _ in
                let text = emoji as NSString
                let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 96)]
                let size = text.size(withAttributes: attributes)
                text.draw(at: CGPoint(x: (128 - size.width) / 2, y: (128 - size.height) / 2),
                    withAttributes: attributes)
            }
        guard let data = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }


    ///
    /// @fcn        CustomItemIconLibrary.importImage(_:title:defaults:)
    /// @brief      Downsample and retain a reusable image icon
    /// @details    Requires `defaults.data(forKey: key) == saved` before continuing
    ///
    /// @param[in]  data      Image file bytes supplied by Photos or Files
    /// @param[in]  title     Display name for the imported icon
    /// @param[in]  defaults  Preference store to read or update
    ///
    /// @return     (CustomItemIcon) saved icon with bounded image dimensions
    ///
    /// @throws     Image decoding, encoding, or persistence failure
    ///
    static func importImage(_ data: Data, title: String, defaults: UserDefaults = .standard) throws -> CustomItemIcon
    {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 128
              ] as CFDictionary),
              let png = UIImage(cgImage: thumbnail).pngData()
        else { throw CocoaError(.fileReadCorruptFile) }

        let icon = CustomItemIcon(id: UUID(), title: title, imageData: png)
        var imported = try Self.imported(from: defaults)
        imported.append(icon)
        let saved = try JSONEncoder().encode(imported)
        defaults.set(saved, forKey: key)
        guard defaults.data(forKey: key) == saved else { throw CocoaError(.fileWriteUnknown) }
        return icon
    }
}


///
/// Creation icon selection
///
/// @section    Purpose
///     Apply explicit creation icon choices while retaining unrelated appearance defaults
///
enum CreationIconSelection
{
    ///
    /// @fcn        CreationIconSelection.apply(_:to:)
    /// @brief      Leave default icons alone until the user makes a choice, including explicit None
    /// @details    Sets `appearance`, `appearance.icon` and `appearance.customIcon` before
    ///             returning
    ///
    /// @param[in]     selection  Optional icon draft; nil means the picker was untouched
    /// @param[in,out] card       New item retaining its existing colors and other appearance values
    ///
    /// @return     (Void) No return value
    ///
    static func apply(_ selection: ItemAppearance?, to card: inout KanbanCard)
    {
        guard let selection else { return }
        var appearance = card.appearance ?? ItemAppearance()
        appearance.icon = selection.icon
        appearance.customIcon = selection.customIcon
        card.appearance = appearance.isEmpty ? nil : appearance
    }
}


///
/// Card header photo
///
/// @section    Purpose
///     Reference one attached original photo and retain its independent header crop
///
struct CardHeaderPhoto: Codable, Hashable, Sendable
{
    var attachmentID: UUID
    var horizontalPosition: Double = 0.5
    var verticalPosition: Double = 0.5
    var zoom: Double = 1

    ///
    /// @fcn        CardHeaderPhoto.isValid
    /// @brief      Accept finite crop coordinates and a bounded enlargement of the original
    /// @details    Uses `contains`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isValid: Bool
    {
        horizontalPosition.isFinite && verticalPosition.isFinite && zoom.isFinite
            && (0...1).contains(horizontalPosition) && (0...1).contains(verticalPosition)
            && (1...2).contains(zoom)
    }
}

/// @section Purpose
///     Feature attached photos independently in the opened header and list cover
extension KanbanCard
{
    ///
    /// @fcn        KanbanCard.headerAttachment
    /// @brief      Resolve an owned photo while tolerating old or missing placement metadata
    /// @details    Uses `attachments?.first`
    ///
    /// @return     (KanbanAttachment?) header attachment when available
    ///
    var headerAttachment: KanbanAttachment?
    {
        guard !isSectionDivider, let header = appearance?.headerPhoto, header.isValid else { return nil }
        return attachments?.first { $0.id == header.attachmentID && $0.kind == .photo }
    }

    ///
    /// @fcn        KanbanCard.setHeaderPhoto(_:useAsCover:)
    /// @brief      Validate a header placement without copying or removing the attached original
    /// @details    Uses `attachments?.contains`
    ///
    /// @param[in]  placement   Attached photo and crop, or nil to remove only the header placement
    /// @param[in]  useAsCover  Whether to also select this same original for list previews
    ///
    /// @return     (Void) No return value
    ///
    /// @throws     Missing photo, divider selection, or invalid crop values
    ///
    mutating func setHeaderPhoto(_ placement: CardHeaderPhoto?, useAsCover: Bool = false) throws
    {
        if let placement
        {
            guard !isSectionDivider, placement.isValid,
                  attachments?.contains(where: {
                      $0.id == placement.attachmentID && $0.kind == .photo
                  }) == true else { throw CocoaError(.validationMissingMandatoryProperty) }
        }
        var updated = appearance ?? ItemAppearance()
        updated.headerPhoto = placement
        appearance = updated.isEmpty ? nil : updated
        if useAsCover, let placement { coverAttachmentID = placement.attachmentID }
    }
}


///
/// Display-only inactive preview choices; nil item overrides inherit the device default
///
/// @section    Purpose
///     Resolve when an inactive or completed item uses the folded paper treatment
///
enum InactiveCardStyle: String, Codable, CaseIterable, Identifiable, Sendable
{
    case softenedPaper, sideRail, compact, paperItalics, compactPaperItalics, original, quietPaper
    static let preferenceKey = "Plenact.InactiveCards.style.v1"

    ///
    /// @fcn        InactiveCardStyle.id
    /// @brief      Identify InactiveCardStyle values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }

    ///
    /// @fcn        InactiveCardStyle.title
    /// @brief      Resolve title for InactiveCardStyle
    /// @details    Maps each case to its title, including `softenedPaper`, `sideRail` and `compact`
    ///
    /// @return     (String) title
    ///
    var title: String
    {
        switch self
        {
        case .softenedPaper: "Softened paper"
        case .sideRail: "Quiet side rail"
        case .compact: "Compact resting state"
        case .paperItalics: "Softened paper + italics"
        case .compactPaperItalics: "Compact paper + italics"
        case .original: "Original marker"
        case .quietPaper: "Quiet paper"
        }
    }

    ///
    /// @fcn        InactiveCardStyle.paper
    /// @brief      Check the paper condition for InactiveCardStyle
    /// @details    Evaluates `[.softenedPaper, .paperItalics, .compactPaperItalics,
    ///             .quietPaper].contains(self)`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var paper: Bool { [.softenedPaper, .paperItalics, .compactPaperItalics, .quietPaper].contains(self) }

    ///
    /// @fcn        InactiveCardStyle.italic
    /// @brief      Check the italic condition for InactiveCardStyle
    /// @details    Evaluates `self == .paperItalics || self == .compactPaperItalics || self ==
    ///             .quietPaper`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var italic: Bool { self == .paperItalics || self == .compactPaperItalics || self == .quietPaper }

    ///
    /// @fcn        InactiveCardStyle.compact
    /// @brief      Check the compact condition for InactiveCardStyle
    /// @details    Evaluates `self == .compact || self == .compactPaperItalics || self ==
    ///             .quietPaper`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var compact: Bool { self == .compact || self == .compactPaperItalics || self == .quietPaper }

    ///
    /// @fcn        InactiveCardStyle.resolve(card:defaultValue:applyToCompleted:)
    /// @brief      Choose the inactive Card appearance
    /// @details    Uses `Self.quietPaper.rawValue`
    ///
    /// @param[in]  card              Card to process
    /// @param[in]  defaultValue      Default value (String)
    /// @param[in]  applyToCompleted  Apply to completed (Bool)
    ///
    /// @return     (Self) resolve
    ///
    static func resolve(card: KanbanCard, defaultValue: String, applyToCompleted: Bool = true) -> Self
    {
        guard card.isOutsideActivePlan || (applyToCompleted && card.isTitleChecked && card.presentation == .card && !card.isSectionDivider) else { return .original }
        // Opting into Quiet paper also covers My Week without editing its template.
        if defaultValue == Self.quietPaper.rawValue { return .quietPaper }
        return card.appearance?.inactiveStyle ?? Self(rawValue: defaultValue) ?? .original
    }
}


///
/// Paper fold
///
/// @section    Purpose
///     Scope the folded-corner preference to the current profile
///
enum PaperFold: String, CaseIterable, Identifiable {
    case whisper, natural, warm

    ///
    /// @fcn        PaperFold.id
    /// @brief      Identify PaperFold values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }

    ///
    /// @fcn        PaperFold.title
    /// @brief      Resolve title for PaperFold
    /// @details    Maps each case to its title, including `whisper`, `natural` and `warm`
    ///
    /// @return     (String) title
    ///
    var title: String {
        switch self {
        case .whisper: "Whisper fold"
        case .natural: "Natural fold"
        case .warm: "Warm fold"
        }
    }

    ///
    /// @fcn        PaperFold.size
    /// @brief      Resolve size for PaperFold
    /// @details    Maps each case to its size, including `whisper`, `natural` and `warm`
    ///
    /// @return     (CGFloat) size
    ///
    var size: CGFloat {
        switch self {
        case .whisper: 12
        case .natural: 16
        case .warm: 14
        }
    }

    ///
    /// @fcn        PaperFold.key(for:)
    /// @brief      Resolve key for PaperFold
    /// @details    Scopes the fold preference to the profile UUID or the guest session
    ///
    /// @param[in]  profile  Profile (UUID?)
    ///
    /// @return     (String) key
    ///
    static func key(for profile: UUID?) -> String {
        "Plenact.InactiveCards.fold.v1." + (profile?.uuidString ?? "guest")
    }
}

///
/// Non-destructive display rules shared by Lists, Focus and Week boards
///
/// @section    Purpose
///     Choose the appearance of completed Cards in a list
///
enum CompletedCardDisplay
{
    static let styleKey = "Plenact.CompletedCards.useInactiveStyle.v1"
    static let hideCardsKey = "Plenact.CompletedCards.hidden.v1"
    static let hideDaysKey = "Plenact.CompletedDayLists.hidden.v1"

    ///
    /// @fcn        CompletedCardDisplay.hides(_:enabled:)
    /// @brief      Check the hides condition for CompletedCardDisplay
    /// @details    Evaluates `enabled && !card.isSectionDivider && card.presentation == .card &&
    ///             card.isTitleChecked`
    ///
    /// @param[in]  card     Card to process
    /// @param[in]  enabled  Enabled (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func hides(_ card: KanbanCard, enabled: Bool) -> Bool
    {
        enabled && !card.isSectionDivider && card.presentation == .card && card.isTitleChecked
    }


    ///
    /// @fcn        CompletedCardDisplay.workspaceKey(owner:listID:day:)
    /// @brief      Resolve workspace key for CompletedCardDisplay
    /// @details    Uses `listID.map`
    ///
    /// @param[in]  owner   Owner (UUID?)
    /// @param[in]  listID  List ID (Int?)
    /// @param[in]  day     Planning day to use
    ///
    /// @return     (String) workspace key
    ///
    static func workspaceKey(owner: UUID?, listID: Int? = nil, day: String? = nil) -> String
    {
        let prefix = "Plenact.CompletedItems.hidden.v1."
        if let day { return prefix + "day." + day }
        let base = prefix + (owner?.uuidString ?? "week")
        return listID.map { base + ".list.\($0)" } ?? base + ".board"
    }


    ///
    /// @fcn        CompletedCardDisplay.isCompletedItem(_:)
    /// @brief      Check whether CompletedCardDisplay is completed item
    /// @details    Evaluates `card.isTitleChecked && !card.isSectionDivider`
    ///
    /// @param[in]  card  Card to process
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isCompletedItem(_ card: KanbanCard) -> Bool
    {
        card.isTitleChecked && !card.isSectionDivider
    }


    ///
    /// @fcn        CompletedCardDisplay.allComplete(_:)
    /// @brief      Check the all complete condition for CompletedCardDisplay
    /// @details    Uses `card.isSectionDivider` and `card.isTitleChecked`
    ///
    /// @param[in]  cards  Cards ([KanbanCard])
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func allComplete(_ cards: [KanbanCard]) -> Bool
    {
        var found = false
        for card in cards where !card.isSectionDivider
        {
            if !card.isTitleChecked { return false }
            found = true
        }
        return found
    }


    ///
    /// @fcn        CompletedCardDisplay.isPastDay(_:now:calendar:)
    /// @brief      Check whether CompletedCardDisplay is past day
    /// @details    Uses `calendar.startOfDay`
    ///
    /// @param[in]  day       Planning day to use
    /// @param[in]  now       Reference time for comparisons
    /// @param[in]  calendar  Calendar used for local date calculations
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    static func isPastDay(_ day: Date?, now: Date, calendar: Calendar) -> Bool
    {
        guard let day else { return false }
        return calendar.startOfDay(for: day) < calendar.startOfDay(for: now)
    }
}

///
/// Presentation only. Older installations that opted out keep their original appearance.
///
/// @section    Purpose
///     Separate completion styling from the Card's recorded outcome
///
enum CompletedCardStyle: String, CaseIterable, Identifiable
{
    case sageCompact, sage, paper, rail, compact, original, matchInactive
    static let key = "Plenact.CompletedCards.appearance.v1"

    ///
    /// @fcn        CompletedCardStyle.id
    /// @brief      Identify CompletedCardStyle values
    /// @details    Returns `rawValue`
    ///
    /// @return     (String) id
    ///
    var id: String { rawValue }

    ///
    /// @fcn        CompletedCardStyle.title
    /// @brief      Resolve title for CompletedCardStyle
    /// @details    Maps each case to its title, including `sageCompact`, `sage` and `paper`
    ///
    /// @return     (String) title
    ///
    var title: String {
        switch self {
        case .sageCompact: "Soft sage + compact"
        case .sage: "Soft sage"
        case .paper: "Quiet paper"
        case .rail: "Completion rail"
        case .compact: "Resting Card"
        case .original: "Original character"
        case .matchInactive: "Use inactive style"
        }
    }

    ///
    /// @fcn        CompletedCardStyle.preference(_:legacyEnabled:)
    /// @brief      Resolve preference for CompletedCardStyle
    /// @details    Returns `Self(rawValue: stored) ?? (legacyEnabled ? .sageCompact : .original)`
    ///
    /// @param[in]  stored         Stored (String)
    /// @param[in]  legacyEnabled  Legacy enabled (Bool)
    ///
    /// @return     (Self) preference
    ///
    static func preference(_ stored: String, legacyEnabled: Bool) -> Self {
        Self(rawValue: stored) ?? (legacyEnabled ? .sageCompact : .original)
    }


    ///
    /// @fcn        CompletedCardStyle.layout(for:inactiveDefault:)
    /// @brief      Resolve layout for CompletedCardStyle
    /// @details    Uses `CompletedCardDisplay.hides` and `card.displayFormat`
    ///
    /// @param[in]  card             Card to process
    /// @param[in]  inactiveDefault  Inactive default (String)
    ///
    /// @return     (InactiveCardStyle) layout
    ///
    func layout(for card: KanbanCard, inactiveDefault: String) -> InactiveCardStyle {
        guard CompletedCardDisplay.hides(card, enabled: true) else {
            return .resolve(card: card, defaultValue: inactiveDefault, applyToCompleted: false)
        }
        if self == .matchInactive { return .resolve(card: card, defaultValue: inactiveDefault) }
        if self == .sageCompact || self == .compact {
            switch card.displayFormat {
            case .picture, .title, .text: return .original
            default: return .compact
            }
        }
        return .original
    }
}
