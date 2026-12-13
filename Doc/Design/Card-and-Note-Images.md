# Card and Note images

Current implementation reference — December 12, 2026

## Summary

Plenact has six main image roles across Cards and Notes. These describe how an image is used, rather than six file formats or six independently stored copies

| Role | Description | Where it appears |
| --- | --- | --- |
| Background artwork | Decorative artwork behind the item’s content, with the existing Studio appearance and readability controls | Behind an opened Card or Note |
| Cover image | A selected attached photo featured as the item’s cover | Card/Note List previews, picture presentations, and supported opened-item cover previews |
| Header photo | A selected attached photo with its own header placement and crop | Across the top of the opened Card or Note; the editor calls this **Header image** |
| Photo attachments | Photos owned by the item and available for viewing or featuring | The item’s attachment collection/gallery |
| Inline images | Image placements within written content | Inside a Note’s rich-text body |
| Custom image icon | A user-supplied image used as the item’s identifying mark | Supported item icon and header/preview presentations |

Drawings are another source of attached artwork, rather than a seventh placement role. A drawing can retain editable PencilKit strokes alongside its rendered image

## Background artwork

Background artwork is an appearance surface, separate from the cover and header selections. It can come from the available bundled artwork collections or the supported Studio photo/artwork sources

An explicit item surface takes precedence over inherited List/Board artwork. New-item defaults supply an initial appearance without repainting existing items. A color or texture surface is also an appearance choice; it does not become an image attachment just because it is used as a background

See [Personalization Studio](Personalization-Studio.md) for inheritance, storage, and provider boundaries, and [Card background portfolio](Card-Background-Portfolio.md) for the artwork collections

## Header Image browser

**Browse header image library** opens **Header Image** for both Cards and Notes

- **Plenact headers** offers curated scenery and activity-specific bundled illustrations as portrait-screen-width landscape previews, 88 or 132 points high (about two or three standard navigation-bar heights)
- **Choose from Photos** opens the system media picker for a personal photo
- **Open Cover Image Library** opens the full existing illustration catalog, using the chosen image as a header

Choosing a header leaves the cover unchanged. The current bundled header is marked with a checkmark, and the existing header crop controls remain available after selection. Canceling a browser does not change the header

## Cover, header, and attached original

A photo attachment can supply a cover, a header, or both. The cover and header may reference the same attached photo or different attached photos

- Selecting a cover uses the attachment identity retained in `coverAttachmentID`
- Selecting a header uses `appearance.headerPhoto`, including its attachment identity and header crop
- The **Use header for both** action selects the same original for both roles
- Removing a cover or header placement keeps the original photo attached
- Removing the underlying photo is a separate attachment-removal action
- Featured cover and header photos are omitted from the Gallery strip to avoid duplicate display; this is a presentation choice, not deletion
- When a header is applied, **View header image** beside **Add photos** opens its original, even if no other gallery photos remain

Header cropping changes the placement, not the original attached image. Background artwork remains independent of both selections

## Inline images and custom icons

Pasting images into a Note body creates owned photo attachments and rich-text image placements referencing their saved filenames. The inline presentation and the retained attachment therefore refer to the same imported media

A custom image icon is selected through item appearance/icon customization and retained in `appearance.customIcon`. It is an identifying mark; selecting it does not also select a cover, header, or background

## Naming for future work

Use **background artwork**, **cover image**, **header photo** (or the existing UI label **Header image**), **photo attachment**, **inline image**, and **custom image icon** when discussing these features

When a request says only “the image,” identify which role is intended before changing selection or removal behavior. In particular, distinguish removing a placement from removing the retained original

This inventory documents the native implementation. It does not expand portable export, cloud synchronization, provider availability, or media-transfer guarantees

## Implementation references

- [Item appearance and header placement](../../Src/Features/Appearance/AppearanceModels.swift)
- [Studio surfaces](../../Src/Features/Appearance/StudioSurfaces.swift)
- [Cover selection and attachment ownership](../../Src/Models/KanbanCard.swift)
- [Card/Note image controls](../../Src/Features/Cards/CardDetailView.swift)
- [Inline image insertion](../../Src/Features/Cards/CardDetailActions.swift)
- [Attachment media and editable drawing metadata](../../Src/Features/Attachments/AttachmentStore.swift)


## Bundled template headers

Jmr and the other bundled routine templates give each activity Card an offline header matched to its purpose, including coffee for Pow-wow, strength training for Gym, and sleep artwork for Sleep. The same artwork is available in the Header Image gallery. Car Wash uses travel/car imagery and Church uses quiet-morning artwork from the existing collection

Template application copies each header attachment and remaps its placement to the new attachment identity. Covers remain independent. Dividers and Notes are not assigned automatic headers

Bundled library revision 10 fills missing headers on recognized starter activities while preserving selected headers, locked items, custom templates, and scheduled workspace Cards. Loading prepares this update in memory without rewriting stored bytes
