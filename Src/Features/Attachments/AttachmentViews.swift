// -------------------------------------------------------------------------------------------------
// @file       AttachmentViews.swift
// @brief      Media sources, galleries, captions, ordering, and playback
// @details    Presents retained attachments and delegates accepted mutations to the current owner
//             rather than modifying snapshots implicitly
//
// -------------------------------------------------------------------------------------------------
import AVKit
import Foundation
import ImageIO
import PencilKit
import PhotosUI
import SwiftUI
import QuickLook
import UIKit


///
/// Identifies the attachment sources available from card detail
///
/// @section    Purpose
///     Provide stable source identities and display metadata for the attachment picker
///
enum CardAttachmentSource: String, CaseIterable, Identifiable
{
    case trello
    case confluence
    case jira
    case file
    case documentScanner
    case qrCode
    case camera
    case photoOrVideo
    case drawing
    case link
    case clipboard

    /// Display order keeps capture, connected services, and import tools distinct.
    static let menuGroups: [[Self]] = [
        [.camera, .photoOrVideo, .drawing, .clipboard, .link],
        [.trello, .confluence, .jira],
        [.file, .qrCode, .documentScanner],
    ]

    ///
    /// @fcn        CardAttachmentSource.id
    /// @brief      Expose the source token as its stable identity
    /// @details    Reuses the enum raw value for picker rows
    ///
    /// @return     (String) attachment-source identifier
    ///
    var id: String      /* Record or view identity */
    {
        rawValue
    }                   /* Stable picker identity */


    ///
    /// @fcn        CardAttachmentSource.title
    /// @brief      Return the display title for an attachment source
    /// @details    Maps each source case to its picker-row label
    ///
    /// @return     (String) display text defined for the source
    ///
    var title: String           /* User-facing title                   */
    {                           /* User-facing attachment-source label */
        switch self
        {
        case .trello:
                    "Trello"
        case .confluence:
                    "Confluence"
        case .jira:
                    "Jira"
        case .file:
                    "File"
        case .documentScanner:
                    "Document Scanner"
        case .qrCode:
                    "QR code"
        case .camera:
                    "Camera"
        case .photoOrVideo:
                    "Photo or video"
        case .drawing:
                    "Drawing"
        case .link:
                    "Link"
        case .clipboard:
                    "Clipboard"
        }
    }


    ///
    /// @fcn        CardAttachmentSource.symbolName
    /// @brief      Return the SF Symbol name for an attachment source
    /// @details    Maps each source case to the icon shown in the picker
    ///
    /// @return     (String) SF Symbol identifier for the source
    ///
    var symbolName: String      /* Symbol name                  */
    {                           /* SF Symbol for the picker row */
        switch self
        {
        case .trello:
                    "square.split.2x2"
        case .confluence:
                    "water.waves"
        case .jira:
                    "checkmark.circle"
        case .file:
                    "paperclip"
        case .documentScanner:
                    "doc.viewfinder"
        case .qrCode:
                    "qrcode.viewfinder"
        case .camera:
                    "camera"
        case .photoOrVideo:
                    "photo.on.rectangle"
        case .drawing:
                    "pencil.tip"
        case .link:
                    "link"
        case .clipboard:
                    "doc.on.clipboard"
        }
    }
}


///
/// Presents supported attachment sources and dispatches the selected action
///
/// @section    Purpose
///     Connect photo selection, link entry, clipboard import, and unavailable source notices
///
struct CardAttachmentSourceSheet: View
{
    @Binding var photoSelection: [PhotosPickerItem]     /* Current Photos-picker selection */

    let onAddLink:        ()       -> Void              /* Callback opening manual link entry                    */
    let onPasteClipboard: ()       -> Void              /* Callback importing clipboard images or a link         */
    let onComingSoon:     (String) -> Void              /* Callback reporting unsupported source                 */
    var onAddDrawing:     (()      -> Void)? = nil      /* Opens the editable canvas when supported by the owner */

    @Environment(\.dismiss) private var dismiss         /* Sheet dismissal action */


    ///
    /// @fcn        CardAttachmentSourceSheet.select(_:)
    /// @brief      Dispatch the action associated with one attachment source
    /// @details    Invokes link or clipboard callbacks, leaves photo selection to PhotosPicker, and
    ///             reports unsupported source choices
    ///
    /// @param[in]  source  Selected attachment source
    ///
    /// @return     (Void) invokes the matching callback or system picker
    ///
    /// @pre        source is one of the available attachment sources
    /// @post       The corresponding callback is invoked where applicable
    ///
    private func select(_ source: CardAttachmentSource)
    {
        switch source
        {
        case .drawing:
            if let onAddDrawing
            {
                onAddDrawing()
            }
            else
            {
                onComingSoon(source.title)
            }

        case .link:
            onAddLink()
        case .clipboard:
            onPasteClipboard()
            dismiss()
        case .photoOrVideo:
            break
        default:
            onComingSoon(source.title)
        }
    }


    ///
    /// @fcn        CardAttachmentSourceSheet.body
    /// @brief      Build the attachment-source picker
    /// @details    Presents PhotosPicker for media and dispatches the other source actions
    ///
    /// @return     (some View) attachment-source sheet
    ///
    /// @pre        The selection binding and action callbacks are configured
    /// @post       Selecting a source dispatches its supported action
    ///
    var body: some View         /* Card Attachment Source layout */
    {                           /* Attachment-source picker      */
        NavigationStack
        {
            List
            {
                ForEach(CardAttachmentSource.menuGroups.indices, id: \.self)
                {
                    group in
                    Section
                    {
                        ForEach(CardAttachmentSource.menuGroups[group])
                        {
                            source in

                            if source == .photoOrVideo
                            {
                                PhotosPicker(
                                    selection: $photoSelection, maxSelectionCount: 12, matching: .any(of: [.images, .videos])
                                )
                                {
                                    Label(source.title, systemImage: source.symbolName)
                                    .foregroundStyle(.primary)
                                }
                            }
                            else
                            {
                                Button
                                {
                                    select(source)
                                }
                                label:
                                {
                                    Label(source.title, systemImage: source.symbolName)
                                    .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }

            .navigationTitle("Add attachment from")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .topBarLeading)
                {
                    Button("Close", systemImage: "xmark")
                    {
                        dismiss()
                    }
                }
            }
        }

        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}


///
/// Collects and validates a web address to attach to a card
///
/// @section    Purpose
///     Accept a valid URL and return it to the owning card-detail view
///
struct CardLinkAttachmentSheet: View
{
    let onSave: (URL) -> Void           /* Callback receiving the validated URL */

    @Environment(\.dismiss) private var dismiss         /* Sheet dismissal action */
    @State private var urlDraft = ""                    /* User-entered URL text  */

    ///
    /// @fcn        CardLinkAttachmentSheet.validatedURL
    /// @brief      Return the parsed URL when the current draft is valid
    /// @details    Delegates URL validation to CardAttachmentStore
    ///
    /// @return     (URL?) valid HTTP or HTTPS URL, or nil for invalid draft text
    ///
    private var validatedURL: URL?                      /* Validated URL                      */
    {                                                   /* Parsed URL when the draft is valid */
        CardAttachmentStore.webURL(from: urlDraft)
    }


    ///
    /// @fcn        CardLinkAttachmentSheet.body
    /// @brief      Build the manual web-link form
    /// @details    Collects URL text and enables submission only when validation succeeds
    ///
    /// @return     (some View) link-entry sheet with Cancel and Add actions
    ///
    /// @pre        The save callback and dismissal environment are available
    /// @post       A valid submitted URL is passed to the save callback
    ///
    var body: some View         /* Card Link Attachment layout */
    {                           /* Manual web-link form        */
        NavigationStack
        {
            Form
            {
                Section("Link")
                {
                    TextField("https://example.com", text: $urlDraft)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(saveLink)
                }
            }

            .navigationTitle("Add link")
            .navigationBarTitleDisplayMode(.inline)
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
                    Button("Add")
                    {
                        saveLink()
                    }

                    .disabled(validatedURL == nil)
                }
            }
        }

        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }


    ///
    /// @fcn        CardLinkAttachmentSheet.saveLink
    /// @brief      Submit the entered URL when it passes web-link validation
    /// @details    Calls the owner callback and dismisses the sheet for a valid draft
    ///
    /// @return     (Void) invokes the save callback and dismisses the sheet
    ///
    /// @pre        The draft has a validated URL
    /// @post       The callback receives that URL and the sheet is dismissed
    ///
    private func saveLink()
    {
        guard let validatedURL else
        {                               /* Validated attachment URL */
            return
        }               /* Require a valid web address */


        onSave(validatedURL)

        dismiss()
    }
}


///
/// Presents photo attachments and their available actions
///
/// @section    Purpose
///     Delegates caption, ordering, removal, and cover selection to the owner while retaining
///     native attachment opening and photo selection
///
struct CardPhotoGallery: View
{
    let photos:                  [KanbanAttachment]             /* Photo selections or gallery entries */
    @Binding var photoSelection: [PhotosPickerItem]             /* Photo selection                     */
    let onOpen:                  (KanbanAttachment) -> Void     /* Open the selected destination       */
    let onCaption:               (UUID, String)     -> Bool     /* Caption callback                    */
    let onReorder:               ([UUID])           -> Bool     /* Reorder callback                    */
    let onRemove:                (KanbanAttachment) -> Void     /* Remove callback                     */
    let onSetCover:              (UUID)             -> Void     /* Set cover callback                  */

    var onOpenHeader: (() -> Void)? = nil

    @ScaledMetric(relativeTo: .body) private var photoWidth  = 220      /* Photo width            */
    @ScaledMetric(relativeTo: .body) private var photoHeight = 180      /* Photo height           */
    @State private var isCollapsed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(CardContentExpansionPolicy.key) private var expandsSectionsOnAdd = true
    @State private var showsArrangement = false                         /* Arrangement visibility */

    @State private var captionPhoto: KanbanAttachment?          /* Caption photo */
    @State private var removalPhoto: KanbanAttachment?          /* Removal photo */

    ///
    /// @fcn        CardPhotoGallery.body
    /// @brief      Build the card photo gallery interface
    /// @details    Includes “Remove photo” and “Cancel” in the rendered content
    ///
    /// @return     (some View) card photo gallery content
    ///
    var body: some View         /* Card Photo Gallery layout */
    {
        VStack(alignment: .leading, spacing: 12)
        {
            ViewThatFits(in: .horizontal)
            {
                HStack
                {
                    galleryHeading
                    Spacer()
                    galleryControls
                }

                VStack(alignment: .leading, spacing: 8)
                {
                    galleryHeading
                    galleryControls
                }
            }

            if !isCollapsed
            {
                ScrollView(.horizontal)
                {
                    LazyHStack(alignment: .top, spacing: 12)
                    {
                        ForEach(Array(photos.enumerated()), id: \.element.id)
                        {
                            index, photo in
                            photoTile(photo, index: index)
                        }
                    }
                }
                .accessibilityIdentifier("photoGallery.row")
            }
        }
        .onChange(of: photos.map(\.id)) { previous, current in
            if expandsSectionsOnAdd && !Set(current).subtracting(previous).isEmpty
            {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { isCollapsed = false }
            }
        }
        .accessibilityIdentifier("photoGallery")
        .sheet(item: $captionPhoto)
        {
            photo in
            CardPhotoCaptionSheet(photo: photo)
            {
                onCaption(photo.id, $0)
            }
            .databaseActivityOverlay()
        }
        .sheet(isPresented: $showsArrangement)
        {
            CardPhotoArrangementSheet(photos: photos, onReorder: onReorder)
            .databaseActivityOverlay()
        }
        .confirmationDialog(
            "Remove this photo?",
            isPresented: Binding(
                get:
                {
                    removalPhoto != nil
                },
                set:
                {
                    if !$0
                    {
                        removalPhoto = nil
                    }
                }
            ), titleVisibility: .visible
        )
        {
            if let photo = removalPhoto
            {
                Button("Remove photo", role: .destructive)
                {
                    onRemove(photo)

                    removalPhoto = nil
                }
            }

            Button("Cancel", role: .cancel)
            {
                removalPhoto = nil
            }
        }
        message:
        {
            Text(
                """
                Removes the photo and its caption from this item. Photos retained elsewhere are \
                kept
                """
            )
        }
    }


    ///
    /// @fcn        CardPhotoGallery.galleryHeading
    /// @brief      Present gallery heading in CardPhotoGallery
    /// @details    Includes “Gallery” in the rendered content
    ///
    /// @return     (some View) gallery heading view
    ///
    private var galleryHeading: some View
    {
        Button
        {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2))
            {
                isCollapsed.toggle()
            }
        }
        label:
        {
            HStack(spacing: 8)
            {
                Text("Gallery").font(.headline).foregroundStyle(.primary)
                Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Gallery")
        .accessibilityValue(isCollapsed ? "Collapsed" : "Expanded")
        .accessibilityHint(isCollapsed ? "Show gallery photos" : "Hide gallery photos")
        .accessibilityIdentifier("photoGallery.toggle")
    }

    ///
    /// @fcn        CardPhotoGallery.galleryControls
    /// @brief      Present gallery controls in CardPhotoGallery
    /// @details    Includes “Arrange”, “Arrange gallery photos” and “Add photos” in the rendered
    ///             content
    ///
    /// @return     (some View) gallery controls view
    ///
    private var galleryControls: some View      /* Gallery controls */
    {
        HStack(spacing: 12)
        {
            if !photos.isEmpty
            {
                Button("Arrange", systemImage: "arrow.left.arrow.right")
                {
                    showsArrangement = true
                }
                .disabled(photos.count < 2)
                .accessibilityLabel("Arrange gallery photos")
                .accessibilityIdentifier("photoGallery.arrange")
            }
            PhotosPicker(selection: $photoSelection, maxSelectionCount: 12, matching: .images)
            {
                Label("Add photos", systemImage: "photo.badge.plus")
            }
            .accessibilityIdentifier("photoGallery.add")
            if let onOpenHeader
            {
                Button(action: onOpenHeader)
                {
                    Image(systemName: "rectangle.topthird.inset.filled")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("View header image")
                .accessibilityIdentifier("photoGallery.header")
            }
        }
        .font(.subheadline)
        .frame(minHeight: 44)
    }


    ///
    /// @fcn        CardPhotoGallery.photoTile(_:index:)
    /// @brief      Build one photo-gallery tile and its actions
    /// @details    Uses the attachment and gallery position for the photo preview, caption, and
    ///             gallery controls. Touch and hold exposes Set as Cover through the existing owner
    ///             callback; tapping opens the photo and dragging still reorders it. The cover
    ///             action is also available to accessibility users
    ///
    /// @param[in]  photo  Photo attachment represented by the editor or gallery tile
    /// @param[in]  index  Current zero-based gallery photo index
    ///
    /// @return     (some View) one photo-gallery tile and its actions
    ///
    private func photoTile(_ photo: KanbanAttachment, index: Int) -> some View
    {
        VStack(alignment: .leading, spacing: 0)
        {
            Button
            {
                onOpen(photo)
            }
            label:
            {
                CardCoverPreview(attachment: photo, height: photoHeight, unavailableTitle:
                    "Photo unavailable"
                )
                .overlay(alignment: .bottomLeading)
                {
                    if let caption = photo.caption, !caption.isEmpty
                    {
                        Text(caption)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background
                        {
                            LinearGradient(
                                colors: [.black.opacity(0.7), .black.opacity(0.95)],
                                startPoint: .top, endPoint: .bottom)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Photo \(index + 1)")
            .accessibilityValue(photo.caption ?? "No caption")
            .accessibilityHint(
                """
                Opens the full photo. Touch and hold to set it as the cover, or drag it to another \
                gallery position
                """
            )
            .accessibilityIdentifier("photoGallery.photo.\(photo.id)")
            .accessibilityAction(named: Text("Set as Cover"))
            {
                onSetCover(photo.id)
            }
            .contextMenu
            {
                Button("Set as Cover", systemImage: "photo")
                {
                    onSetCover(photo.id)
                }
            }
            .draggable("plenact.gallery.\(photo.id.uuidString)")
            .dropDestination(for: String.self)
            {
                items, _ in
                guard items.count == 1,
                let token = items.first,
                token.hasPrefix("plenact.gallery."),
                let id = UUID(uuidString: String(token.dropFirst("plenact.gallery.".count))),
                let source = photos.firstIndex(where:
                    {
                        $0.id == id
                    }),
                id != photo.id
                else
                {
                    return false
                }

                var ids = photos.map(\.id)      /* Record identifiers */

                ids.remove(at: source)
                ids.insert(id, at: index)
                return onReorder(ids)
            }

            HStack
            {
                Text("Photo \(index + 1)")
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Menu
                {
                    Button(photo.caption == nil ? "Add caption" : "Edit caption", systemImage:
                        "text.bubble"
                    )
                    {
                        captionPhoto = photo
                    }

                    Button("Move earlier", systemImage: "arrow.left")
                    {
                        movePhoto(index, by: -1)
                    }
                    .disabled(index == 0)
                    Button("Move later", systemImage: "arrow.right")
                    {
                        movePhoto(index, by: 1)
                    }
                    .disabled(index == photos.count - 1)
                    Button("Set as Cover", systemImage: "photo")
                    {
                        onSetCover(photo.id)
                    }

                    Button("Remove photo", systemImage: "trash", role: .destructive)
                    {
                        removalPhoto = photo
                    }
                }
                label:
                {
                    Image(systemName: "ellipsis")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Options for photo \(index + 1)")
                .accessibilityIdentifier("photoGallery.options.\(photo.id)")
            }
        }
        .frame(width: photoWidth)
    }


    ///
    /// @fcn        CardPhotoGallery.movePhoto(_:by:)
    /// @brief      Request a relative gallery-photo move
    /// @details    Builds the revised photo ID ordering for the requested offset and uses the
    ///             checked reorder callback before accepting a change
    ///
    /// @param[in]  index   Current zero-based gallery photo index
    /// @param[in]  offset  Relative section or photo movement, or normalized scroll displacement
    ///
    /// @return     (Void) no return value
    ///
    private func movePhoto(_ index: Int, by offset: Int)
    {
        var ids = photos.map(\.id)      /* Record identifiers */

        ids.swapAt(index, index + offset)

        _ = onReorder(ids)
    }
}


///
/// Edits one photo caption before saving
///
/// @section    Purpose
///     Seeds local writing from the attachment and dismisses only when the owner's checked callback
///     accepts it
///
struct CardPhotoCaptionSheet: View
{
    let photo:                  KanbanAttachment        /* Photo selection or source      */
    let onSave:                 (String) -> Bool        /* Persist the edited value       */
    @State private var caption: String                  /* Supporting media caption       */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation */


    ///
    /// @fcn        CardPhotoCaptionSheet.init(photo:onSave:)
    /// @brief      Seed photo-caption editing from its attachment
    /// @details    Retains the photo and checked save callback and uses an empty draft caption when
    ///             the attachment has none
    ///
    /// @param[in]  photo   Photo attachment represented by the editor or gallery tile
    /// @param[in]  onSave  Save callback returning true only when the owner accepts the edited
    ///                     value
    ///
    /// @return     (CardPhotoCaptionSheet) initialized instance
    ///
    init(photo: KanbanAttachment, onSave: @escaping (String) -> Bool)
    {
        self.photo = photo
        self.onSave = onSave
        _caption = State(initialValue: photo.caption ?? "")
    }


    ///
    /// @fcn        CardPhotoCaptionSheet.body
    /// @brief      Build the card photo caption sheet interface
    /// @details    Includes “Caption”, “Optional caption” and “Photo caption” in the rendered
    ///             content
    ///
    /// @return     (some View) card photo caption sheet content
    ///
    var body: some View         /* Card Photo Caption layout */
    {
        NavigationStack
        {
            Form
            {
                Section
                {
                    CardCoverPreview(attachment: photo, height: 180, unavailableTitle:
                        "Photo unavailable"
                    )
                }

                Section("Caption")
                {
                    TextField("Optional caption", text: $caption, axis: .vertical).textInputAutocapitalization(
                        .sentences
                    )
                    .accessibilityIdentifier("photoGallery.captionField")
                    Text("Shown over the bottom of the photo. Clear the text to remove its caption")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Photo caption")
            .navigationBarTitleDisplayMode(.inline)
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
                    Button("Save")
                    {
                        if onSave(caption)
                        {
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("photoGallery.saveCaption")
                }
            }
        }
    }
}


///
/// Edits the order of retained photo attachments
///
/// @section    Purpose
///     Publishes an ordered identity list through the checked callback rather than rewriting
///     attachment records locally
///
struct CardPhotoArrangementSheet: View
{
    let photos:    [KanbanAttachment]                   /* Photo selections or gallery entries */
    let onReorder: ([UUID]) -> Bool                     /* Reorder callback                    */
    @Environment(\.dismiss) private var dismiss         /* Close the current presentation      */

    ///
    /// @fcn        CardPhotoArrangementSheet.body
    /// @brief      Build the card photo arrangement sheet interface
    /// @details    Includes “Arrange photos” and “Done” in the rendered content
    ///
    /// @return     (some View) card photo arrangement sheet content
    ///
    var body: some View         /* Card Photo Arrangement layout */
    {
        NavigationStack
        {
            List
            {
                Section
                {
                    ForEach(Array(photos.enumerated()), id: \.element.id)
                    {
                        index, photo in
                        HStack(spacing: 12)
                        {
                            CardCoverPreview(attachment: photo, height: 64, unavailableTitle:
                                "Photo unavailable"
                            )
                            .frame(width: 80)
                            Text(photo.caption ?? "Photo \(index + 1)")
                        }
                    }
                    .onMove
                    {
                        source, destination in

                        var ids = photos.map(\.id)      /* Record identifiers */

                        ids.move(fromOffsets: source, toOffset: destination)

                        _ = onReorder(ids)
                    }
                }
                footer:
                {
                    Text(
                        """
                        Drag the handles to arrange photos. The cover stays separate. Changes are \
                        saved as you move photos
                        """
                    )
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Arrange photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done")
                    {
                        dismiss()
                    }
                }
            }
        }
    }
}


///
/// Displays a square thumbnail for an attached card item
///
/// @section    Purpose
///     Provide a compact preview for photos, videos, and web links in card details
///
struct CardAttachmentThumbnail: View
{
    let attachment: KanbanAttachment    /* Attachment represented by the thumbnail */

    ///
    /// @fcn        CardAttachmentThumbnail.body
    /// @brief      Build a square preview for an attached card item
    /// @details    Shows a link or video symbol, a cropped local photo, or a photo placeholder when
    ///             the local image cannot be loaded
    ///
    /// @return     (some View) square attachment thumbnail or missing-photo fallback
    ///
    /// @pre        attachment contains metadata for a local image file
    /// @post       Rendering does not modify the attachment or stored image data
    ///
    var body: some View         /* Card Attachment Thumbnail layout            */
    {                           /* Local image, remote link, or media fallback */
        GeometryReader
        {
            geometry in
            Group
            {
                if let url = attachment.url
                {                               /* Remote link URL */
                    VStack(spacing: 6)
                    {
                        Image(systemName: "link")
                        .font(.title2)

                        Text(url.host ?? url.absoluteString)
                        .font(.caption2)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    }

                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground))
                }
                else if attachment.kind == .document
                {
                    VStack {
                        Image(systemName: "doc.text").font(.title2)
                        Text(attachment.caption ?? "Document").font(.caption).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground))
                }
                else if attachment.kind == .audio
                {
                    Image(systemName: "waveform")
                    .font(.title2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground))
                    .accessibilityLabel("Voice recording")
                }
                else if attachment.kind == .video
                {
                    Image(systemName: "play.rectangle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground))
                }
                else if let imageURL = CardAttachmentStore.imageURL(for: attachment),           /* Local photo file URL */

                let image = UIImage(contentsOfFile: imageURL.path)
                {                                                       /* Decoded local image */
                    Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                }
                else
                {
                    Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemGroupedBackground))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }

        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}


///
/// Coordinates native playback of captured audio
///
/// @section    Purpose
///     Owns the audio player and publishes playback status and errors while allowing the
///     presentation to stop playback on lifecycle changes
///
@MainActor
final class CaptureAudioPlayback: NSObject, ObservableObject, AVAudioPlayerDelegate
{
    @Published private(set) var isPlaying = false       /* Playing state             */
    private var player: AVAudioPlayer?                  /* Audio playback controller */


    ///
    /// @fcn        CaptureAudioPlayback.toggle(url:)
    /// @brief      Toggle playback of the requested audio URL
    /// @details    Stops current playback or creates and starts an audio player, publishing
    ///             playback state and reporting setup failures
    ///
    /// @param[in]  url  File URL for the requested audio resource
    ///
    /// @return     (Void) no return value
    ///
    func toggle(url: URL)
    {
        if isPlaying
        {
            stop();
            return
        }

        do
        {
            let session = AVAudioSession.sharedInstance()       /* Current operation session */

            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)

            let player = try AVAudioPlayer(contentsOf: url)     /* Audio playback controller */

            player.delegate = self;
            self.player = player
            isPlaying = player.play()
        }
        catch
        {
            isPlaying = false;
            errorMessage = "This recording couldn't be played. The file may be unavailable"
        }
    }


    @Published var errorMessage: String?        /* User-facing failure message */


    ///
    /// @fcn        CaptureAudioPlayback.stop
    /// @brief      Stop and release the current audio player
    /// @details    Clears the retained player and resets the observable playing state
    ///
    /// @return     (Void) no return value
    ///
    func stop()
    {
        guard player != nil else
        {
            isPlaying = false;

            return
        }

        player?.stop();

        player = nil;
        isPlaying = false

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }


    ///
    /// @fcn        CaptureAudioPlayback.audioPlayerDidFinishPlaying(_:successfully:)
    /// @brief      Clear playback state when audio finishes
    /// @details    Handles the delegate completion by releasing the finished playback session
    ///             through the shared stop path
    ///
    /// @param[in]  player  Audio player delivering completion
    /// @param[in]  flag    Whether the system reports successful completion
    ///
    /// @return     (Void) no return value
    ///
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool)
    {
        Task
        {
            @MainActor [weak self] in
            self?.stop()
        }
    }
}


///
/// Plays a retained audio attachment
///
/// @section    Purpose
///     Owns playback state for the supplied file URL and responds to scene changes so audio does
///     not outlive its intended presentation
///
struct AudioAttachmentPlayer: View
{
    let url: URL                                                        /* Resource location            */
    @StateObject private var playback = CaptureAudioPlayback()          /* Current audio playback state */
    @Environment(\.scenePhase) private var scenePhase                   /* Scene phase                  */

    ///
    /// @fcn        AudioAttachmentPlayer.body
    /// @brief      Build the audio attachment player interface
    /// @details    Composes `VStack`, `Image` and `Button` for AudioAttachmentPlayer
    ///
    /// @return     (some View) audio attachment player content
    ///
    var body: some View         /* Audio Attachment Player layout */
    {
        VStack(spacing: 16)
        {
            Image(systemName: "waveform").font(.largeTitle).foregroundStyle(.secondary)
            Button(
                playback.isPlaying ? "Stop playback" : "Play recording",
                systemImage: playback.isPlaying ? "stop.circle" : "play.circle"
            )
            {
                playback.toggle(url: url)
            }
            .frame(minHeight: 44)
            if let error = playback.errorMessage
            {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .onDisappear
        {
            playback.stop()
        }
        .onChange(of: scenePhase)
        {
            _, phase in
            if phase != .active
            {
                playback.stop()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name(
            "Plenact.StopAudioPreview"
        )))
        {
            _ in
            playback.stop()
        }
    }
}


///
/// Previews an attachment using its retained media type
///
/// @section    Purpose
///     Selects the appropriate viewer and supports checked drawing updates when an editing callback
///     is supplied
///
struct CardAttachmentPreview: View
{
    let attachment: KanbanAttachment    /* The media attachment to preview */
    var onRemoveCover: (() -> Void)? = nil
    var onUpdateCover: (() -> Void)? = nil

    var onSaveDrawing:                   ((KanbanAttachment) -> Bool)? =        /* Save drawing callback     */
        nil
    @State private var showsDrawingEditor = false                               /* Drawing Editor visibility */

    @State private var editedAttachment: KanbanAttachment?      /* Edited attachment         */

    ///
    /// @fcn        CardAttachmentPreview.currentAttachment
    /// @brief      Resolve current attachment for CardAttachmentPreview
    /// @details    Returns `editedAttachment ?? attachment`
    ///
    /// @return     (KanbanAttachment) current attachment
    ///
    private var currentAttachment: KanbanAttachment     /* Current attachment */
    {
        editedAttachment ?? attachment
    }

    @Environment(\.dismiss) private var dismiss         /* Preview dismissal action */

    ///
    /// @fcn        CardAttachmentPreview.body
    /// @brief      Build a large preview for an attached photo
    /// @details    Plays a local video or displays a local photo scaled to fit, with a fallback
    ///             view when the referenced file is unavailable
    ///
    /// @return     (some View) navigable image preview with a Done action
    ///
    /// @pre        attachment identifies a photo previously imported for a card
    /// @post       The preview is shown without modifying the image or its metadata
    ///
    var body: some View         /* Card Attachment Preview layout                   */
    {                           /* Video or image preview with unavailable fallback */
        NavigationStack
        {
            Group
            {
                if attachment.kind == .document
                {
                    if let url = CardAttachmentStore.fileURL(for: currentAttachment),
                       FileManager.default.fileExists(atPath: url.path) {
                        DocumentPreview(url: url)
                    } else {
                        ContentUnavailableView("Document unavailable", systemImage: "doc")
                    }
                }
                else if attachment.kind == .audio, let url = CardAttachmentStore.fileURL(for: currentAttachment)
                {
                    AudioAttachmentPlayer(url: url).padding()
                }
                else if attachment.kind == .video,

                let videoURL = CardAttachmentStore.fileURL(for: currentAttachment)
                {                                                                       /* Local video file URL */
                    VideoPlayer(player: AVPlayer(url: videoURL))
                }
                else
                {
                    ScrollView
                    {
                        VStack(spacing: 12)
                        {
                            if let imageURL = CardAttachmentStore.imageURL(for: currentAttachment),
                            let image = UIImage(contentsOfFile: imageURL.path)
                            {
                                Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                            }
                            else
                            {
                                ContentUnavailableView("Photo unavailable", systemImage: "photo")
                            }

                            if let caption = attachment.caption, !caption.isEmpty
                            {
                                Text(caption)
                                .font(.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal)
                            }
                        }
                    }
                }
            }

            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(onUpdateCover == nil ? "Attachment" : "Cover image")
            .safeAreaInset(edge: .bottom)
            {
                if let onUpdateCover, let onRemoveCover
                {
                    HStack
                    {
                        Button("Remove Cover", systemImage: "photo.badge.minus", action: onRemoveCover)
                        Spacer()
                        Button("Update Cover", systemImage: "photo", action: onUpdateCover)
                    }
                    .buttonStyle(.bordered)
                    .padding()
                    .background(.bar)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .topBarLeading)
                {
                    if currentAttachment.drawingFileName != nil, onSaveDrawing != nil
                    {
                        Button("Edit drawing", systemImage: "pencil.tip")
                        {
                            showsDrawingEditor = true
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing)
                {
                    Button("Done")
                    {
                        dismiss()
                    }
                }
            }
        }

        .sheet(isPresented: $showsDrawingEditor)
        {
            if let draft = try? DrawingAttachmentStore.load(currentAttachment)
            {
                DrawingCaptureEditor(initial: draft)
                {
                    drawing in
                    guard let onSaveDrawing else
                    {
                        return false
                    }

                    do
                    {
                        let replacement =                                                               /* Replacement content or state */
                            try DrawingAttachmentStore.save(drawing, replacing: currentAttachment)

                        guard onSaveDrawing(replacement) else
                        {
                            try? CardAttachmentStore.removeDeletedFiles(
                                Set(replacement.storedFileNames), keeping: Set(currentAttachment.storedFileNames))
                            return false
                        }

                        editedAttachment = replacement

                        return true
                    }
                    catch
                    {
                        return false
                    }
                }
            }
            else
            {
                ContentUnavailableView(
                    "Drawing unavailable", systemImage: "pencil.tip",
                    description: Text(
                        """
                        The image preview is still available, but its editable strokes could not \
                        be read
                        """
                        ))
            }
        }
        .presentationDetents([.large])
    }
}


///
/// Card photo review target
///
/// @section    Purpose
///     Give list-cover images an independent full-screen review action inside navigable rows
///
struct CardPhotoReviewTarget: ViewModifier
{
    let attachment: KanbanAttachment
    @State private var presentedPhoto: KanbanAttachment?

    ///
    /// @fcn        CardPhotoReviewTarget.body(content:)
    /// @brief      Consume the image tap separately from row navigation and show the uncropped
    ///             original
    /// @details    Composes `CardPhotoReviewButton` and `CardAttachmentPreview` for
    ///             CardPhotoReviewTarget
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) card photo review target content
    ///
    func body(content: Content) -> some View
    {
        content.overlay
        {
            CardPhotoReviewButton(label: "View cover image",
                                  identifier: "card.preview.viewCoverImage")
            {
                presentedPhoto = attachment
            }
        }
        .fullScreenCover(item: $presentedPhoto)
        {
            CardAttachmentPreview(attachment: $0)
        }
    }
}


///
/// Optional picture review
///
/// @section    Purpose
///     Keep empty Picture placeholders navigable while attached pictures open their original
///
struct OptionalPictureReview: ViewModifier
{
    let attachment: KanbanAttachment?

    ///
    /// @fcn        OptionalPictureReview.body(content:)
    /// @brief      Add photo review only when there is a selected original to display
    /// @details    Composes `CardPhotoReviewTarget` for OptionalPictureReview
    ///
    /// @param[in]  content  Content supplied by the enclosing view
    ///
    /// @return     (some View) optional picture review content
    ///
    @ViewBuilder
    func body(content: Content) -> some View
    {
        if let attachment { content.modifier(CardPhotoReviewTarget(attachment: attachment)) }
        else { content }
    }
}


///
/// Card photo review button
///
/// @section    Purpose
///     Isolate image touches from surrounding navigation while preserving native accessibility
///
struct CardPhotoReviewButton: UIViewRepresentable
{
    let label: String
    let identifier: String
    let onReview: () -> Void

    ///
    /// Coordinator for CardPhotoReviewButton
    ///
    /// @section    Purpose
    ///     Keep the current review action available to the native image-only control
    ///
    final class Coordinator: NSObject
    {
        var onReview: () -> Void

        ///
        /// @fcn        CardPhotoReviewButton.Coordinator.init(onReview:)
        /// @brief      Retain the image action without capturing an obsolete SwiftUI state value
        /// @details    Sets `onReview` during construction
        ///
        /// @param[in]  onReview  Callback for on review
        ///
        /// @return     (Coordinator) Initialized instance
        ///
        init(onReview: @escaping () -> Void) { self.onReview = onReview }


        ///
        /// @fcn        CardPhotoReviewButton.Coordinator.review
        /// @brief      Consume the image button activation independently of list navigation
        /// @details    Uses `onReview()`
        ///
        /// @return     (Void) No return value
        ///
        @objc func review() { onReview() }
    }


    ///
    /// @fcn        CardPhotoReviewButton.makeCoordinator
    /// @brief      Create one target for the lifetime of the native button
    /// @details    Returns `Coordinator(onReview: onReview)`
    ///
    /// @return     (Coordinator) make coordinator
    ///
    func makeCoordinator() -> Coordinator { Coordinator(onReview: onReview) }


    ///
    /// @fcn        CardPhotoReviewButton.makeUIView(context:)
    /// @brief      Place a transparent accessible button over the image's exact visible bounds
    /// @details    Uses `button.addTarget`
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (UIButton) make UI view
    ///
    func makeUIView(context: Context) -> UIButton
    {
        let button = UIButton(type: .custom)
        button.backgroundColor = .clear
        button.accessibilityLabel = label
        button.accessibilityIdentifier = identifier
        button.addTarget(context.coordinator, action: #selector(Coordinator.review), for: .touchUpInside)
        return button
    }


    ///
    /// @fcn        CardPhotoReviewButton.sizeThatFits(_:uiView:context:)
    /// @brief      Match the image proposal rather than the empty button's intrinsic content size
    /// @details    Returns `CGSize(width: proposal.width ?? 44, height: proposal.height ?? 44)`
    ///
    /// @param[in]  proposal  Proposal (ProposedViewSize)
    /// @param[in]  uiView    Ui view (UIButton)
    /// @param[in]  context   Context supplied by the caller
    ///
    /// @return     (CGSize?) size that fits when available
    ///
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize?
    {
        CGSize(width: proposal.width ?? 44, height: proposal.height ?? 44)
    }


    ///
    /// @fcn        CardPhotoReviewButton.updateUIView(_:context:)
    /// @brief      Refresh only the action and accessibility metadata, leaving image layout
    ///             untouched
    /// @details    Sets `context.coordinator.onReview`, `button.accessibilityLabel` and
    ///             `button.accessibilityIdentifier` before returning
    ///
    /// @param[in]  button   Button (UIButton)
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIView(_ button: UIButton, context: Context)
    {
        context.coordinator.onReview = onReview
        button.accessibilityLabel = label
        button.accessibilityIdentifier = identifier
    }
}

///
/// Document preview
///
/// @section    Purpose
///     Bridge the native control and its updates to SwiftUI
///
private struct DocumentPreview: UIViewControllerRepresentable {
    let url: URL

    ///
    /// Coordinator for DocumentPreview
    ///
    /// @section    Purpose
    ///     Supply the native preview controller with the selected document
    ///
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL

        ///
        /// @fcn        DocumentPreview.Coordinator.init(_:)
        /// @brief      Initialize Coordinator
        /// @details    Sets `url` during construction
        ///
        /// @param[in]  url  Resource location
        ///
        /// @return     (Coordinator) Initialized instance
        ///
        init(_ url: URL) { self.url = url }


        ///
        /// @fcn        DocumentPreview.Coordinator.numberOfPreviewItems(in:)
        /// @brief      Resolve number of preview items for Coordinator
        /// @details    Returns `1`
        ///
        /// @param[in]  controller  Controller (QLPreviewController)
        ///
        /// @return     (Int) number of preview items
        ///
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }


        ///
        /// @fcn        DocumentPreview.Coordinator.previewController(_:previewItemAt:)
        /// @brief      Resolve preview controller for Coordinator
        /// @details    Returns `url as NSURL`
        ///
        /// @param[in]  controller  Controller (QLPreviewController)
        /// @param[in]  index       Position in the collection
        ///
        /// @return     (QLPreviewItem) preview controller
        ///
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }


    ///
    /// @fcn        DocumentPreview.makeCoordinator
    /// @brief      Create the coordinator for DocumentPreview
    /// @details    Returns `Coordinator(url)`
    ///
    /// @return     (Coordinator) make coordinator
    ///
    func makeCoordinator() -> Coordinator { Coordinator(url) }


    ///
    /// @fcn        DocumentPreview.makeUIViewController(context:)
    /// @brief      Make the native controller for DocumentPreview
    /// @details    Sets `controller` and `controller.dataSource` before returning
    ///
    /// @param[in]  context  Context supplied by the caller
    ///
    /// @return     (QLPreviewController) make UI view controller
    ///
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }


    ///
    /// @fcn        DocumentPreview.updateUIViewController(_:context:)
    /// @brief      Update the native controller for DocumentPreview
    /// @details    Uses `controller.reloadData`
    ///
    /// @param[in]  controller  Controller (QLPreviewController)
    /// @param[in]  context     Context supplied by the caller
    ///
    /// @return     (Void) No return value
    ///
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.url = url
            controller.reloadData()
        }
    }
}
