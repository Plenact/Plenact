# Features

Feature code compiles into the existing `Plenact` application target. Canonical records live in
[Models](../Models/README.md); workspace ownership and routing live in [App](../App/README.md).

## Feature map

| Folder | Responsibility |
| --- | --- |
| Activity | Recent and saved content, archive inspection |
| Appearance | Item/Board styling, Studio materials, artwork, and appearance editing |
| Attachments | Media metadata, capture, galleries, covers, header photos, and drawings |
| Boards | Board composition, viewport, zoom, and drag/swipe routing |
| Calendar | Dated Week ownership, storage, and calendar navigation |
| Capture | Inline and full Card/Note creation and creation reveal |
| Cards | Detail editing, checklists, locations, completion, history, and previews |
| Examples | Bundled examples, starter content, and reversible example loading |
| Importance | Owner-qualified importance and star controls |
| Labels | Reusable labels and assignment editing |
| Library | Personal Lists/Boards, Coming Soon, and collection workflows |
| Lists | Focused Day/List presentation, List metadata, and rescheduling |
| Movement | Checked Card/List movement, copying, and destination selection |
| Planning | Daily planning, check-ins, reviews, routines, and recovery transactions |
| Profile | Local profile, first-run setup, preferences, and settings |
| Search | Derived workspace search and owner-resolved result actions |
| Sections | Day sections and section transfer |
| Sync | Separate shared-demo API foundation and database activity feedback |
| Today | Today composition, Focus, encouragement, shortcuts, and scroll behavior |

## Integration rules

- Keep canonical ownership and checked persistence explicit. Derived UI must not become a second
  content store.
- Reuse existing lifecycle, schedule, media-retention, and editing policies before adding a parallel
  implementation.
- Preserve Codable compatibility, archived content, and source bytes during migrations.
- Keep local profile identity separate from remote authentication. Do not enable remote operations
  or upload private content as part of unrelated interface work.
- Add focused tests for changed behavior and document feature-specific data/privacy boundaries.

See the [detailed file map](../../Doc/ProjectLayout.md) and [application source guide](../README.md).
