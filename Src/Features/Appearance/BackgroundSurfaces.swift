// -------------------------------------------------------------------------------------------------
// @file       BackgroundSurfaces.swift
// @brief      Appearance rendering and independent background storage
// @details    Resolves palette values, item visuals, and collection backgrounds while keeping
//             custom background photos separate from attachment pruning. Supplies inherited
//             subtitle styling
//
// -------------------------------------------------------------------------------------------------
import AVKit
import Foundation
import ImageIO
import PencilKit
import PhotosUI
import SwiftUI
import UIKit


///
/// Shared warm planning colors for New Card and the preparation/reflection spaces
///
/// @section    Purpose
///     Coordinate colors across planning forms
///
enum PlanningFormPalette
{
    ///
    /// @fcn        PlanningFormPalette.canvas(for:)
    /// @brief      Resolve canvas for PlanningFormPalette
    /// @details    Returns `scheme == .dark ? Color(.systemGroupedBackground) : Color(red: 0.98,
    ///             green: 0.96, blue: 0.93)`
    ///
    /// @param[in]  scheme  Scheme (ColorScheme)
    ///
    /// @return     (Color) canvas
    ///
    static func canvas(for scheme: ColorScheme) -> Color
    {
        scheme == .dark ? Color(.systemGroupedBackground) : Color(red: 0.98, green: 0.96, blue: 0.93)
    }


    ///
    /// @fcn        PlanningFormPalette.accent(for:)
    /// @brief      Resolve accent for PlanningFormPalette
    /// @details    Uses `Color`
    ///
    /// @param[in]  scheme  Scheme (ColorScheme)
    ///
    /// @return     (Color) accent
    ///
    static func accent(for scheme: ColorScheme) -> Color
    {
        scheme == .dark ? Color(red: 0.48, green: 0.83, blue: 0.80)
            : Color(red: 0.13, green: 0.40, blue: 0.39)
    }


    ///
    /// @fcn        PlanningFormPalette.panel(for:)
    /// @brief      Resolve panel for PlanningFormPalette
    /// @details    Returns `scheme == .dark ? Color(.secondarySystemGroupedBackground) :
    ///             Color.white.opacity(0.78)`
    ///
    /// @param[in]  scheme  Scheme (ColorScheme)
    ///
    /// @return     (Color) panel
    ///
    static func panel(for scheme: ColorScheme) -> Color
    {
        scheme == .dark ? Color(.secondarySystemGroupedBackground) : Color.white.opacity(0.78)
    }
}


///
/// Maps stored List tints to SwiftUI colors
///
/// @section    Purpose
///     Keeps model tint cases independent of presentation while supplying the muted List surface
///     colors
///
extension KanbanListTint
{
    ///
    /// @fcn        KanbanListTint.color
    /// @brief      Resolve color for KanbanListTint
    /// @details    Maps each case to its color, including `neutral`, `blue` and `green`
    ///
    /// @return     (Color) color
    ///
    var color: Color    /* Resolved color value */
    {
        switch self
        {
        case .neutral:
            Color(.systemGray6)
        case .blue:
            Color.blue.opacity(0.12)
        case .green:
            Color.green.opacity(0.12)
        case .orange:
            Color.orange.opacity(0.12)
        case .red:
            Color.red.opacity(0.12)
        }
    }
}


///
/// Maps stored item accents to presentation colors
///
/// @section    Purpose
///     Supplies standard and dark-header variants without altering the persisted accent identity
///
extension ItemAccent
{
    ///
    /// @fcn        ItemAccent.color
    /// @brief      Resolve color for ItemAccent
    /// @details    Maps each case to its color, including `teal`, `blue` and `purple`
    ///
    /// @return     (Color) color
    ///
    var color: Color    /* Resolved color value */
    {
        switch self
        {
        case .teal:
            .teal
        case .blue:
            .blue
        case .purple:
            .purple
        case .coral:
            ProfileColor.coral.color
        case .graphite:
            ProfileColor.graphite.color
        case .rose:
            .pink
        case .orange:
            .orange
        case .green:
            .green
        }
    }


    ///
    /// @fcn        ItemAccent.darkHeaderColor
    /// @brief      Resolve dark header color for ItemAccent
    /// @details    Maps each case to its dark header color, including `teal`, `blue` and `purple`
    ///
    /// @return     (Color) dark header color
    ///
    var darkHeaderColor: Color          /* Dark header color */
    {
        switch self
        {
        case .teal:
            Color(red: 0.08, green: 0.28, blue: 0.28)
        case .blue:
            Color(red: 0.08, green: 0.20, blue: 0.36)
        case .purple:
            Color(red: 0.24, green: 0.12, blue: 0.32)
        case .coral:
            Color(red: 0.48, green: 0.13, blue: 0.16)
        case .graphite:
            Color(red: 0.32, green: 0.33, blue: 0.36)
        case .rose:
            Color(red: 0.34, green: 0.12, blue: 0.22)
        case .orange:
            Color(red: 0.34, green: 0.20, blue: 0.08)
        case .green:
            Color(red: 0.12, green: 0.28, blue: 0.14)
        }
    }


    ///
    /// @fcn        ItemAccent.bannerColor(increasedContrast:)
    /// @brief      Resolve an accent's banner surface color
    /// @details    Uses the increased-contrast choice to select the appropriate opacity or
    ///             treatment for the accent
    ///
    /// @param[in]  increasedContrast  Whether the system requests increased visual contrast
    ///
    /// @return     (Color) accent banner color adjusted for the requested contrast setting
    ///
    func bannerColor(increasedContrast: Bool) -> Color
    {
        Color(
            uiColor: UIColor
            {
                traits in

                let tint               =                                        /* Resolved display tint       */
                    UIColor(self.color).resolvedColor(with: traits)
                let base               =                                        /* Base value before overrides */
                    UIColor.systemBackground.resolvedColor(with: traits)
                var red: CGFloat       = 0                                      /* Resolved red channel        */
                var green: CGFloat     = 0                                      /* Resolved green channel      */
                var blue: CGFloat      = 0                                      /* Resolved blue channel       */
                var alpha: CGFloat     = 0                                      /* Resolved opacity channel    */
                var baseRed: CGFloat   = 0                                      /* Base red                    */
                var baseGreen: CGFloat = 0                                      /* Base green                  */
                var baseBlue: CGFloat  = 0                                      /* Base blue                   */

                tint.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
                base.getRed(&baseRed, green: &baseGreen, blue: &baseBlue, alpha: &alpha)

                let amount: CGFloat = increasedContrast ? 0.10 : 0.16           /* Amount operation value */

                return UIColor(
                    red: baseRed * (1 - amount) + red * amount,
                    green: baseGreen * (1 - amount) + green * amount,
                    blue: baseBlue * (1 - amount) + blue * amount,
                    alpha: 1
                )
            })
    }
}


///
/// Displays an item's optional appearance icon
///
/// @section    Purpose
///     Uses the configured icon tint with a secondary fallback and hides purely decorative artwork
///     from accessibility
///
struct ItemAppearanceMark: View
{
    let appearance: ItemAppearance?     /* Resolved appearance choices */
    var isCompleted = false

    ///
    /// @fcn        ItemAppearanceMark.body
    /// @brief      Build the item appearance mark interface
    /// @details    Composes `Group`, `UIImage` and `Image` for ItemAppearanceMark
    ///
    /// @return     (some View) item appearance mark content
    ///
    var body: some View         /* Item Appearance Mark layout */
    {
        Group
        {
            if let custom = appearance?.customIcon, let image = UIImage(data: custom.imageData)
            {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            }
            else if let icon = appearance?.icon
            {
                Image(systemName: icon.rawValue)
                .foregroundStyle(appearance?.iconColor?.color ?? Color.secondary)
                .accessibilityHidden(true)
            }
        }
        .completedItemIcon(isCompleted)
    }
}


extension ItemAppearance
{
    ///
    /// @fcn        ItemAppearance.bannerTitleColor
    /// @brief      Resolve banner title color for ItemAppearance
    /// @details    Uses `base.getRed`
    ///
    /// @return     (Color?) banner title color when available
    ///
    var bannerTitleColor: Color?
    {
        guard activeBannerStyle == .coloredTitle, let background else { return nil }
        return Color(uiColor: UIColor { traits in
            let dark = traits.userInterfaceStyle == .dark
            let base = UIColor(background.color).resolvedColor(with: traits)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard base.getRed(&r, green: &g, blue: &b, alpha: &a) else { return .label }
            let weight: CGFloat = traits.accessibilityContrast == .high ? 0.35 : 0.55
            let lift: CGFloat = dark ? 1 - weight : 0
            return UIColor(red: lift + r * weight, green: lift + g * weight, blue: lift + b * weight, alpha: 1)
        })
    }
}

///
/// Item title banner
///
/// @section    Purpose
///     Render the title against the selected banner treatment
///
private struct ItemTitleBanner: ViewModifier
{
    let appearance: ItemAppearance?
    @Environment(\.colorSchemeContrast) private var contrast

    ///
    /// @fcn        ItemTitleBanner.body(content:)
    /// @brief      Apply the item title banner modifier
    /// @details    Composes `Capsule`, `RoundedRectangle` and `LinearGradient` for ItemTitleBanner
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) item title banner content
    ///
    func body(content: Content) -> some View
    {
        if let color = appearance?.background?.color, let style = appearance?.activeBannerStyle
        {
            switch style
            {
            case .accentRail:
                content.padding(.leading, 10)
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: 4).padding(.vertical, 2)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
            case .softGradient, .roundedTint:
                content.padding(.horizontal, 8).padding(.vertical, 4)
                    .background {
                        let tint = color.opacity(contrast == .increased ? 0.09 : 0.16)
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [tint, style == .softGradient ? .clear : tint],
                                                 startPoint: .leading, endPoint: .trailing))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
            case .coloredTitle:
                content
            }
        }
        else { content }
    }
}

extension View
{
    ///
    /// @fcn        View.itemTitleBanner(_:)
    /// @brief      Present item title banner in View
    /// @details    Composes `ItemTitleBanner` for View
    ///
    /// @param[in]  appearance  Appearance (ItemAppearance?)
    ///
    /// @return     (some View) item title banner view
    ///
    func itemTitleBanner(_ appearance: ItemAppearance?) -> some View
    {
        modifier(ItemTitleBanner(appearance: appearance))
    }
}


///
/// Applies an item's decorative banner background
///
/// @section    Purpose
///     Resolves appearance and accessibility contrast while leaving content and mutation behavior
///     with the wrapped view
///
struct ItemBannerBackground: ViewModifier
{
    let appearance: ItemAppearance?                             /* Resolved appearance choices   */
    @Environment(\.colorSchemeContrast) private var contrast    /* Accessibility contrast choice */


    ///
    /// @fcn        ItemBannerBackground.body(content:)
    /// @brief      Apply a decorative item banner background
    /// @details    Uses the available item appearance and accessibility contrast context to render
    ///             the banner surface
    ///
    /// @param[in]  content  View content to decorate with this modifier
    ///
    /// @return     (some View) a decorative item banner background
    ///
    func body(content: Content) -> some View
    {
        if let background = appearance?.background
        {
            content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background.bannerColor(increasedContrast: contrast == .increased))
        }
        else
        {
            content
        }
    }
}


///
/// Adds the shared appearance banner modifier to views
///
/// @section    Purpose
///     Keeps call sites independent of the modifier implementation and accepts absent appearance
///     overrides
///
extension View
{
    ///
    /// @fcn        View.itemBannerBackground(_:)
    /// @brief      Attach the shared appearance-driven banner modifier
    /// @details    Wraps the view in ItemBannerBackground using the optional appearance supplied by
    ///             its owner
    ///
    /// @param[in]  appearance  Optional or explicit appearance overrides supplied by the caller
    ///
    /// @return     (some View) attach the shared appearance-driven banner modifier
    ///
    func itemBannerBackground(_ appearance: ItemAppearance?) -> some View
    {
        modifier(ItemBannerBackground(appearance: appearance))
    }
}


///
/// Displays a complete item picture preview
///
/// @section    Purpose
///     Reuses the thumbnail loader and preserves the selected image's natural aspect ratio
///
struct ItemPicturePreview: View
{
    let attachment: KanbanAttachment?           /* Owned attachment content */
    var title:      String? = nil               /* User-facing title        */

    ///
    /// @fcn        ItemPicturePreview.accessibleDescription
    /// @brief      Resolve accessible description for ItemPicturePreview
    /// @details    Sets `text` before returning
    ///
    /// @return     (String) accessible description
    ///
    private var accessibleDescription: String           /* Accessible description */
    {
        let text = [title, attachment?.caption]         /* Text being processed */
        .compactMap
        {
            $0?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        .filter
        {
            !$0.isEmpty
        }
        .joined(separator: ", ")

        return text.isEmpty ? "Picture" : text
    }

    @State private var unavailable = false      /* Unresolved reference state   */

    @State private var image: UIImage?          /* Image used by this operation */

    ///
    /// @fcn        ItemPicturePreview.body
    /// @brief      Build the item picture preview interface
    /// @details    Composes `Group`, `Image` and `Label` for ItemPicturePreview
    ///
    /// @return     (some View) item picture preview content
    ///
    var body: some View         /* Item Picture Preview layout */
    {
        Group
        {
            if let image
            {
                Image(uiImage: image)
                .resizable()
                .aspectRatio(image.size.width / max(image.size.height, 1), contentMode: .fit)
            }
            else
            {
                Label(
                    attachment == nil ? "Choose picture" : (unavailable ? "Picture unavailable" :
                        "Loading picture…"
                    ),
                    systemImage: "photo"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
                .background(Color.secondary.opacity(0.08))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibleDescription)
        .accessibilityValue(attachment == nil ? "Choose picture" : (unavailable ?
            "Picture unavailable" :
            ""
        ))
        .accessibilityAddTraits(.isImage)
        .task(id: attachment)
        {
            image = nil
            unavailable = false

            guard let attachment else
            {
                return
            }

            let result = await Task.detached(priority: .utility)        /* Result being assembled */
            {
                Result
                {
                    try CardAttachmentStore.coverThumbnail(for: attachment)
                }
            } .value

            guard !Task.isCancelled else
            {
                return
            }

            switch result
            {
            case .success(let thumbnail):

                image = thumbnail

            case .failure:

                unavailable = true
            }
        }
    }
}


///
/// Presents canonical item display-format choices
///
/// @section    Purpose
///     Updates only display metadata through the supplied owner action without changing Card or
///     Note identity
///
struct ItemDisplayFormatMenu: View
{
    let card:     KanbanCard                    /* Card under consideration */
    let onUpdate: (KanbanCard) -> Void          /* Publish item edits       */

    ///
    /// @fcn        ItemDisplayFormatMenu.body
    /// @brief      Build the item display format menu interface
    /// @details    Includes “Display as” in the rendered content
    ///
    /// @return     (some View) item display format menu content
    ///
    var body: some View         /* Item Display Format Menu layout */
    {
        Menu
        {
            ForEach(ItemDisplayFormat.allCases)
            {
                format in
                Button
                {
                    var updated = card          /* Edited value to publish */

                    updated.displayFormat = format

                    onUpdate(updated)
                }
                label:
                {
                    Label(format.title, systemImage: card.displayFormat == format ? "checkmark" : format.symbol)
                }
            }
        }
        label:
        {
            Label("Display as", systemImage: "rectangle.on.rectangle")
        }
    }
}


///
/// Edits an optional Card preview display profile
///
/// @section    Purpose
///     Stores Unchanged as no override so inherited presentation remains available
///
struct CardDisplayProfilePicker: View
{
    @Binding var selection: BoardCardDetail?    /* Current selection state */

    ///
    /// @fcn        CardDisplayProfilePicker.body
    /// @brief      Build the card display profile picker interface
    /// @details    Includes “Card display”, “Unchanged” and “Detailed” in the rendered content
    ///
    /// @return     (some View) card display profile picker content
    ///
    var body:               some View           /* Card Display Profile Picker layout */
    {
        Picker("Card display", selection: $selection)
        {
            Text("Unchanged").tag(Optional<BoardCardDetail>.none)
            Text("Detailed").tag(Optional(BoardCardDetail.detailed))
            Text("Compact").tag(Optional(BoardCardDetail.compact))
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("appearance.cardDisplay")
    }
}


///
/// Maps preview text palettes to adaptive colors
///
/// @section    Purpose
///     Uses separate light and dark component values so stored palette choices remain legible
///     across appearances
///
extension ListPreviewTextColor
{
    ///
    /// @fcn        ListPreviewTextColor.color
    /// @brief      Resolve color for ListPreviewTextColor
    /// @details    Maps each case to its color, including `graphite`, `blue` and `teal`
    ///
    /// @return     (Color) color
    ///
    var color: Color    /* Resolved color value */
    {
        let light: (CGFloat, CGFloat, CGFloat)          /* Light-appearance color */
        let dark: (CGFloat, CGFloat, CGFloat)           /* Dark-appearance color  */

        switch self
        {
        case .graphite:

            light = (0.22, 0.25, 0.29);
            dark = (0.78, 0.81, 0.85)

        case .blue:

            light = (0.16, 0.32, 0.56);
            dark = (0.59, 0.75, 0.98)

        case .teal:

            light = (0.12, 0.40, 0.42);
            dark = (0.52, 0.83, 0.83)

        case .green:

            light = (0.19, 0.39, 0.23);
            dark = (0.60, 0.84, 0.62)

        case .plum:

            light = (0.40, 0.26, 0.48);
            dark = (0.81, 0.67, 0.92)

        case .rose:

            light = (0.55, 0.25, 0.34);
            dark = (0.95, 0.65, 0.73)

        case .amber:

            light = (0.47, 0.34, 0.13);
            dark = (0.92, 0.78, 0.49)
        }

        return Color(
            uiColor: UIColor
            {
                traits in

                let rgb = traits.userInterfaceStyle == .dark ? dark : light     /* Encoded RGB color */

                return UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
            })
    }
}


// Board colors are a draft until Save; applying to all clears only List color overrides


///
/// Stores custom collection background photos separately
///
/// @section    Purpose
///     Keeps background files outside Card attachment storage so ordinary attachment pruning cannot
///     remove a collection's image
///
enum CollectionBackgroundPhotoStore
{
    private static let cache = NSCache<NSString, UIImage>()     /* Reusable lookup results */


    ///
    /// @fcn        CollectionBackgroundPhotoStore.directory
    /// @brief      Resolve the directory for collection background photos
    /// @details    Creates the application-owned storage directory when needed and propagates
    ///             directory access failures
    ///
    /// @return     (URL) application-owned directory used for saved collection backgrounds
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func directory() throws -> URL
    {
        let root = try FileManager.default.url(                                                 /* Workspace or view root */
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let url =                                                                               /* Resolved file location */
            root.appendingPathComponent("PlenactCollectionBackgrounds", isDirectory: true)

        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }


    ///
    /// @fcn        CollectionBackgroundPhotoStore.preparedPhoto(_:)
    /// @brief      Prepare a bounded JPEG collection background
    /// @details    Decodes the source with orientation correction, caps its thumbnail at 2048
    ///             pixels, and encodes JPEG at 0.8 quality; invalid input throws
    ///
    /// @param[in]  data  Encoded input or media bytes
    ///
    /// @return     (Data) orientation-corrected JPEG thumbnail bytes with a 2048-pixel bound
    ///
    /// @throws     Explicit failures include `CocoaError(.fileReadCorruptFile)`. Errors from
    ///             throwing dependencies propagate unless handled within this operation
    ///
    static func preparedPhoto(_ data: Data) throws -> Data
    {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
        let image = CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
            ] as CFDictionary),
        let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.8)
        else
        {
            throw CocoaError(.fileReadCorruptFile)
        }

        return jpeg
    }


    ///
    /// @fcn        CollectionBackgroundPhotoStore.save(_:)
    /// @brief      Write prepared background-photo bytes under a fresh file name
    /// @details    Writes the supplied bytes atomically to a UUID-named .jpg file and returns the
    ///             storage name; image conversion is performed separately by preparedPhoto
    ///
    /// @param[in]  data  Encoded input or media bytes
    ///
    /// @return     (String) newly written background photo's UUID-based .jpg file name
    ///
    /// @throws     Errors from throwing dependencies propagate unless handled within this operation
    ///
    static func save(_ data: Data) throws -> String
    {
        let name = UUID().uuidString + ".jpg"           /* Display or lookup name */

        try data.write(to: directory().appendingPathComponent(name), options: .atomic)
        return name
    }


    ///
    /// @fcn        CollectionBackgroundPhotoStore.image(named:)
    /// @brief      Load and cache a stored collection background photo
    /// @details    Requires a last-path-component .jpg name, reuses the image cache, and returns
    ///             nil if storage or image decoding is unavailable
    ///
    /// @param[in]  name  Storage file name, symbol name, or accessible control name selected for
    ///                   this operation
    ///
    /// @return     (UIImage?) cached or decoded background image, or nil for invalid names or
    ///             unavailable files
    ///
    static func image(named name: String?) -> UIImage?
    {
        guard let name, name == URL(fileURLWithPath: name).lastPathComponent, name.hasSuffix(".jpg") else
        {
            return nil
        }

        if let image = cache.object(forKey: name as NSString)
        {
            return image
        }

        guard let directory = try? directory(),
        let image = UIImage(contentsOfFile: directory.appendingPathComponent(name).path)
        else
        {
            return nil
        }

        cache.setObject(image, forKey: name as NSString, cost: Int(image.size.width * image.size.height * 4))

        cache.totalCostLimit = 32 * 1024 * 1024

        return image
    }


    ///
    /// @fcn        CollectionBackgroundPhotoStore.remove(_:)
    /// @brief      Remove a stored collection background photo and cached image
    /// @details    Accepts only a last-path-component name, attempts file removal when the
    ///             directory is available, and evicts its cache entry; file-removal errors are
    ///             ignored
    ///
    /// @param[in]  name  Storage file name, symbol name, or accessible control name selected for
    ///                   this operation
    ///
    /// @return     (Void) no return value
    ///
    static func remove(_ name: String)
    {
        guard name == URL(fileURLWithPath: name).lastPathComponent, let directory = try? directory() else
        {
            return
        }

        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        cache.removeObject(forKey: name as NSString)
    }
}


///
/// Renders offline collection background surfaces
///
/// @section    Purpose
///     Combines stationary procedural or photo backgrounds with the configured appearance behind
///     List content
///
struct CollectionBackgroundSurface: View
{
    var background:     CollectionBackground? = nil     /* Resolved background appearance */
    var draftPhoto:     Data?                 = nil     /* Draft photo                    */

    ///
    /// @fcn        CollectionBackgroundSurface.colors
    /// @brief      Resolve colors for CollectionBackgroundSurface
    /// @details    Uses `background?.preset`
    ///
    /// @return     ([Color]) colors
    ///
    private var colors: [Color]         /* Colors used by this appearance */
    {
        switch background?.preset
        {
        case .linen:
            [Color(red: 0.47, green: 0.39, blue: 0.31), Color(red: 0.64, green: 0.54, blue: 0.43)]
        case .sage:
            [Color(red: 0.19, green: 0.33, blue: 0.27), Color(red: 0.39, green: 0.52, blue: 0.38)]
        case .ocean:
            [Color(red: 0.08, green: 0.26, blue: 0.36), Color(red: 0.21, green: 0.49, blue: 0.53)]
        case .plum:
            [Color(red: 0.26, green: 0.18, blue: 0.31), Color(red: 0.49, green: 0.34, blue: 0.43)]
        case .sandstone, .brew:
            [Color(red: 0.43, green: 0.28, blue: 0.22), Color(red: 0.65, green: 0.47, blue: 0.34)]
        case .midnight:
            [Color(red: 0.10, green: 0.13, blue: 0.23), Color(red: 0.22, green: 0.27, blue: 0.38)]
        default:
            [Color(red: 0.10, green: 0.18, blue: 0.25), Color(red: 0.22, green: 0.34, blue: 0.38)]
        }
    }

    ///
    /// @fcn        CollectionBackgroundSurface.photo
    /// @brief      Resolve photo for CollectionBackgroundSurface
    /// @details    Requires `background?.preset == .photo` before continuing
    ///
    /// @return     (UIImage?) photo when available
    ///
    private var photo: UIImage?         /* Photo selection or source */
    {
        switch background?.preset
        {
        case .tabletop:
            return UIImage(named: "DefaultListTable")
        case .forestPath:
            return UIImage(named: "DefaultListQueue")
        case .brew:
            return UIImage(named: "DefaultListBrew")
        case .sunlitWall:
            return UIImage(named: "DefaultListScheduled")
        default:
            break
        }

        guard background?.preset == .photo else
        {
            return nil
        }

        if let draftPhoto
        {
            return UIImage(data: draftPhoto)
        }

        return CollectionBackgroundPhotoStore.image(named: background?.photoFileName)
    }

    ///
    /// @fcn        CollectionBackgroundSurface.body
    /// @brief      Build the collection background surface interface
    /// @details    Composes `GeometryReader`, `ZStack` and `LinearGradient` for
    ///             CollectionBackgroundSurface
    ///
    /// @return     (some View) collection background surface content
    ///
    var body: some View         /* Collection Background Surface layout */
    {
        GeometryReader
        {
            geometry in
            ZStack
            {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                if let photo
                {
                    Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    Color.black.opacity(0.30)
                    LinearGradient(colors: [.black.opacity(0.32), .clear], startPoint: .top, endPoint: .center)
                }
                else if let preset = background?.preset, preset != .photo, preset != .plain
                {
                    Canvas
                    {
                        context, size in

                        var grain = Path()      /* Grain operation value */

                        for row in stride(from: 0, through: Int(size.height), by: 7)
                        {
                            for column in stride(from: 0, through: Int(size.width), by: 7)
                            {
                                let shift = (row * 17 + column * 13) % 5        /* Shift operation value */

                                grain.addEllipse(
                                    in: CGRect(x: CGFloat(column + shift), y: CGFloat(row), width: 0.8, height: 0.8))
                            }
                        }

                        context.fill(grain, with: .color(.white.opacity(0.12)))
                        if preset == .linen || preset == .sandstone
                        {
                            var weave = Path()          /* Weave operation value */

                            for x in stride(from: 0, through: Int(size.width), by: 4)
                            {
                                weave.move(to: CGPoint(x: x, y: 0));

                                weave.addLine(to: CGPoint(x: CGFloat(x), y: size.height))
                            }

                            context.stroke(weave, with: .color(.white.opacity(0.045)), lineWidth: 0.5)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .accessibilityHidden(true)
    }
}


///
/// Supplies the resolved parent subtitle style to nested presentations
///
/// @section    Purpose
///     Keeps inheritance available in previews, navigation destinations, and appearance sheets
///     while allowing each item to apply its own optional override
///
private struct SubtitleItalicKey: EnvironmentKey
{
    static let defaultValue = false     /* Fallback environment value */
}


///
/// Exposes the parent subtitle style within the workspace
///
/// @section    Purpose
///     Carries a display-only inherited value without rewriting descendants' stored appearance
///
extension EnvironmentValues
{
    ///
    /// @fcn        EnvironmentValues.inheritedSubtitleItalic
    /// @brief      Check the inherited subtitle italic condition for EnvironmentValues
    /// @details    Uses `SubtitleItalicKey` as the environment key for reading and writing this
    ///             value
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var inheritedSubtitleItalic: Bool           /* Inherited subtitle styling */
    {
        get
        {
            self[SubtitleItalicKey.self]
        }
        set
        {
            self[SubtitleItalicKey.self] = newValue
        }
    }
}


/// @section Purpose
///     Apply subdued completed-item title typography without changing unfinished titles
extension View
{
    ///
    /// @fcn        View.completedItemTitle(_:font:color:)
    /// @brief      Render completed Card and Note titles with consistent subdued typography
    /// @details    Composes `Color` and `UIColor` for View
    ///
    /// @param[in]  checked  Canonical completion state
    /// @param[in]  font     Existing title font retained for unfinished items
    /// @param[in]  color    Existing title color retained for unfinished items
    ///
    /// @return     (some View) regular-weight italic grey completed title, or its normal styling
    ///
    func completedItemTitle(_ checked: Bool, font: Font = .body, color: Color = .primary) -> some View
    {
        self
            .font(checked ? font.weight(.regular).italic() : font)
            .foregroundStyle(checked ? Color(uiColor: UIColor
                {
                    traits in
                    traits.userInterfaceStyle == .dark ? .lightGray : .darkGray
                }) : color)
    }
}


///
/// Completed item icon slant
///
/// @section    Purpose
///     A centered shear gives image icons an italic lean without rotating their baseline
///
private struct CompletedItemIconSlant: GeometryEffect
{
    var amount: CGFloat

    ///
    /// @fcn        CompletedItemIconSlant.animatableData
    /// @brief      Resolve animatable data for CompletedItemIconSlant
    /// @details    Sets `amount` before returning
    ///
    /// @return     (CGFloat) animatable data
    ///
    var animatableData: CGFloat
    {
        get { amount }
        set { amount = newValue }
    }

    ///
    /// @fcn        CompletedItemIconSlant.effectValue(size:)
    /// @brief      Slant the icon forward while preserving its center and layout size
    /// @details    Uses `ProjectionTransform` and `CGAffineTransform`
    ///
    /// @param[in]  size  Available dimensions
    ///
    /// @return     (ProjectionTransform) horizontal shear around the icon's vertical center
    ///
    func effectValue(size: CGSize) -> ProjectionTransform
    {
        ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: -amount, d: 1,
            tx: amount * size.height / 2, ty: 0))
    }
}

/// @section Purpose
///     Match completed-item image icons to the italic title treatment
extension View
{
    ///
    /// @fcn        View.completedItemIcon(_:)
    /// @brief      Match a completed item's icon to its italic title
    /// @details    Composes `CompletedItemIconSlant` for View
    ///
    /// @param[in]  checked  Canonical completion state
    ///
    /// @return     (some View) gently slanted completed icon, or its upright original
    ///
    func completedItemIcon(_ checked: Bool) -> some View
    {
        modifier(CompletedItemIconSlant(amount: checked ? 0.22 : 0))
    }
}
