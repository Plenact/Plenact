// -------------------------------------------------------------------------------------------------
// @file       ProfileColorEditors.swift
// @brief      Local avatar and accessible color editing
// @details    Provides photo cropping, icon choices, color wheels, presets, and RGB controls
//             without remote identity or authentication
//
// -------------------------------------------------------------------------------------------------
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
            Int((min(max(red, 0), 1) * 255).rounded()),
            Int((min(max(green, 0), 1) * 255).rounded()),
            Int((min(max(blue, 0), 1) * 255).rounded())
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
    /// @fcn        ProfileAvatarIconPicker.init(selection:avatarColor:foregroundColor:photoData:displayName:onRemoveProfile:)
    /// @brief      Initialize the avatar editor from parent bindings
    /// @details    Copies current selections into local draft state so Cancel does not commit edits
    ///
    /// @param[in]  selection        Parent binding for the selected icon
    /// @param[in]  avatarColor      Parent binding for the avatar background
    /// @param[in]  foregroundColor  Parent binding for icon and initials color
    /// @param[in]  photoData        Parent binding for optional photo bytes
    /// @param[in]  displayName      Name used for the initials preview
    /// @param[in]  onRemoveProfile  Callback for on remove profile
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
    /// @fcn        ProfileAvatarIconPicker.saveSelection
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
                PlenactColorEditor(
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
                PlenactColorEditor(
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


extension ProfileColor
{
    ///
    /// @fcn        ProfileColor.init(rgbHex:)
    /// @brief      Initialize ProfileColor
    /// @details    Uses `input.trimmingCharacters`, `digits.removeFirst` and `digits.allSatisfy`
    ///
    /// @param[in]  input  Input (String)
    ///
    /// @return     (ProfileColor?) Initialized instance or nil if initialization fails
    ///
    init?(rgbHex input: String)
    {
        var digits = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if digits.first == "#" { digits.removeFirst() }
        guard digits.utf8.count == 6, digits.allSatisfy({ $0.isHexDigit }),
              let rgb = UInt32(digits, radix: 16) else { return nil }
        self.init(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }


    ///
    /// @fcn        ProfileColor.init(resolving:)
    /// @brief      Initialize ProfileColor
    /// @details    Uses `UIColor` and `getRed`
    ///
    /// @param[in]  color  Color to apply
    ///
    /// @return     (ProfileColor) Initialized instance
    ///
    init(resolving color: Color)
    {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: nil)
        self.init(red: r, green: g, blue: b)
    }
}

///
/// Retain wheel coordinates at zero brightness. Partial typing never replaces the preview.
///
/// @section    Purpose
///     Keep hue, saturation and brightness together during color edits
///
struct ColorWheelDraft
{
    var hue: Double
    var saturation: Double
    var brightness: Double
    var input: String?

    ///
    /// @fcn        ColorWheelDraft.init(_:)
    /// @brief      Initialize ColorWheelDraft
    /// @details    Decomposes the selected color into hue, saturation and brightness
    ///
    /// @param[in]  color  Color to apply
    ///
    /// @return     (ColorWheelDraft) Initialized instance
    ///
    init(_ color: ProfileColor)
    {
        (hue, saturation, brightness) = color.hueSaturationBrightness
    }


    ///
    /// @fcn        ColorWheelDraft.color
    /// @brief      Resolve color for ColorWheelDraft
    /// @details    Returns `ProfileColor(hue: hue, saturation: saturation, brightness: brightness)`
    ///
    /// @return     (ProfileColor) color
    ///
    var color: ProfileColor
    {
        ProfileColor(hue: hue, saturation: saturation, brightness: brightness)
    }

    ///
    /// @fcn        ColorWheelDraft.isValid
    /// @brief      Check whether ColorWheelDraft is valid
    /// @details    Uses `ProfileColor`
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    var isValid: Bool { input == nil || ProfileColor(rgbHex: input ?? "") != nil }

    ///
    /// @fcn        ColorWheelDraft.type(_:)
    /// @brief      Handle type for ColorWheelDraft
    /// @details    Sets `rgb`, `self` and `input` before returning
    ///
    /// @param[in]  text  Text to process
    ///
    /// @return     (Void) No return value
    ///
    mutating func type(_ text: String)
    {
        if let rgb = ProfileColor(rgbHex: text) { self = Self(rgb) }
        input = text
    }


    ///
    /// @fcn        ColorWheelDraft.marker(radius:)
    /// @brief      Resolve marker for ColorWheelDraft
    /// @details    Sets `angle` before returning
    ///
    /// @param[in]  radius  Radius (Double)
    ///
    /// @return     (CGPoint) marker
    ///
    func marker(radius: Double) -> CGPoint
    {
        let angle = hue * 2 * Double.pi
        return CGPoint(x: radius * (1 + saturation * cos(angle)),
                       y: radius * (1 + saturation * sin(angle)))
    }


    ///
    /// @fcn        ColorWheelDraft.pick(_:radius:)
    /// @brief      Handle pick for ColorWheelDraft
    /// @details    Requires `radius > 0` before continuing
    ///
    /// @param[in]  point   Point (CGPoint)
    /// @param[in]  radius  Radius (Double)
    ///
    /// @return     (Void) No return value
    ///
    mutating func pick(_ point: CGPoint, radius: Double)
    {
        guard radius > 0 else { return }
        let x = point.x - radius, y = point.y - radius
        let turn = atan2(y, x) / (2 * Double.pi)
        if x != 0 || y != 0 { hue = turn < 0 ? turn + 1 : turn }
        saturation = min(1, hypot(x, y) / radius)
        input = nil
    }
}

///
/// Form row for arbitrary RGB colors. Only Save writes through to the parent.
///
/// @section    Purpose
///     Open a color editor for the bound selection
///
struct PlenactColorPicker: View
{
    let title: String
    @Binding var selection: ProfileColor
    var presets: [ProfileColorPreset] = []
    var showsDefault = false
    @State private var presented = false

    ///
    /// @fcn        PlenactColorPicker.body
    /// @brief      Build the Plenact color picker interface
    /// @details    Includes “Default” in the rendered content
    ///
    /// @return     (some View) Plenact color picker content
    ///
    var body: some View
    {
        Button { presented = true } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if showsDefault {
                    Text("Default").foregroundStyle(.secondary)
                    Image(systemName: "paintpalette").foregroundStyle(.tint)
                } else {
                    Text(selection.hexString).font(.callout.monospaced()).foregroundStyle(.secondary)
                    Circle().fill(selection.color).frame(width: 28, height: 28)
                        .overlay(Circle().strokeBorder(.secondary.opacity(0.4)))
                }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $presented) {
            NavigationStack {
                PlenactColorEditor(title: title, selection: $selection, presets: presets)
            }
        }
    }
}

///
/// Plenact color editor
///
/// @section    Purpose
///     Keep the color wheel and hexadecimal input synchronized
///
struct PlenactColorEditor: View
{
    let title: String
    @Binding var selection: ProfileColor
    let defaultColor: ProfileColor?
    let presets: [ProfileColorPreset]
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ColorWheelDraft
    @FocusState private var typing: Bool

    ///
    /// @fcn        PlenactColorEditor.init(title:selection:defaultColor:presets:)
    /// @brief      Initialize PlenactColorEditor
    /// @details    Sets `title`, `_selection`, `defaultColor` and `presets` during construction
    ///
    /// @param[in]  title         Text to display as the title
    /// @param[in]  selection     Selection (Binding<ProfileColor>)
    /// @param[in]  defaultColor  Default color (ProfileColor?)
    /// @param[in]  presets       Presets ([ProfileColorPreset])
    ///
    /// @return     (PlenactColorEditor) Initialized instance
    ///
    init(title: String, selection: Binding<ProfileColor>, defaultColor: ProfileColor? = nil,
         presets: [ProfileColorPreset] = [])
    {
        self.title = title
        self._selection = selection
        self.defaultColor = defaultColor
        self.presets = presets
        _draft = State(initialValue: ColorWheelDraft(selection.wrappedValue))
    }


    ///
    /// @fcn        PlenactColorEditor.choose(_:)
    /// @brief      Choose for PlenactColorEditor
    /// @details    Sets `typing` and `draft` before returning
    ///
    /// @param[in]  color  Color to apply
    ///
    /// @return     (Void) No return value
    ///
    private func choose(_ color: ProfileColor)
    {
        typing = false
        draft = ColorWheelDraft(color)
    }


    ///
    /// @fcn        PlenactColorEditor.wheel
    /// @brief      Present wheel in PlenactColorEditor
    /// @details    Includes “Hue” and “Saturation” in the rendered content
    ///
    /// @return     (some View) wheel view
    ///
    private var wheel: some View
    {
        GeometryReader { geometry in
            let radius = geometry.size.width / 2
            let colors = (0...6).map { ProfileColor(hue: Double($0) / 6, saturation: 1, brightness: 1).color }
            Circle()
                .fill(AngularGradient(colors: colors, center: .center))
                .overlay(Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)],
                    center: .center, startRadius: 0, endRadius: radius)))
                .overlay(Circle().fill(.black.opacity(1 - draft.brightness)))
                .overlay {
                    Circle().fill(draft.color.color)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                        .overlay(Circle().strokeBorder(.black.opacity(0.45)))
                        .frame(width: 26, height: 26).shadow(radius: 2)
                        .position(draft.marker(radius: radius))
                }
                .contentShape(Circle())
                .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { value in
                    typing = false
                    draft.pick(value.location, radius: radius)
                })
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 268)
        .padding(14)
        .frame(maxWidth: .infinity)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { draft.hue }, set: { draft.input = nil; draft.hue = $0 }), in: 0...1) { Text("Hue") }
            Slider(value: Binding(get: { draft.saturation }, set: { draft.input = nil; draft.saturation = $0 }), in: 0...1) { Text("Saturation") }
        }
    }

    ///
    /// @fcn        PlenactColorEditor.channel(_:_:)
    /// @brief      Present channel in PlenactColorEditor
    /// @details    Composes `HStack`, `Text` and `Slider` for PlenactColorEditor
    ///
    /// @param[in]  name  Name to use
    /// @param[in]  key   Lookup key
    ///
    /// @return     (some View) channel view
    ///
    private func channel(_ name: String, _ key: WritableKeyPath<ProfileColor, Double>) -> some View
    {
        let value = Binding<Double>(get: { (draft.color[keyPath: key] * 255).rounded() }, set: { byte in
            var rgb = draft.color
            rgb[keyPath: key] = byte / 255
            choose(rgb)
        })
        return HStack {
            Text(name).frame(minWidth: 54, alignment: .leading)
            Slider(value: value, in: 0...255, step: 1) { Text(name) }
            Text(String(format: "%02X", Int(value.wrappedValue))).font(.body.monospaced())
        }
    }


    ///
    /// @fcn        PlenactColorEditor.body
    /// @brief      Build the Plenact color editor interface
    /// @details    Includes “RGB hex”, “#RRGGBB” and “Use six digits from 0–9 or A–F, like
    ///             #008080.” in the rendered content
    ///
    /// @return     (some View) Plenact color editor content
    ///
    var body: some View
    {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Circle().fill(draft.color.color).frame(width: 44, height: 44)
                        .overlay(Circle().strokeBorder(.secondary.opacity(0.4)))
                    Text("RGB hex").font(.headline)
                    Spacer()
                    TextField("#RRGGBB", text: Binding(
                        get: { draft.input ?? draft.color.hexString },
                        set: { draft.type($0) }))
                        .font(.body.monospaced()).textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 142).focused($typing)
                        .keyboardType(.asciiCapable).textInputAutocapitalization(.characters)
                        .autocorrectionDisabled().submitLabel(.done)
                        .accessibilityLabel("RGB hex")
                        .onSubmit { if draft.isValid { draft.input = nil } }
                }
                if !draft.isValid {
                    Text("Use six digits from 0–9 or A–F, like #008080.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                wheel
                HStack {
                    Text("Brightness")
                    Spacer()
                    Text(draft.brightness, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: Binding(get: { draft.brightness }, set: {
                    typing = false
                    draft.input = nil
                    draft.brightness = $0
                }), in: 0...1) { Text("Brightness") }

                if !presets.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(presets) { preset in
                                Button { choose(preset.color) } label: {
                                    VStack {
                                        Circle().fill(ColorWheelDraft(preset.color).color.color).frame(width: 30, height: 30)
                                            .overlay(Circle().strokeBorder(.secondary.opacity(0.4)))
                                        Text(preset.name).font(.caption)
                                    }.frame(minWidth: 52, minHeight: 48)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                DisclosureGroup("RGB channels") {
                    channel("Red", \.red)
                    channel("Green", \.green)
                    channel("Blue", \.blue)
                }
                HStack {
                    Button("Reset") { choose(selection) }
                    Spacer()
                    if let defaultColor { Button("Default") { choose(defaultColor) } }
                }.frame(minHeight: 44)
            }.padding()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    selection = draft.color
                    dismiss()
                }.disabled(!draft.isValid)
            }
        }
    }
}


///
/// Remove local workspace key
///
/// @section    Purpose
///     Expose the local removal action through the SwiftUI environment
///
private struct RemoveLocalWorkspaceKey: EnvironmentKey {
    static let defaultValue: (() -> String?)? = nil
}

extension EnvironmentValues {
    ///
    /// @fcn        EnvironmentValues.removeLocalWorkspace
    /// @brief      Remove local workspace
    /// @details    Uses `RemoveLocalWorkspaceKey` as the environment key for reading and writing
    ///             this value
    ///
    /// @return     ((() -> String?)?) remove local workspace when available
    ///
    var removeLocalWorkspace: (() -> String?)? {
        get { self[RemoveLocalWorkspaceKey.self] }
        set { self[RemoveLocalWorkspaceKey.self] = newValue }
    }
}

///
/// Local profile removal button
///
/// @section    Purpose
///     Let the user choose whether to keep local plans when removing a profile
///
struct LocalProfileRemovalButton: View
{
    let onRemove: () -> Void
    @Environment(\.removeLocalWorkspace) private var removeWorkspace
    @State private var confirmsErase = false
    @State private var failure: String?
    @State private var confirmsRemoval = false

    ///
    /// @fcn        LocalProfileRemovalButton.body
    /// @brief      Build the local profile removal button interface
    /// @details    Includes “Remove local profile”, “Remove profile only” and “Remove profile and
    ///             local data…” in the rendered content
    ///
    /// @return     (some View) local profile removal button content
    ///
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
