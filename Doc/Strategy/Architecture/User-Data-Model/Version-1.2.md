# Plenact User Data Model 1.2

**Supported User Data Model versions:** 1.0 published base, 1.1 and 1.2 working definitions.

Working definition for an iOS and Windows private workspace. Use synthetic data while building adapters. Version 1.0 remains the published contract. The [1.1 appearance extension](Version-1.1.md), native backup formats and service protocol keep their own versions. No release, production migration or network access is implied.

## What travels together

A [workspace document](Contracts/1.2/workspace-export.schema.json) carries one workspace UUID, model version `1.2`, payload schema version `1`, an intact 1.1 document in `base_workspace`, and the 17 groups in the [registry](Contracts/1.2/registry.json). The nested 1.0 document owns identity, content order, planning dates, profiles, references, tombstones and assets. The base and extensions are one snapshot. Validate all three layers before use.

Every group key is required. Use an empty array for no records and null for an unset optional value. Explicit false and zero survive transport. A missing group cannot mean “delete this group.” Records extend base IDs within this workspace. Never match by title, profile display name, native integer alone or array position. Keep stable identity mappings for local IDs. Preserve ordered arrays and unmodified groups across edits. A client unable to do so must decline writes.

| Groups | Changes and mapping |
| --- | --- |
| cards | Extend the same Card or Note with outcome, optional note, inactivity, completion and reopening history, metadata with keywords, named fields and creation place, Focus title, location choices, schedule intent, reminders, routine origin, cover visibility, checklist presentation and edit context. Completed must agree with the base flag. Inactivity is independent. |
| appearances, custom_icons, media | Resolve owner, header photo, custom icon, attachment kind, example image, banner, section title visibility, fold state, checklist counts, colors, inactive styling and background. Keep 1.1 artwork and global Week appearance. |
| rich_content | Ordered text runs by owner and field retain emphasis, color, font, link destination, inline image asset, alignment and width. Preserve the source text fallback. |
| labels, saved_filters | Retain custom RGB, a single parent within a category and saved Library criteria. Resolve labels before filters. |
| profiles, settings | Preserve personal direction, saved places, checklist count defaults, Strike and reminder defaults, new Card layout, metadata editor visibility, move confirmation, empty sections, completed and inactive styles, list counts, Today return delay and Activity preview size. Resolve the legacy completed-style switch only when no explicit style exists. |
| strike_plans | Day plus ordered objectives, importance, origin, link snapshot, outcome, avoidance and note. A removed Card needs an explicit unavailable reference. Do not recreate it from its title. |
| inspirations, reflections | Keep words, sources, favorites, media, revisits, timed rhythm, moments with snapshots and reflections, prompt progress, answers and feedback. |
| reminder_history | Stable series ID and UTC occurrence anchor identify a response stream. Keep the action, time and follow-up flag for each response. Opening, dismissing, acknowledging, checking and reopening are separate actions. No response is unknown. An open is never proof of completion. |
| template_revisions, routine_responses, review_decisions | Retain immutable template snapshots and restoration lineage, weekly review choices and review actions with any selected date. Historical IDs must retain their original meaning when routines change. |
| windows | Preserve week start, board behavior, named views with ordered list IDs, list templates, scoped activity and four daily appearance periods. Map native Board to collection, archived Cards to base content, Day priorities to planning and owned files to assets. |

## Scheduling and recovery

Map Swift startSchedule and finishSchedule onto base start and due with their corresponding precision, plus start_intent and finish_intent. Preserve the zone, offset, ambiguity choice and UTC instant for exact dates. Keep date-only and time-only values distinct. Open expressions stay open. Relative windows preserve the original anchor and bounds across midnight and travel. Expected Window requires two ordered date-and-time endpoints. Clear the flag when moving without times. Apply the same rules to a routine origin.

Keep recurrence days, local minutes, intervals, completion keys and response settings. Journal entries may outlive a removed reminder. Preserve historical series IDs. Rebuild local notification requests only after import and explicit device permission. Do not replay alerts during validation. Decide which device delivers alerts before enabling multi-device reminders.

## Native boundaries

The [inventory](Contracts/1.2/source-index.json) lists Swift Codable declarations, fields, enum cases, literal preference segments and selected Windows value headers. The routes table on each baseline type covers 38 added fields. Routes name the primary extension destination, base label color or local recovery. Schedule routes also use the base dates and Expected Window flag described above. It identifies changes relative to the [frozen mapping](Source-Coverage.json). A disposition identifies the feature responsible for review. It does not assert a field-by-field native conversion. Dynamic keys, file bytes, conditional encoders and runtime defaults require separate checks.

* Keep Comfort Mode, reading size, location capture precision, desktop selection and My Day height in the separate [local settings schema](Contracts/1.2/device-settings.schema.json). On iOS, 0 follows the mode, 1 follows the device and 2 through 13 select the twelve text sizes. Never copy permissions or enable location capture from another device.
* Keep viewport, fold hints, local bookmark ordering, recents, draft setup, sample seed flags, alarm signatures, snoozes, queued and followAt values, migration journals and undo buffers on their originating device. Retired Card IDs and empty Board retired IDs protect local recovery. Resolve pending deletions and emit authorized tombstones before sharing. Never turn recovery snapshots into live Cards.
* Treat locations, notes, reflections and reminder history as private. Exclude development seed settings. Use synthetic fixtures for verification. Never transfer sandbox paths, credentials or notification registrations.
* The existing iOS archive is a local backup. Check Application Support/Inspirations.json, InspirationMedia/ and ReminderHistory/responses.json separately when building the adapter. Resolve original icons, inline images, media, attachments, avatars, backgrounds and artwork to verified assets. Block promotion on missing bytes. JSON validation cannot establish byte integrity.
* Windows C++/WinUI writes its own store version 1 and local export. Preserve that store and its attachment ownership rules. The C# reference probe and WinRT JSON smoke test do not implement a desktop migration.

## Verification and release boundary

Use the [synthetic workspace](Contracts/1.2/Fixtures/complete-workspace.json) for codec tests. In a combined checkout the shared Doc tree and PlenactiOS Doc tree must have identical 1.2 JSON. Run the steps in PlenactiOS/Tools/UserDataModel/README.md, followed by PlenactWin/App/Scripts/Build.ps1 -Test on Windows.

Before live sharing, implement both native adapters and test native save, restart, edit, reverse transfer and recovery with asset bytes. Require explicit read and write capability for 1.2. Never silently strip extensions for older writers. Keep the [synchronization rules](Synchronization.md) for owner checks, transaction revisions, retries, conflicts and deletions. Extend the service and storage mappings and test offline concurrent edits and interrupted transfers before publishing. The current validator checks structure and selected relationships offline. It grants no access and makes no changes to native stores.
