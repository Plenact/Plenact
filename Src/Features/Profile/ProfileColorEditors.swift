// --------------------------------------------------------------------------------------------------
// @file       ProfileColorEditors.swift
// @brief      Local avatar and accessible color editing
// @details    Provides photo cropping, icon choices, color maps, presets, and RGB controls without
//             remote identity or authentication
//
// --------------------------------------------------------------------------------------------------
import ImageIO
import PhotosUI
import SwiftUI
import UIKit


// -------------------------------------- MARK: - Avatar Palette ------------------------------- //


///
/// Provides SwiftUI display formatting for the Codable profile color model
///
/// @section    Purpose
///     Keep color presentation helpers outside the local profile data model
///
extension ProfileColor
{
    ///
    /// @fcn        ProfileColor.color
    /// @brief      Resolve the palette token to its SwiftUI color
    /// @details    Keeps SwiftUI presentation outside the Codable profile model
    ///
    /// @return     (Color) avatar presentation color
    ///
    var color: Color            /* Resolved color value */
    {                           /* Avatar color         */
        switch legacyToken
        {
        case "teal":
            Color.teal
        case "blue":
            Color.blue
        case "green":
            Color.green
        case "orange":
            Color.orange
        case "graphite":
            Color.gray
        default:
            Color(red: red, green: green, blue: blue)
        }
    }


    ///
    /// @fcn        ProfileColor.hexString
    /// @brief      Format the profile color as an RGB hexadecimal string
    /// @details    Clamps each component to the unit range before converting to a byte
    ///
    /// @return     (String) six-digit RGB color prefixed with #
    ///
    /// @pre        The color stores RGB component values
    /// @post       The stored color remains unchanged
    ///
    var hexString: String       /* Hex string                      */
    {                           /* Six-digit RGB hexadecimal value */
        String(
            format: "#%02X%02X%02X",
            Int(min(max(red, 0), 1) * 255),
            Int(min(max(green, 0), 1) * 255),
            Int(min(max(blue, 0), 1) * 255)
        )
    }
}


///
/// Provides display labels and SF Symbols for profile avatar icon choices
///
/// @section    Purpose
///     Resolve persisted icon tokens into the text and imagery used by SwiftUI
///
extension ProfileAvatarIcon
{
    ///
    /// @fcn        ProfileAvatarIcon.title
    /// @brief      Return a display title for an avatar icon choice
    /// @details    Maps each persisted icon case to its user-facing name
    ///
    /// @return     (String) display title for this icon
    ///
    var title: String           /* User-facing title             */
    {                           /* User-facing avatar icon title */
        switch self
        {
        case .initials:
                    "Initials"
        case .person:
                    "Person"
        case .personCircle:
                    "Portrait"
        case .smilingFace:
                    "Smile"
        case .leaf:
                    "Leaf"
        case .sun:
                    "Sun"
        case .moon:
                    "Moon"
        case .sparkles:
                    "Sparkles"
        case .bolt:
                    "Bolt"
        case .heart:
                    "Heart"
        case .star:
                    "Star"
        case .cloud:
                    "Cloud"
        }
    }


    ///
    /// @fcn        ProfileAvatarIcon.symbolName
    /// @brief      Return the SF Symbol associated with an avatar icon choice
    /// @details    Initials use no symbol; the remaining cases map to built-in symbols
    ///
    /// @return     (String?) SF Symbol name, or nil for initials
    ///
    var symbolName: String?     /* Symbol name                    */
    {                           /* SF Symbol for this icon choice */
        switch self
        {
        case .initials:
            nil
        case .person:
                    "person.fill"
        case .personCircle:
                    "person.crop.circle.fill"
        case .smilingFace:
                    "face.smiling"
        case .leaf:
                    "leaf.fill"
        case .sun:
                    "sun.max.fill"
        case .moon:
                    "moon.stars.fill"
        case .sparkles:
                    "sparkles"
        case .bolt:
                    "bolt.fill"
        case .heart:
                    "heart.fill"
        case .star:
                    "star.fill"
        case .cloud:
                    "cloud.sun.fill"
        }
    }
}


///
/// Edits a profile avatar's icon, colors, or locally selected photo
///
/// @section    Purpose
///     Stage avatar changes locally and commit them only when the picker is saved
///
struct ProfileAvatarIconPicker: View
{
    @Binding var selection:       ProfileAvatarIcon                     /* Parent's saved icon choice             */
    @Binding var avatarColor:     ProfileAvatarColor                    /* Parent's saved avatar background       */
    @Binding var foregroundColor: ProfileAvatarForegroundColor          /* Parent's saved icon and initials color */
    @Binding var photoData:       Data?                                 /* Parent's saved in-memory photo bytes   */
    let displayName:              String                                /* Name used to preview initials          */
    let onRemoveProfile: (() -> Void)?

    @Environment(\.dismiss) private var dismiss                                 /* Picker dismissal action                 */
    @State private var draftIcon:            ProfileAvatarIcon                  /* Unsaved icon selection                  */
    @State private var draftAvatarColor:     ProfileAvatarColor                 /* Unsaved avatar background               */
    @State private var draftForegroundColor: ProfileAvatarForegroundColor       /* Unsaved foreground color                */
    @State private var isEditingColorMap = false                                /* Whether a nested color editor is active */
    @State private var isLoadingPhoto    = false                                /* Whether selected photo data is loading  */

    @State private var draftPhotoData: Data?                    /* Unsaved photo bytes               */
    @State private var selectedPhoto:  PhotosPickerItem?        /* Current system photo selection    */
    @State private var cropImage:      AvatarCropImage?         /* Image awaiting crop confirmation  */
    @State private var photoError: String?                      /* Photo selection or decoding error */

    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 12)]       /* Adaptive icon-grid layout */


    ///
    /// @fcn        ProfileAvatarIconPicker.init(selection:avatarColor:foregroundColor:photoData:displayName:)
    /// @brief      Initialize the avatar editor from parent bindings
    /// @details    Copies current selections into local draft state so Cancel does not commit edits
    ///
    /// @param[in]  selection        Parent binding for the selected icon
    /// @param[in]  avatarColor      Parent binding for the avatar background
    /// @param[in]  foregroundColor  Parent binding for icon and initials color
    /// @param[in]  photoData        Parent binding for optional photo bytes
    /// @param[in]  displayName      Name used for the initials preview
    ///
    /// @return     (ProfileAvatarIconPicker) initialized avatar editor
    ///
    init(
        selection:       Binding<ProfileAvatarIcon>,
        avatarColor:     Binding<ProfileAvatarColor>,
        foregroundColor: Binding<ProfileAvatarForegroundColor>,
        photoData:       Binding<Data?>,
        displayName:     String,
        onRemoveProfile: (() -> Void)? = nil
    )
    {
        _selection = selection
        _avatarColor = avatarColor
        _foregroundColor = foregroundColor
        _photoData = photoData
        self.displayName = displayName
        self.onRemoveProfile = onRemoveProfile
        _draftIcon = State(initialValue: selection.wrappedValue)
        _draftAvatarColor = State(initialValue: avatarColor.wrappedValue)
        _draftForegroundColor = State(initialValue: foregroundColor.wrappedValue)
        _draftPhotoData = State(initialValue: photoData.wrappedValue)
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.initials
    /// @brief      Derive the initials shown in the avatar preview
    /// @details    Uses the local-profile initials formatting for the current display name
    ///
    /// @return     (String) one or two uppercase initials, or the profile fallback
    ///
    private var initials: String                        /* Local profile initials                        */
    {                                                   /* Preview initials for the current display name */
        LocalProfile(displayName: displayName).initials
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.saveSelection()
    /// @brief      Commit the staged avatar choices to the parent bindings
    /// @details    Copies the draft icon, colors, and photo bytes before dismissing the picker
    ///
    /// @return     (Void) updates the parent selection and closes the picker
    ///
    /// @pre        Draft avatar values contain the choices to retain
    /// @post       Parent bindings match the draft values
    ///
    private func saveSelection()
    {
        selection = draftIcon
        avatarColor = draftAvatarColor
        foregroundColor = draftForegroundColor
        photoData = draftPhotoData

        dismiss()
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.previewHeader
    /// @brief      Build the current avatar preview header
    /// @details    Renders the draft appearance beside the display name
    ///
    /// @return     (some View) avatar preview and profile name
    ///
    private var previewHeader: some View        /* Preview header                        */
    {                                           /* Draft avatar preview and display name */
        HStack(spacing: 14)
        {
            ProfileAvatarView(
                profile: LocalProfile(
                    displayName: displayName, avatarColor: draftAvatarColor,
                    avatarIcon: draftIcon, avatarForegroundColor: draftForegroundColor
                ),
                size: 60,
                photoData: draftPhotoData
            )

            VStack(alignment: .leading, spacing: 3)
            {
                Text(displayName.isEmpty ? "Local profile" : displayName)
                .font(.headline)
                Text("Preview")
                .font(.caption)
                .foregroundStyle(.secondary)
            }


            Spacer(minLength: 0)
        }

        .padding(.horizontal)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.colorControls
    /// @brief      Build controls for avatar background and foreground colors
    /// @details    Opens the color-map picker with role-appropriate presets
    ///
    /// @return     (some View) navigation links for the two avatar colors
    ///
    private var colorControls: some View                /* Color controls                */
    {                                                   /* Profile avatar color controls */
        VStack(alignment: .leading, spacing: 10)
        {
            NavigationLink
            {
                ProfileColorMapPicker(
                    title: "Avatar color",
                    selection: $draftAvatarColor,
                    defaultColor: .teal,
                    presets: [
                        .init(name: "Teal", color: .teal),
                        .init(name: "Blue", color: .blue),
                        .init(name: "Green", color: .green),
                        .init(name: "Orange", color: .orange),
                        .init(name: "Graphite", color: .graphite)
                    ]
                )
                .onAppear
                {
                    isEditingColorMap = true
                }
                .onDisappear
                {
                    isEditingColorMap = false
                }
            }
            label:
            {
                colorSettingRow("Avatar color", color: draftAvatarColor)
            }

            .buttonStyle(.plain)

            NavigationLink
            {
                ProfileColorMapPicker(
                    title: "Icon and initials",
                    selection: $draftForegroundColor,
                    defaultColor: .white,
                    presets: [
                        .init(name: "White", color: .white),
                        .init(name: "Charcoal", color: .charcoal),
                        .init(name: "Lemon", color: .lemon),
                        .init(name: "Sky", color: .sky),
                        .init(name: "Coral", color: .coral)
                    ]
                )
                .onAppear
                {
                    isEditingColorMap = true
                }
                .onDisappear
                {
                    isEditingColorMap = false
                }
            }
            label:
            {
                colorSettingRow("Icon and initials", color: draftForegroundColor)
            }

            .buttonStyle(.plain)
        }

        .padding()
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.iconGrid
    /// @brief      Build the built-in avatar icon selection grid
    /// @details    Updates the icon draft and clears a selected photo when an icon is chosen
    ///
    /// @return     (some View) selectable grid of supported avatar icons
    ///
    private var iconGrid: some View                     /* Icon grid                   */
    {                                                   /* Selectable avatar icon grid */
        VStack(alignment: .leading, spacing: 10)
        {
            Text("Choose an icon")
            .font(.headline)

            LazyVGrid(columns: columns, spacing: 8)
            {
                ForEach(ProfileAvatarIcon.allCases)
                {
                    icon in
                    Button
                    {
                        draftIcon = icon
                        draftPhotoData = nil
                    }
                    label:
                    {
                        VStack(spacing: 6)
                        {
                            avatarPreview(
                                icon: icon, background: draftAvatarColor, foreground: draftForegroundColor, size: 42)

                            Text(icon.title)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        }

                        .frame(maxWidth: .infinity, minHeight: 68)
                        .background(
                            draftIcon == icon ? Color.accentColor.opacity(0.12) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .overlay
                        {
                            RoundedRectangle(cornerRadius: 8)
                            .stroke(
                                draftIcon == icon ? Color.accentColor : Color.secondary.opacity(0.22),
                                lineWidth: draftIcon == icon ? 2 : 1
                            )
                        }

                        .contentShape(RoundedRectangle(cornerRadius: 8))
                    }

                    .buttonStyle(.plain)
                    .accessibilityLabel(icon.title)
                    .accessibilityValue(draftIcon == icon ? "Selected" : "")
                    .accessibilityHint("Select this profile icon")
                }
            }
        }

        .padding(.horizontal)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.body
    /// @brief      Build the avatar selection and photo-import interface
    /// @details    Loads selected photos for cropping and exposes staged icon, color, and photo
    ///             changes
    ///
    /// @return     (some View) avatar editor with photo selection and Save/Cancel actions
    ///
    var body: some View         /* Profile Avatar Icon Picker layout */
    {                           /* Avatar icon and photo picker      */
        VStack(spacing: 0)
        {
            previewHeader

            ScrollView
            {
                VStack(spacing: 10)
                {
                    PhotosPicker(selection: $selectedPhoto, matching: .images)
                    {
                        Label(draftPhotoData == nil ? "Choose Photo" : "Replace Photo", systemImage:
                            "photo"
                        )
                    }

                    .disabled(isLoadingPhoto)

                    if isLoadingPhoto
                    {
                        ProgressView()
                    }


                    if draftPhotoData != nil
                    {
                        Button("Remove Photo", role: .destructive)
                        {
                            draftPhotoData = nil
                        }
                    }
                    else
                    {
                        colorControls
                    }
                }
                .padding(.top, 12)

                iconGrid
                    .padding(.top, 50)
            }
            .frame(maxHeight: .infinity)

            if let onRemoveProfile
            {
                Rectangle()
                    .fill(Color.secondary.opacity(0.3))
                    .frame(height: 1)
                    .padding(.vertical, 12)
                LocalProfileRemovalButton(onRemove: onRemoveProfile)
                    .accessibilityIdentifier("profile.icon.removeLocalProfile")
                    .padding(.bottom, 5)
                Text("Choose whether to keep your Cards, Notes and other local data.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        }

        .navigationTitle("Choose Icon")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .task(id: selectedPhoto)
        {
            guard let selectedPhoto else
            {                                   /* Chosen Photos picker item */
                return
            }


            isLoadingPhoto = true

            defer
            {
                isLoadingPhoto = false
            }


            do
            {
                guard
                let data = try await selectedPhoto.loadTransferable(
                    type: Data.self),                                   /* Transferred photo bytes    */
                let image = AvatarPhotoCrop.image(from: data)
                else
                {                                               /* Decoded photo for cropping */
                    throw CocoaError(.fileReadCorruptFile)
                }


                guard !Task.isCancelled else
                {
                    return
                }


                cropImage = AvatarCropImage(image: image)
            }
            catch
            {
                if !Task.isCancelled
                {
                    photoError = error.localizedDescription
                }
            }
        }

        .sheet(item: $cropImage, onDismiss:
            {
                selectedPhoto = nil
            })
        {
            crop in
            AvatarPhotoCropView(image: crop.image)
            {
                data in

                draftPhotoData = data
            }
        }

        .alert(
            "Could not load photo",
            isPresented: Binding(
                get:
                {
                    photoError != nil
                },
                set:
                {
                    if !$0
                    {
                        photoError = nil;
                        selectedPhoto = nil
                    }
                }
            )
        )
        {
            Button("OK", role: .cancel)
            {
                photoError = nil;
                selectedPhoto = nil
            }
        }
        message:
        {
            Text(photoError ?? "")
        }
        .toolbar
        {
            if !isEditingColorMap
            {
                ToolbarItem(placement: .topBarLeading)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }


                ToolbarItem(placement: .topBarTrailing)
                {
                    Button("Save", action: saveSelection)
                }
            }
        }
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.colorSettingRow(_:color:)
    /// @brief      Build a row describing one selected avatar color
    /// @details    Shows its label, color swatch, hexadecimal value, and navigation affordance
    ///
    /// @param[in]  title  Color role displayed in the row
    /// @param[in]  color  Current color value for that role
    ///
    /// @return     (some View) tappable-style color setting row
    ///
    private func colorSettingRow(_ title: String, color: ProfileColor) -> some View
    {
        HStack(spacing: 10)
        {
            Text(title)
            Spacer()
            Circle()
            .fill(color.color)
            .frame(width: 20, height: 20)
            .overlay
            {
                Circle()
                .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1)
            }

            Text(color.hexString)
            .font(.caption.monospaced())
            .foregroundStyle(.secondary)
            Image(systemName: "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.tertiary)
        }

        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }


    ///
    /// @fcn        ProfileAvatarIconPicker.avatarPreview(icon:background:foreground:size:)
    /// @brief      Render one icon choice using the current color draft
    /// @details    Displays the SF Symbol or profile initials within a circular color swatch
    ///
    /// @param[in]  icon        Icon represented by the preview
    /// @param[in]  background  Avatar circle background
    /// @param[in]  foreground  Icon or initials foreground
    /// @param[in]  size        Diameter of the preview
    ///
    /// @return     (some View) circular avatar preview
    ///
    private func avatarPreview(
        icon:       ProfileAvatarIcon,
        background: ProfileAvatarColor,
        foreground: ProfileAvatarForegroundColor,
        size:       CGFloat
    ) -> some View
    {
        ZStack
        {
            Circle()
            .fill(background.color)
            .frame(width: size, height: size)

            if let symbolName = icon.symbolName
            {                                   /* SF Symbol for the selected icon */
                Image(systemName: symbolName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(foreground.color)
            }
            else
            {
                Text(initials)
                .font(.system(size: size * 0.36, weight: .semibold))
                .foregroundStyle(foreground.color)
            }
        }

        .accessibilityHidden(true)
    }
}


///
/// Identifies a decoded image being presented to the avatar crop flow
///
/// @section    Purpose
///     Make the pending crop image usable as an identifiable SwiftUI sheet item
///
struct AvatarCropImage: Identifiable
{
    let id = UUID()             /* Identity for the pending crop presentation */
    let image: UIImage          /* Decoded source image                       */
}


///
/// Decodes, constrains, and renders square avatar-photo crops
///
/// @section    Purpose
///     Share image preparation and crop geometry between photo selection and the crop interface
///
enum AvatarPhotoCrop
{
    ///
    /// @fcn        AvatarPhotoCrop.image(from:)
    /// @brief      Decode image data into a transformed thumbnail
    /// @details    Applies image orientation and limits the thumbnail's longest edge to 2048 pixels
    ///
    /// @param[in]  data  Encoded image bytes selected by the user
    ///
    /// @return     (UIImage?) decoded thumbnail, or nil when ImageIO cannot create one
    ///
    /// @pre        data contains an image representation supported by ImageIO
    /// @post       The source data remains unchanged
    ///
    static func image(from data: Data) -> UIImage?
    {
        guard
        let source = CGImageSourceCreateWithData(data as CFData, nil),          /* ImageIO source for the selected photo */
        let thumbnail = CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
            ] as CFDictionary)                                  /* Orientation-correct downsampled photo */
        else
        {
            return nil
        }

        return UIImage(cgImage: thumbnail)
    }


    ///
    /// @fcn        AvatarPhotoCrop.constrainedOffset(_:imageSize:side:zoom:)
    /// @brief      Clamp a crop offset so the crop remains covered by the image
    /// @details    Computes the visible overflow at the requested zoom and bounds horizontal and
    ///             vertical movement independently
    ///
    /// @param[in]  offset     Requested image translation in points
    /// @param[in]  imageSize  Source image dimensions
    /// @param[in]  side       Square crop viewport side length
    /// @param[in]  zoom       Image magnification factor
    ///
    /// @return     (CGSize) offset limited to the available image overflow
    ///
    static func constrainedOffset(_ offset: CGSize, imageSize: CGSize, side: CGFloat, zoom: CGFloat) -> CGSize
    {
        let scale           = max(side / imageSize.width, side / imageSize.height) * zoom       /* Aspect-fill crop scale           */
        let horizontalLimit = max(0, (imageSize.width * scale - side) / 2)                      /* Maximum horizontal crop movement */
        let verticalLimit   = max(0, (imageSize.height * scale - side) / 2)                     /* Maximum vertical crop movement   */

        return CGSize(
            width: min(max(offset.width, -horizontalLimit), horizontalLimit),
            height: min(max(offset.height, -verticalLimit), verticalLimit)
        )
    }


    ///
    /// @fcn        AvatarPhotoCrop.jpeg(image:side:zoom:offset:)
    /// @brief      Render the selected crop as a square JPEG
    /// @details    Draws the constrained image region into a 512-by-512 opaque renderer
    ///
    /// @param[in]  image   Source photo to crop
    /// @param[in]  side    Crop viewport side length in points
    /// @param[in]  zoom    Image magnification factor
    /// @param[in]  offset  Requested image translation in points
    ///
    /// @return     (Data?) JPEG bytes, or nil for invalid dimensions or failed encoding
    ///
    /// @pre        side and image dimensions are positive for a crop to be produced
    /// @post       The source image remains unchanged
    ///
    static func jpeg(image: UIImage, side: CGFloat, zoom: CGFloat, offset: CGSize) -> Data?
    {
        guard side > 0, image.size.width > 0, image.size.height > 0 else
        {
            return nil
        }


        let scale =                                             /* Current layout scale */
        max(side / image.size.width, side / image.size.height)
        * zoom                                                          /* Aspect-fill crop scale                   */
        let offset = constrainedOffset(                                 /* Current position offset                  */
            offset, imageSize: image.size, side: side, zoom: zoom)      /* Bounded crop translation                 */
        let outputScale = 512 / side                                    /* Convert viewport points to output pixels */
        let format      = UIGraphicsImageRendererFormat()               /* Square JPEG renderer settings            */

        format.scale = 1
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(                         /* Image rendering context */
            size: CGSize(width: 512, height: 512), format: format)      /* 512-pixel crop renderer */

        return renderer.image
        {
            _ in
            image.draw(
                in: CGRect(
                    x: ((side - image.size.width * scale) / 2 + offset.width) * outputScale,
                    y: ((side - image.size.height * scale) / 2 + offset.height) * outputScale,
                    width: image.size.width * scale * outputScale,
                    height: image.size.height * scale * outputScale
                ))
        } .jpegData(compressionQuality: 0.9)
    }
}


///
/// Lets the user position and magnify a photo inside a circular avatar crop
///
/// @section    Purpose
///     Provide direct-manipulation and directional controls before saving a square JPEG crop
///
struct AvatarPhotoCropView: View
{
    let image:      UIImage                                     /* Decoded source photo                */
    let onUsePhoto: (Data) -> Void                              /* Callback receiving the cropped JPEG */
    @Environment(\.dismiss) private var dismiss                 /* Crop-sheet dismissal action         */
    @State private var zoom:                 CGFloat = 1        /* Current image zoom                  */
    @State private var offset:               CGSize  = .zero    /* Current image translation           */
    @State private var cropSide:             CGFloat = 1        /* Current square crop viewport side   */
    @GestureState private var drag:          CGSize  = .zero    /* In-progress drag translation        */
    @GestureState private var magnification: CGFloat = 1        /* In-progress pinch scale             */
    @State private var cropFailed                    = false    /* Whether crop rendering failed       */


    ///
    /// @fcn        AvatarPhotoCropView.stage(side:)
    /// @brief      Build the interactive crop viewport
    /// @details    Constrains the image to the square crop and applies drag and magnification
    ///             gestures
    ///
    /// @param[in]  side  Side length of the crop viewport
    ///
    /// @return     (some View) clipped image with crop mask and gestures
    ///
    /// @pre        image has positive dimensions and side is positive
    /// @post       User interaction updates the crop view's zoom and offset state
    ///
    private func stage(side: CGFloat) -> some View
    {
        let currentZoom   = min(max(zoom * magnification, 1), 6)                                /* Zoom including the in-progress pinch */
        let currentOffset = AvatarPhotoCrop.constrainedOffset(                                  /* Drag-adjusted, bounded crop position */
            CGSize(width: offset.width + drag.width, height: offset.height + drag.height),
            imageSize: image.size, side: side, zoom: currentZoom
        )
        let scale =                                                             /* Current layout scale      */
        max(side / image.size.width, side / image.size.height) * currentZoom    /* Aspect-fill display scale */

        return ZStack
        {
            Image(uiImage: image)
            .resizable()
            .frame(width: image.size.width * scale, height: image.size.height * scale)
            .offset(currentOffset)
            .frame(width: side, height: side)

            Path
            {
                path in
                path.addRect(CGRect(x: 0, y: 0, width: side, height: side))
                path.addEllipse(in: CGRect(x: 0, y: 0, width: side, height: side))
            }

            .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
            .frame(width: side, height: side)
            .allowsHitTesting(false)

            Circle()
            .strokeBorder(.white, lineWidth: 2)
            .frame(width: side, height: side)
            .allowsHitTesting(false)
        }

        .frame(width: side, height: side)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture()
            .updating($drag)
            {
                value, state, _ in

                state = value.translation
            }
            .onEnded
            {
                value in

                offset = AvatarPhotoCrop.constrainedOffset(
                    CGSize(
                        width: offset.width + value.translation.width,
                        height: offset.height + value.translation.height),
                    imageSize: image.size, side: side, zoom: zoom
                )
            }
        )
        .simultaneousGesture(
            MagnificationGesture()
            .updating($magnification)
            {
                value, state, _ in

                state = value
            }
            .onEnded
            {
                value in

                zoom = min(max(zoom * value, 1), 6)
                offset = AvatarPhotoCrop.constrainedOffset(offset, imageSize: image.size, side: side, zoom: zoom)
            }
        )
        .accessibilityLabel("Avatar photo crop")
        .onAppear
        {
            cropSide = side
        }
        .onChange(of: side)
        {
            oldSide, newSide in

            offset = CGSize(width: offset.width * newSide / oldSide, height: offset.height * newSide / oldSide)
            cropSide = newSide
        }
    }


    ///
    /// @fcn        AvatarPhotoCropView.body
    /// @brief      Build the avatar photo crop screen
    /// @details    Combines the crop viewport, zoom and movement controls, and JPEG save action
    ///
    /// @return     (some View) interactive crop screen with Cancel and Use Photo actions
    ///
    /// @pre        image and crop callback are configured
    /// @post       Use Photo returns cropped data only when rendering succeeds
    ///
    var body: some View         /* Avatar Photo Crop layout       */
    {                           /* Interactive avatar crop screen */
        NavigationStack
        {
            GeometryReader
            {
                geometry in

                let side = max(                                                         /* Current drawing side */
                    1, min(geometry.size.width - 32, geometry.size.height - 160, 360))          /* Available square crop viewport */

                VStack(spacing: 16)
                {
                    stage(side: side)

                    HStack
                    {
                        Image(systemName: "minus.magnifyingglass")
                        Slider(value: $zoom, in: 1 ... 6)
                        .accessibilityLabel("Photo zoom")
                        Image(systemName: "plus.magnifyingglass")
                    }

                    .frame(maxWidth: 360)

                    HStack(spacing: 20)
                    {
                        Button
                        {
                            offset.width -= side / 10
                        }
                        label:
                        {
                            Image(systemName: "arrow.left")
                        }
                        .accessibilityLabel("Move photo left")
                        Button
                        {
                            offset.height -= side / 10
                        }
                        label:
                        {
                            Image(systemName: "arrow.up")
                        }
                        .accessibilityLabel("Move photo up")
                        Button
                        {
                            offset.height += side / 10
                        }
                        label:
                        {
                            Image(systemName: "arrow.down")
                        }
                        .accessibilityLabel("Move photo down")
                        Button
                        {
                            offset.width += side / 10
                        }
                        label:
                        {
                            Image(systemName: "arrow.right")
                        }
                        .accessibilityLabel("Move photo right")
                        Button("Reset")
                        {
                            zoom = 1;
                            offset = .zero
                        }
                    }

                    .buttonStyle(.bordered)
                }

                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }

            .navigationTitle("Crop Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .topBarLeading)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }


                ToolbarItem(placement: .topBarTrailing)
                {
                    Button("Use Photo")
                    {
                        if let data = AvatarPhotoCrop.jpeg(image: image, side: cropSide, zoom: zoom, offset: offset)
                        {                       /* Successfully rendered crop JPEG */
                            onUsePhoto(data)
                            dismiss()
                        }
                        else
                        {
                            cropFailed = true
                        }
                    }
                }
            }

            .alert("Could not crop photo", isPresented: $cropFailed)
            {
                Button("OK", role: .cancel)
                {
                }
            }
        }

        .presentationDetents([.large])
    }
}


///
/// Names one preset color offered by the profile color picker
///
/// @section    Purpose
///     Pair a user-facing preset label with its profile color value
///
struct ProfileColorPreset: Identifiable
{
    let name:  String           /* Display name for the preset */
    let color: ProfileColor     /* Preset color value          */

    ///
    /// @fcn        ProfileColorPreset.id
    /// @brief      Expose the preset name as its SwiftUI identity
    /// @details    Preset names are used as the stable identity in this picker
    ///
    /// @return     (String) preset name
    ///
    var id: String      /* Record or view identity */
    {
        name
    }           /* Stable preset identity */
}


///
/// Edits a profile color with a color map, brightness control, and named presets
///
/// @section    Purpose
///     Keep color adjustments in a draft until the user confirms the selection
///
struct ProfileColorMapPicker: View
{
    let title:                String                    /* Color role shown in navigation and preview */
    let defaultColor:         ProfileColor              /* Role-specific default choice               */
    let presets:              [ProfileColorPreset]      /* Named colors available for quick selection */
    @Binding var selection:   ProfileColor              /* Parent color value committed on save       */
    private let initialColor: ProfileColor              /* Value used by Reset                        */

    @Environment(\.dismiss) private var dismiss         /* Picker dismissal action                 */
    @State private var hue:        Double               /* Draft hue component                     */
    @State private var saturation: Double               /* Draft saturation component              */
    @State private var brightness: Double               /* Draft brightness component              */
    @State private var isEditingRGB = false             /* Whether the nested RGB editor is active */


    ///
    /// @fcn        ProfileColorMapPicker.init(title:selection:defaultColor:presets:)
    /// @brief      Initialize color-picker state from the current selection
    /// @details    Converts the initial RGB value to HSB components for interactive editing
    ///
    /// @param[in]  title         Color role shown by the picker
    /// @param[in]  selection     Parent binding updated on Save
    /// @param[in]  defaultColor  Role-specific default color
    /// @param[in]  presets       Named quick-selection colors
    ///
    /// @return     (ProfileColorMapPicker) initialized color editor
    ///
    init(
        title:        String,
        selection:    Binding<ProfileColor>,
        defaultColor: ProfileColor,
        presets:      [ProfileColorPreset]
    )
    {
        self.title = title
        self.defaultColor = defaultColor
        self.presets = presets
        _selection = selection
        initialColor = selection.wrappedValue

        let components = selection.wrappedValue.hueSaturationBrightness         /* Initial selection's HSB components */

        _hue = State(initialValue: components.hue)
        _saturation = State(initialValue: components.saturation)
        _brightness = State(initialValue: components.brightness)
    }


    ///
    /// @fcn        ProfileColorMapPicker.selectedColor
    /// @brief      Resolve the current HSB draft to an RGB profile color
    /// @details    Converts the color-map and brightness state for display and saving
    ///
    /// @return     (ProfileColor) color represented by the current draft
    ///
    private var selectedColor: ProfileColor                                     /* Selected color                             */
    {                                                                           /* Profile color represented by the HSB draft */
        ProfileColor(hue: hue, saturation: saturation, brightness: brightness)
    }


    ///
    /// @fcn        ProfileColorMapPicker.saveSelection()
    /// @brief      Commit the selected color to its parent binding
    /// @details    Writes the current HSB-derived color and dismisses the picker
    ///
    /// @return     (Void) updates selection and closes the picker
    ///
    private func saveSelection()
    {
        selection = selectedColor

        dismiss()
    }


    ///
    /// @fcn        ProfileColorMapPicker.resetColor()
    /// @brief      Restore the color that was selected when the picker opened
    /// @details    Reloads the initial RGB value into the editable HSB state
    ///
    /// @return     (Void) resets the current color draft
    ///
    private func resetColor()
    {
        setColor(initialColor)
    }


    ///
    /// @fcn        ProfileColorMapPicker.useDefaultColor()
    /// @brief      Select the role-specific default color
    /// @details    Loads the configured default into the editable HSB state
    ///
    /// @return     (Void) updates the current color draft
    ///
    private func useDefaultColor()
    {
        setColor(defaultColor)
    }


    ///
    /// @fcn        ProfileColorMapPicker.setColor(_:)
    /// @brief      Load an RGB profile color into the editable HSB state
    /// @details    Uses the model conversion to update hue, saturation, and brightness together
    ///
    /// @param[in]  color  RGB color to display and edit
    ///
    /// @return     (Void) updates the three draft components
    ///
    private func setColor(_ color: ProfileColor)
    {
        let components = color.hueSaturationBrightness          /* Converted HSB components */

        hue = components.hue
        saturation = components.saturation
        brightness = components.brightness
    }


    ///
    /// @fcn        ProfileColorMapPicker.hexEditorLink
    /// @brief      Build the link to direct RGB color editing
    /// @details    Shows the current color and opens ProfileRGBColorEditor for hexadecimal input
    ///
    /// @return     (some View) navigation link for entering RGB values
    ///
    private var hexEditorLink: some View        /* Hex editor link            */
    {                                           /* Link to direct RGB editing */
        NavigationLink
        {
            ProfileRGBColorEditor(color: selectedColor)
            {
                updatedColor in
                setColor(updatedColor)
            }
            .onAppear
            {
                isEditingRGB = true
            }
            .onDisappear
            {
                isEditingRGB = false
            }
        }
        label:
        {
            HStack(spacing: 12)
            {
                Circle()
                .fill(selectedColor.color)
                .frame(width: 48, height: 48)
                .overlay
                {
                    Circle()
                    .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1)
                }


                VStack(alignment: .leading, spacing: 3)
                {
                    Text(title)
                    .font(.headline)
                    Text(selectedColor.hexString)
                    .font(.caption.monospaced())
                    .foregroundStyle(.tint)
                }


                Spacer()
                Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }

            .contentShape(Rectangle())
        }

        .buttonStyle(.plain)
    }


    ///
    /// @fcn        ProfileColorMapPicker.body
    /// @brief      Build the interactive profile color picker
    /// @details    Combines RGB editing, the hue/saturation surface, presets, and brightness control
    ///
    /// @return     (some View) color picker with Reset, Default, Save, and Cancel actions
    ///
    /// @pre        The parent selection and color presets are initialized
    /// @post       The parent value changes only when Save is selected
    ///
    var body: some View                                 /* Profile Color Map Picker layout  */
    {                                                   /* Interactive profile color picker */
        VStack(alignment: .leading, spacing: 20)
        {
            hexEditorLink

            ProfileColorMapSurface(hue: $hue, saturation: $saturation, brightness: brightness)
            .frame(height: 240)

            ScrollView(.horizontal)
            {
                HStack(spacing: 12)
                {
                    ForEach(presets)
                    {
                        preset in
                        Button
                        {
                            setColor(preset.color)
                        }
                        label:
                        {
                            VStack(spacing: 5)
                            {
                                Circle()
                                .fill(preset.color.color)
                                .frame(width: 26, height: 26)
                                .overlay
                                {
                                    Circle()
                                    .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1)
                                }


                                Text(preset.name)
                                .font(.caption2)
                                .lineLimit(1)
                            }

                            .frame(width: 56, height: 48)
                            .contentShape(Rectangle())
                        }

                        .buttonStyle(.plain)
                        .accessibilityLabel("\(preset.name) preset")
                    }
                }

                .padding(.vertical, 2)
            }


            VStack(alignment: .leading, spacing: 8)
            {
                HStack
                {
                    Text("Brightness")
                    Spacer()
                    Text("\(Int((brightness * 100).rounded()))%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }


                Slider(value: $brightness, in: 0 ... 1)
                .tint(selectedColor.color)
            }


            HStack
            {
                Button("Reset", action: resetColor)
                Spacer()
                Button("Default", action: useDefaultColor)
            }


            Spacer(minLength: 0)
        }

        .padding()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar
        {
            if !isEditingRGB
            {
                ToolbarItem(placement: .topBarLeading)
                {
                    Button("Cancel")
                    {
                        dismiss()
                    }
                }


                ToolbarItem(placement: .topBarTrailing)
                {
                    Button("Save", action: saveSelection)
                }
            }
        }
    }
}


///
/// Edits the red, green, and blue channels of a profile color
///
/// @section    Purpose
///     Offer direct RGB channel controls as an alternative to the color map
///
struct ProfileRGBColorEditor: View
{
    let onSave: (ProfileColor) -> Void                  /* Callback receiving the edited profile color */
    @Environment(\.dismiss) private var dismiss         /* Editor dismissal action                     */
    @State private var red:   Double                    /* Draft red channel in the 0...255 range      */
    @State private var green: Double                    /* Draft green channel in the 0...255 range    */
    @State private var blue:  Double                    /* Draft blue channel in the 0...255 range     */


    ///
    /// @fcn        ProfileRGBColorEditor.init(color:onSave:)
    /// @brief      Initialize RGB controls from an existing profile color
    /// @details    Converts normalized color components to 8-bit channel values
    ///
    /// @param[in]  color   Starting color value
    /// @param[in]  onSave  Callback receiving the edited color
    ///
    /// @return     (ProfileRGBColorEditor) initialized RGB editor
    ///
    init(color: ProfileColor, onSave: @escaping (ProfileColor) -> Void)
    {
        self.onSave = onSave
        _red = State(initialValue: color.red * 255)
        _green = State(initialValue: color.green * 255)
        _blue = State(initialValue: color.blue * 255)
    }


    ///
    /// @fcn        ProfileRGBColorEditor.editedColor
    /// @brief      Convert the channel drafts to a profile color
    /// @details    Normalizes each 8-bit channel to the model's RGB component range
    ///
    /// @return     (ProfileColor) color represented by the current channel values
    ///
    private var editedColor: ProfileColor                                       /* Edited color                           */
    {                                                                           /* RGB draft converted to a profile color */
        ProfileColor(red: red / 255, green: green / 255, blue: blue / 255)
    }


    ///
    /// @fcn        ProfileRGBColorEditor.saveColor()
    /// @brief      Return the edited RGB color to the parent picker
    /// @details    Invokes the save callback and dismisses the editor
    ///
    /// @return     (Void) sends the edited color to onSave
    ///
    private func saveColor()
    {
        onSave(editedColor)
        dismiss()
    }


    ///
    /// @fcn        ProfileRGBColorEditor.body
    /// @brief      Build the direct RGB editing interface
    /// @details    Presents one channel control for each component of the profile color
    ///
    /// @return     (some View) RGB editor with Cancel and Save actions
    ///
    /// @pre        The editor has initial channel values and a save callback
    /// @post       The parent color is updated only when Save is selected
    ///
    var body: some View                                 /* Profile RGB Color Editor layout */
    {                                                   /* Direct RGB channel editor       */
        VStack(alignment: .leading, spacing: 20)
        {
            HStack(spacing: 12)
            {
                Circle()
                .fill(editedColor.color)
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 3)
                {
                    Text("RGB color")
                    .font(.headline)
                    Text(editedColor.hexString)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                }
            }


            RGBChannelControl(title: "Red", value: $red)
            RGBChannelControl(title: "Green", value: $green)
            RGBChannelControl(title: "Blue", value: $blue)

            Spacer(minLength: 0)
        }

        .padding()
        .navigationTitle("RGB Values")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(false)
        .toolbar
        {
            ToolbarItem(placement: .cancellationAction)
            {
                Button("Cancel")
                {
                    dismiss()
                }
            }


            ToolbarItem(placement: .confirmationAction)
            {
                Button("Save", action: saveColor)
            }
        }
    }
}


///
/// Edits one 8-bit RGB channel with slider and hexadecimal input
///
/// @section    Purpose
///     Keep slider and two-digit hexadecimal entry synchronized for a single color channel
///
struct RGBChannelControl: View
{
    let title:          String          /* Channel label                        */
    @Binding var value: Double          /* Channel intensity from 0 through 255 */

    @State private var hexValue:          String        /* Editable two-character hexadecimal value */
    @FocusState private var isEditingHex: Bool          /* Whether the text field owns focus        */


    ///
    /// @fcn        RGBChannelControl.init(title:value:)
    /// @brief      Initialize a channel editor with its label and value binding
    /// @details    Formats the current numeric channel value as two hexadecimal digits
    ///
    /// @param[in]  title  Channel label
    /// @param[in]  value  Binding to the numeric channel value
    ///
    /// @return     (RGBChannelControl) initialized channel editor
    ///
    init(title: String, value: Binding<Double>)
    {
        self.title = title
        _value = value
        _hexValue = State(initialValue: Self.hexString(value.wrappedValue))
    }


    ///
    /// @fcn        RGBChannelControl.hexString(_:)
    /// @brief      Format a channel value as two uppercase hexadecimal digits
    /// @details    Rounds the numeric channel value to the nearest integer before formatting
    ///
    /// @param[in]  value  Channel intensity to format
    ///
    /// @return     (String) two-digit hexadecimal channel text
    ///
    private static func hexString(_ value: Double) -> String
    {
        String(format: "%02X", Int(value.rounded()))
    }


    ///
    /// @fcn        RGBChannelControl.body
    /// @brief      Build the slider and hexadecimal field for one channel
    /// @details    Synchronizes typed hexadecimal input with the bound numeric channel value
    ///
    /// @return     (some View) labeled RGB channel control
    ///
    var body: some View         /* RGB Channel Control layout                       */
    {                           /* Slider and hexadecimal input for one RGB channel */
        HStack(spacing: 10)
        {
            Text(title)
            .frame(width: 48, alignment: .leading)

            Slider(value: $value, in: 0 ... 255, step: 1)

            TextField("00", text: $hexValue)
            .frame(width: 54)
            .multilineTextAlignment(.center)
            .textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            .focused($isEditingHex)
            .onChange(of: value)
            {
                _, newValue in
                if !isEditingHex
                {
                    hexValue = Self.hexString(newValue)
                }
            }

            .onChange(of: hexValue)
            {
                _, newValue in

                let validCharacters = Set("0123456789ABCDEF")           /* Accepted hexadecimal digits */
                let normalized      = String(                           /* Comparison-normalized value */
                    newValue.uppercased().filter
                    {
                        validCharacters.contains($0)
                    } .prefix(2))                       /* Uppercase two-digit input   */

                if normalized != newValue
                {
                    hexValue = normalized
                }


                value = normalized.isEmpty ? 0 : Double(UInt8(normalized, radix: 16) ?? 0)
            }

            .onChange(of: isEditingHex)
            {
                _, isEditing in
                if !isEditing
                {
                    hexValue = Self.hexString(value)
                }
            }
        }
    }
}


///
/// Provides an interactive two-dimensional hue and saturation selector
///
/// @section    Purpose
///     Update bound HSB components by direct manipulation and expose adjustable accessibility
///     actions
///
struct ProfileColorMapSurface: View
{
    @Binding var hue:        Double     /* Selected horizontal hue coordinate            */
    @Binding var saturation: Double     /* Selected vertical saturation coordinate       */
    let brightness:          Double     /* Fixed brightness used for the surface preview */


    ///
    /// @fcn        ProfileColorMapSurface.spectrum
    /// @brief      Return the hues used for the color-map gradient
    /// @details    Defines evenly spaced full-saturation colors around the hue circle
    ///
    /// @return     ([Color]) gradient stops spanning red through the hue spectrum
    ///
    private var spectrum: [Color]       /* Spectrum display color             */
    {                                   /* Full-saturation hue-gradient stops */
        [
            Color(hue: 0, saturation: 1, brightness: 1, opacity: 1),
            Color(hue: 1.0 / 6, saturation: 1, brightness: 1, opacity: 1),
            Color(hue: 2.0 / 6, saturation: 1, brightness: 1, opacity: 1),
            Color(hue: 3.0 / 6, saturation: 1, brightness: 1, opacity: 1),
            Color(hue: 4.0 / 6, saturation: 1, brightness: 1, opacity: 1),
            Color(hue: 5.0 / 6, saturation: 1, brightness: 1, opacity: 1),
            Color(hue: 1, saturation: 1, brightness: 1, opacity: 1)
        ]
    }


    ///
    /// @fcn        ProfileColorMapSurface.body
    /// @brief      Build the hue and saturation selection surface
    /// @details    Layers the hue spectrum, saturation and brightness treatments, and a marker
    ///             for the current color
    ///
    /// @return     (some View) accessible color map with direct manipulation
    ///
    /// @pre        Hue, saturation, and brightness describe the current draft color
    /// @post       User input updates only the bound hue and saturation values
    ///
    var body: some View         /* Profile Color Map Surface layout       */
    {                           /* Interactive hue and saturation surface */
        GeometryReader
        {
            geometry in

            let width  = max(geometry.size.width, 1)            /* Safe color-map width  */
            let height = max(geometry.size.height, 1)           /* Safe color-map height */

            ZStack
            {
                LinearGradient(colors: spectrum, startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom)
                Color.black.opacity(1 - brightness)

                Circle()
                .fill(Color(hue: hue, saturation: saturation, brightness: brightness, opacity: 1))
                .frame(width: 30, height: 30)
                .overlay
                {
                    Circle()
                    .strokeBorder(.white, lineWidth: 3)
                }
                .overlay
                {
                    Circle()
                    .strokeBorder(.black.opacity(0.75), lineWidth: 1)
                }

                .shadow(color: .black.opacity(0.25), radius: 2)
                .position(
                    x: min(max(hue * width, 15), width - 15),
                    y: min(max((1 - saturation) * height, 15), height - 15)
                )
            }

            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
            .gesture(
                DragGesture(minimumDistance: 0)
                .onChanged
                {
                    value in

                    hue = min(max(value.location.x / width, 0), 1)
                    saturation = 1 - min(max(value.location.y / height, 0), 1)
                }
            )
            .accessibilityElement()
            .accessibilityLabel("Hue and saturation color map")
            .accessibilityValue(
                "Hue \(Int(hue * 360)) degrees, saturation \(Int(saturation * 100)) percent"
            )
            .accessibilityAdjustableAction
            {
                direction in
                switch direction
                {
                case .increment:

                    hue = min(hue + 0.02, 1)

                case .decrement:

                    hue = max(hue - 0.02, 0)

                @unknown default:
                    break
                }
            }
        }

        .frame(height: 240)
    }
}


private struct RemoveLocalWorkspaceKey: EnvironmentKey {
    static let defaultValue: (() -> String?)? = nil
}

extension EnvironmentValues {
    var removeLocalWorkspace: (() -> String?)? {
        get { self[RemoveLocalWorkspaceKey.self] }
        set { self[RemoveLocalWorkspaceKey.self] = newValue }
    }
}
struct LocalProfileRemovalButton: View
{
    let onRemove: () -> Void
    @Environment(\.removeLocalWorkspace) private var removeWorkspace
    @State private var confirmsErase = false
    @State private var failure: String?
    @State private var confirmsRemoval = false

    var body: some View
    {
        Button("Remove local profile", role: .destructive) { confirmsRemoval = true }
            .confirmationDialog("Remove local profile?", isPresented: $confirmsRemoval,
                titleVisibility: .visible)
            {
                Button("Remove profile only", role: .destructive, action: onRemove)
                if removeWorkspace != nil {
                    Button("Remove profile and local data…", role: .destructive) { confirmsErase = true }
                }
                Button("Cancel", role: .cancel) { }
            }
            message:
            {
                Text("Removing only the profile keeps all Cards, Notes and other plans on this device.")
            }
            .alert("Erase all local Plenact data?", isPresented: $confirmsErase) {
                Button("Cancel", role: .cancel) {}
                Button("Erase local data", role: .destructive) { failure = removeWorkspace?() }
            } message: {
                Text("This permanently removes the profile and the entire workspace on this device, including archived Cards and Notes, attachments, routines, inspirations, reminders, settings and internal backups. Files exported elsewhere stay intact. This can’t be undone.")
            }
            .alert("Couldn’t remove local data", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK") {}
            } message: { Text(failure ?? "") }
    }
}
