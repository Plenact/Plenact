// -------------------------------------------------------------------------------------------------
// @file       CardDetailActions.swift
// @brief      Owner-scoped Card editing and attachment operations
// @details    Applies explicit editor actions through complete working snapshots while respecting
//             editing locks, callbacks, and attachment retention
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


///
/// CardDetailView behavior grouped separately from stored view state
///
/// @section    Purpose
///     Keep owner-scoped operations with the existing view while retaining its state and lifecycle
///
extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.richTextFocusBinding(for:)
    /// @brief      Bridge one rich-text field into shared editor focus
    /// @details    Clears native header focus when a rich editor becomes active and clears only the
    ///             matching rich-text selection on blur
    ///
    /// @param[in]  field  Selected editable field or field key path
    ///
    /// @return     (Binding<Bool>) binding that coordinates this rich-text field with the native
    ///             header editor focus
    ///
    /// @note       UIKit focus uses ordinary state; SwiftUI FocusState only tracks native text
    ///             fields
    ///
    func richTextFocusBinding(for field: EditableField) -> Binding<Bool>
    {
        Binding(
            get:
            {
                richTextFocusedField == field
            },
            set:
            {
                isFocused in
                if isFocused
                {
                    hideNoteDetailsForWriting(field)
                    focusedField = nil
                    richTextFocusedField = field
                }
                else if richTextFocusedField == field
                {
                    richTextFocusedField = nil
                }
            })
    }


    ///
    /// @fcn        CardDetailView.hideNoteDetailsForWriting(_:)
    /// @brief      Lower Note information when returning to title, subtitle, or body editing
    /// @details    Requires `presentation == .note, field == .title || field == .subtitle || field
    ///             == .description` before continuing
    ///
    /// @param[in]  field  Field (EditableField)
    ///
    /// @return     (Void) Keeps writing focus and draft text intact; other fields and Cards are
    ///             unchanged
    ///
    func hideNoteDetailsForWriting(_ field: EditableField)
    {
        guard presentation == .note,
              field == .title || field == .subtitle || field == .description else { return }
        showsNoteDetails = false
    }


    ///
    /// @fcn        CardDetailView.dismissEditing
    /// @brief      End header and rich-text editing together
    /// @details    Clears rich-text focus, native field focus, and the active header-field editing
    ///             mode
    ///
    /// @return     (Void) no return value
    ///
    func dismissEditing()
    {
        _ = flushTextEdits()
        richTextFocusedField = nil
        focusedField = nil
        editingHeaderField = nil
    }


    ///
    /// @fcn        CardDetailView.memberIconColor(for:)
    /// @brief      Resolve the display color assigned to a member name
    /// @details    Trims surrounding whitespace and lowercases the name before dictionary lookup
    ///
    /// @param[in]  memberName  Display name whose normalized color key is queried
    ///
    /// @return     (Color) assigned member color or the system accent color
    ///
    /// @post       Member assignments and shared colors remain unchanged
    ///
    func memberIconColor(for memberName: String) -> Color
    {
        let normalizedName =                                            /* Normalized name */
            memberName.trimmingCharacters(in: .whitespacesAndNewlines)
        .lowercased()                                                   /* Member-color lookup key */

        return memberColors[normalizedName] ?? .accentColor
    }


    ///
    /// @fcn        CardDetailView.saveHeaderPhoto(_:useAsCover:)
    /// @brief      Commit header and optional cover together, restoring drafts on save failure
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @param[in]  placement   Placement (CardHeaderPhoto?)
    /// @param[in]  useAsCover  Use as cover (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @discardableResult
    func saveHeaderPhoto(_ placement: CardHeaderPhoto?, useAsCover: Bool = false) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return false }
        var updated = workingCardSnapshot
        do
        {
            try updated.setHeaderPhoto(placement, useAsCover: useAsCover)
            let previousAppearance = appearance
            let previousCover = coverAttachmentID
            appearance = updated.appearance
            coverAttachmentID = updated.coverAttachmentID
            guard syncCardState() else
            {
                appearance = previousAppearance
                coverAttachmentID = previousCover
                return false
            }
            if useAsCover
            {
                coverImportID = nil
                selectedCoverPhoto = nil
            }
            return true
        }
        catch
        {
            DatabaseActivity.shared.report("Could not set this header image. Choose an attached photo")
            return false
        }
    }


    ///
    /// @fcn        CardDetailView.importHeaderPhoto(_:_:)
    /// @brief      Import one Photos selection and commit its header placement together with
    ///             ownership
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @param[in]  data           Input bytes
    /// @param[in]  fileExtension  File extension (String)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func importHeaderPhoto(_ data: Data, _ fileExtension: String) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return false }
        do
        {
            let photo = try CardAttachmentStore.saveMedia(
                data, kind: .photo, fileExtension: fileExtension)
            let previousAttachments = attachments
            attachments.append(photo)
            guard saveHeaderPhoto(CardHeaderPhoto(attachmentID: photo.id)) else
            {
                attachments = previousAttachments
                if let fileName = photo.fileName
                {
                    try? CardAttachmentStore.removeDeletedFiles([fileName], keeping: [])
                }
                return false
            }
            return true
        }
        catch
        {
            DatabaseActivity.shared.report("Could not import this header image")
            return false
        }
    }


    ///
    /// @fcn        CardDetailView.useLibraryHeader(_:)
    /// @brief      Attach or reuse library artwork without replacing the independent cover
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @param[in]  image  Image (ExampleCoverImage)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func useLibraryHeader(_ image: ExampleCoverImage) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return false }
        var updated = workingCardSnapshot
        do
        {
            try updated.useLibraryCover(image)
            guard let photoID = updated.coverAttachmentID else { return false }
            let previousAttachments = attachments
            attachments = updated.attachments ?? []
            guard saveHeaderPhoto(CardHeaderPhoto(attachmentID: photoID)) else
            {
                attachments = previousAttachments
                return false
            }
            return true
        }
        catch
        {
            DatabaseActivity.shared.report("Could not select this header image")
            return false
        }
    }


    ///
    /// @fcn        CardDetailView.setCover(_:)
    /// @brief      Validate and synchronize an explicit cover choice
    /// @details    Uses current attachment drafts and reports invalid selection without replacing
    ///             the cover
    ///
    /// @param[in]  id  Attached photo identity, or nil to remove the cover
    ///
    /// @return     (Void) validate and synchronize an explicit cover choice
    ///
    func setCover(_ id: UUID?)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { setCover(id) }; return }
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            return
        }

        var updated = workingCardSnapshot

        do
        {
            try updated.setCover(id)

            let previousCover = coverAttachmentID
            coverAttachmentID = updated.coverAttachmentID
            guard syncCardState() else
            {
                coverAttachmentID = previousCover
                return
            }
            coverImportID = nil
            selectedCoverPhoto = nil
        }
        catch
        {
            DatabaseActivity.shared.report(
                "Could not set this cover: \(error.localizedDescription) Choose an attached photo")
        }
    }


    ///
    /// @fcn        CardDetailView.useLibraryCover(_:)
    /// @brief      Publish a library selection while preserving all working card content
    /// @details    Reuses attachment identities and cancels superseded cover photo imports
    ///
    /// @param[in]  image  Explicit illustration choice
    ///
    /// @return     (Bool) whether selection succeeded; errors are shown through standard feedback
    ///
    func useLibraryCover(_ image: ExampleCoverImage) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            return false
        }


        var updated = workingCardSnapshot

        do
        {
            try updated.useLibraryCover(image)

            let previousAttachments = attachments
            let previousCover = coverAttachmentID
            attachments = updated.attachments ?? []
            coverAttachmentID = updated.coverAttachmentID
            guard syncCardState() else
            {
                attachments = previousAttachments
                coverAttachmentID = previousCover
                return false
            }
            coverImportID = nil
            selectedCoverPhoto = nil
            return true
        }
        catch
        {
            DatabaseActivity.shared.report(
                "Could not select this cover: \(error.localizedDescription)"
            )

            return false
        }
    }


    ///
    /// @fcn        CardDetailView.attachmentContent(for:)
    /// @brief      Build the tap behavior for one card attachment
    /// @details    Opens remote links directly and presents local media in the attachment viewer
    ///
    /// @param[in]  attachment  Attachment metadata shown in the card gallery
    ///
    /// @return     (some View) link or local attachment-preview button
    ///
    @ViewBuilder
    func attachmentContent(for attachment: KanbanAttachment) -> some View
    {
        if let url = attachment.url
        {                               /* Remote link target */
            Link(destination: url)
            {
                CardAttachmentThumbnail(attachment: attachment)
            }
        }
        else
        {
            Button
            {
                activeSheet = .attachmentPreview(attachment)
            }
            label:
            {
                CardAttachmentThumbnail(attachment: attachment)
            }

            .buttonStyle(.plain)
        }
    }


    ///
    /// @fcn        CardDetailView.attachmentGalleryItem(_:)
    /// @brief      Add cover and removal actions to one attachment thumbnail
    /// @details    Only photos can become covers; accessibility actions mirror the contextual menu
    ///
    /// @param[in]  attachment  Current attachment metadata
    ///
    /// @return     (some View) interactive gallery item
    ///
    func attachmentGalleryItem(_ attachment: KanbanAttachment) -> some View
    {
        attachmentContent(for: attachment)
        .contextMenu
        {
            if attachment.kind == .photo
            {
                Button(coverAttachmentID == attachment.id ? "Remove Cover" : "Set as Cover")
                {
                    setCover(coverAttachmentID == attachment.id ? nil : attachment.id)
                }
            }


            Button("Remove attachment", systemImage: "trash", role: .destructive)
            {
                removeAttachment(attachment)
            }
        }

        .accessibilityLabel(attachment.url == nil ? "View attached media" : "Open attached link")
        .accessibilityActions
        {
            if attachment.kind == .photo
            {
                Button(coverAttachmentID == attachment.id ? "Remove Cover" : "Set as Cover")
                {
                    setCover(coverAttachmentID == attachment.id ? nil : attachment.id)
                }
            }


            Button("Remove attachment")
            {
                removeAttachment(attachment)
            }
        }
    }


    ///
    /// @fcn        CardDetailView.attachmentGallery(_:)
    /// @brief      Build a photo Gallery and a grid of nonphoto attachments
    /// @details    Renders each attachment using the gallery item view and leaves cover filtering
    ///             to the caller's visible-attachment selection
    ///
    /// @param[in]  visibleAttachments  Attachments to display in this gallery
    ///
    /// @return     (some View) editable photo Gallery and nonphoto attachment grid
    ///
    func attachmentGallery(_ visibleAttachments: [KanbanAttachment]) -> some View
    {
        let photos = visibleAttachments.filter          /* Photo selections or gallery entries */
        {
            $0.kind == .photo && $0.id != workingCardSnapshot.headerAttachment?.id
        }

        let otherMedia = visibleAttachments.filter      /* Other media */
        {
            $0.kind != .photo
        }

        return VStack(alignment: .leading, spacing: 16)
        {
            if !photos.isEmpty || workingCardSnapshot.headerAttachment != nil
            {
                CardPhotoGallery(
                    photos: photos,
                    photoSelection: $selectedPhotoItems,
                    onOpen:
                    {
                        activeSheet = .attachmentPreview($0)
                    },
                    onCaption: updatePhotoCaption,
                    onReorder: reorderGalleryPhotos,
                    onRemove: removeAttachment,
                    onSetCover:
                    {
                        setCover($0)
                    },
                    onOpenHeader: workingCardSnapshot.headerAttachment.map { photo in
                        { activeSheet = .attachmentPreview(photo) }
                    }
                )
                .padding(16)
                .background(showsArtworkBehindSections ? Color.clear : Color(.secondarySystemGroupedBackground))
            }

            if !otherMedia.isEmpty
            {
                DetailSection(title: "Attachments", showsBackground: !showsArtworkBehindSections)
                {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8)
                    {
                        ForEach(otherMedia)
                        {
                            attachment in
                            attachmentGalleryItem(attachment)
                        }
                    }
                }
            }
        }
    }


    ///
    /// @fcn        CardDetailView.updatePhotoCaption(_:_:)
    /// @brief      Save a photo caption through the card's checked update
    /// @details    Edits a working card snapshot, publishes attachment state only after sync
    ///             accepts it, and reports validation or save failures
    ///
    /// @param[in]  id       Stable draft or objective identity
    /// @param[in]  caption  Proposed photo caption text
    ///
    /// @return     (Bool) true only after the edited attachment caption is accepted by card
    ///             synchronization
    ///
    func updatePhotoCaption(_ id: UUID, _ caption: String) -> Bool
    {
        var updated = workingCardSnapshot       /* Edited value to publish */

        do
        {
            try updated.setPhotoCaption(caption, for: id)
            guard syncCardState(attachments: updated.attachments ?? []) else
            {
                return false
            }

            attachments = updated.attachments ?? []

            return true
        }
        catch
        {
            DatabaseActivity.shared.report(
                "Could not save this photo caption: \(error.localizedDescription)"
            )
            return false
        }
    }


    ///
    /// @fcn        CardDetailView.reorderGalleryPhotos(_:)
    /// @brief      Save a validated photo-gallery order
    /// @details    Reorders a working snapshot and updates local attachments only after checked
    ///             card synchronization succeeds
    ///
    /// @param[in]  ids  Photo identities in their requested display order
    ///
    /// @return     (Bool) true only after validated gallery ordering is accepted by card
    ///             synchronization
    ///
    func reorderGalleryPhotos(_ ids: [UUID]) -> Bool
    {
        var updated = workingCardSnapshot       /* Edited value to publish */

        do
        {
            // Keep featured header and inline originals in their existing slots
            let visibleIDs = visibleGalleryAttachments.filter {
                $0.kind == .photo && $0.id != updated.headerAttachment?.id
            }.map(\.id)
            guard ids.count == visibleIDs.count, Set(ids) == Set(visibleIDs) else { return false }
            var order = ids.makeIterator()
            let visibleSet = Set(visibleIDs)
            let completeOrder = updated.galleryPhotos.map { photo in
                visibleSet.contains(photo.id) ? order.next()! : photo.id
            }
            try updated.reorderGalleryPhotos(completeOrder)
            guard syncCardState(attachments: updated.attachments ?? []) else
            {
                return false
            }

            attachments = updated.attachments ?? []

            return true
        }
        catch
        {
            DatabaseActivity.shared.report(
                "Could not arrange these photos: \(error.localizedDescription)"
            )
            return false
        }
    }


    ///
    /// @fcn        CardDetailView.selectedCoverPreview(_:)
    /// @brief      Build the selected cover's accessible preview button
    /// @details    Opens the attachment preview on tap and supplies the photo caption as the
    ///             accessibility value
    ///
    /// @param[in]  cover  Currently selected cover attachment
    ///
    /// @return     (some View) the selected cover's accessible preview button
    ///
    func selectedCoverPreview(_ cover: KanbanAttachment) -> some View
    {
        Button
        {
            activeSheet = .attachmentPreview(cover)
        }
        label:
        {
            CardCoverPreview(attachment: cover)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open selected cover")
        .accessibilityValue(cover.caption ?? "No caption")
        .contextMenu
        {
            if !isEditingLocked
            {
                Button("Update Cover", systemImage: "photo") { activeSheet = .cover }
                Button("Remove Cover", systemImage: "photo.badge.minus") { setCover(nil) }
            }
        }
    }


    ///
    /// @fcn        CardDetailView.importPhotos(from:coverRequestID:)
    /// @brief      Import selected photo-library items as card attachments
    /// @details    Loads each selected photo or video, stores successful transfers in the app
    ///             container, synchronizes the attachment metadata to the card, and reports partial
    ///             failures
    ///
    /// @param[in]  photoItems      PhotosPicker items selected for the current card
    /// @param[in]  coverRequestID  Explicit cover import identity; nil means ordinary attachment
    ///                             import
    ///
    /// @return     (Void) updates the card with successfully imported photo and video attachments
    ///
    /// @pre        photoItems were selected from the PhotosPicker for this card
    /// @post       The selection is cleared; saved attachment records are synchronized to board
    ///             state
    ///
    /// @note       Successful imports are retained even if another selected item fails to load or
    ///             save
    ///
    @MainActor
    func importPhotos(from photoItems: [PhotosPickerItem], coverRequestID: UUID? = nil) async
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            return
        }


        if let coverRequestID, coverImportID != coverRequestID
        {                                                       /* Cover request checked against the latest import */
            return
        }


        var importFailed = false        /* Whether any selected media failed to import */

        for photoItem in photoItems
        {                               /* Selected Photos-library item */
            do
            {
                guard let mediaData = try await photoItem.loadTransferable(type: Data.self)
                else
                {                       /* Transferred media bytes */
                    importFailed = true

                    continue
                }


                guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
                {
                    return
                }


                if let coverRequestID, coverImportID != coverRequestID
                {                                                       /* Cover request checked before importing media */
                    return
                }


                let contentType = photoItem.supportedContentTypes.first         /* Preferred selected-media type        */
                let isVideo     = photoItem.supportedContentTypes.contains      /* Video state                          */
                {                                                               /* Whether the selection is video media */
                    $0.conforms(to: .movie) || $0.conforms(to: .video)
                }


                let mediaKind: KanbanAttachmentKind = isVideo ? .video : .photo         /* Stored media category */
                let fileExtension                   =                                   /* File extension        */
                contentType?.preferredFilenameExtension
                ?? (isVideo ? "mov" : "jpg")            /* File type used for local storage */

                let attachment = try CardAttachmentStore.saveMedia(             /* Owned attachment content */
                    mediaData, kind: mediaKind, fileExtension: fileExtension)           /* Persisted media record ready to attach */

                attachments.append(attachment)

                if coverRequestID != nil && mediaKind == .photo
                {
                    coverAttachmentID = attachment.id
                }
            }
            catch
            {
                importFailed = true
            }
        }


        if let coverRequestID, coverImportID != coverRequestID
        {                                                       /* Cover request checked before publishing saved media */
            return
        }


        if coverRequestID != nil
        {
            coverImportID = nil
            selectedCoverPhoto = nil
        }
        else
        {
            selectedPhotoItems = []
            activeSheet = nil
        }


        syncCardState(attachments: attachments)

        if importFailed
        {
            attachmentNoticeMessage =
                "One or more selected photos or videos could not be added. Please try again"
            showingAttachmentNotice = true
        }
    }


    ///
    /// @fcn        CardDetailView.addDrawingAttachment(_:)
    /// @brief      Import and save an editable drawing on this card
    /// @details    Rejects deleted or moved cards and restores the previous attachment state if
    ///             media import or card synchronization fails
    ///
    /// @param[in]  draft  Editable value proposed for persistence
    ///
    /// @return     (Bool) true when the imported drawing is retained by the owner; false on
    ///             rejection or failure
    ///
    /// @note       Attach both the preview and editable strokes, publishing only after the owner
    ///             accepts the update
    ///
    func addDrawingAttachment(_ draft: DrawingCaptureDraft) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            return false
        }

        let previous = attachments      /* Previous value for comparison */

        do
        {
            return try QuickCaptureMediaCommit.save([], drawings: [draft])
            {
                imported in
                attachments.append(contentsOf: imported)
                guard syncCardState(attachments: attachments) else
                {
                    attachments = previous

                    return false
                }

                return true
            }
        }
        catch
        {
            attachments = previous

            return false
        }
    }


    ///
    /// @fcn        CardDetailView.addWebLink(_:)
    /// @brief      Add a validated web URL to the card's attachment list
    /// @details    Appends link metadata, closes the active sheet, and emits the complete card
    ///             snapshot
    ///
    /// @param[in]  url  Web address selected for attachment
    ///
    /// @return     (Void) updates local detail state and synchronizes the card
    ///
    /// @pre        The caller has validated the URL as an acceptable web link
    /// @post       No remote content is downloaded or local media file created by this helper
    ///
    func addWebLink(_ url: URL)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { addWebLink(url) }; return }
        attachments.append(KanbanAttachment(url: url, mediaKind: .link))

        activeSheet = nil

        syncCardState(attachments: attachments)
    }


    ///
    /// @fcn        CardDetailView.addClipboardAttachment
    /// @brief      Import copied images or a web address from the system clipboard
    /// @details    Prefers a clipboard URL over string content and validates with the
    ///             attachment-store helper
    ///
    /// @return     (Void) adds a valid link or presents an invalid-link notice
    ///
    /// @post       Invalid input closes the source sheet and shows a notice without adding an
    ///             attachment
    ///
    func addClipboardAttachment()
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { addClipboardAttachment() }; return }
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            return
        }

        let pasteboard = UIPasteboard.general           /* System clipboard contents */

        activeSheet = nil

        if let images = pasteboard.images, !images.isEmpty
        {
            let previous                     = attachments      /* Previous value for comparison */
            var imported: [KanbanAttachment] = []               /* Imported isolated content     */

            do
            {
                for image in images
                {
                    guard let data = image.pngData() else
                    {
                        throw CocoaError(.fileReadCorruptFile)
                    }

                    imported.append(try CardAttachmentStore.saveMedia(data, kind: .photo, fileExtension:
                        "png"
                    ))
                }

                attachments.append(contentsOf: imported)
                guard syncCardState(attachments: attachments) else
                {
                    throw CocoaError(.fileWriteUnknown)
                }
            }
            catch
            {
                attachments = previous

                try? CardAttachmentStore.removeDeletedFiles(
                    Set(imported.flatMap(\.storedFileNames)), keeping: Set(previous.flatMap(\.storedFileNames)))

                attachmentNoticeMessage = "Could not add the clipboard image. Please try again"
                showingAttachmentNotice = true
            }

            return
        }


        let clipboardText =                                             /* Clipboard text */
            pasteboard.url?.absoluteString ?? pasteboard.string ?? ""

        guard let url = CardAttachmentStore.webURL(from: clipboardText) else
        {
            attachmentNoticeMessage = "The clipboard does not contain an image or a valid web link"
            showingAttachmentNotice = true

            return
        }

        addWebLink(url)
    }


    ///
    /// @fcn        CardDetailView.showAttachmentSourceComingSoon(_:)
    /// @brief      Explain an attachment source that is not yet supported
    /// @details    Names the selected source in a notice and closes the source-selection sheet
    ///
    /// @param[in]  source  Display name of the unavailable attachment source
    ///
    /// @return     (Void) updates the notice and dismisses the source sheet
    ///
    /// @post       Card attachments and files remain unchanged
    ///
    func showAttachmentSourceComingSoon(_ source: String)
    {
        attachmentNoticeMessage = "\(source) attachments are coming soon."
        showingAttachmentNotice = true
        activeSheet = nil
    }


    ///
    /// @fcn        CardDetailView.removeAttachment(_:)
    /// @brief      Remove an attachment record from the current card
    /// @details    Deletes the attachment record from local detail state and synchronizes the
    ///             updated card; attachment-file pruning depends on the parent Board's update
    ///             callback
    ///
    /// @param[in]  attachment  Photo, video, or link attachment selected for removal
    ///
    /// @return     (Void) updates the card's attachment collection and persistence state
    ///
    /// @pre        attachment identifies an item in the current card's attachment collection
    /// @post       Matching attachment IDs are absent locally; this helper does not delete stored
    ///             files directly
    ///
    func removeAttachment(_ attachment: KanbanAttachment)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { removeAttachment(attachment) }; return }
        let removesCover =                      /* Removes cover                                          */
        coverAttachmentID == attachment.id      /* Whether removing this attachment also clears the cover */
        let previousAppearance = appearance
        let previousAttachments = attachments
        let previousCover = coverAttachmentID
        var updated = workingCardSnapshot

        updated.attachments = attachments
        updated.coverAttachmentID = coverAttachmentID

        updated.removeAttachment(attachment.id)

        attachments = updated.attachments ?? []
        coverAttachmentID = updated.coverAttachmentID
        appearance = updated.appearance

        if removesCover
        {
            coverImportID = nil
            selectedCoverPhoto = nil
        }


        if !syncCardState(attachments: attachments)
        {
            appearance = previousAppearance
            attachments = previousAttachments
            coverAttachmentID = previousCover
        }
    }


    ///
    /// @fcn        CardDetailView.syncCardState(title:subtitle:members:labelIDs:attachments:titleChecked:startDate:dueDate:clearStartDate:clearDueDate:editingLocked:)
    /// @brief      Push the current card state back to the parent board
    /// @details    Combines explicit overrides with working text, checklists, comments,
    ///             assignments, labels, attachments, dates, and activity dismissal state. Preserves
    ///             card identity and original list/divider metadata while emitting through
    ///             onTitleToggle
    ///
    /// @param[in]  title           Optional title override; nil uses current titleText
    /// @param[in]  subtitle        Optional subtitle override; nil resolves current/default
    ///                             subtitle state
    /// @param[in]  members         Optional assignment override; nil uses local members
    /// @param[in]  labelIDs        Optional label-ID override; nil uses local selection
    /// @param[in]  attachments     Optional attachment override; nil uses local records
    /// @param[in]  titleChecked    Optional updated checked state for the card title
    /// @param[in]  startDate       Optional updated start date for the card
    /// @param[in]  dueDate         Optional updated due date for the card
    /// @param[in]  clearStartDate  Whether to remove the card's start date
    /// @param[in]  clearDueDate    Whether to remove the card's due date
    /// @param[in]  editingLocked   Optional explicit editing-lock value used for lock or unlock
    ///                             snapshots
    ///
    /// @return     (Bool) false when locking, deletion, or a rejected relocated-Note update
    ///             prevents submission
    ///
    /// @post       Explicit overrides do not modify local State; nil callbacks perform no parent
    ///             update. Confirmed deletion suppresses all snapshots, including dismissal and
    ///             delayed edits
    ///
    /// @note       Date removal requires the corresponding clear flag; nil dates retain working
    ///             values. The unchanged generated subtitle remains nil when no original override
    ///             existed
    ///
    @discardableResult
    func syncCardState(
        title:          String?             = nil,      /* Updated card title               */
        subtitle:       String?             = nil,      /* Updated card subtitle            */
        members:        [CardAssignee]?     = nil,      /* Updated card assignees           */
        labelIDs:       [String]?           = nil,      /* Updated card label IDs           */
        attachments:    [KanbanAttachment]? = nil,      /* Updated card attachments         */
        titleChecked:   Bool?               = nil,      /* Updated card title checked state */
        startDate:      Date?               = nil,      /* Updated card start date          */
        dueDate:        Date?               = nil,      /* Updated card due date            */
        clearStartDate: Bool                = false,    /* Whether to clear the start date  */
        clearDueDate:   Bool                = false,    /* Whether to clear the due date    */
        editingLocked:  Bool?               = nil       /* Explicit lock or unlock request  */
    ) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked || editingLocked == false else
        {
            return false
        }


        var updatedCard = workingCardSnapshot           /* Complete working record receiving submitted field changes */

        if let editingLocked
        {
            updatedCard.isEditingLocked = editingLocked
        }


        if let title
        {                               /* Submitted replacement title */
            updatedCard.word = title
        }

        if let subtitle
        {                                               /* Submitted replacement subtitle */
            updatedCard.subtitleOverride = subtitle
        }

        if let members
        {                                       /* Submitted replacement assignees */
            updatedCard.members = members
        }

        if let labelIDs
        {                                       /* Submitted replacement label assignments */
            updatedCard.labelIDs = labelIDs
        }

        if let attachments
        {                                               /* Submitted replacement attachment collection */
            updatedCard.attachments = attachments
        }

        if let titleChecked
        {                                               /* Submitted title completion state */
            updatedCard.isTitleChecked = titleChecked
        }

        updatedCard.startDate = clearStartDate ? nil : (startDate ?? self.startDate)
        updatedCard.dueDate = clearDueDate ? nil : (dueDate ?? self.dueDate)

        updatedCard = updatedCard.recordingEdits(from: lastSavedHistoryCard)
        if updatedCard == lastSavedHistoryCard
        {
            textSaves.cancel()
            return true
        }
        let accepted = saveEditedSnapshot(updatedCard)
        if accepted { textSaves.cancel() }
        return accepted
    }


    ///
    /// @fcn        CardDetailView.saveFocusTitle(_:)
    /// @brief      Normalize and save the optional Today's Focus title
    /// @details    Route an already prepared edit through the active owner Trims whitespace, stores
    ///             an empty override as nil, and records the accepted change
    ///
    /// @param[in]  title  User-entered title to normalize and save
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    func saveFocusTitle(_ title: String) -> Bool
    {
        guard !isEditingLocked, !hasDeletedCard, !hasMovedCard else { return false }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = workingCardSnapshot
        updated.todayFocusTitle = title.isEmpty ? nil : title
        return saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard))
    }


    ///
    /// @fcn        CardDetailView.saveMetadata(_:)
    /// @brief      Save metadata for CardDetailView
    /// @details    Requires `!isEditingLocked, !hasDeletedCard, !hasMovedCard,
    ///             !requiresCompletedEditConfirmation` before continuing
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func saveMetadata(_ value: CardMetadata?) -> Bool {
        guard !isEditingLocked, !hasDeletedCard, !hasMovedCard, !requiresCompletedEditConfirmation else { return false }
        var updated = workingCardSnapshot
        updated.metadata = value
        return saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard))
    }


    ///
    /// @fcn        CardDetailView.saveEditedSnapshot(_:)
    /// @brief      Save a complete edit through the item's current owner
    /// @details    Routes edits through the relocated or original owner before updating local
    ///             history state
    ///
    /// @param[in]  updatedCard  Complete proposed item snapshot
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    private func saveEditedSnapshot(_ updatedCard: KanbanCard) -> Bool
    {
        guard !requiresCompletedEditConfirmation || updatedCard == lastSavedHistoryCard else { return false }
        if relocatedCard != nil
        {
            guard saveRelocatedChange({ owner, list, item in
                owner.lists[list].cards[item] = updatedCard
            }) else
            {
                return false
            }
        }
        else if let currentPersonalCollectionID,                /* Current collection used to route relocated Note edits */
        currentPersonalCollectionID != personalCollectionID
        {
            guard onUpdateMovedNote?(currentPersonalCollectionID, updatedCard) == true else
            {
                return false
            }
        }
        else if let onSaveChecked
        {
            guard onSaveChecked(updatedCard) else { return false }
        }
        else
        {
            guard let onTitleToggle else
            {
                return false
            }
            onTitleToggle(updatedCard)
        }

        if let invitation = CompletionReflectionRequest(
            before: lastSavedHistoryCard, after: updatedCard, listID: 0)
        {
            completionSuggestion = invitation
        }
        else if !updatedCard.isTitleChecked { completionSuggestion = nil }
        let addedSections = CardContentExpansionPolicy.sections(
            before: lastSavedHistoryCard, after: updatedCard, enabled: expandsSectionsOnAdd)
        for section in addedSections
        {
            sectionExpansionRequests[section, default: 0] += 1
        }
        if addedSections.contains(.activity)
        {
            isActivityCollapsed = false
            activityFilter = .all
        }
        if presentation == .note,
           !addedSections.intersection([.details, .checklists, .activity]).isEmpty
        {
            showsNoteDetails = true
        }
        lastSavedHistoryCard = updatedCard

        return true
    }


    ///
    /// @fcn        CardDetailView.saveOutcome(_:note:)
    /// @brief      Save outcome for CardDetailView
    /// @details    Requires `!isEditingLocked, !hasDeletedCard, !hasMovedCard` before continuing
    ///
    /// @param[in]  outcome  Outcome (CardOutcome)
    /// @param[in]  note     Note (String?)
    ///
    /// @return     (Void) No return value
    ///
    func saveOutcome(_ outcome: CardOutcome, note: String?)
    {
        guard !isEditingLocked, !hasDeletedCard, !hasMovedCard else { return }
        var updated = workingCardSnapshot
        updated.setOutcome(outcome, note: note)
        guard updated != lastSavedHistoryCard else { return }
        if saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard)) {
            titleChecked = updated.isTitleChecked
        } else { DatabaseActivity.shared.report("Could not save the outcome. Please try again") }
    }


    ///
    /// @fcn        CardDetailView.saveMissedNote(_:)
    /// @brief      Save missed note
    /// @details    Requires `!isEditingLocked, !hasDeletedCard, !hasMovedCard, !titleChecked`
    ///             before continuing
    ///
    /// @param[in]  note  Note (String?)
    ///
    /// @return     (Void) No return value
    ///
    func saveMissedNote(_ note: String?)
    {
        guard !isEditingLocked, !hasDeletedCard, !hasMovedCard, !titleChecked else { return }
        var updated = workingCardSnapshot
        updated.setMissedNote(note)
        guard updated != lastSavedHistoryCard else { return }
        if !saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard))
        { DatabaseActivity.shared.report("Could not save the missed status. Please try again") }
    }


    ///
    /// @fcn        CardDetailView.setInactive(_:)
    /// @brief      Keep activation as an explicit checked content edit, including its history
    /// @details    Requires `!isEditingLocked, !hasDeletedCard, !hasMovedCard` before continuing
    ///
    /// @param[in]  inactive  Inactive (Bool)
    ///
    /// @return     (Void) No return value
    ///
    func setInactive(_ inactive: Bool)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { setInactive(inactive) }; return }
        guard !isEditingLocked, !hasDeletedCard, !hasMovedCard else { return }
        var updated = workingCardSnapshot
        updated.isInactive = inactive
        if !saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard))
        { DatabaseActivity.shared.report("The item’s active status could not be saved. Please try again") }
    }


    ///
    /// @fcn        CardDetailView.clearRevisionHistory
    /// @brief      Save the removal of earlier item revisions
    /// @details    Requires an editable retained item with revisions and saves the cleared history
    ///             snapshot
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    func clearRevisionHistory() -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked, !lastSavedHistoryCard.revisions.isEmpty else
        {
            return false
        }

        return saveEditedSnapshot(lastSavedHistoryCard.clearingRevisionHistory())
    }


    ///
    /// @fcn        CardDetailView.undoRevision(_:replacingConflicts:)
    /// @brief      Restore selected revision fields and synchronize the editor state
    /// @details    Applies the revision with conflict handling and restores the editor’s working
    ///             fields
    ///
    /// @param[in]  revision            Revision supplied to this operation
    /// @param[in]  replacingConflicts  Whether confirmed conflicting field values may be replaced
    ///
    /// @return     (Void) no return value
    ///
    /// @throws     Propagates errors from validation, decoding, persistence, or throwing callbacks
    ///
    func undoRevision(_ revision: CardEditRecord, replacingConflicts: Bool) throws
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            throw CardRevisionUndoError.unavailable
        }

        let restored = try revision.undo(on: workingCardSnapshot, replacingConflicts: replacingConflicts)

        guard saveEditedSnapshot(restored) else
        {
            throw CardRevisionUndoError.unavailable
        }

        titleText = restored.word
        subtitleText = restored.subtitle
        descriptionText = restored.descriptionText
        hasEditedDescription = false
        startIntent = restored.startSchedule.intent
        finishIntent = restored.finishSchedule.intent
        startDate = restored.startDate
        startDateKind = restored.startDateKind
        dueDate = restored.dueDate
        dueDateKind = restored.dueDateKind
        location = restored.location
        locationOptions = restored.locationOptions ?? []
    }


    ///
    /// @fcn        CardDetailView.setEditingLocked(_:)
    /// @brief      Save an explicit lock change while retaining the complete working content
    /// @details    Ends editing before saving the current draft and lock flag together. A failed
    ///             checked callback for a relocated Note leaves the prior lock state in place.
    ///             Clearing media selections prevents pending imports from modifying the locked
    ///             presentation; unlocking is allowed by the normal content-update guard
    ///
    /// @param[in]  locked  Requested content-editing lock state
    ///
    /// @return     (Void) no return value
    ///
    func setEditingLocked(_ locked: Bool)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { setEditingLocked(locked) }; return }
        dismissEditing()
        guard syncCardState(editingLocked: locked) else
        {
            return
        }

        if locked
        {
            var snapshot = workingCardSnapshot          /* Working state snapshot */

            snapshot.isEditingLocked = true
            lockedSnapshot = snapshot
        }
        else
        {
            lockedSnapshot = nil
        }

        isEditingLocked = locked
        activeSheet = nil
        selectedPhotoItems = []
        selectedCoverPhoto = nil
        coverImportID = nil
    }


    ///
    /// @fcn        CardDetailView.toggleReaction(_:)
    /// @brief      Toggle the current author's reaction only while editing is unlocked
    /// @details    Validates the emoji before creating an author identity and restores the prior
    ///             reactions if the owner rejects synchronization. Locked items never create a
    ///             reaction identity or submit changes
    ///
    /// @param[in]  emoji  Proposed single emoji reaction
    ///
    /// @return     (Void) no return value
    ///
    func toggleReaction(_ emoji: String)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { toggleReaction(emoji) }; return }
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked, !workingCardSnapshot.isSectionDivider,
        ItemEmojiReaction.validatedEmoji(emoji) != nil
        else
        {
            return
        }

        let author = LocalReactionIdentity.forUserAction()      /* Discussion author */

        guard let updated = ItemEmojiReaction.toggling(emoji, authorID: author, in: reactions ?? []) else
        {
            return
        }

        let previous = reactions        /* Previous value for comparison */

        reactions = updated.isEmpty ? nil : updated
        reactionAuthorID = author

        if !syncCardState()
        {
            reactions = previous
        }
    }


    ///
    /// @fcn        CardDetailView.deleteCard
    /// @brief      Permanently delete the card after explicit confirmation
    /// @details    Blocks snapshot synchronization before clearing focus or invoking the caller, so
    ///             dismissal and delayed editor callbacks cannot recreate the deleted card
    ///
    /// @return     (Void) dismisses after successful deletion; failed saves retain the editor and
    ///             drafts
    ///
    /// @pre        The user confirmed permanent deletion; onDelete owns persistence and file
    ///             pruning
    /// @post       Further onTitleToggle synchronization is disabled for this detail instance.
    ///             Missing callbacks and repeated successful deletion requests have no effect
    ///
    func deleteCard()
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { deleteCard() }; return }
        guard let onDelete, !hasDeletedCard else
        {                                               /* Original-owner deletion callback available for this record */
            return
        }


        guard flushTextEdits() else { return }
        textSaves.cancel()
        hasDeletedCard = true

        let deleted = withRemovalUndo(archiving: false)
        {
            if relocatedCard != nil
            {
                return saveRelocatedChange { owner, _, _ in owner.permanentlyDeleteCard(recordID) }
            }
            if let currentPersonalCollectionID, currentPersonalCollectionID != personalCollectionID
            {
                return onDeleteMovedNote?(currentPersonalCollectionID, workingCardSnapshot) == true
            }
            return onDelete()
        }

        guard deleted else
        {
            hasDeletedCard = false

            return
        }


        dismissEditing()
        closeDetail()
    }


    ///
    /// @fcn        CardDetailView.completionDay
    /// @brief      Resolve the day associated with completion
    /// @details    Uses the listed date until relocation supplies a new day
    ///
    /// @return     (Date?) completion day when available
    ///
    private var completionDay: Date?
    {
        relocatedCard == nil ? listedOnDate : relocatedCard?.day
    }

    ///
    /// @fcn        CardDetailView.toggleCardTitle
    /// @brief      Toggle editable completion, requesting confirmation before completing a past-day
    ///             item
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @return     (Void) No return value
    ///
    /// @post       Other working Card fields are preserved
    ///
    func toggleCardTitle()
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { toggleCardTitle() }; return }
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return }
        if PastDayCompletion.needsConfirmation(
            day: completionDay, completed: titleChecked, now: .now,
            calendar: checklistTypePlanningAccess?.document.calendar ?? .current),
           let day = completionDay
        {
            pastDayCompletion = PastDayCompletionRequest(cardID: recordID, listID: nil, day: day)
            return
        }
        let previous = titleChecked
        titleChecked.toggle()
        if !syncCardState(titleChecked: titleChecked) { titleChecked = previous }
    }


    ///
    /// @fcn        CardDetailView.confirmPastDayCompletion(_:)
    /// @brief      Complete the still-matching past-day Card after confirmation without toggling it
    ///             back
    /// @details    Sets `pastDayCompletion` and `titleChecked` before returning
    ///
    /// @param[in]  request  Previously captured completion request
    ///
    /// @return     (Void) No return value
    ///
    func confirmPastDayCompletion(_ request: PastDayCompletionRequest)
    {
        pastDayCompletion = nil
        guard request.cardID == recordID, request.day == completionDay,
              !hasDeletedCard, !hasMovedCard, !isEditingLocked, !titleChecked
        else { return }
        titleChecked = true
        if !syncCardState(titleChecked: true) { titleChecked = false }
    }


    ///
    /// @fcn        CardDetailView.toggleSavedCard
    /// @brief      Toggle the card's device-local bookmark membership
    /// @details    Inserts or removes the stable card ID in the caller-supplied bookmark binding
    ///
    /// @return     (Void) updates savedCardIDs
    ///
    /// @post       Card content is unchanged; bookmark persistence belongs to the binding owner
    ///
    func toggleSavedCard()
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { toggleSavedCard() }; return }
        let isSaved = isCurrentRecordSaved      /* Bookmark state before toggling */

        if relocatedCard != nil
        {
            guard saveRelocatedChange({ owner, _, _ in
                if isSaved
                {
                    owner.savedCardIDs.remove(recordID)
                }
                else
                {
                    owner.savedCardIDs.insert(recordID)
                }
            }) else
            {
                return
            }
            movedNoteIsSaved = !isSaved
        }
        else if let currentPersonalCollectionID,                /* Current owner used to route relocated Note bookmarking */
        currentPersonalCollectionID != personalCollectionID
        {
            guard onToggleMovedNoteBookmark?(currentPersonalCollectionID, recordID, !isSaved) == true else
            {
                return
            }

            movedNoteIsSaved = !isSaved
        }
        else if isSaved
        {
            savedCardIDs.remove(recordID)

            movedNoteIsSaved = nil
        }
        else
        {
            savedCardIDs.insert(recordID)

            movedNoteIsSaved = nil
        }
    }


    ///
    /// @fcn        CardDetailView.postComment
    /// @brief      Post a comment to the current card
    /// @details    Ignores empty drafts, appends a timestamped comment, and syncs it to the board
    ///
    /// @return     (Void) appends a trimmed comment and clears a nonblank draft
    ///
    /// @post       Blank input leaves state unchanged; the optional callback receives the updated
    ///             card
    ///
    /// @note       This main-card composer currently uses the fixed Justin Reina author name,
    ///             rather than currentUserName used by generated activity and Action Detail
    ///             comments
    ///
    func postComment()
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { postComment() }; return }
        let text = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)         /* Normalized comment draft */

        guard !PlanRichText.plain(text).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else
        {
            return
        }


        comments.append(KanbanComment(author: "Justin Reina", body: text))

        commentDraft = ""

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.deleteComment(with:)
    /// @brief      Delete a posted comment from the current card
    /// @details    Removes the comment matching its stable identifier and synchronizes the updated
    ///             card with the board
    ///
    /// @param[in]  commentID  Stable identifier of the comment to remove
    ///
    /// @return     (Void) the comment collection and parent card state are updated in place
    ///
    /// @pre        commentID identifies a comment in the current card
    /// @post       Matching comments are absent locally; persistence after reopening requires the
    ///             parent callback to store the submitted snapshot
    ///
    func deleteComment(with commentID: UUID)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { deleteComment(with: commentID) }; return }
        comments.removeAll
        {
            $0.id == commentID
        }

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.dismissGeneratedActivity(_:)
    /// @brief      Dismiss one generated activity entry from the current card
    /// @details    Records the entry's stable identifier as dismissed and synchronizes that state
    ///             with the board
    ///
    /// @param[in]  activity  Generated activity entry selected for removal
    ///
    /// @return     (Void) the entry is removed from the rendered Activity feed
    ///
    /// @pre        activity is a generated entry belonging to the current card
    /// @post       The entry is hidden locally; persistence after reopening depends on the parent
    ///             callback
    ///
    func dismissGeneratedActivity(_ activity: GeneratedActivity)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { dismissGeneratedActivity(activity) }; return }
        dismissedActivityIDs.insert(activity.id)
        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.resetDate(for:)
    /// @brief      Reset the selected card date to its unset value
    /// @details    Clears only the requested date, synchronizes the card, and closes the calendar
    ///             sheet
    ///
    /// @param[in]  field  The date field to reset
    ///
    /// @return     (Void) clears local date state and submits its explicit clear flag
    ///
    /// @post       The other date is preserved and the active sheet is closed
    ///
    func resetDate(for field: DateField)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { resetDate(for: field) }; return }
        if saveDate(nil, kind: .date, for: field)
        {
            activeSheet = nil
        }
    }


    ///
    /// @fcn        CardDetailView.saveDate(_:kind:for:reminderOverride:intent:)
    /// @brief      Save or clear one card schedule endpoint
    /// @details    Normalizes the chosen precision, explicitly signals a cleared endpoint, and
    ///             restores both dates and kinds if card synchronization rejects the change
    ///
    /// @param[in]  value             Optional schedule value; nil explicitly clears the endpoint
    /// @param[in]  kind              Date, review, or collection kind selecting this operation's
    ///                               behavior
    /// @param[in]  field             Selected editable field or field key path
    /// @param[in]  reminderOverride  Reminder override (PlanItemReminder??)
    /// @param[in]  intent            Intent (PlenactSchedule.Intent)
    ///
    /// @return     (Bool) true when date and kind save together; false after restoring the original
    ///             selection
    ///
    /// @note       Commit date value and kind together; failed persistence retains the original
    ///             selection
    ///
    func saveDate(_ value: Date?, kind: CardDateKind, for field: DateField, reminderOverride: PlanItemReminder?? = nil, intent: PlenactSchedule.Intent = .init()) -> Bool
    {
        let previousIntents = (startIntent, finishIntent)
        if field == .start { startIntent = intent } else { finishIntent = intent }
        let previousReminder = planReminder
        if let reminderOverride { planReminder = reminderOverride }
        if field == .start && value == nil && !intent.isFlexible {
            planReminder?.clearStartTiming()
            if planReminder == PlanItemReminder() { planReminder = nil }
        }
        let previousStart = startDate, previousDue = dueDate    /* Schedule before editing     */
        let previousStartKind =                                 /* Prior schedule date kinds   */
            startDateKind, previousDueKind = dueDateKind
        let normalized = value.map                              /* Comparison-normalized value */
        {
            kind.normalized($0)
        }

        switch field
        {
        case .start:

            startDate = normalized;
            startDateKind = value == nil ? .date : kind

        case .due:

            dueDate = normalized;
            dueDateKind = value == nil ? .date : kind
        }

        if startDateKind != .dateAndTime || dueDateKind != .dateAndTime || startDate == nil || dueDate == nil {
            startIntent.expected = nil
        }
        guard CardScheduleRules.isValid(
            start: startDate, startKind: startDateKind, finish: dueDate, finishKind: dueDateKind),
        syncCardState(clearStartDate: field == .start && value == nil, clearDueDate: field == .due && value == nil)
        else
        {
            planReminder = previousReminder
            (startIntent, finishIntent) = previousIntents
            startDate = previousStart;
            dueDate = previousDue
            startDateKind = previousStartKind;
            dueDateKind = previousDueKind

            return false
        }

        let placementCalendar = checklistTypePlanningAccess?.document.calendar ?? .current
        if field == .start, cardMovementAccess.moveToDate != nil,
           let proposed = StartDatePlacement.proposed(
                value: normalized ?? intent.when?.placementDay(calendar: placementCalendar), kind: kind,
                previous: previousStart ?? previousIntents.0.when?.placementDay(calendar: placementCalendar),
                previousKind: previousStartKind,
                sourceDay: relocatedCard == nil ? listedOnDate : relocatedCard?.day,
                calendar: placementCalendar)
        { proposedStartDestination = proposed }
        return true
    }


    ///
    /// @fcn        CardDetailView.moveCardMenu(label:)
    /// @brief      Build the shared active-list destination menu
    /// @details    Lists supplied destinations and disables the menu when none exist. Selection
    ///             invokes the optional move callback before dismissing detail
    ///
    /// @param[in]  label  View builder providing the menu's visible control
    ///
    /// @return     (some View) destination-list menu
    ///
    /// @pre        availableLists contains appropriate destinations other than the current list
    /// @post       Construction does not move a card; selection dismisses even with no move
    ///             callback
    ///
    @ViewBuilder
    func moveCardMenu<Label: View>(@ViewBuilder label: () -> Label) -> some View
    {
        Menu
        {
            ForEach(availableLists)
            {
                list in
                Button(list.title)
                {
                    guard flushTextEdits() else { return }
                    onMoveToList?(list.id)
                    closeDetail()
                }
            }
        }
        label:
        {
            label()
        }

        .disabled(availableLists.isEmpty)
    }


    ///
    /// @fcn        CardDetailView.moveNote(to:)
    /// @brief      Move the current Note to another personal List
    /// @details    Calls the supplied move operation with the latest card snapshot and updates the
    ///             editor's location and record identity only when that operation succeeds
    ///
    /// @param[in]  collectionID  Identity of the destination personal List
    ///
    /// @return     (Void) keeps the existing location when the move cannot be completed
    ///
    /// @post       Successful moves update the editor's collection identity and List title
    ///
    func moveNote(to collectionID: UUID)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { moveNote(to: collectionID) }; return }
        guard let onMoveNoteToPersonalList,                                                     /* Callback handling checked movement between personal Lists */
        let sourceID = currentPersonalCollectionID,                                             /* Collection currently owning the Note                      */
        let moved = onMoveNoteToPersonalList(workingCardSnapshot, sourceID, collectionID)
        else
        {               /* Persisted Note with its destination-local identity        */
            return
        }


        let restore = editorBeforeMove()
        movedNoteIsSaved = movedNoteIsSaved ?? savedCardIDs.contains(recordID)
        recordID = moved.id
        currentListTitle = moved.listTitle
        self.currentPersonalCollectionID = collectionID
        bindMoveUndo(ownerID: collectionID, card: moved, restore: restore)
    }


    ///
    /// @fcn        CardDetailView.editorBeforeMove
    /// @brief      Resolve editor before move for CardDetailView
    /// @details    Uses `textSaves.cancel`
    ///
    /// @return     (() -> Void) editor before move
    ///
    private func editorBeforeMove() -> () -> Void
    {
        let original = (relocatedCard, recordID, currentListTitle, currentPersonalCollectionID,
                        movedNoteIsSaved, lastSavedHistoryCard, lockedSnapshot)
        return {
            textSaves.cancel()
            (relocatedCard, recordID, currentListTitle, currentPersonalCollectionID,
             movedNoteIsSaved, lastSavedHistoryCard, lockedSnapshot) = original
        }
    }


    ///
    /// @fcn        CardDetailView.bindMoveUndo(ownerID:card:restore:)
    /// @brief      Bind move undo
    /// @details    Uses `TransferConfirmationPresenter.shared.bindEditor`
    ///
    /// @param[in]  ownerID  Owner ID (UUID)
    /// @param[in]  card     Card to process
    /// @param[in]  restore  Callback for restore
    ///
    /// @return     (Void) No return value
    ///
    private func bindMoveUndo(ownerID: UUID, card: KanbanCard, restore: @escaping () -> Void)
    {
        let expected = workingCardSnapshot
        TransferConfirmationPresenter.shared.bindEditor(ownerID: ownerID, card: card,
            canRestore: { workingCardSnapshot == expected }, didRestore: restore)
    }


    ///
    /// @fcn        CardDetailView.currentImportanceLevel
    /// @brief      Resolve current importance level for CardDetailView
    /// @details    Uses `LibraryImportanceSelection.level` and `libraryImportance?.level`
    ///
    /// @return     (Int) current importance level
    ///
    var currentImportanceLevel: Int
    {
        if let relocatedCard
        {
            return LibraryImportanceSelection.level(cardID: recordID, collectionID: relocatedCard.ownerID,
                data: movedImportanceData)
        }

        return libraryImportance?.level(recordID) ?? 0
    }


    ///
    /// @fcn        CardDetailView.adjustCurrentImportance(by:)
    /// @brief      Adjust importance in the item's current owning collection
    /// @details    Uses the relocated owner when present and otherwise delegates to the current
    ///             importance controls
    ///
    /// @param[in]  direction  Direction supplied to this operation
    ///
    /// @return     (Void) no return value
    ///
    func adjustCurrentImportance(by direction: Int)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { adjustCurrentImportance(by: direction) }; return }
        if let relocatedCard
        {
            movedImportanceData = LibraryImportanceSelection.adjusting(cardID: recordID,
                collectionID: relocatedCard.ownerID, direction: direction, data: movedImportanceData)
        }
        else
        {
            libraryImportance?.adjust(recordID, direction)
        }
    }


    ///
    /// @fcn        CardDetailView.followMovedCard(_:)
    /// @brief      Retarget the open editor to the moved Card and its destination
    /// @details    Adopt the saved destination without closing the Card or Note editor Refreshes
    ///             the working identity, List title, and saved snapshot from the accepted move
    ///             result
    ///
    /// @param[in]  result  Result supplied to this operation
    ///
    /// @return     (Void) no return value
    ///
    func followMovedCard(_ result: CardMoveResult)
    {
        let restore = editorBeforeMove()
        textSaves.cancel()
        relocatedCard = result
        recordID = result.card.id
        currentListTitle = result.card.listTitle
        currentPersonalCollectionID = result.ownerID
        movedNoteIsSaved = result.isSaved
        lastSavedHistoryCard = result.card

        if isEditingLocked
        {
            lockedSnapshot = result.card
        }

        bindMoveUndo(ownerID: result.ownerID, card: result.card, restore: restore)
        ActivityRecentStore.remember(LibraryRecentItem(collectionID: result.ownerID, cardID: result.card.id))
    }


    ///
    /// @fcn        CardDetailView.saveRelocatedChange(_:)
    /// @brief      Save a mutation against the relocated Card's active owner
    /// @details    Requires a current relocation result and workspace access before saving the
    ///             supplied mutation
    ///
    /// @param[in]  change  Mutation or stored field change to apply
    ///
    /// @return     (Bool) whether the operation or eligibility check succeeds
    ///
    @discardableResult
    func saveRelocatedChange(_ change: (inout PersonalCollection, Int, Int) -> Void) -> Bool
    {
        guard let relocatedCard, let access = checklistTypePlanningAccess,
              relocatedCard.saveChange(using: access, change) else
        {
            return false
        }

        return true
    }


    ///
    /// @fcn        CardDetailView.personalListDestinationButton(_:)
    /// @brief      Build a menu action for moving a Note to one personal List
    /// @details    Shows the destination name, marks the current List, and disables selection of
    ///             the already active destination
    ///
    /// @param[in]  collection  Candidate personal List destination
    ///
    /// @return     (some View) destination button with current-location state
    ///
    func personalListDestinationButton(_ collection: PersonalCollection) -> some View
    {
        Button
        {
            moveNote(to: collection.id)
        }
        label:
        {
            Label(
                collection.isBrew && currentPersonalCollectionID != collection.id
                    ? "Up for Brew · Pause alerts" : collection.title,
                systemImage: currentPersonalCollectionID == collection.id ? "checkmark"
                    : (collection.isBrew ? "cup.and.saucer.fill" : "folder")
            )
        }
        .disabled(currentPersonalCollectionID == collection.id)
    }


    ///
    /// @fcn        CardDetailView.personalListMenu(label:)
    /// @brief      Build a menu for moving a Note between available personal Lists
    /// @details    Uses the supplied label as the menu trigger, provides one action per active
    ///             destination, and disables movement when no destination or callback is available
    ///
    /// @param[in]  label  View-builder closure that renders the menu trigger
    ///
    /// @return     (some View) List destination menu
    ///
    @ViewBuilder
    func personalListMenu<Label: View>(@ViewBuilder label: () -> Label) -> some View
    {
        Menu
        {
            ForEach(availablePersonalLists)
            {
                collection in
                personalListDestinationButton(collection)
            }
        }
        label:
        {
            label()
        }
        .disabled(availablePersonalLists.isEmpty || onMoveNoteToPersonalList == nil)
    }


    ///
    /// @fcn        CardDetailView.dateRow(for:)
    /// @brief      Build one start-date or due-date row
    /// @details    Opens date picker when tapped & enables swipe-to-remove only while date is set
    ///
    /// @param[in]  field  Date field represented by this row
    ///
    /// @return     (some View) date row with the appropriate add, edit, and removal actions
    ///
    /// @pre        field is either the card's start date or due date
    /// @post       Rendering the row does not modify the stored date
    ///
    @ViewBuilder
    func dateRow(for field: DateField) -> some View
    {
        let currentDate = field == .start ? startDate : dueDate                                                         /* Date currently stored for the selected field */
        let hasTiming = currentDate != nil || (field == .start ? startIntent : finishIntent).isFlexible
        let timeOnly    = workingCardSnapshot.usesTimeOnlySchedule(on: relocatedCard.map(\.day) ?? listedOnDate)        /* Time only                                    */
        let iconName    =                                                                                               /* Icon name                                    */
        timeOnly
        ? (field == .start ? "clock" : "checkmark.circle")
        : (field == .start ? "calendar" : "calendar.badge.clock")
        let title     =                                                         /* User-facing title          */
            timeOnly ? (field == .start ? "Start" : "Finish") : field.title
        let kind      =                                                         /* Content kind discriminator */
            field == .start ? startDateKind : dueDateKind
        let baseLabel = currentDate.map                                         /* Date label                 */
        {
            (timeOnly ? CardDateKind.time : kind).label(for: $0)
        }
        let dateLabel = (field == .start ? startIntent : finishIntent).label(baseLabel) ?? "Add date"
        let fieldName = field.title.lowercased()        /* Accessibility label value */

        let row = HStack(alignment: .center)    /* Rendered or stored item row  */
        {                                       /* Shared date-row presentation */
            Image(systemName: iconName)
            .foregroundStyle(.secondary)

            Text(title)
            .font(.body)

            Spacer()

            Button
            {
                activeSheet = .date(field)
            }
            label:
            {
                Text(dateLabel)
            }

            .buttonStyle(.plain)
            .accessibilityLabel("\(hasTiming ? "Edit" : "Add") \(fieldName)")
        }


        if hasTiming
        {
            ActivitySwipeRow(
                onDelete:
                {
                    resetDate(for: field)
                },
                deletionAccessibilityLabel: "Remove \(fieldName)"
            )
            {
                row
            }
        }
        else
        {
            row
        }
    }


    ///
    /// @fcn        CardDetailView.addChecklist(using:)
    /// @brief      Append a new empty checklist to the selected card's detail state
    /// @details    Adds a default checklist with its first item, syncs it to the card, scrolls it
    ///             into view, and focuses the item
    ///
    /// @param[in]  scrollProxy  Proxy used to scroll the new checklist into view
    ///
    /// @return     (Void) appends and synchronizes a checklist, then schedules scrolling
    ///
    /// @post       The new checklist's first item is visible and ready for editing
    ///
    func addChecklist(using scrollProxy: ScrollViewProxy)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { addChecklist(using: scrollProxy) }; return }
        let checklist = KanbanChecklist(title: "Checklist", showsCompletedCount: appearance?.showsChecklistCompletedCount ?? true, items: [
            ""])        /* New checklist with an initial item */

        checklists.append(checklist)

        checklistToFocus = checklist.id

        syncCardState()

        DispatchQueue.main.async
        {
            withAnimation(.easeInOut)
            {
                scrollProxy.scrollTo(checklist.id, anchor: .center)
            }
        }
    }


    ///
    /// @fcn        CardDetailView.deleteChecklist(with:)
    /// @brief      Remove a checklist from the selected card's detail state
    /// @details    Filters the checklist collection by its stable identifier
    ///
    /// @param[in]  checklistID  Identifier of the checklist to remove
    ///
    /// @return     (Void) removes matching checklists and emits the current card snapshot
    ///
    /// @post       The selected checklist is no longer rendered in the Checklists section
    ///
    func deleteChecklist(with checklistID: UUID)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { deleteChecklist(with: checklistID) }; return }
        checklists.removeAll
        {
            $0.id == checklistID
        }


        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.renameChecklist(with:to:subtitle:)
    /// @brief      Rename a checklist on the current card
    /// @details    Trims the proposed title, preserves the checklist's items and completion state,
    ///             and syncs the card
    ///
    /// @param[in]  checklistID  Stable identifier of the checklist to rename
    /// @param[in]  title        Proposed checklist title
    /// @param[in]  subtitle     Proposed context; nil preserves the existing value, empty text
    ///                          clears it
    ///
    /// @return     (Void) updates the checklist and parent card when the title is non-empty
    ///
    /// @pre        checklistID identifies a checklist in the current card
    /// @post       The checklist displays the trimmed title; blank titles leave state unchanged
    ///
    func renameChecklist(with checklistID: UUID, to title: String, subtitle: String? = nil)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { renameChecklist(with: checklistID, to: title, subtitle: subtitle) }; return }
        guard
        let checklistIndex = checklists.firstIndex(where:
            {                                                   /* Position of the checklist to rename */
                $0.id == checklistID
            })
        else
        {
            return
        }


        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)        /* Normalized checklist title */

        guard !trimmedTitle.isEmpty else
        {
            return
        }


        let checklist = checklists[checklistIndex]      /* Current checklist snapshot */

        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id,
            title: trimmedTitle, subtitle: subtitle ?? checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: checklist.items,
            completedItemIndices: checklist.completedItemIndices
        )

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.toggleAllItems(in:)
    /// @brief      Check every item or clear all checks in one checklist
    /// @details    Clears completion for a nonempty checklist whose every item is checked;
    ///             otherwise checks every item, including blank-title actions
    ///
    /// @param[in]  checklistID  Stable identifier of the checklist to update
    ///
    /// @return     (Void) updates item completion state and synchronizes the card
    ///
    /// @pre        checklistID identifies a checklist on the current card
    /// @post       All items are checked, or all are unchecked when they were already all checked
    ///
    func toggleAllItems(in checklistID: UUID)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { toggleAllItems(in: checklistID) }; return }
        guard
        let checklistIndex = checklists.firstIndex(
            where:
            {                           /* Checklist whose action completion states are toggled together */
                $0.id == checklistID
            })
        else
        {
            return
        }


        let checklist            = checklists[checklistIndex]           /* Current checklist snapshot */
        let manual = checklist.items.indices.filter {
            checklist.style != .steps || checklist.items[$0].type != .linkedCard
        }
        guard !manual.isEmpty else { return }
        let complete = !manual.allSatisfy { checklist.items[$0].isCompleted }
        for index in manual { checklists[checklistIndex].items[index].isCompleted = complete }

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.moveChecklist(with:direction:)
    /// @brief      Move a checklist to an adjacent or absolute position
    /// @details    Removes the selected checklist and reinserts it at the requested position
    ///
    /// @param[in]  checklistID  Stable identifier of the checklist to move
    /// @param[in]  direction    Requested destination from ChecklistMoveDirection
    ///
    /// @return     (Void) updates checklist order and synchronizes the card
    ///
    /// @pre        checklistID identifies a checklist on the current card
    /// @post       The checklist occupies the requested position; boundary and single-checklist
    ///             moves leave order unchanged
    ///
    func moveChecklist(with checklistID: UUID, direction: ChecklistMoveDirection)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { moveChecklist(with: checklistID, direction: direction) }; return }
        // Ensure the checklist exists and there is more than one checklist to move
        guard
        let sourceIndex = checklists.firstIndex(where:
            {                                           /* Checklist position before reordering */
                $0.id == checklistID
            }),                         /* Current checklist position */
        checklists.count > 1
        else
        {
            return
        }


        let destinationIndex: Int       /* Position resolved from the requested direction */

        switch direction
        {
        case .top:

            destinationIndex = 0

        case .up:

            destinationIndex = max(sourceIndex - 1, 0)

        case .down:

            destinationIndex = min(sourceIndex + 1, checklists.count - 1)

        case .bottom:

            destinationIndex = checklists.count - 1
        }


        guard sourceIndex != destinationIndex else
        {
            return
        }


        let movedChecklist = checklists.remove(at: sourceIndex)         /* Checklist temporarily removed for reinsertion */

        checklists.insert(movedChecklist, at: destinationIndex)

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.addItem(to:text:)
    /// @brief      Append a new item to a checklist
    /// @details    Appends one action per nonblank line while preserving existing records and
    ///             completion states
    ///
    /// @param[in]  checklistID  Identifier of the checklist receiving the new item
    /// @param[in]  text         Submitted checklist action writing, including supported multiline
    ///                          input
    ///
    /// @return     (Void) updates the matching checklist and submits the card snapshot
    ///
    /// @post       The new item appears above the checklist's Add item... control
    ///
    func addItem(to checklistID: UUID, text: String)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { addItem(to: checklistID, text: text) }; return }
        // Find the index of the checklist to which the new item will be added
        guard
        let checklistIndex = checklists.firstIndex(where:
            {                                                   /* Checklist receiving the new action */
                $0.id == checklistID
            })
        else
        {               /* Target checklist position */
            return
        }


        let lines = MultilineEntry.titles(text)
        let numbered = OrderedActionText.numbered(lines)
        let titles = lines.indices.map { numbered[$0] ?? lines[$0] }        /* Ordered display titles */

        guard !titles.isEmpty else
        {
            return
        }

        let checklist = checklists[checklistIndex]      /* Checklist group and items */

        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id, title: checklist.title, subtitle: checklist.subtitle, style: (checklist.items.isEmpty || checklist.hasBlankStarter) && checklist.style == .standard && !numbered.isEmpty ? .numbered : checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: (checklist.hasBlankStarter ? [] : checklist.items) + titles.map
            {
                KanbanChecklistItem(title: $0)
            },
            completedItemIndices: checklist.completedItemIndices
        )

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.toggleItem(in:at:)
    /// @brief      Toggle one checklist item's completion state
    /// @details    Replaces the matching value-type checklist with updated completed item indices
    ///
    /// @param[in]  checklistID  Identifier of the checklist being updated
    /// @param[in]  itemIndex    Zero-based index of the item being toggled
    ///
    /// @return     (Void) replaces completion state and emits the updated card snapshot
    ///
    /// @pre        The caller supplies a valid current itemIndex; only checklist existence is
    ///             guarded here
    /// @post       The selected item changes between complete and incomplete
    ///
    func toggleItem(in checklistID: UUID, at itemIndex: Int)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { toggleItem(in: checklistID, at: itemIndex) }; return }
        // Find the index of the checklist being updated
        guard
        let checklistIndex = checklists.firstIndex(where:
            {                                                   /* Checklist containing the action to toggle */
                $0.id == checklistID
            })
        else
        {               /* Checklist being toggled */
            return
        }


        let checklist            = checklists[checklistIndex]           /* Checklist being updated               */
        var completedItemIndices = checklist.completedItemIndices       /* Mutable set of completed item indices */

        // Toggle the completion state of the specified item within the checklist
        if completedItemIndices.contains(itemIndex)
        {
            completedItemIndices.remove(itemIndex)
        }
        else
        {
            completedItemIndices.insert(itemIndex)
        }


        // Update the checklist with the new set of completed item indices
        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id,
            title: checklist.title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: checklist.items,
            completedItemIndices: completedItemIndices
        )

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.updateItem(in:at:with:)
    /// @brief      Update one checklist item's text
    /// @details    Replaces the matching value-type checklist with an updated item label
    ///
    /// @param[in]  checklistID  Identifier of the checklist being updated
    /// @param[in]  itemIndex    Zero-based index of the item being edited
    /// @param[in]  text         New display text for the item
    ///
    /// @return     (Void) updates the item title and submits the card snapshot
    ///
    /// @post       The edited text is displayed in the checklist row
    ///
    /// @note       Missing checklists or out-of-range indices leave state unchanged; text is not
    ///             trimmed
    ///
    func updateItem(in checklistID: UUID, at itemIndex: Int, with text: String)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { updateItem(in: checklistID, at: itemIndex, with: text) }; return }
        // Find the index of the checklist being updated
        guard
        let checklistIndex = checklists.firstIndex(where:
            {                                                   /* Checklist containing the action to replace */
                $0.id == checklistID
            })
        else
        {               /* Checklist being edited */
            return
        }


        // Retrieve the checklist being updated
        let checklist = checklists[checklistIndex]      /* Checklist being edited */

        // Ensure the item index is within the bounds of the checklist's items array
        guard checklist.items.indices.contains(itemIndex) else
        {
            return
        }


        var items = checklist.items     /* Mutable checklist actions */

        items[itemIndex].title = text           /* Update the text while preserving stable item identity       */

        // Update the checklist with the modified items array
        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id,
            title: checklist.title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: items,
            completedItemIndices: checklist.completedItemIndices
        )

        scheduleTextSave()
    }


    ///
    /// @fcn        CardDetailView.deleteItem(in:at:)
    /// @brief      Delete one checklist item
    /// @details    Removes the item and shifts completed item indices that follow it
    ///
    /// @param[in]  checklistID  Identifier of the checklist being updated
    /// @param[in]  itemIndex    Zero-based index of the item being deleted
    ///
    /// @return     (Void) removes the record and submits the card snapshot
    ///
    /// @post       The selected item is removed from the checklist
    ///
    /// @note       Missing checklists or out-of-range indices leave state unchanged
    ///
    func deleteItem(in checklistID: UUID, at itemIndex: Int)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { deleteItem(in: checklistID, at: itemIndex) }; return }
        // Find the index of the checklist being updated
        guard
        let checklistIndex = checklists.firstIndex(where:
            {                                                   /* Checklist containing the action to delete */
                $0.id == checklistID
            })
        else
        {               /* Checklist being edited */
            return
        }


        // Retrieve the checklist being updated
        let checklist = checklists[checklistIndex]      /* Checklist before item removal */

        // Ensure the item index is within the bounds of the checklist's items array
        guard checklist.items.indices.contains(itemIndex) else
        {
            return
        }


        var items = checklist.items     /* Mutable checklist actions */

        items.remove(at: itemIndex)     /* Remove the specified item from the checklist    */

        // Recalculate the set of completed item indices after the deletion
        let completedItemIndices: Set<Int> = Set(       /* Completion indices adjusted for removal */

            checklist.completedItemIndices.compactMap
            {
            (index: Int) -> Int? in     /* Previous completion position */

                // Skip the index if it matches the deleted item index
                guard index != itemIndex else
                {
                    return nil
                }


                return index > itemIndex ? index - 1 : index
            }
        )

        // Update the checklist with the recalculated completed item indices
        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id,
            title: checklist.title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: items,
            completedItemIndices: completedItemIndices
        )

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.updateActionDetail(checklistID:itemID:detail:)
    /// @brief      Save reduced detail content into its owning checklist action
    /// @details    Replaces only the selected item's content while preserving checklist and item
    ///             identity
    ///
    /// @param[in]  checklistID  Stable identity of the containing checklist
    /// @param[in]  itemID       Stable identity of the owning checklist action
    /// @param[in]  detail       Updated reduced detail content
    ///
    /// @return     (Void) updates checklist state and synchronizes the parent card
    ///
    /// @pre        checklistID and itemID identify an Action Detail item on the current card
    /// @post       The parent card contains the updated Action Detail when both IDs resolve
    ///
    func updateActionDetail(checklistID: UUID, itemID: UUID, detail: KanbanChecklistActionDetail)
    {
        if requiresCompletedEditConfirmation { requestCompletedEdit { updateActionDetail(checklistID: checklistID, itemID: itemID, detail: detail) }; return }
        guard
        let checklistIndex = checklists.firstIndex(
            where:
            {                           /* Position of the checklist containing the requested action */
                $0.id == checklistID
            })
        else
        {
            return
        }


        let checklist = checklists[checklistIndex]      /* Owning checklist */

        guard
        let itemIndex = checklist.items.firstIndex(where:
            {                                                   /* Position of the requested checklist action */
                $0.id == itemID
            })
        else
        {
            return
        }


        var items = checklist.items     /* Mutable checklist actions */

        items[itemIndex].content = .actionDetail(detail)

        checklists[checklistIndex] = KanbanChecklist(
            id: checklist.id,
            title: checklist.title, subtitle: checklist.subtitle, style: checklist.style, showsCompletedCount: checklist.showsCompletedCount,
            items: items
        )

        syncCardState()
    }


    ///
    /// @fcn        CardDetailView.checklistBlock(for:workspace:)
    /// @brief      Build a checklist block wired to card checklist actions
    /// @details    Connects row actions to checklist state handlers and supplies the one-time
    ///             first-item focus request
    ///
    /// @param[in]  checklist  Checklist data and identity used to configure the block
    /// @param[in]  workspace  Workspace (StepWorkspace?)
    ///
    /// @return     (some View) identified checklist block with edit, completion, add, delete, and
    ///             rename actions
    ///
    /// @pre        checklist belongs to the current card's checklist collection
    /// @post       Rendering the block does not mutate checklist state
    ///
    @ViewBuilder
    func checklistBlock(for checklist: KanbanChecklist, workspace: StepWorkspace?) -> some View
    {
        let checklistIndex =            /* Checklist index */
        checklists.firstIndex(where:
            {
                $0.id == checklist.id
            }) ?? 0                     /* Current checklist position */

        ChecklistBlock(
            checklist: workspace?.displaying(checklist) ?? checklist,
            workspace: workspace,
            onReplace: { value in
                guard let index = checklists.firstIndex(where: { $0.id == value.id }), !isEditingLocked else { return false }
                if requiresCompletedEditConfirmation
                {
                    requestCompletedEdit {
                        guard checklists.indices.contains(index), checklists[index].id == value.id else { return }
                        let previous = checklists
                        checklists[index] = value
                        if !syncCardState() { checklists = previous }
                    }
                    return true
                }
                let previous = checklists
                checklists[index] = value
                guard syncCardState() else { checklists = previous; return false }
                return true
            },
            onCreateStep: { name, itemID in
                createStepCard(name, checklistID: checklist.id, itemID: itemID)
            },
            onChangeCompletedCount:
            {
                value in
                guard let index = checklists.firstIndex(where: { $0.id == checklist.id }) else { return }
                let previous = checklists
                let current = checklists[index]
                checklists[index] = KanbanChecklist(id: current.id, title: current.title,
                    subtitle: current.subtitle, style: current.style, showsCompletedCount: value, items: current.items)
                if !syncCardState() { checklists = previous }
            },
            linkedCardsByID: linkedCardsByID,
            onDelete:
            {
                deleteChecklist(with: checklist.id)
            },
            onAddItem:
            {
                text in
                addItem(to: checklist.id, text: text)
            },
            onToggleItem:
            {
                itemIndex in
                toggleItem(in: checklist.id, at: itemIndex)
            },
            onUpdateItem:
            {
                itemIndex, text in
                updateItem(in: checklist.id, at: itemIndex, with: text)
            },
            onDeleteItem:
            {
                itemIndex in
                deleteItem(in: checklist.id, at: itemIndex)
            },
            onOpenActionDetail:
            {
                itemID in

                activeSheet = .actionDetail(checklist.id, itemID)
            },
            onRename:
            {
                title in
                renameChecklist(with: checklist.id, to: title)
            },
            onEditHeading:
            {
                title, subtitle in
                renameChecklist(with: checklist.id, to: title, subtitle: subtitle)
            },
            onToggleAllItems:
            {
                toggleAllItems(in: checklist.id)
            },
            onMove:
            {
                direction in
                moveChecklist(with: checklist.id, direction: direction)
            },
            canMoveUp: checklistIndex > 0,
            canMoveDown: checklistIndex < checklists.count - 1,
            focusFirstItem: checklist.id == checklistToFocus,
            onFirstItemFocused:
            {
                checklistToFocus = nil
            },
            onChangeType:
            {
                item in
                guard let index = checklists.firstIndex(where:
                    {
                        $0.id == checklist.id
                    }),
                let position = checklists[index].items.firstIndex(where:
                    {
                        $0.id == item.id
                    })
                else
                {
                    return false
                }

                let previous = checklists                       /* Previous value for comparison */
                var items    = checklists[index].items          /* Items being processed         */
                var updated  = item                             /* Edited value to publish       */

                if case .linkedCard = updated.content, updated.linkedCollectionID == nil
                {
                    updated.linkedCollectionID =
                    currentPersonalCollectionID ?? checklistCollectionID
                    ?? checklistTypePlanningAccess?.document.weeks.first(where:
                        {
                            $0.startKey == checklistTypePlanningAccess?.document.currentWeekKey
                        })?.id
                }

                items[position] = updated
                checklists[index] = KanbanChecklist(
                    id: checklist.id, title: checklists[index].title, subtitle: checklists[index].subtitle, style: checklists[index].style, showsCompletedCount: checklists[index].showsCompletedCount, items: items,
                    completedItemIndices: checklists[index].completedItemIndices)

                if !syncCardState()
                {
                    checklists = previous;

                    return false
                }

                return true
            },
            showsRowBackground: !showsArtworkBehindSections
        )
        .id(checklist.id)
    }


    ///
    /// @fcn        CardDetailView.saveDisplayAppearance(_:format:)
    /// @brief      Save display and decoration together while retaining the complete record
    /// @details    Rejected updates restore the local draft and keep Appearance open
    ///
    /// @param[in]  updated  Proposed appearance overrides, or nil to restore inherited styling
    /// @param[in]  format   Explicit Card, Note, or picture preview format to retain with the
    ///                      appearance
    ///
    /// @return     (Bool) whether the canonical update accepted the snapshot
    ///
    func saveDisplayAppearance(_ updated: ItemAppearance?, format: ItemDisplayFormat) -> Bool
    {
        let previousAppearance   = appearance           /* Previous appearance   */
        let previousFormat       = displayFormat        /* Previous format       */
        let previousPresentation = presentation         /* Previous presentation */
        let previousDescription  = descriptionText      /* Previous description  */
        let previousDetails      = showsNoteDetails     /* Previous details      */

        dismissEditing()

        // Photo placements commit independently from the appearance sheet's older draft
        var merged = updated ?? ItemAppearance()
        merged.headerPhoto = appearance?.headerPhoto
        merged.inactiveStyle = appearance?.inactiveStyle
        appearance = merged.isEmpty ? nil : merged
        displayFormat = format
        presentation = [.note, .title, .text].contains(format) ? .note : .card
        showsNoteDetails = false

        if !hasEditedDescription
        {
            descriptionText = lastSavedHistoryCard.descriptionText
        }

        guard syncCardState() else
        {
            appearance = previousAppearance
            displayFormat = previousFormat
            presentation = previousPresentation
            descriptionText = previousDescription
            showsNoteDetails = previousDetails

            return false
        }

        return true
    }


    ///
    /// @fcn        CardDetailView.cardCoverPanel(onDone:)
    /// @brief      Present the current item's cover controls
    /// @details    Wraps the shared cover controls in a sheet-sized navigation surface with an
    ///             explicit Done action and database error presentation
    ///
    /// @param[in]  onDone  Action invoked by the cover panel's Done button
    ///
    /// @return     (some View) cover editing panel
    ///
    func cardCoverPanel(onDone: @escaping () -> Void) -> some View
    {
        NavigationStack
        {
            ScrollView
            {
                VStack(spacing: 20)
                {
                    headerPhotoControls
                    coverControls
                }
            }
            .navigationTitle("Photos & Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar
            {
                ToolbarItem(placement: .confirmationAction)
                {
                    Button("Done", action: onDone)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .databaseActivityOverlay()
    }


    ///
    /// @fcn        CardDetailView.addMenu(using:)
    /// @brief      Build the card or note's contextual Add menu
    /// @details    Provides reaction, cover, checklist, date, and comment actions while excluding
    ///             presentation-specific actions for dividers
    ///
    /// @param[in]  scrollProxy  Proxy used to reveal newly added content in the detail view
    ///
    /// @return     (some View) the card or note's contextual add menu
    ///
    @ViewBuilder
    func addMenu(using scrollProxy: ScrollViewProxy) -> some View
    {
        if requiresCompletedEditConfirmation
        {
            Button { requestCompletedEdit() } label:
            {
                Image(systemName: "plus.circle").font(.title2)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Edit completed item before adding content")
            .accessibilityIdentifier("note.addMenu")
        }
        else
        {
        Menu
        {
            if displayFormat != .divider
            {
                Button("Add reaction", systemImage: "face.smiling")
                {
                    dismissEditing()

                    activeSheet = .reactions
                }

                Button("Photos & Appearance", systemImage:
                    "photo"
                )
                {
                    dismissEditing()

                    activeSheet = .cover
                }
            }


            Button
            {
                showsNoteDetails = true

                addChecklist(using: scrollProxy)
            }
            label:
            {
                Label("Add checklist", systemImage: "checklist")
            }

            Button
            {
                activeSheet = .date(.start)
            }
            label:
            {
                Label(startDate == nil && !startIntent.isFlexible ? "Add start date" : "Edit start date", systemImage:
                    "calendar"
                )
            }

            Button
            {
                activeSheet = .date(.due)
            }
            label:
            {
                Label(dueDate == nil && !finishIntent.isFlexible ? "Add due date" : "Edit due date", systemImage:
                    "calendar.badge.clock"
                )
            }

            if displayFormat != .divider && !isEditingLocked && !startIntent.isFlexible && !finishIntent.isFlexible
            {
                Button("Expected Window", systemImage: "clock.badge.questionmark")
                {
                    dismissEditing()
                    activeSheet = .expectedWindow
                }
            }

            Button
            {
                showsNoteDetails = true
                richTextFocusedField = .comment
            }
            label:
            {
                Label("Add comment", systemImage: "text.bubble")
            }
        }
        label:
        {
            Image(systemName: "plus.circle")
            .font(.title2)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Add to \(displayFormat.title.lowercased())")
        .accessibilityIdentifier("note.addMenu")
        }
    }
}


/// @section Purpose
///     Commit pasted Note images and their owned media together before updating the editor
extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.insertInlineImages(_:into:at:)
    /// @brief      Save inline image placement and owned attachments before publishing the changed
    ///             description
    /// @details    Requires a value from `image.pngData()` before continuing
    ///
    /// @param[in]  images  Clipboard images to retain as owned Card or Note media
    /// @param[in]  body    Original attributed description
    /// @param[in]  range   Cursor or replacement range in the original attributed body
    ///
    /// @return     (NSAttributedString?) Updated attributed body, or nil if image insertion cannot
    ///             be committed
    ///
    func insertInlineImages(_ images: [UIImage], into body: NSAttributedString, at range: NSRange) -> NSAttributedString?
    {
        guard !requiresCompletedEditConfirmation, !hasDeletedCard, !hasMovedCard, !isEditingLocked,
              range.location >= 0, range.location <= body.length,
              range.length >= 0, range.length <= body.length - range.location else { return nil }
        let previous = attachments
        var imported: [KanbanAttachment] = []
        do
        {
            let insertion = NSMutableAttributedString(string: "")
            for image in images
            {
                guard let bytes = image.pngData() else { throw CocoaError(.fileReadCorruptFile) }
                let media = try CardAttachmentStore.saveMedia(bytes, kind: .photo, fileExtension:
                    "png"
                )
                imported.append(media)
                guard let file = media.fileName else { throw CocoaError(.fileWriteUnknown) }
                if insertion.length > 0 { insertion.append(NSAttributedString(string: "\n")) }
                insertion.append(NSAttributedString(attachment: PlanInlineImageAttachment(fileName: file)))
            }
            let inserted = NSMutableAttributedString(attributedString: body)
            inserted.replaceCharacters(in: range, with: insertion)
            let encoded = PlanRichText.encode(inserted)
            var updated = workingCardSnapshot
            updated.descriptionOverride = encoded
            updated.attachments = previous + imported
            guard saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard)) else
            { throw CocoaError(.fileWriteUnknown) }
            attachments = previous + imported
            hasEditedDescription = true
            descriptionText = encoded
            return inserted
        }
        catch
        {
            try? CardAttachmentStore.removeDeletedFiles(Set(imported.flatMap(\.storedFileNames)),
                                                       keeping: Set(previous.flatMap(\.storedFileNames)))
            attachmentNoticeMessage =
                "Could not insert the photo. Your text is unchanged. Please try again"
            showingAttachmentNotice = true
            return nil
        }
    }
}


/// @section Purpose
///     Coordinate deferred text persistence with explicit Card-editor lifecycle boundaries
extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.splitNewNoteWriting(_:fromTitle:)
    /// @brief      Promote multiline writing only during the new Note editing session
    /// @details    Uses `titleText.trimmingCharacters` and `NoteCreationText.split`
    ///
    /// @param[in]  text       Text to process
    /// @param[in]  fromTitle  From title (Bool)
    ///
    /// @return     (Void) No return value
    ///
    func splitNewNoteWriting(_ text: String, fromTitle: Bool)
    {
        guard focusesNewNoteTitle, presentation == .note, !isEditingLocked,
              fromTitle || titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let writing = NoteCreationText.split(text, existingBody: fromTitle ? descriptionText : "")
        else { return }
        titleText = writing.title
        hasEditedDescription = true
        descriptionText = writing.body
        focusedField = .description
    }


    ///
    /// @fcn        CardDetailView.scheduleTextSave
    /// @brief      Schedule a checked Card text save only while the item remains editable and owned
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @return     (Void) No return value
    ///
    func scheduleTextSave()
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return }
        textSaves.schedule { syncCardState() }
    }


    ///
    /// @fcn        CardDetailView.flushTextEdits
    /// @brief      Flush pending writing and save dirty editor state before accepting a lifecycle
    ///             boundary
    /// @details    Uses `textSaves.cancel`
    ///
    /// @return     (Bool) True when the editor can accept the requested persistence boundary
    ///
    @discardableResult
    func flushTextEdits() -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else
        {
            textSaves.cancel()
            return true
        }
        // Legacy divider markers are hidden in the title field.
        let savedTitle = lastSavedHistoryCard.isSectionDivider
            ? (lastSavedHistoryCard.sectionHeading ?? "") : lastSavedHistoryCard.word
        let dirty = titleText != savedTitle
            || subtitleText != lastSavedHistoryCard.subtitle
            || checklists != lastSavedHistoryCard.checklists
            || (hasEditedDescription
                && descriptionText != (lastSavedHistoryCard.descriptionOverride ?? ""))
        guard dirty else { textSaves.cancel(); return true }
        return syncCardState()
    }
}


extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.saveCompletionReflection(_:_:_:)
    /// @brief      Save one optional reflection through the existing owner and failure-aware save
    ///             path
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @param[in]  eventID  Event ID (UUID?)
    /// @param[in]  rating   Rating (Int?)
    /// @param[in]  text     Text to process
    ///
    /// @return     (Bool) False retains the sheet and draft for retry without reporting success
    ///
    func saveCompletionReflection(_ eventID: UUID?, _ rating: Int?, _ text: String) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return false }
        var updated = workingCardSnapshot
        guard updated.setCompletionReflection(eventID: eventID, rating: rating, text: text)
        else { return false }
        return saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard))
    }
}


extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.hideCompletionActivity(_:)
    /// @brief      Hide a completion Activity entry only after its owner accepts the visibility
    ///             update
    /// @details    Requires `updated.setCompletionActivityHidden(entryID, hidden: true)` before
    ///             continuing
    ///
    /// @param[in]  entryID  Entry ID (String)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    @discardableResult
    func hideCompletionActivity(_ entryID: String) -> Bool
    {
        var updated = workingCardSnapshot
        guard updated.setCompletionActivityHidden(entryID, hidden: true) else { return false }
        return saveCompletionActivityVisibility(updated)
    }


    ///
    /// @fcn        CardDetailView.restoreCompletionActivity
    /// @brief      Restore hidden completion rows without exposing unrelated dismissed generated
    ///             entries
    /// @details    Uses `updated.completionActivity.map` and
    ///             `updated.dismissedActivityIDs.subtract`
    ///
    /// @return     (Void) No return value
    ///
    func restoreCompletionActivity()
    {
        var updated = workingCardSnapshot
        let keys = Set(updated.completionActivity.map(\.visibilityID))
        updated.dismissedActivityIDs.subtract(keys)
        _ = saveCompletionActivityVisibility(updated)
    }


    ///
    /// @fcn        CardDetailView.saveCompletionActivityVisibility(_:)
    /// @brief      Preserve both live editor state and persisted visibility across later autosaves
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @param[in]  updated  Updated (KanbanCard)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    private func saveCompletionActivityVisibility(_ updated: KanbanCard) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return false }
        guard saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard)) else
        {
            showsActivitySaveFailure = true
            return false
        }
        dismissedActivityIDs = updated.dismissedActivityIDs
        return true
    }
}


extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.deleteEarlierCompletion(_:)
    /// @brief      Delete earlier completion
    /// @details    Requires `!hasDeletedCard, !hasMovedCard, !isEditingLocked` before continuing
    ///
    /// @param[in]  event  Event (ItemCompletionEvent)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func deleteEarlierCompletion(_ event: ItemCompletionEvent) -> Bool
    {
        guard !hasDeletedCard, !hasMovedCard, !isEditingLocked else { return false }
        var updated = workingCardSnapshot
        guard updated.removeEarlierCompletion(event) else { return false }
        return saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard))
    }
}


extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.stepWorkspace
    /// @brief      Resolve step workspace for CardDetailView
    /// @details    Uses `access.document.weeks.first` and `access.stepGraph`
    ///
    /// @return     (StepWorkspace?) step workspace when available
    ///
    var stepWorkspace: StepWorkspace?
    {
        guard let access = checklistTypePlanningAccess,
              let owner = currentPersonalCollectionID ?? checklistCollectionID
                ?? access.document.weeks.first(where: { $0.startKey == access.document.currentWeekKey })?.id
        else { return nil }
        let graph = access.stepGraph(owner: owner, cardID: recordID)
        return graph.targets[graph.parentID] == nil ? nil : graph
    }

    ///
    /// @fcn        CardDetailView.createStepCard(_:checklistID:itemID:)
    /// @brief      Commit the parent link and its new child together in one checked owner save
    /// @details    Requires `access.saveWeek(current)` before continuing
    ///
    /// @param[in]  name         Name to use
    /// @param[in]  checklistID  Checklist ID (UUID)
    /// @param[in]  itemID       Item ID (UUID?)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func createStepCard(_ name: String, checklistID: UUID, itemID: UUID?) -> Bool
    {
        if requiresCompletedEditConfirmation
        {
            requestCompletedEdit {
                if !createStepCard(name, checklistID: checklistID, itemID: itemID)
                { DatabaseActivity.shared.report("Could not create the linked Card. Please try again.") }
            }
            return true
        }
        guard !isEditingLocked, !hasDeletedCard, !hasMovedCard,
              let access = checklistTypePlanningAccess, let graph = stepWorkspace,
              let source = graph.targets[graph.parentID], let index = checklists.firstIndex(where: { $0.id == checklistID }),
              syncCardState() else { return false }
        let id = source.collectionID
        let week = access.resolveWeek?(id)
        let library = access.resolveStepLibrary?(id)
        guard var owner = week?.collection ?? library,
              let list = owner.lists.firstIndex(where: { $0.id == source.listID && !$0.isArchived }),
              let position = owner.lists[list].cards.firstIndex(where: { $0.id == recordID }),
              owner.lists[list].cards[position].checklists == checklists,
              !owner.lists[list].cards[position].isEditingLocked else { return false }
        do
        {
            let parent = try StepCardCreation.append(name, to: &owner, list: list, parent: position,
                                                     checklist: index, replacing: itemID)
            if var current = week
            {
                current.collection = owner
                guard access.saveWeek(current) else { return false }
            }
            else if !access.saveLibrary(owner) { return false }
            checklists = parent.checklists
            lastSavedHistoryCard = parent
            return true
        }
        catch { return false }
    }
}

///
/// Step card creation
///
/// @section    Purpose
///     Create a Card that can be referenced by a linked step
///
@MainActor
enum StepCardCreation
{
    ///
    /// @fcn        StepCardCreation.append(_:to:list:parent:checklist:replacing:root:)
    /// @brief      Append the new Card for the checklist step
    /// @details    Uses `name.trimmingCharacters`, `KanbanList.reservedCardMaximum` and
    ///             `title.contains`
    ///
    /// @param[in]     name       Name to use
    /// @param[in,out] owner      Owner (inout PersonalCollection)
    /// @param[in]     list       List containing the affected items
    /// @param[in]     parent     Parent (Int)
    /// @param[in]     checklist  Checklist (Int)
    /// @param[in]     replacing  Replacing (UUID?)
    /// @param[in]     root       Root (URL)
    ///
    /// @return     (KanbanCard) append
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func append(_ name: String, to owner: inout PersonalCollection, list: Int, parent: Int,
                       checklist: Int, replacing: UUID?,
                       root: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)) throws -> KanbanCard
    {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let maximum = KanbanList.reservedCardMaximum(owner.lists)
        guard !title.isEmpty, !title.contains(where: \.isNewline), !KanbanCard.isDividerTitle(title),
              maximum < Int.max, owner.lists.indices.contains(list),
              owner.lists[list].cards.indices.contains(parent),
              owner.lists[list].cards[parent].checklists.indices.contains(checklist)
        else { throw CocoaError(.validationMissingMandatoryProperty) }
        let id = try PortableCreationIdentity.reserve(proposed: maximum + 1, root: root)
        var child = owner.lists[list].makeItem(id: id, title: title, description: "",
            presentationOverride: .card, actions: [])
        var updated = owner.lists[list].cards[parent]
        if let replacing, let old = updated.checklists[checklist].items.first(where: { $0.id == replacing })
        { child.isTitleChecked = old.isCompleted }
        guard updated.checklists[checklist].linkStep(child, owner: owner.id, replacing: replacing)
        else { throw CocoaError(.validationMissingMandatoryProperty) }
        owner.lists[list].cards[parent] = updated
        owner.lists[list].cards.append(child)
        return owner.lists[list].cards[parent]
    }
}


extension CardDetailView
{
    ///
    /// @fcn        CardDetailView.presentDescriptionLink(_:)
    /// @brief      Present description link
    /// @details    Requires `!isEditingLocked, !requiresCompletedEditConfirmation, !hasMovedCard,
    ///             !hasDeletedCard` before continuing
    ///
    /// @param[in]  selection  Selection (DescriptionLink)
    ///
    /// @return     (Void) No return value
    ///
    func presentDescriptionLink(_ selection: DescriptionLink) {
        guard !isEditingLocked, !requiresCompletedEditConfirmation, !hasMovedCard, !hasDeletedCard else { return }
        dismissEditing()
        editingLink = selection
    }


    ///
    /// @fcn        CardDetailView.openDescriptionLink(_:)
    /// @brief      Open description link
    /// @details    Uses `DescriptionLink.itemID`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (Void) No return value
    ///
    func openDescriptionLink(_ value: String) {
        guard let id = DescriptionLink.itemID(value), let target = stepWorkspace?.targets[id],
              !target.card.isSectionDivider, flushTextEdits() else { missingLink = true; return }
        linkedDestination = DescriptionLinkDestination(target)
    }


    ///
    /// @fcn        CardDetailView.saveDescriptionLink(_:_:)
    /// @brief      Save description link
    /// @details    Requires `access.saveWeek(week)` before continuing
    ///
    /// @param[in]  selection  Selection (DescriptionLink)
    /// @param[in]  choice     Choice (DescriptionLinkChoice)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func saveDescriptionLink(_ selection: DescriptionLink, _ choice: DescriptionLinkChoice) -> Bool {
        guard !isEditingLocked, !requiresCompletedEditConfirmation, !hasMovedCard, !hasDeletedCard,
              flushTextEdits() else { return false }
        let encoded: String
        switch choice {
        case .create(let title):
            guard let access = checklistTypePlanningAccess, let graph = stepWorkspace,
                  let source = graph.targets[graph.parentID] else { return false }
            let week = access.resolveWeek?(source.collectionID)
            guard var owner = week?.collection ?? access.resolveStepLibrary?(source.collectionID),
                  let list = owner.lists.firstIndex(where: { $0.id == source.listID && !$0.isArchived }),
                  let parent = owner.lists[list].cards.firstIndex(where: { $0.id == recordID }),
                  owner.lists[list].cards[parent].descriptionText == descriptionText,
                  let updated = try? DescriptionLinkCreation.append(title, selection: selection, to: &owner,
                                                                    list: list, parent: parent)
            else { return false }
            if var week {
                week.collection = owner
                guard access.saveWeek(week) else { return false }
            } else if !access.saveLibrary(owner) { return false }
            lastSavedHistoryCard = updated
            encoded = updated.descriptionText
        case .set(let value):
            if let value, let id = DescriptionLink.itemID(value) {
                guard let graph = stepWorkspace, id != graph.parentID,
                      let target = graph.targets[id], !target.card.isSectionDivider else { return false }
            }
            guard let body = selection.replacing(in: descriptionText, with: value) else { return false }
            var updated = workingCardSnapshot
            updated.descriptionOverride = body
            guard saveEditedSnapshot(updated.recordingEdits(from: lastSavedHistoryCard)) else { return false }
            encoded = body
        }
        hasEditedDescription = true
        descriptionText = encoded
        return true
    }
}

///
/// Description link creation
///
/// @section    Purpose
///     Create a destination item for text selected in a description
///
@MainActor
enum DescriptionLinkCreation
{
    ///
    /// @fcn        DescriptionLinkCreation.append(_:selection:to:list:parent:root:)
    /// @brief      Add the item referenced by the description link
    /// @details    Requires `!original.isEditingLocked, !original.isSectionDivider` before
    ///             continuing
    ///
    /// @param[in]     name       Name to use
    /// @param[in]     selection  Selection (DescriptionLink)
    /// @param[in,out] owner      Owner (inout PersonalCollection)
    /// @param[in]     list       List containing the affected items
    /// @param[in]     parent     Parent (Int)
    /// @param[in]     root       Root (URL)
    ///
    /// @return     (KanbanCard) append
    ///
    /// @throws     Reports `CocoaError`
    ///
    static func append(_ name: String, selection: DescriptionLink, to owner: inout PersonalCollection,
                       list: Int, parent: Int,
                       root: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)) throws -> KanbanCard {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let maximum = KanbanList.reservedCardMaximum(owner.lists)
        guard owner.lists.indices.contains(list), !owner.lists[list].isArchived,
              owner.lists[list].cards.indices.contains(parent), !title.isEmpty,
              !title.contains(where: \.isNewline), !KanbanCard.isDividerTitle(title), maximum < Int.max
        else { throw CocoaError(.validationMissingMandatoryProperty) }
        let original = owner.lists[list].cards[parent]
        guard !original.isEditingLocked, !original.isSectionDivider else { throw CocoaError(.fileWriteNoPermission) }
        let id = try PortableCreationIdentity.reserve(proposed: maximum + 1, root: root)
        guard let encoded = selection.replacing(in: original.descriptionText, with: DescriptionLink.item(owner.id, id))
        else { throw CocoaError(.fileWriteUnknown) }
        let child = owner.lists[list].makeItem(id: id, title: title, description: "",
                                               presentationOverride: .card, actions: [])
        var updated = original
        updated.descriptionOverride = encoded
        updated = updated.recordingEdits(from: original)
        owner.lists[list].cards[parent] = updated
        owner.lists[list].cards.append(child)
        return updated
    }
}

extension CardDetailView {
    ///
    /// @fcn        CardDetailView.saveExpectedWindow(_:enabled:)
    /// @brief      Save expected window
    /// @details    Requires `!isEditingLocked, !requiresCompletedEditConfirmation` before
    ///             continuing
    ///
    /// @param[in]  window   Window (ExpectedWindow)
    /// @param[in]  enabled  Enabled (Bool)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func saveExpectedWindow(_ window: ExpectedWindow, enabled: Bool) -> Bool {
        guard !isEditingLocked, !requiresCompletedEditConfirmation else { return false }
        let previous = (dueDate, dueDateKind, finishIntent)
        dueDate = window.finish
        dueDateKind = .dateAndTime
        finishIntent.period = nil
        var intent = startIntent
        intent.period = nil
        intent.expected = enabled ? true : nil
        if saveDate(window.start, kind: .dateAndTime, for: .start, intent: intent) { return true }
        (dueDate, dueDateKind, finishIntent) = previous
        return false
    }
}
