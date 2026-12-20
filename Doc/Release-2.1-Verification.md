# Plenact iOS 2.1 follow-up verification

Use a build containing the local fixes. The previously distributed build will not include them. Record the commit, build, device, iOS version and result for each route. Stop on a crash, missing content or unexpected edits. Retain the crash report and the last known good backup.

## Morning iPhone pass

Before upgrading, save an independent native backup outside the app and check that you can open its folder. Keep the original. Use disposable Cards for the following checks. Keep the existing installation and avoid downgrading. Run destructive recovery tests only in an isolated workspace.

1. **Storage and startup.** Open an existing calendar and template library. Compare a saved Week, a custom routine, its version history and an attachment before and after relaunch. On a simulator also exercise interrupted migration recovery, corrupt references and large payloads.
2. **Card opening.** Start with the original crashing Card. Open and close three times from Week and three times from a standalone List or Day. Confirm a single detail per tap, artwork and labels, title focus and no changes after Back. Repeat with a long title and a Note. Repeat in a distribution build. The Debug stack guard samples heading entry and cannot rule out a device crash.
3. **Reminders.** Set future Start and Finish, two Start offsets and a Finish alert. Swipe to clear Start. Check the Finish alert, undo and verify the Start offsets return. Repeat with the Schedule editor. Confirm actual delivery with notifications allowed.
4. **Copied links.** Link A to B in a routine, plus a link outside that routine. Apply to another Week. Check both links, then duplicate both items together. The local link should follow the copy and the external one should stay put. Delete the last target in the test copy and create another item. The old link must never open the new item.
5. **Portable conversion.** In an isolated Simulator workspace, reconstruct a Card with inline media, an internal link, a header, flexible timing, routine origin and checklist choices. Verify the destination and asset identity. Verify unknown fields and broken references block conversion. Retain both folders from edited export. Template versions and Day recovery history stay in the exact native backup. Desktop acceptance and live sync require separate validation.
6. **Launch isolation.** Run the absent-store export test before first-run eligibility, matching Week and corrupt calendar tests. Compare with a run in isolation.
7. **Preferences.** Move and restore an existing item without changing its checklist count override. Create a new checklist under a different parent preference. Check that existing choices survive reopening.
8. **Schedule and text entry.** Choose a calendar day, Cancel, reopen and Save. Try an invalid range. Check the title cursor in New Card and New Note, type after an emoji in an existing checklist item, and edit each evening reflection field with the keyboard open.
9. **Layout.** Navigate directly to a middle Week list. Check neighbor previews, overview width, return to the first list and the wide single List. Scroll a long editable Studio photo Note. Its inline title may scroll. The status strip should stay clean and the bottom toolbar should remain usable. Check both small and large screens.

## Boundaries

The ID reservation covers references still present in the scanned active and archived lists. It cannot repair identities already reused in old data or find every inbound reference from another workspace. Template copies remap only destinations included in the copy. Treat ambiguous portable references as a review condition. Use the native backup for recovery.

## Portable test package notes

These optional fields are iOS test-adapter extensions. The shared desktop schema and deployed clients have not been updated or verified. Do not use a successful iOS test import as authorization to sync a live workspace.

| Data | Mapping and limits |
| --- | --- |
| Today’s Focus title | The optional Card field `today_focus_title` stores the exact native `todayFocusTitle` string, including whitespace and Unicode. Keep the regular title separate. Omit the key when unset or cleared. Older records without it use the regular title. Reject null and other non-string values. |
| Card details | Preserve start_intent, finish_intent, routine_origin and location_options when present. Date and time precision still use the existing schedule values. |
| Appearance | Carry banner_style, shows_checklist_completed_count, inactive_style and header_photo. The header references the converted attachment ID. |
| Checklist | Preserve style, subtitle and shows_completed_count. An absent override stays absent on load. |
| Description | Map the owning collection and item through portable UUIDs and the image filename through the asset table. Keep dimensions, alignment, run order and web links. Reject unresolved or ambiguous imports. |
| Recovery | The edited test package pairs current editable contents with EditedNativeBackup. Keep them together. Day recovery records and template version snapshots are native-only. A fresh migration containing unsupported history may still require review. |

### Focus title regression checks

Run these tests on an isolated iOS Simulator using the synthetic cases in [Fix03FocusTitleTests.swift](../Test/BugFixes/Fix03FocusTitleTests.swift).

- `MigrationContentTests/testPortableRichDescriptionAndTimingSurviveReconstruction` checks the exported key, exact reconstructed value, display fallback and malformed values.
- `MigrationStudioTests/testFocusTitleSurvivesEditedExportAndClearingRestoresFallback` checks that adding or clearing a title survives export and reopening, and an unrelated edit preserves the existing title.

A package produced before this fix may have already omitted a custom title. If the original native data is available, regenerate the test package from it. Reopening an older package cannot recover a missing value.

### Additional verification notes

The hosted calendar test drives the sheet’s own selection and button handlers in a Debug host. It does not tap physical touch targets. The Quick Capture template test exercises layout changes because presentation is now chosen before opening the composer. The checklist editor starts with an insertion point after existing text, including emoji. The Focus dismissal test requires an intermediate partially visible frame.
