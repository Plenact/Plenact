Plenact cards can hold local photos, local videos, recorded audio, and web links. Attachment controls are presented from card details.

## User Experience

Users can choose supported media through the system photo picker, add a valid `http` or `https` link, and view attachments associated with a Card or Note. Removal uses the existing save-first, retained-reference cleanup; media retained by Week, personal collections, archives, or undo snapshots must not be deleted.

### Inline header image

Tap an uncovered part of the Card or Note header to bring the image below the status bar. The editor slides down while the image is open. Tap the image or its chevron to fold it back. Reduce Motion skips the slide. This temporary view preserves the saved crop and leaves editing controls available. To open the original attachment, use **View header image** beside **Add photos** in the Gallery.

### Photo Gallery

Cards and Notes share a horizontal **Gallery** of their existing photo attachments. The selected cover is shown separately, once; the active header photo is also omitted from the Gallery strip and is accessible through **View header image** beside **Add photos**, including when it is the only photo or also serves as the cover. These are presentation choices; the originals remain attached. Other videos and links retain their own **Attachments** grid. Use the existing Add Attachment entry for the first photo, then **Add photos** in the Gallery for more.

Tap **Gallery** or its chevron to collapse or expand the photo strip in either a Card or Note. Collapse is local presentation state and leaves photos, captions, and order unchanged. **Add photos** remains available; adding a new gallery photo expands the strip when the existing automatic section-expansion setting is enabled

Each photo's options menu offers **Add/Edit caption**, **Move earlier/later**, **Set as Cover**, and confirmed **Remove photo**. Drag a photo onto another Gallery photo to reorder it, or use **Arrange** and the native reorder handles. Menu movement is an alternative to drag gestures. Removal can be canceled and removes only the current item's reference; it does not directly delete image bytes.

Captions are optional text over the bottom of each photo. The overlay shows up to three lines; the full caption is available to VoiceOver, in its editor, and in the scrollable full-photo preview (also when the image is unavailable). Caption **Cancel** preserves the record; **Save** trims surrounding whitespace, and clearing the field removes the caption.

The optional `KanbanAttachment.caption` field is additive Codable metadata: older records without it still decode and nil captions omit the key. Gallery order reuses the canonical attachment array, rearranging only non-cover photo slots while preserving cover, video, and link positions. Photo UUIDs, filenames, added dates, bundled references, and captions stay together. No second photo store, file renaming, destructive migration, upload, or synchronization is introduced.

### Card covers

Open **Card/Note actions → Appearance → Card Cover**, in its own section below Banner background, for a visual chooser of attached photos, **Add Photo as Cover**, and **Remove Cover**. Cover changes apply immediately, separately from the Appearance icon/background draft; Done returns to Appearance. Photo thumbnail menus also offer **Set as Cover**. Selection is explicit: attaching a photo normally never creates a cover. Removing a cover keeps the attachment and bytes; removing the selected attachment clears the cover without choosing a fallback.

Covers reuse the selected attachment UUID; no second image file is saved. Audio, videos, and links are not cover choices. The device-only **Board Settings → Show card covers** switch hides row previews without altering content. Original bundled example photos use an optional typed `exampleImage` reference instead of a Documents filename, so canceled example drafts create no files and cleanup never treats these app resources as user media.

`CardCoverPreview` downscales local/bundled photos off the main actor before displaying bounded, decorative previews. Its decode path applies image orientation and limits the longest edge to 960 pixels. Missing images show a visible unavailable notice. It does not fetch images from external links.

### Offline Cover Library

Open **Card detail → Appearance → Card Cover → Browse Cover Library**. The chooser starts with **All Covers**. Browse eight albums of 50 illustrations each or search titles and tags within the selected album. Tap a named preview to select it. **Cancel** leaves the Card unchanged. The selected cover has a checkmark and an accessible label. Accessibility text sizes use a single column with wrapping labels.

The [bundled cover images](../../../Design/CoverLibrary/CardCoverImages/) include 400 PNGs at 960 × 480 pixels and the search index, `cover-tags.json`. See the [Cover Library guide](../../../Design/CoverLibrary/README.md) for generation instructions and compatibility checks.

Selection creates lightweight attachment metadata referencing the bundled image through the existing `exampleImage` field. Repeated selection reuses a matching attachment UUID rather than adding duplicates. Changing covers preserves personal photos and earlier illustration attachments, which can be reused or removed in the normal gallery. **Remove Cover** clears only the selected cover; **Show card covers** remains the device-only row visibility switch.

Existing demo selections, attachment formats, storage keys, and user covers remain unchanged. Categories organize artwork, not cards. Nothing is automatically applied, no card text is analyzed or transmitted, and canceled browsing creates no files. Color customization and recommendations remain future work.

## Implementation

Attachment code is grouped in [`AttachmentStore.swift`](AttachmentStore.swift),
[`AttachmentViews.swift`](AttachmentViews.swift), [`CreationAttachments.swift`](CreationAttachments.swift),
[`DrawingEditor.swift`](DrawingEditor.swift), and [`CoverLibrary.swift`](CoverLibrary.swift).
Appearance controls and backgrounds live in the adjacent `Appearance` feature. Together these provide:

- `KanbanAttachment` and `KanbanAttachmentKind` metadata models.
- `CardAttachmentStore` for local media files and link validation.
- Photo/video picker transfer handling.
- Shared Card/Note photo Gallery, caption/arrangement sheets, preview, and source-selection UI.

Board JSON stores lightweight attachment metadata. Imported media bytes are written atomically under unique filenames in the app's private `Documents/CardAttachments` directory.

## Data and Privacy

Attachments are local to this app installation. This feature does not upload, synchronize, share, encrypt, or back up media. Links may open external websites, whose own privacy practices apply.

Do not present private-container storage as guaranteed secure sharing or backup. Never delete attachment files without first checking all card metadata references.

## Limitations

- No cloud or multi-device attachment synchronization.
- No collaborative attachment permissions.
- No external document-provider workflow.
- Legacy broad orphan-pruning paths still ignore cleanup errors; confirmed deletion uses candidate-only cleanup and reports failures.

Developers changing attachment Codable fields or paths must preserve existing metadata and file references.

### Picture display

**Appearance → Display as → Picture → Save** displays the existing selected Card Cover as the item’s image in Board/focused Today rows. Picture rows show the full image at its natural proportions using the same background thumbnail decoder. A missing selection shows **Choose picture**; missing image bytes show **Picture unavailable**. The image fills the rounded List row with no internal padding, visible title/footer, or ellipsis. The stored title and caption identify it to VoiceOver, and tapping opens the same record for editing. In detail, tap the picture/placeholder to open Appearance and Card Cover. Switching formats retains all photo identities, captions, filenames, cover selection, and other content. Save a Divider’s new Picture format before choosing a cover. Cover selection remains immediate and separate from the cancelable format/icon/background draft.


### Voice capture

Today → Quick capture → Voice records temporary AAC/M4A audio with an explicit Audio/Text/Both save choice. Only Audio/Both create a `.audio` attachment; Text/Both append reviewed text to the item’s writing while retaining existing formatting. Audio files use `CardAttachmentStore`, so existing retained-reference cleanup, archives, and offline workspace backup include them. A waveform thumbnail opens a playback view; audio is never decoded as a photo or used as a cover. Draft files are removed on capture dismissal, and rejected commits remove newly created attachment files. Microphone and speech authorization are requested at their respective first uses. Speech availability is device/language dependent; on-device recognition is used where supported, with the system service otherwise potentially requiring a connection.

## Editable drawings

Quick capture Drawing uses PencilKit with finger/Pencil input. A drawing is a photo attachment with a PNG preview and optional `drawingFileName` sidecar containing editable strokes. Include `storedFileNames` when retaining or removing attachments so both files survive backup, archive retention and cleanup. Legacy photos omit the optional field. Draft cancellation writes no persistent files; capture failures clean both files. Saved edits prepare new files and preserve attachment identity before the existing Card/Note update callback publishes metadata. Old files remain until normal retention cleanup.

Edit drawing exposes PNG (white or transparent) and JPEG (white) export through the system share sheet. Raster output is cropped with padding and capped at 4096 pixels per edge; the editable original is unchanged. Temporary exports are removed after sharing.

Existing Cards and Notes also offer **Add Attachment → Drawing**. It opens the same editable canvas and image export options as Quick capture. Done appends a drawing attachment while keeping the item's current content and cover; Cancel adds nothing. A rejected update removes the newly prepared preview and stroke files and keeps the canvas open for retry.

Day/Week templates retain attachment references, including drawing stroke sidecars. Both targeted deletion and general pruning consult the template store before deleting files. If templates cannot be decoded, cleanup retains media rather than guessing. Applied copies use new attachment identities and immutable shared files; editing a drawing writes new files.

## Share a file into Plenact

In Photos, Files or a compatible host, share one item and select **New Plenact Card** or **New Plenact Note** in the Share sheet action list. Check **Edit Actions** if necessary. Open Plenact after the confirmation, review the title and destination in the active workspace, and tap **Add**. Use **Discard** to remove the queued copy. The original stays with the source app.

The two iOS Action extensions share the same controller and activation rule. They accept one photo, video, audio file, PDF or Word document. A provider offering only a file URL is checked after selection. Other formats and multiple selections are unsupported. A host controls its own context menu and the types it offers.

The app and both extensions require the App Group `group.com.plenact.app.capture`. Device and distribution profiles must cover this group for `com.plenact.app`, `com.plenact.app.card` and `com.plenact.app.note`. Build the Plenact scheme to embed both actions.

The group holds pending files outside individual profiles. Copies remain on this device until saved or discarded. The extension has no workspace access. It copies the provider file into a hidden temporary directory and publishes the directory by renaming it. Plenact waits for an active workspace and an available editor. Pending files are offered one at a time. A rejected save cleans up the attempted attachment and leaves the queued copy for retry. If interrupted before Add, only the incoming file and destination type are retained. PDFs and Word files use the document attachment kind and Quick Look.

### Verification

Run `PlenactTests/SharedCaptureTests` for the embedded action rules, provider lifetime, same-name isolation, invalid inputs, byte retention and rejected commits. On a signed test phone, share a photo from Photos to a Card and a DOCX from Files to a Note. Check both appear in the Share sheet, confirm each destination, save, relaunch and open the attachments. Repeat with PDF and video, then discard a shared draft and confirm the source file remains intact.
